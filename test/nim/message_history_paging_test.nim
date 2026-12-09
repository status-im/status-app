import std/[importutils, json, tables, unittest]

import app/core/eventemitter
import app_service/service/message/service as message_service
import app_service/service/message/message_cursor
import app_service/service/devices/service as devices_service

privateAccess(message_service.Service)
privateAccess(devices_service.Service)

# A chat with a page of its history in flight, and every SIGNAL_MESSAGES_LOADED
# it answers with.
proc chatWithPageInFlight(answers: ref seq[MessagesLoadedArgs]): message_service.Service =
  let events = createEventEmitter()
  events.on(SIGNAL_MESSAGES_LOADED) do(e: Args):
    answers[].add(MessagesLoadedArgs(e))

  result = message_service.newService(events, nil, nil, nil, nil, nil, nil)
  result.msgCursor["chat-id"] = initMessageCursor("cursor-1", pending = true, mostRecent = false)

suite "message history paging":
  # The view waits for every request to be answered: a failed page must still
  # reach the chat that asked, and must not leave the request pending for ever.
  test "a failed page is answered for its chat and can be asked again":
    let answers = new seq[MessagesLoadedArgs]
    let service = chatWithPageInFlight(answers)

    service.onAsyncLoadMoreMessagesForChat($(%* {
      "chatId": "chat-id",
      "threadId": "",
      "error": "boom"
    }))

    check(answers[].len == 1)
    check(answers[][0].chatId == "chat-id")
    check(answers[][0].messages.len == 0)

    let cursor = service.msgCursor["chat-id"]
    check(not cursor.isPending())
    check(cursor.isFetchable())
    check(cursor.getValue() == "cursor-1")
    check(not cursor.isMostRecent())

  test "a loaded page moves the cursor on":
    let answers = new seq[MessagesLoadedArgs]
    let service = chatWithPageInFlight(answers)

    service.onAsyncLoadMoreMessagesForChat($(%* {
      "chatId": "chat-id",
      "threadId": "",
      "messages": [],
      "messagesCursor": "cursor-2",
      "reactions": []
    }))

    check(answers[].len == 1)
    check(answers[][0].chatId == "chat-id")

    let cursor = service.msgCursor["chat-id"]
    check(not cursor.isPending())
    check(cursor.getValue() == "cursor-2")
    check(not cursor.isMostRecent())

suite "pinned messages cursor after leave":
  test "resetting the message cursor allows pinned messages to be fetched again":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    const chatId = "0xcommunity-general"
    service.msgCursor[chatId] = initMessageCursor("msg-cursor", pending = false, mostRecent = true)
    service.pinnedMsgCursor[chatId] = initMessageCursor("pin-cursor", pending = false, mostRecent = true)

    service.resetMessageCursor(chatId)

    check not service.msgCursor.hasKey(chatId)
    check not service.pinnedMsgCursor.hasKey(chatId)

  test "resetting the message cursor drops a stale pinned cursor even when message cursor is absent":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    const chatId = "0xcommunity-general"
    service.pinnedMsgCursor[chatId] = initMessageCursor("pin-cursor", pending = false, mostRecent = true)

    service.resetMessageCursor(chatId)

    check not service.pinnedMsgCursor.hasKey(chatId)


suite "chat history fetched before its view listened":
  test "a settled page is fetched again by the module that loads":
    let answers = new seq[MessagesLoadedArgs]
    let service = chatWithPageInFlight(answers)
    service.onAsyncLoadMoreMessagesForChat($(%* {
      "chatId": "chat-id",
      "threadId": "",
      "messages": [],
      "messagesCursor": "cursor-2",
      "reactions": []
    }))

    service.restartChatHistory("chat-id")

    check not service.msgCursor.hasKey("chat-id")

  test "a page still in flight is kept for the module that loads":
    let answers = new seq[MessagesLoadedArgs]
    let service = chatWithPageInFlight(answers)

    service.restartChatHistory("chat-id")

    check service.msgCursor["chat-id"].isPending()
    check service.msgCursor["chat-id"].getValue() == "cursor-1"

