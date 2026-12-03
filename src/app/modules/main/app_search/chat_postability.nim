import std/sequtils

import app_service/service/chat/dto/chat
import app_service/service/contacts/dto/contacts

proc canPostInOneToOne*(contactState: ContactRequestState, chatId, myPubKey: string): bool =
  (myPubKey.len > 0 and chatId == myPubKey) or contactState == ContactRequestState.Mutual

# Match the chat input rules: direct chats allow yourself or a mutual contact.
# Groups need membership, and community channels carry their own post rights.
proc canPostInChat*(chat: ChatDto, contactState: ContactRequestState, myPubKey: string): bool =
  case chat.chatType
  of ChatType.OneToOne:
    canPostInOneToOne(contactState, chat.id, myPubKey)
  of ChatType.PrivateGroupChat:
    chat.members.anyIt(it.id == myPubKey)
  else:
    chat.canPost
