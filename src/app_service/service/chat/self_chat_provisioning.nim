import std/json
import chronicles

logScope:
  topics = "chat-service"

proc ensureSelfChat*(chats: JsonNode, selfChatId: string,
    createChat: proc(chatId: string): JsonNode {.gcsafe.}): JsonNode =
  result = chats
  if selfChatId.len == 0:
    return
  if chats.kind == JArray:
    for chat in chats:
      if chat{"id"}.getStr == selfChatId:
        return

  try:
    let chat = createChat(selfChatId)
    if chat{"id"}.getStr != selfChatId or not chat{"active"}.getBool:
      raise newException(ValueError, "missing active self-chat in creation response")

    if chats.kind == JNull:
      result = newJArray()
    result.add(chat)
  except CatchableError as e:
    # The rest of the chat list is still usable if provisioning fails.
    error "failed to provision self-chat", msg = e.msg