suite "device resync history refresh":
  test "only a successful resync notifies the message service":
    let events = createEventEmitter()
    let messages = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    messages.init()
    let devices = devices_service.newService(events, nil, nil, nil, nil)
    var invalidations = 0
    events.on(SIGNAL_MESSAGE_HISTORY_INVALIDATED) do(e: Args):
      inc invalidations

    devices.activeResync = devices_service.newLocalPairingStatus(
      devices_service.PairingType.AppSync, devices_service.LocalPairingMode.Receiver)
    devices.inputConnectionStringForResyncingFinished($(%* {"error": "different profile"}))
    check invalidations == 0

    devices.activeResync = devices_service.newLocalPairingStatus(
      devices_service.PairingType.AppSync, devices_service.LocalPairingMode.Receiver)
    devices.inputConnectionStringForResyncingFinished($(%* {"error": "", "installationId": ""}))
    check invalidations == 1

  test "completion invalidates chat, thread and pinned cursors and notifies views":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.init()
    service.msgCursor["chat-id"] = initMessageCursor("old", pending = true, mostRecent = false)
    service.threadMsgCursor["chat-id:thread-id"] = initMessageCursor("old", pending = true, mostRecent = false)
    service.pinnedMsgCursor["chat-id"] = initMessageCursor("old", pending = true, mostRecent = false)
    var invalidations = 0
    events.on(SIGNAL_MESSAGE_HISTORY_INVALIDATED) do(e: Args):
      inc invalidations
      check service.msgCursor.len == 0
      check service.threadMsgCursor.len == 0
      check service.pinnedMsgCursor.len == 0

    events.emit(devices_service.SIGNAL_DEVICE_RESYNC_COMPLETED, Args())

    check invalidations == 1
    check service.historyGeneration == 1

  test "old in-flight pages cannot overwrite the refreshed chat cursor":
    let answers = new seq[MessagesLoadedArgs]
    let service = chatWithPageInFlight(answers)
    service.init()
    service.events.emit(devices_service.SIGNAL_DEVICE_RESYNC_COMPLETED, Args())
    service.msgCursor["chat-id"] = initMessageCursor("new", pending = true, mostRecent = false)

    service.onAsyncLoadMoreMessagesForChat($(%* {
      "chatId": "chat-id", "historyGeneration": 0, "messages": [],
      "messagesCursor": "stale", "reactions": []
    }))
    check answers[].len == 0
    check service.msgCursor["chat-id"].getValue() == "new"
    check service.msgCursor["chat-id"].isPending()

    service.onAsyncLoadMoreMessagesForChat($(%* {
      "chatId": "chat-id", "historyGeneration": 1, "messages": [],
      "messagesCursor": "next", "reactions": []
    }))
    check answers[].len == 1
    check service.msgCursor["chat-id"].getValue() == "next"
    check not service.msgCursor["chat-id"].isPending()

  test "old thread and pinned responses cannot replace refreshed cursors":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.init()
    events.emit(devices_service.SIGNAL_DEVICE_RESYNC_COMPLETED, Args())
    service.threadMsgCursor["chat-id:thread-id"] = initMessageCursor("new-thread", pending = true, mostRecent = false)
    service.pinnedMsgCursor["chat-id"] = initMessageCursor("new-pin", pending = true, mostRecent = false)
    service.onAsyncLoadMoreMessagesForThread($(%* {
      "chatId": "chat-id", "threadId": "thread-id", "historyGeneration": 0,
      "messagesCursor": "stale", "messages": [], "reactions": []
    }))
    service.onAsyncLoadPinnedMessagesForChat($(%* {
      "chatId": "chat-id", "historyGeneration": 0,
      "pinnedMessagesCursor": "stale", "pinnedMessages": [], "reactions": []
    }))
    check service.threadMsgCursor["chat-id:thread-id"].getValue() == "new-thread"
    check service.threadMsgCursor["chat-id:thread-id"].isPending()
    check service.pinnedMsgCursor["chat-id"].getValue() == "new-pin"
    check service.pinnedMsgCursor["chat-id"].isPending()

suite "device shown after resync":
  test "a saved installation name replaces the blank draft":
    let received = devices_service.InstallationDto(
      id: "inst-1", metadata: devices_service.InstallationMetadata(name: ""))
    let saved = devices_service.InstallationDto(
      id: "inst-1", metadata: devices_service.InstallationMetadata(name: "Laptop"))
    let shown = devices_service.installationShownAfterResync(received, "inst-1", @[saved])
    check shown.metadata.name == "Laptop"
    check shown.id == "inst-1"

  test "an empty response id keeps the installation already on the status":
    let received = devices_service.InstallationDto(
      id: "inst-1", metadata: devices_service.InstallationMetadata(name: "Phone"))
    let shown = devices_service.installationShownAfterResync(received, "", @[])
    check shown.id == "inst-1"
    check shown.metadata.name == "Phone"

  test "a different response id is not replaced by the received installation":
    let received = devices_service.InstallationDto(
      id: "inst-1", metadata: devices_service.InstallationMetadata(name: "Phone"))
    let shown = devices_service.installationShownAfterResync(received, "inst-2", @[])
    check shown.id == "inst-2"
    check shown.metadata.name == ""
