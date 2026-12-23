import std/[atomics, importutils, tables, unittest]

import app/core/eventemitter
import app/global/global_singleton
import app/global/user_profile
import app_service/service/chat/dto/chat
import app_service/service/chat/service as chat_service
import backend/core
import ./support/qt_app

privateAccess(UserProfile)
privateAccess(chat_service.Service)

ensureQtCoreApp()

const OwnKey = "0x0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8"
const FriendKey = "friend-key"

proc rememberPubKey(): string =
  singletonInstance.userProfile.pubKey

proc restorePubKey(saved: string) =
  singletonInstance.userProfile.pubKey = saved

suite "leaveChat self":
  test "leaving the own chat id keeps self-chat and the other chats":
    let saved = rememberPubKey()
    defer: restorePubKey(saved)
    singletonInstance.userProfile.pubKey = OwnKey

    let events = createEventEmitter()
    let chats = chat_service.newService(events, nil, nil)
    chats.chats[OwnKey] = ChatDto(id: OwnKey, name: "My notes", active: true, chatType: ChatType.OneToOne)
    chats.chats[FriendKey] = ChatDto(id: FriendKey, name: "Alice", active: true, chatType: ChatType.OneToOne)

    var left: seq[string] = @[]
    events.on(SIGNAL_CHAT_LEFT) do(e: Args):
      left.add(ChatArgs(e).chatId)

    let requestsBefore = requestId.load
    chats.leaveChat(OwnKey)
    check requestId.load == requestsBefore

    check chats.chats.hasKey(OwnKey)
    check chats.chats.hasKey(FriendKey)
    check chats.getChatById(OwnKey).name == "My notes"
    check left.len == 0
