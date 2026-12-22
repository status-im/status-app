import std/[json, unittest]
import app_service/service/chat/self_chat_provisioning

const ownId = "self"

proc loadWithReply(chats, reply: JsonNode): JsonNode =
  ensureSelfChat(chats, ownId, proc(chatId: string): JsonNode = reply)

suite "self-chat provisioning":
  test "an existing self-chat is reused without calling the creation RPC":
    let chats = %*[{"id": ownId, "active": true, "name": "My notes"}, {"id": "friend"}]
    let original = chats.copy()
    var calls = 0

    let loaded = ensureSelfChat(chats, ownId, proc(chatId: string): JsonNode =
      inc calls
      newJNull())

    check calls == 0
    check loaded == original

  test "an RPC failure preserves the original chat list":
    let chats = %*[{"id": "friend", "active": true}, {"id": "group", "active": true}]
    let original = chats.copy()
    var requestedOwnId = false

    let loaded = ensureSelfChat(chats, ownId, proc(chatId: string): JsonNode =
      requestedOwnId = chatId == ownId
      raise newException(IOError, "RPC unavailable"))

    check requestedOwnId
    check loaded == original
    check chats == original

  test "an invalid creation response preserves the original chat list":
    let chats = %*[{"id": "friend"}]
    let original = chats.copy()
    for reply in [newJNull(), %*{"id": "other", "active": true}, %*{"id": ownId, "active": false}]:
      check loadWithReply(chats, reply) == original
    check chats == original

  test "a successful response adds self-chat to an empty account":
    let chat = %*{"id": ownId, "active": true}
    var requestedOwnId = false

    let loaded = ensureSelfChat(newJNull(), ownId, proc(chatId: string): JsonNode =
      requestedOwnId = chatId == ownId
      %*{"id": ownId, "active": true})

    check requestedOwnId
    check loaded == %*[chat]
