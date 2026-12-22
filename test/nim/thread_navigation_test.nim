import std/[importutils, json, sequtils, tables, sets, unittest]
import nimqml
import ./support/qt_app

import app/core/eventemitter
import app/core/signals/types
import app/modules/main/chat_section/chat_content/io_interface as chat_content_interface
import app/modules/main/chat_section/chat_content/messages/module as messages_module
import app_service/service/message/service as message_service
import app/global/feature_flags
import app/global/global_singleton
import app/global/user_profile
import app/modules/main/chat_section/chat_content/messages/[controller, view, reading_positions]
import app/modules/main/chat_section/chat_content/messages/io_interface as messages_interface
import app/modules/shared_models/message_model
import app/modules/shared_models/message_item
import app_service/service/contacts/dto/contact_details
import app_service/service/chat/service as chat_service
import app_service/service/chat/dto/chat
import app_service/service/contacts/service as contact_service
import app_service/service/community/service as community_service
import app_service/service/community/dto/community
import app_service/service/message/message_cursor
import app_service/service/message/dto/[message, reaction]
import app_service/service/message/dto/thread
import app_service/common/types
import backend/response_type

ensureQtCoreApp()

privateAccess(messages_module.Module)
privateAccess(message_service.Service)
privateAccess(chat_service.Service)
privateAccess(community_service.Service)
privateAccess(UserProfile)
privateAccess(view.View)

type
  OpenedThread = object
    threadId, name, parentMessageId: string
    setActive, hasUnreadMessages: bool
    notificationsCount: int

  MockDelegate = ref object of chat_content_interface.AccessInterface
    opened: seq[OpenedThread]

  ThreadDetailsDelegate = ref object of messages_interface.AccessInterface
    controller: controller.Controller
    names: seq[string]
    namesAtCompletion: seq[string]
    deletions: seq[string]
    summaries: seq[ThreadDto]
    inlineChanges: seq[JsonNode]

  SendDelegate = ref object of messages_interface.AccessInterface
    started, finished, errors: seq[string]
    newThreadNames: seq[string]

method onSendingStarted(self: SendDelegate, sendToken, text, replyTo: string, contentType: int,
    startNewThread: bool, newThreadName: string) =
  self.started.add(sendToken)
  if startNewThread:
    self.newThreadNames.add(newThreadName)

method onSendingFinished(self: SendDelegate, sendToken: string) =
  self.finished.add(sendToken)

method onSendingMessageError(self: SendDelegate, error: string) =
  self.errors.add(error)

method inlineLinkDataChanged(self: ThreadDetailsDelegate, changes: string) =
  self.inlineChanges.add(parseJson(changes))

method updateThreadDetails(self: ThreadDetailsDelegate) =
  self.names.add(self.controller.getThread().name)

method onThreadEditFinished(self: ThreadDetailsDelegate, requestId, error: string) =
  self.namesAtCompletion.add(self.names[^1])

method onThreadDeleteFinished(self: ThreadDetailsDelegate, requestId, error: string) =
  self.deletions.add(requestId)

method onChatThreadsLoaded(self: ThreadDetailsDelegate, threads: seq[ThreadDto], listLoaded: bool = false) =
  self.summaries = threads

method messagesDidLoad(self: MockDelegate) =
  discard

method openThreadAsChat(self: MockDelegate, threadId, threadName, parentMessageId: string,
    setActive: bool = true, hasUnreadMessages: bool = false, notificationsCount: int = 0) =
  self.opened.add(OpenedThread(threadId: threadId, name: threadName,
    parentMessageId: parentMessageId, setActive: setActive,
    hasUnreadMessages: hasUnreadMessages, notificationsCount: notificationsCount))

suite "thread navigation":
  test "community updates clear stale thread state in a channel without reading the caches":
    let events = createEventEmitter()
    let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, nil, nil, nil, nil, nil, nil)
    defer: module.delete()
    module.view.setThreadDetails("Old thread", "Channel", true, deleted = true, followed = true)
    module.view.setThreadMute(true, 123)

    module.updateCommunityDetails(CommunityDto(id: "section"))

    check module.view.threadName == ""
    check module.view.threadParentChatName == ""
    check not module.view.getCanEditThread()
    check not module.view.getThreadDeleted()
    check not module.view.getThreadFollowed()
    check not module.view.threadMuted
    check module.view.threadMuteTill == 0
    check not module.canManageThreadById("")

  test "thread headers and cards honor live channel permissions":
    let events = createEventEmitter()
    let messages = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let chats = chat_service.newService(events, nil, nil)
    let communities = community_service.newService(events, nil, chats, nil, messages)
    chats.chats["chat"] = ChatDto(id: "chat", chatType: ChatType.CommunityChat, canView: true)
    communities.communities["section"] = CommunityDto(id: "section", isMember: true)
    messages.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["chat"], "threads": [{"threadId": "thread", "chatId": "chat",
      "parentMessageId": "root", "creatorId": "creator"}]
    }))
    let profile = singletonInstance.userProfile
    let previousPubKey = profile.pubKey
    profile.pubKey = "creator"
    defer: profile.pubKey = previousPubKey
    let channel = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, nil, communities, chats, messages, nil, nil)
    let thread = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, nil, communities, chats, messages, nil, nil, threadId = "thread")
    defer:
      channel.delete()
      thread.delete()

    thread.updateThreadDetails()
    check thread.view.getCanEditThread() == THREADS_ENABLED
    check channel.canManageThreadById("thread") == THREADS_ENABLED

    thread.updateThreadCanView(false)
    channel.updateThreadCanView(false)
    check not thread.view.getCanEditThread()
    check not channel.canManageThreadById("thread")
    check chats.getChatById("chat").canView

    thread.updateThreadCanView(true)
    channel.updateThreadCanView(true)
    check thread.view.getCanEditThread() == THREADS_ENABLED
    check channel.canManageThreadById("thread") == THREADS_ENABLED

  test "new thread pending sends reach only the parent and preserve the title on replay":
    let events = createEventEmitter()
    let chats = chat_service.newService(events, nil, nil)
    let parent = SendDelegate()
    let thread = SendDelegate()
    let parentController = controller.newController(parent, events, "section", "chat",
      true, nil, nil, chats, nil, nil, nil)
    let threadController = controller.newController(thread, events, "section", "chat",
      true, nil, nil, chats, nil, nil, nil, threadId = "another-thread")
    parentController.init()
    threadController.init()
    defer:
      parentController.delete()
      threadController.delete()
    chats.announceSending(chat_service.SendingStartedArgs(chatId: "chat", sendToken: "token",
      text: "First reply", startNewThread: true, newThreadName: "Title"))
    check parent.started == @["token"]
    check parent.newThreadNames == @["Title"]
    check thread.started.len == 0
    require parentController.pendingSends().len == 1
    check parentController.pendingSends()[0].newThreadName == "Title"
    check parentController.pendingSends()[0].startNewThread

  test "send response caches the summary before publishing its root message":
    let events = createEventEmitter()
    let chats = chat_service.newService(events, nil, nil)
    let messages = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    messages.init()
    var seen = false
    events.on(chat_service.SIGNAL_SENDING_SUCCESS) do(e: Args):
      let args = chat_service.MessageSendingSuccess(e)
      if args.message.id == "root":
        let summary = messages.getThreadForParentMessage("chat", "root")
        check summary.threadId == "root"
        check summary.messagesCount == 1
        check summary.lastMessage.text == "First reply"
        seen = true
    discard chats.processMessengerResponse(RpcResponse[JsonNode](result: %* {
      "chats": [{"id": "chat"}],
      "messages": [{"id": "root", "chatId": "chat"}],
      "threads": [{"chatId": "chat", "threadId": "root", "parentMessageId": "root",
        "messagesCount": 1, "lastMessage": {"text": "First reply"}}]
    }))
    check seen

  test "pending thread cards are isolated and removed on completion":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil)
    defer: module.delete()

    module.onSendingStarted("one", "First reply", "", 1, true, "Title")
    module.onSendingStarted("two", "Second reply", "", 4, true, "")
    let first = module.view.model().findIndexForMessageId("pending-one")
    let second = module.view.model().findIndexForMessageId("pending-two")
    require first >= 0
    require second >= 0
    check module.view.model().items[first].hasThread
    check module.view.model().items[first].unparsedText == "First reply"
    check module.view.model().items[first].threadSummary.title == "Title"
    check module.view.model().items[first].threadSummary.messagesCount == 1
    check module.view.model().items[first].threadSummary.lastMessageText == "First reply"
    check module.view.model().items[first].threadSummary.threadId == ""
    check module.view.model().items[second].threadSummary.title == "Second reply"
    check module.view.model().items[second].contentType == ContentType.Emoji
    module.onSendingFinished("one")
    check module.view.model().findIndexForMessageId("pending-one") == -1
    check module.view.model().findIndexForMessageId("pending-two") >= 0
    module.onSendingFinished("two")
    check module.view.model().findIndexForMessageId("pending-two") == -1

  test "new thread send reconciles the pending card and removes failed sends":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil)
    service.init()
    module.controller.init()
    defer: module.delete()

    chats.announceSending(chat_service.SendingStartedArgs(chatId: "chat", sendToken: "one",
      text: "First reply", startNewThread: true, newThreadName: "Title"))
    require module.view.model().findIndexForMessageId("pending-one") >= 0
    chats.onAsyncSendMessageDone($(%* {
      "chatId": "chat", "threadId": "", "sendToken": "one",
      "response": {"result": {
        "chats": [{"id": "chat"}],
        "messages": [{"id": "root", "chatId": "chat", "text": "First reply"}],
        "threads": [{"chatId": "chat", "threadId": "root", "parentMessageId": "root",
          "name": "Title", "messagesCount": 1, "lastMessage": {"from": "alice", "text": "First reply"}}]
      }}
    }))
    check module.view.model().findIndexForMessageId("pending-one") == -1
    let root = module.view.model().findIndexForMessageId("root")
    require root >= 0
    check module.view.model().items[root].hasThread
    check module.view.model().items[root].unparsedText == "First reply"
    check module.view.model().items[root].threadSummary.title == "Title"
    check module.view.model().items[root].threadSummary.messagesCount == 1
    check module.view.model().items[root].threadSummary.lastMessageText == "First reply"

    chats.announceSending(chat_service.SendingStartedArgs(chatId: "chat", sendToken: "two",
      text: "Failed reply", startNewThread: true))
    require module.view.model().findIndexForMessageId("pending-two") >= 0
    chats.onAsyncSendMessageDone($(%* {
      "chatId": "chat", "threadId": "", "sendToken": "two", "error": "Offline"
    }))
    check module.view.model().findIndexForMessageId("pending-two") == -1
    check module.view.model().findIndexForMessageId("root") >= 0

  test "send responses route replies to the destination thread, not the main chat":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let mainChat = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil)
    let thread = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil, threadId = "root")
    let otherThread = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil, threadId = "other")
    service.init()
    mainChat.controller.init()
    thread.controller.init()
    otherThread.controller.init()
    defer:
      mainChat.delete()
      thread.delete()
      otherThread.delete()

    chats.onAsyncSendMessageDone($(%* {
      "chatId": "chat", "threadId": "root", "sendToken": "reply",
      "response": {"result": {
        "chats": [{"id": "chat"}],
        "messages": [{"id": "reply", "chatId": "chat", "threadId": "root", "text": "Reply"}]
      }}
    }))
    check mainChat.view.model().findIndexForMessageId("reply") == -1
    check thread.view.model().findIndexForMessageId("reply") >= 0
    check otherThread.view.model().findIndexForMessageId("reply") == -1

  test "only the destination thread receives or replays its pending send":
    let events = createEventEmitter()
    let chats = chat_service.newService(events, nil, nil)
    let channel = SendDelegate()
    let threadA = SendDelegate()
    let threadB = SendDelegate()
    let channelController = controller.newController(channel, events, "section", "chat",
      true, nil, nil, chats, nil, nil, nil)
    let controllerA = controller.newController(threadA, events, "section", "chat",
      true, nil, nil, chats, nil, nil, nil, threadId = "thread-a")
    let controllerB = controller.newController(threadB, events, "section", "chat",
      true, nil, nil, chats, nil, nil, nil, threadId = "thread-b")
    channelController.init()
    controllerA.init()
    controllerB.init()
    defer:
      channelController.delete()
      controllerA.delete()
      controllerB.delete()

    let send = chat_service.SendingStartedArgs(chatId: "chat", threadId: "thread-a",
      sendToken: "reply", text: "Thread reply")
    chats.announceSending(send)
    check channel.started.len == 0
    check threadA.started == @["reply"]
    check threadB.started.len == 0
    check channelController.pendingSends().len == 0
    check controllerA.pendingSends() == @[send]
    check controllerB.pendingSends().len == 0

    chats.onAsyncSendMessageDone($(%* {
      "chatId": "chat", "threadId": "thread-a", "sendToken": "reply", "error": "Offline"
    }))
    check controllerA.pendingSends().len == 0
    check threadA.finished == @["reply"]
    check threadA.errors == @["Offline"]
    check channel.finished.len == 0
    check channel.errors.len == 0
    check threadB.finished.len == 0
    check threadB.errors.len == 0

  test "inline thread notifications reuse the existing subscription and disconnect":
    let events = createEventEmitter()
    let delegate = ThreadDetailsDelegate()
    let reader = controller.newController(delegate, events, "section", "current", false,
      nil, nil, nil, nil, nil, nil)
    reader.init()
    let loaded = ChatThreadsForChatsLoadedArgs(completedChatIds: @["other"], threads: @[
      ThreadDto(chatId: "other", threadId: "one"),
      ThreadDto(chatId: "other", threadId: "two")])
    events.emit(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED, loaded)
    require delegate.inlineChanges.len == 1
    check delegate.inlineChanges[0]["chats"] == %*["other"]
    events.emit(SIGNAL_INLINE_MESSAGE_DATA_CHANGED, ChatArgs(chatId: "other"))
    check delegate.inlineChanges.len == 2
    reader.delete()
    events.emit(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED, loaded)
    events.emit(SIGNAL_INLINE_MESSAGE_DATA_CHANGED, ChatArgs(chatId: "other"))
    check delegate.inlineChanges.len == 2

  test "thread-only signals carry archive transitions without losing summaries":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.init()
    service.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["chat-id"], "includeSummaries": true,
      "threads": [{"chatId": "chat-id", "threadId": "thread-id", "parentMessageId": "parent-id",
        "name": "Thread", "messagesCount": 3,
        "lastMessage": {"from": "alice", "text": "Reply", "timestamp": 100}}]
    }))
    var updates: seq[ThreadDto]
    events.on(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED) do(e: Args):
      updates = ChatThreadsForChatsLoadedArgs(e).threads
    for archived in [true, false]:
      let signal = MessageSignal.fromEvent(%* {"event": {"threads": [{
        "chatId": "chat-id", "threadId": "thread-id", "parentMessageId": "parent-id",
        "name": "Thread", "archived": archived
      }]}})
      check signal.messages.len == 0
      events.emit(SignalType.Message.event, signal)
      let cached = service.getThreadById("chat-id", "thread-id")
      check cached.archived == archived
      check cached.messagesCount == 3
      check cached.lastMessage.text == "Reply"
      require updates.len == 1
      check updates[0] == cached

  test "live archive transitions win over each overlapping snapshot order":
    for summariesFirst in [false, true]:
      for archived in [true, false]:
        let events = createEventEmitter()
        let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
        service.init()
        service.chatThreadListsLoadingChats.incl("chat-id")
        service.chatThreadSummariesLoadingChats.incl("chat-id")
        events.emit(SignalType.Message.event, MessageSignal(threads: @[
          ThreadDto(chatId: "chat-id", threadId: "thread-id", parentMessageId: "parent-id",
            name: "Thread", archived: archived)]))
        for summaries in (if summariesFirst: @[true, false] else: @[false, true]):
          service.onAsyncLoadChatThreadsForChats($(%* {
            "chatIds": ["chat-id"], "includeSummaries": summaries,
            "threads": [{"chatId": "chat-id", "threadId": "thread-id",
              "parentMessageId": "parent-id", "name": "Thread",
              "archived": not archived, "messagesCount": (if summaries: 3 else: 0)}]
          }))
          check service.getThreadById("chat-id", "thread-id").archived == archived
        check service.getThreadById("chat-id", "thread-id").messagesCount == 3
        check not service.chatThreadListsPendingUpdates.hasKey("chat-id")
        check not service.chatThreadSummariesPendingUpdates.hasKey("chat-id")
        check "chat-id" notin service.chatThreadListsLoadingChats
        check "chat-id" notin service.chatThreadSummariesLoadingChats

  test "lightweight loads preserve live archives and clean pending state on failure or invalidation":
    for completion in ["success", "failure", "invalidation"]:
      let events = createEventEmitter()
      let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
      service.init()
      service.chatThreadListsLoadingChats.incl("chat-id")
      events.emit(SignalType.Message.event, MessageSignal(threads: @[
        ThreadDto(chatId: "chat-id", threadId: "thread-id", parentMessageId: "parent-id",
          name: "Thread", archived: true)]))
      require service.chatThreadListsPendingUpdates.hasKey("chat-id")
      if completion == "invalidation":
        events.emit(chat_service.SIGNAL_CHAT_HISTORY_CLEARED, chat_service.ChatArgs(chatId: "chat-id"))
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"], "error": (if completion == "failure": "load failed" else: ""),
        "threads": [{"chatId": "chat-id", "threadId": "thread-id",
          "parentMessageId": "parent-id", "archived": false}]
      }))
      check not service.chatThreadListsPendingUpdates.hasKey("chat-id")
      check "chat-id" notin service.chatThreadListsLoadingChats
      if completion == "invalidation":
        check service.getThreadById("chat-id", "thread-id").threadId == ""
      else:
        check service.getThreadById("chat-id", "thread-id").archived

  test "local and remote renames refresh both thread headers before edit completion":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.init()
    var delegates: seq[ThreadDetailsDelegate]
    for (chatId, threadId) in [("chat-id", "thread-id"), ("chat-id", "thread-id"),
        ("chat-id", "other-thread"), ("other-chat", "thread-id"), ("chat-id", "")]:
      let delegate = ThreadDetailsDelegate(names: @["Original"])
      delegate.controller = controller.newController(delegate, events, "section-id", chatId,
        true, nil, nil, nil, service, nil, nil, threadId = threadId)
      delegate.controller.init()
      delegates.add(delegate)
    defer:
      for delegate in delegates:
        delegate.controller.delete()

    service.onAsyncEditThread($(%* {
      "chatId": "chat-id", "threadId": "thread-id", "requestId": "rename",
      "error": "", "threads": [{"chatId": "chat-id", "threadId": "thread-id",
        "parentMessageId": "parent-id", "name": "Local rename"}]
    }))
    events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED,
      chat_service.ChatThreadsUpdatedArgs(threads: @[
        ThreadDto(chatId: "chat-id", threadId: "thread-id", parentMessageId: "parent-id",
          name: "Remote rename")
      ]))

    for delegate in delegates[0..1]:
      check(delegate.names == @["Original", "Local rename", "Remote rename"])
      check(delegate.namesAtCompletion == @["Local rename"])
      check(delegate.summaries.len == 0)
    for delegate in delegates[2..3]:
      check(delegate.names == @["Original"])
      check(delegate.namesAtCompletion.len == 0)
    check(delegates[4].names == @["Original"])
    require(delegates[4].summaries.len == 1)
    check(delegates[4].summaries[0].name == "Remote rename")

  test "reopening an existing thread forwards current unread state":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let delegate = MockDelegate()
    let module = messages_module.newModule(delegate, events, "section-id", "chat-id",
      true, nil, nil, nil, service, nil, nil)
    defer: module.delete()

    for (unreadCount, mentionsCount) in [(1, 0), (2, 1), (0, 0)]:
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"],
        "threads": [{
          "threadId": "thread-id",
          "chatId": "chat-id",
          "parentMessageId": "parent-id",
          "name": "Thread title",
          "unviewedMessagesCount": unreadCount,
          "unviewedMentionsCount": mentionsCount
        }]
      }))

      module.createThread("parent-id")
      check(delegate.opened[^1] == OpenedThread(threadId: "thread-id",
        name: "Thread title", parentMessageId: "parent-id", setActive: false,
        hasUnreadMessages: unreadCount > 0, notificationsCount: mentionsCount))

    check(delegate.opened.len == 3)

  test "creating a thread preserves the selected parent chat":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let delegate = MockDelegate()
    let module = messages_module.newModule(delegate, events, "section-id", "chat-id",
      true, nil, nil, nil, service, nil, nil)
    defer: module.delete()

    module.onThreadCreated("parent-id", @[ThreadDto(threadId: "parent-id",
      parentMessageId: "parent-id", name: "New thread",
      unviewedMessagesCount: 2, unviewedMentionsCount: 1)])

    check(delegate.opened == @[OpenedThread(threadId: "parent-id",
      name: "New thread", parentMessageId: "parent-id", setActive: false,
      hasUnreadMessages: true, notificationsCount: 1)])

  test "empty and filtered final pages finish a pending message search":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    # the final page brings the history end rows, built from the chat's details
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    service.msgCursor["chat-id"] = initMessageCursor("", false, true)
    let module = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, communities, chats, service, nil, nil)
    defer: module.delete()
    module.onFirstUnseenMessageLoaded("")
    module.switchToMessage("missing-id")
    module.view.setMessageSearchOngoing(true)

    module.newMessagesLoaded(@[], @[])

    check(module.controller.getSearchedMessageId() == "")
    check(not module.view.getMessageSearchOngoing())
    check(not module.view.isLoading())

    if THREADS_ENABLED:
      module.switchToMessage("missing-reply")
      module.view.setMessageSearchOngoing(true)
      module.newMessagesLoaded(@[MessageDto(id: "filtered-reply", threadId: "thread-id")], @[])
      check(module.controller.getSearchedMessageId() == "")
      check(not module.view.getMessageSearchOngoing())
      check(not module.view.isLoading())

  # search, notification, Activity Center, pinned and deep-link jumps all go
  # through scrollToMessage: a view built later still finds the jump
  test "a jump to a loaded message is kept until a view takes it":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, communities, chats, service, nil, nil)
    defer: module.delete()
    module.newMessagesLoaded(@[MessageDto(id: "old-message", clock: 1)], @[])

    module.controller.setSearchedMessageId("old-message")
    module.view.setMessageSearchOngoing(true)
    module.onGetMessageById(module.getMessageRequestId, "old-message",
      MessageDto(id: "old-message", clock: 1), "")

    check(module.view.readingPositions().takeJump() == "old-message")
    check(module.view.readingPositions().takeJump() == "")

  test "thread reply visibility follows the feature flag for loaded and added messages":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, communities, chats, service, nil, nil)
    defer: module.delete()

    module.newMessagesLoaded(@[MessageDto(id: "loaded-reply", threadId: "thread-id", clock: 1)], @[])
    module.messagesAdded(@[MessageDto(id: "added-reply", threadId: "thread-id", clock: 2)])

    for id in ["loaded-reply", "added-reply"]:
      check((module.view.model().findIndexForMessageId(id) >= 0) == not THREADS_ENABLED)

  test "thread view displays the root as a standalone message":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil, threadId = "root")
    defer: module.delete()

    module.newMessagesLoaded(@[MessageDto(id: "root", threadId: "root", text: "Initial message", clock: 1)], @[])
    let root = module.view.model().findIndexForMessageId("root")
    require root >= 0
    check module.view.model().items[root].unparsedText == "Initial message"
    check module.view.model().items[root].responseToMessageWithId == ""

    module.messagesAdded(@[MessageDto(id: "reply", threadId: "root", text: "Reply",
      responseTo: "root", clock: 2)])
    let reply = module.view.model().findIndexForMessageId("reply")
    require reply >= 0
    check module.view.model().items[reply].responseToMessageWithId == "root"

  test "an album image arriving during first-page loading is merged once":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil, threadId = "root")
    defer: module.delete()
    service.chatThreadsByParentIdByChat["chat"] = {
      "root": ThreadDto(chatId: "chat", threadId: "root", parentMessageId: "root")
    }.toOrderedTable

    let late = MessageDto(id: "late", albumId: "album", contentType: ContentType.Image, image: "late.png")
    module.messagesAdded(@[late, late, MessageDto(id: "other", albumId: "other-album", image: "other.png")])
    module.newMessagesLoaded(@[MessageDto(id: "root", threadId: "root", albumId: "album",
      contentType: ContentType.Image, image: "root.png", albumImagesCount: 2, clock: 1)], @[])
    module.messagesAdded(@[late])

    let model = module.view.model()
    let index = model.findIndexForMessageId("root")
    require index >= 0
    check model.items[index].albumMessageIds == @["root", "late"]
    check model.items[index].albumMessageImages == @["root.png", "late.png"]
    check model.findIndexForMessageId("other") == -1

  test "sibling-first album histories use the canonical root metadata and reactions":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    for acrossPages in [false, true]:
      let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
        true, contacts, communities, chats, service, nil, nil)
      defer: module.delete()
      let sibling = MessageDto(id: "sibling", albumId: "album", contentType: ContentType.Image,
        image: "sibling.png", clock: 3, timestamp: 300, text: "Sibling caption")
      let parent = MessageDto(id: "root", albumId: "album", contentType: ContentType.Image,
        image: "root.png", startsThread: true, clock: 1, timestamp: 100, text: "Root caption")
      let intervening = MessageDto(id: "intervening", clock: 2, timestamp: 200)
      let siblingReaction = ReactionDto(id: "sibling-reaction", messageId: "sibling", emoji: "sibling")
      let rootReaction = ReactionDto(id: "root-reaction", messageId: "root", emoji: "root")
      if acrossPages:
        module.newMessagesLoaded(@[sibling, intervening], @[siblingReaction])
        module.newMessagesLoaded(@[parent], @[rootReaction])
      else:
        module.newMessagesLoaded(@[sibling, intervening, parent], @[siblingReaction, rootReaction])
      let model = module.view.model()
      let index = model.findIndexForMessageId("root")
      require index >= 0
      let item = model.items[index]
      check item.id == "root"
      check item.clock == 1
      check item.timestamp == 100
      check item.unparsedText == "Root caption"
      check item.albumMessageImages == @["sibling.png", "root.png"]
      check model.findIndexForMessageId("intervening") < index
      check item.getReactionId("root", "") == "root-reaction"
      check item.getReactionId("sibling", "") == ""
      check model.findIndexForMessageId("sibling") == index

  test "album root context renders the card on the first page and deduplicates the next page":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    let module = messages_module.newModule(MockDelegate(), events, "section", "chat",
      true, contacts, communities, chats, service, nil, nil)
    defer: module.delete()
    let thread = ThreadDto(chatId: "chat", threadId: "root", parentMessageId: "root",
      name: "Photos", messagesCount: 1)
    service.chatThreadsByParentIdByChat["chat"] = {"root": thread}.toOrderedTable
    let sibling = MessageDto(id: "sibling", albumId: "album", contentType: ContentType.Image,
      image: "sibling.png", clock: 2)
    let root = MessageDto(id: "root", albumId: "album", contentType: ContentType.Image,
      image: "root.png", startsThread: true, clock: 1)
    let reaction = ReactionDto(id: "root-reaction", messageId: "root", emoji: "root")

    module.newMessagesLoaded(@[sibling, root], @[reaction])
    let model = module.view.model()
    let index = model.findIndexForMessageId("root")
    require index >= 0
    let item = model.items[index]
    check item.id == "root"
    check item.startsThread
    check item.hasThread
    check item.threadSummary.title == "Photos"
    check item.getReactionId("root", "") == "root-reaction"

    module.newMessagesLoaded(@[root], @[reaction])
    check model.items.filterIt(it.albumId == "album").len == 1
    check item.albumMessageIds == @["sibling", "root"]
    check item.getReactionId("root", "") == "root-reaction"

  test "info thread snapshots settle empty lists and incremental updates preserve other rows":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let module = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, nil, nil, nil, service, nil, nil)
    defer: module.delete()
    privateAccess(view.View)
    module.view.setThreadsState(true, false)
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent-first", name: "First"),
      ThreadDto(threadId: "second", parentMessageId: "parent-second", name: "Second")
    ], listLoaded = true)
    check(module.view.threadsModel().rowCount(nil) == 2)
    check(not module.view.threadsLoading)
    module.onChatThreadsLoaded(@[ThreadDto(threadId: "first", parentMessageId: "parent-first", name: "Updated")])
    check(module.view.threadsModel().rowCount(nil) == 2)
    module.view.setThreadsState(true, false)
    module.onChatThreadsLoaded(@[], listLoaded = true)
    check(module.view.threadsModel().rowCount(nil) == 0)
    check(not module.view.threadsLoading)
    module.view.setThreadsState(true, false)
    module.onChatThreadsLoadingFailed()
    check(module.view.threadsLoading)
    check(not module.view.threadsError)
    module.onChatThreadsLoadingFailed(summariesRequested = true)
    check(module.view.threadsError)
    check(not module.view.threadsLoading)

  test "bulk thread summaries resolve message and album parents":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let module = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, nil, nil, nil, service, nil, nil)
    defer: module.delete()
    let parent = createMessageItemFromDtos(MessageDto(id: "parent", clock: 1), "", ContactDetails(), false, "")
    let album = createMessageItemFromDtos(MessageDto(id: "album-parent", albumId: "album", clock: 2), "",
      ContactDetails(), false, "", albumMessageIds = @["album-parent", "album-child"])
    module.view.model().insertItemBasedOnClock(parent)
    module.view.model().insertItemBasedOnClock(album)
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent", name: "First", messagesCount: 2),
      ThreadDto(threadId: "second", parentMessageId: "album-child", name: "Second", messagesCount: 3),
      ThreadDto(threadId: "third", parentMessageId: "not-loaded", name: "Third", messagesCount: 1)
    ], listLoaded = true)
    check(parent.hasThread)
    check(parent.threadSummary.threadId == "first")
    check(album.hasThread)
    check(album.threadSummary.threadId == "second")
    check(module.view.threadsModel().rowCount(nil) == 3)
    # Unread activity and mentions are tracked independently of mute state.
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent", name: "First", messagesCount: 2,
        followed: true, unviewedMessagesCount: 5)
    ])
    check(parent.threadSummary.hasUnreadMessages)
    check(parent.threadSummary.notificationCount == 0)
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent", name: "First", messagesCount: 2, muted: true,
        unviewedMessagesCount: 5, unviewedMentionsCount: 0)
    ])
    check(parent.threadSummary.muted)
    check(parent.threadSummary.hasUnreadMessages)
    check(parent.threadSummary.notificationCount == 0)
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent", name: "First", messagesCount: 2, muted: true,
        unviewedMessagesCount: 6, unviewedMentionsCount: 1)
    ])
    check(parent.threadSummary.notificationCount == 1)
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent", name: "First", messagesCount: 2,
        unviewedMessagesCount: 6, unviewedMentionsCount: 1)
    ])
    check(not parent.threadSummary.muted)
    check(parent.threadSummary.hasUnreadMessages)
    check(parent.threadSummary.notificationCount == 1)
    module.onChatThreadsLoaded(@[
      ThreadDto(threadId: "first", parentMessageId: "parent", name: "First", messagesCount: 2)
    ])
    check(not parent.threadSummary.hasUnreadMessages)
    check(parent.threadSummary.notificationCount == 0)


  test "thread info models are lazy and are not built for thread conversations":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let parent = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, nil, nil, nil, service, nil, nil)
    let child = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, nil, nil, nil, service, nil, nil, threadId = "thread-id")
    defer:
      parent.delete()
      child.delete()
    check(not parent.view.hasThreadsModel())
    check(not child.view.hasThreadsModel())
    let threads = @[ThreadDto(threadId: "first", parentMessageId: "parent-first", name: "First")]
    parent.onChatThreadsLoaded(threads)
    child.onChatThreadsLoaded(threads, listLoaded = true)
    check(not parent.view.hasThreadsModel())
    check(not child.view.hasThreadsModel())
    check(child.view.threadsModel().isNil)
    parent.onChatThreadsLoaded(threads, listLoaded = true)
    check(parent.view.threadsModel().rowCount(nil) == 1)
    check(not child.view.hasThreadsModel())

  test "loaded thread events carry the same enriched DTOs as the cache":
    for includeSummaries in [false, true]:
      let events = createEventEmitter()
      let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
      service.init()
      events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED,
        chat_service.ChatThreadsUpdatedArgs(threads: @[
          ThreadDto(chatId: "chat-id", threadId: "thread-id", parentMessageId: "parent-id",
            name: "Original", messagesCount: 2, participantsCount: 1,
            participantsPreviewIds: @["alice"], unviewedMessagesCount: 1,
            lastMessage: ThreadLastMessageDto(`from`: "alice", text: "Latest", timestamp: 100))
        ]))
      var emitted: seq[ThreadDto]
      events.on(message_service.SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED) do(e: Args):
        let args = ChatThreadsForChatsLoadedArgs(e)
        emitted = args.threads
        check(args.completedChatIds == @["chat-id"])
        check(args.summariesLoaded == includeSummaries)
        for thread in args.threads:
          check(thread == service.getThreadForParentMessage(thread.chatId, thread.parentMessageId))
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"], "includeSummaries": includeSummaries,
        "threads": [{"chatId": "chat-id", "threadId": "thread-id", "parentMessageId": "parent-id",
          "name": "Updated", "messagesCount": 0, "unviewedMessagesCount": 0}]
      }))
      require(emitted.len == 1)
      check(emitted[0].name == "Updated")
      check(emitted[0].unviewedMessagesCount == 0)
      check(emitted[0].messagesCount == 2)
      check(emitted[0].participantsCount == 1)
      check(emitted[0].participantsPreviewIds == @["alice"])
      check(emitted[0].lastMessage.text == "Latest")
      check(emitted[0].lastMessage.timestamp == 100)

  test "thread summary snapshots preserve concurrent creations and unread updates":
    if THREADS_ENABLED:
      let events = createEventEmitter()
      let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
      service.init()
      service.chatThreadSummariesLoadingChats.incl("chat-id")
      events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED,
        chat_service.ChatThreadsUpdatedArgs(threads: @[
          ThreadDto(chatId: "chat-id", threadId: "existing", parentMessageId: "parent-existing",
            name: "Updated", unviewedMessagesCount: 3),
          ThreadDto(chatId: "chat-id", threadId: "new", parentMessageId: "parent-new", name: "New")
        ]))
      var completed: seq[ThreadDto]
      events.on(message_service.SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED) do(e: Args):
        let args = ChatThreadsForChatsLoadedArgs(e)
        if args.summariesLoaded:
          completed = args.threads
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"], "includeSummaries": true,
        "threads": [{"chatId": "chat-id", "threadId": "existing",
          "parentMessageId": "parent-existing", "name": "Old", "messagesCount": 2}]
      }))
      check(completed.len == 2)
      let existing = service.getThreadForParentMessage("chat-id", "parent-existing")
      check(existing.name == "Updated")
      check(existing.unviewedMessagesCount == 3)
      check(existing.messagesCount == 2)
      check(service.chatHasThreadForParentMessage("chat-id", "parent-new"))
      check(not service.chatThreadSummariesPendingUpdates.hasKey("chat-id"))
      completed = @[]
      service.asyncLoadChatThreadSummaries("chat-id")
      check(completed.len == 2)

  test "pending metadata preserves fresh summaries without replaying the old cache":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.init()
    service.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["chat-id"], "includeSummaries": true,
      "threads": [{"chatId": "chat-id", "threadId": "thread-id", "parentMessageId": "parent-id",
        "name": "Thread", "messagesCount": 2,
        "lastMessage": {"from": "alice", "text": "Old", "timestamp": 100}}]
    }))
    service.chatThreadSummariesLoadingChats.incl("chat-id")
    events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED,
      chat_service.ChatThreadsUpdatedArgs(threads: @[
        ThreadDto(chatId: "chat-id", threadId: "thread-id", parentMessageId: "parent-id",
          name: "Renamed", unviewedMessagesCount: 0)
      ]))
    service.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["chat-id"], "includeSummaries": true,
      "threads": [{"chatId": "chat-id", "threadId": "thread-id", "parentMessageId": "parent-id",
        "name": "Thread", "messagesCount": 3, "unviewedMessagesCount": 1,
        "lastMessage": {"from": "bob", "text": "New", "timestamp": 200}}]
    }))
    let thread = service.getThreadForParentMessage("chat-id", "parent-id")
    check(thread.name == "Renamed")
    check(thread.unviewedMessagesCount == 0)
    check(thread.messagesCount == 3)
    check(thread.lastMessage.text == "New")
    check(thread.lastMessage.timestamp == 200)

  test "overlapping lightweight and summary responses preserve the richer snapshot in either order":
    for summariesFirst in [false, true]:
      let events = createEventEmitter()
      let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
      service.init()
      service.chatThreadListsLoadingChats.incl("chat-id")
      service.chatThreadSummariesLoadingChats.incl("chat-id")
      events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED,
        chat_service.ChatThreadsUpdatedArgs(threads: @[
          ThreadDto(chatId: "chat-id", threadId: "new", parentMessageId: "new-parent", name: "New")
        ]))
      let lightweight = $(%* {
        "chatIds": ["chat-id"], "includeSummaries": false,
        "threads": [{"chatId": "chat-id", "threadId": "existing", "parentMessageId": "parent-id", "name": "Thread"}]
      })
      let summaries = $(%* {
        "chatIds": ["chat-id"], "includeSummaries": true,
        "threads": [{"chatId": "chat-id", "threadId": "existing", "parentMessageId": "parent-id",
          "name": "Thread", "messagesCount": 3,
          "lastMessage": {"from": "alice", "text": "Latest", "timestamp": 200}}]
      })
      for response in (if summariesFirst: @[summaries, lightweight] else: @[lightweight, summaries]):
        service.onAsyncLoadChatThreadsForChats(response)
      check(service.chatHasThreadForParentMessage("chat-id", "new-parent"))
      let thread = service.getThreadForParentMessage("chat-id", "parent-id")
      check(thread.messagesCount == 3)
      check(thread.lastMessage.timestamp == 200)
      check("chat-id" in service.chatThreadSummariesLoadedChats)
      check("chat-id" notin service.chatThreadSummariesLoadingChats)
      check("chat-id" notin service.chatThreadListsLoadingChats)

  test "history invalidation filters stale chats from lightweight batch responses":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.init()
    events.emit(chat_service.SIGNAL_CHAT_HISTORY_CLEARED, chat_service.ChatArgs(chatId: "cleared"))
    var completed: seq[string]
    events.on(message_service.SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED) do(e: Args):
      completed = ChatThreadsForChatsLoadedArgs(e).completedChatIds
    service.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["cleared", "current"], "includeSummaries": false,
      "chatRevisions": {"cleared": 0, "current": 0},
      "threads": [
        {"chatId": "cleared", "threadId": "old", "parentMessageId": "old-parent"},
        {"chatId": "current", "threadId": "live", "parentMessageId": "live-parent"}
      ]
    }))
    check(not service.chatHasThreadForParentMessage("cleared", "old-parent"))
    check(service.chatHasThreadForParentMessage("current", "live-parent"))
    check(completed == @["current"])
    service.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["cleared"], "includeSummaries": false,
      "chatRevisions": {"cleared": 1},
      "threads": [{"chatId": "cleared", "threadId": "new", "parentMessageId": "new-parent"}]
    }))
    check(service.chatHasThreadForParentMessage("cleared", "new-parent"))

  test "thread summary cache replays live updates and invalidates with chat history":
    if THREADS_ENABLED:
      let events = createEventEmitter()
      let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
      service.init()
      var completed: seq[ThreadDto]
      events.on(message_service.SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED) do(e: Args):
        let args = ChatThreadsForChatsLoadedArgs(e)
        if args.summariesLoaded:
          completed = args.threads
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"], "includeSummaries": true,
        "threads": [{"chatId": "chat-id", "threadId": "thread-id",
          "parentMessageId": "parent-id", "name": "First", "messagesCount": 2}]
      }))
      completed = @[]
      # With no threadpool, a cache miss would fail instead of issuing a new RPC.
      service.asyncLoadChatThreadSummaries("chat-id")
      require(completed.len == 1)
      check(completed[0].name == "First")
      completed = @[]
      service.asyncLoadChatThreadSummaries("chat-id", notifyIfCached = false)
      check(completed.len == 0)
      events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED,
        chat_service.ChatThreadsUpdatedArgs(threads: @[
          ThreadDto(chatId: "chat-id", threadId: "thread-id", parentMessageId: "parent-id",
            name: "Updated", unviewedMessagesCount: 3)
        ]))
      service.asyncLoadChatThreadSummaries("chat-id")
      require(completed.len == 1)
      check(completed[0].name == "Updated")
      check(completed[0].unviewedMessagesCount == 3)
      check(completed[0].messagesCount == 2)
      service.chatThreadSummariesLoadingChats.incl("pending-chat")
      service.asyncLoadChatThreadSummaries("pending-chat")
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["pending-chat"], "includeSummaries": true, "error": "Failed"
      }))
      check("pending-chat" notin service.chatThreadSummariesLoadingChats)
      events.emit(chat_service.SIGNAL_CHAT_HISTORY_CLEARED, chat_service.ChatArgs(chatId: "chat-id"))
      check("chat-id" notin service.chatThreadSummariesLoadedChats)
      check(not service.chatThreadsByParentIdByChat.hasKey("chat-id"))
      # A response started before invalidation must not restore the old cache.
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"], "includeSummaries": true, "threads": []
      }))
      check("chat-id" notin service.chatThreadSummariesLoadedChats)
      check(not service.chatThreadsByParentIdByChat.hasKey("chat-id"))
      service.onAsyncLoadChatThreadsForChats($(%* {
        "chatIds": ["chat-id"], "includeSummaries": true,
        "chatRevisions": {"chat-id": service.chatThreadsRevision.getOrDefault("chat-id")}, "threads": []
      }))
      service.asyncLoadChatThreadSummaries("chat-id")
      check(completed.len == 0)
      check("chat-id" in service.chatThreadSummariesLoadedChats)

  test "deleted threads keep the parent card and reject stale reply pages":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let contacts = contact_service.newService(events, nil, nil, nil)
    let module = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, nil, nil, service, nil, nil)
    defer: module.delete()
    let parent = createMessageItemFromDtos(MessageDto(id: "parent", clock: 1), "",
      ContactDetails(), false, "")
    module.view.model().insertItemBasedOnClock(parent)
    module.onChatThreadsLoaded(@[ThreadDto(threadId: "dead", parentMessageId: "parent",
      deleted: true, deletedAt: 100)], listLoaded = true)
    check parent.hasThread
    check parent.threadSummary.deleted
    check parent.threadSummary.lastMessageTimestamp == 100
    check module.view.threadsModel().rowCount(nil) == 0
    check module.view.model().findIndexForMessageId("parent") >= 0
    service.onAsyncLoadChatThreadsForChats($(%* {
      "chatIds": ["chat-id"], "threads": [{"threadId": "dead", "chatId": "chat-id",
      "parentMessageId": "parent", "deleted": true}]
    }))
    let thread = messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, nil, nil, service, nil, nil, threadId = "dead")
    defer: thread.delete()
    thread.messagesAdded(@[MessageDto(id: "late", threadId: "dead")])
    thread.newMessagesLoaded(@[MessageDto(id: "stale", threadId: "dead")], @[])
    check thread.view.model().rowCount(nil) == 0
    module.createThread("parent")

  test "summary deletions complete in their parent chat as well as the selected thread":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    var delegates: seq[ThreadDetailsDelegate]
    for (chatId, threadId) in [("chat", ""), ("chat", "target"), ("chat", "other"), ("elsewhere", "")]:
      let delegate = ThreadDetailsDelegate()
      delegate.controller = controller.newController(delegate, events, "section", chatId,
        false, nil, nil, nil, service, nil, nil, threadId = threadId)
      delegate.controller.init()
      delegates.add(delegate)
    defer:
      for delegate in delegates:
        delegate.controller.delete()
    events.emit(SIGNAL_THREAD_DELETE_FINISHED,
      ThreadDeleteFinishedArgs(chatId: "chat", threadId: "target", requestId: "request"))
    check delegates[0].deletions == @["request"]
    check delegates[1].deletions == @["request"]
    check delegates[2].deletions.len == 0
    check delegates[3].deletions.len == 0

suite "chat history before the messages module loads":
  proc chatModule(events: EventEmitter, service: message_service.Service): messages_module.Module =
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, communities, chats, service, nil, nil)

  # A section build can select a chat, and fetch its newest page, before the
  # chat's module listens: the page never reaches the model.
  test "a page fetched before the module listened is fetched again":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.msgCursor["chat-id"] = initMessageCursor("cursor-2", false, false)
    let module = chatModule(events, service)
    defer: module.delete()

    module.load()

    check(not service.msgCursor.hasKey("chat-id"))

  test "a page still in flight reaches the module that loads meanwhile":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.msgCursor["chat-id"] = initMessageCursor("cursor-1", true, false)
    let module = chatModule(events, service)
    defer: module.delete()

    module.load()

    check(service.msgCursor["chat-id"].isPending())

  test "an invalidated chat reloads its model with restored messages":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let module = chatModule(events, service)
    defer: module.delete()
    module.controller.init()
    service.msgCursor["chat-id"] = initMessageCursor("refresh", true, false)
    module.view.model().insertItemBasedOnClock(
      createMessageItemFromDtos(MessageDto(id: "old", clock: 1), "", ContactDetails(), false, ""))

    events.emit(SIGNAL_MESSAGE_HISTORY_INVALIDATED, Args())
    check module.view.model().findIndexForMessageId("old") == -1

    service.onAsyncLoadMoreMessagesForChat($(%* {
      "chatId": "chat-id",
      "messages": [{"id": "old", "clock": 1}, {"id": "restored", "clock": 2}],
      "messagesCursor": "next",
      "reactions": []
    }))
    check module.view.model().findIndexForMessageId("old") >= 0
    check module.view.model().findIndexForMessageId("restored") >= 0

suite "threads and the chat history restart":
  proc contentModule(events: EventEmitter, service: message_service.Service,
      threadId: string): messages_module.Module =
    let contacts = contact_service.newService(events, nil, nil, nil)
    let chats = chat_service.newService(events, nil, contacts)
    let communities = community_service.newService(events, nil, chats, nil, service)
    messages_module.newModule(MockDelegate(), events, "section-id", "chat-id",
      true, contacts, communities, chats, service, nil, nil, threadId = threadId)

  test "a thread that loads leaves its parent chat's history alone":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.msgCursor["chat-id"] = initMessageCursor("chat-cursor", false, false)
    service.threadMsgCursor["chat-id:thread-id"] = initMessageCursor("", true, false)
    let thread = contentModule(events, service, "thread-id")
    defer: thread.delete()

    thread.load()

    check(service.msgCursor["chat-id"].getValue() == "chat-cursor")
    check(service.threadMsgCursor["chat-id:thread-id"].isPending())

  test "a parent chat that loads leaves its threads' history alone":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.threadMsgCursor["chat-id:thread-id"] = initMessageCursor("thread-cursor", false, false)
    let parent = contentModule(events, service, "")
    defer: parent.delete()

    parent.load()

    check(service.threadMsgCursor["chat-id:thread-id"].getValue() == "thread-cursor")

  test "replies received before a thread loads come with its first page":
    let events = createEventEmitter()
    let service = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    service.threadMsgCursor["chat-id:thread-id"] = initMessageCursor("", true, false)
    let thread = contentModule(events, service, "thread-id")
    defer: thread.delete()
    let reply = MessageDto(id: "reply-1", threadId: "thread-id", localChatId: "chat-id", clock: 5)

    events.emit(SIGNAL_NEW_MESSAGE_RECEIVED, MessagesArgs(chatId: "chat-id",
      threadId: "thread-id", messages: @[reply]))
    check(thread.view.model().findIndexForMessageId("reply-1") == -1)

    thread.load()
    service.onAsyncLoadMoreMessagesForThread($(%* {
      "chatId": "chat-id",
      "threadId": "thread-id",
      "messages": [{"id": "reply-1", "threadId": "thread-id", "localChatId": "chat-id", "clock": 5}],
      "messagesCursor": "",
      "reactions": []
    }))

    check(thread.view.model().findIndexForMessageId("reply-1") >= 0)

suite "inline metadata read bridge":
  test "deleted thread links become unavailable without losing their cached tombstone":
    singletonInstance.userProfile.setFixedData("", "", "me", false, false)
    let events = createEventEmitter()
    let chats = chat_service.Service()
    chats.chats["chat"] = ChatDto(id: "chat", active: true,
      chatType: ChatType.PrivateGroupChat, members: @[ChatMember(id: "me")])
    let messages = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    messages.init()
    let delegate = ThreadDetailsDelegate()
    delegate.controller = controller.newController(delegate, events, "section", "current", false,
      nil, nil, chats, messages, nil, nil)
    delegate.controller.init()
    defer: delegate.controller.delete()
    for summariesLoaded in [false, true]:
      messages.chatThreadSummariesLoadedChats.excl("chat")
      messages.chatThreadSummariesLoadingChats.excl("chat")
      if summariesLoaded: messages.chatThreadSummariesLoadedChats.incl("chat")
      else: messages.chatThreadSummariesLoadingChats.incl("chat")
      messages.chatThreadsByParentIdByChat["chat"] = {
        "parent": ThreadDto(chatId: "chat", threadId: "thread", parentMessageId: "parent", name: "Plans")
      }.toOrderedTable
      check not delegate.controller.getInlineThreadDetails("chat", "thread", "")["contentUnavailable"].getBool
      delegate.inlineChanges.setLen(0)
      events.emit(chat_service.SIGNAL_CHAT_THREADS_UPDATED, chat_service.ChatThreadsUpdatedArgs(threads: @[
        ThreadDto(chatId: "chat", threadId: "thread", parentMessageId: "parent", deleted: true)]))
      require delegate.inlineChanges.len == 1
      check delegate.inlineChanges[0]["chats"] == %*["chat"]
      let data = delegate.controller.getInlineThreadDetails("chat", "thread", "")
      check data["contentUnavailable"].getBool
      check not data["noAccess"].getBool
      check messages.getThreadById("chat", "thread").deleted

  test "cached thread details respect group membership and channel visibility":
    singletonInstance.userProfile.setFixedData("", "", "me", false, false)
    let events = createEventEmitter()
    let chats = chat_service.Service()
    let communities = community_service.Service()
    let messages = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    messages.chatThreadSummariesLoadedChats.incl("chat")
    messages.chatThreadsByParentIdByChat["chat"] = {
      "parent": ThreadDto(chatId: "chat", threadId: "thread", parentMessageId: "parent", name: "Plans")
    }.toOrderedTable
    let reader = controller.newController(ThreadDetailsDelegate(), events, "section", "current", false,
      nil, communities, chats, messages, nil, nil)
    defer: reader.delete()
    for row in [
      (chat: ChatDto(id: "chat", name: "Group", active: true, chatType: ChatType.PrivateGroupChat,
        members: @[ChatMember(id: "me")]), readable: true),
      (chat: ChatDto(id: "chat", name: "Group", active: true, chatType: ChatType.PrivateGroupChat,
        members: @[ChatMember(id: "other")]), readable: false),
      (chat: ChatDto(id: "chat", name: "Channel", chatType: ChatType.CommunityChat,
        communityId: "community", canView: true), readable: true),
      (chat: ChatDto(id: "chat", name: "Channel", chatType: ChatType.CommunityChat,
        communityId: "community", canView: false), readable: false),
      (chat: ChatDto(id: "chat", name: "Channel", chatType: ChatType.CommunityChat,
        communityId: "missing-community", canView: true), readable: false)]:
      chats.chats["chat"] = row.chat
      if row.chat.communityId == "community":
        communities.communities["community"] = CommunityDto(id: "community", isMember: true, chats: @[row.chat])
      let data = reader.getInlineThreadDetails("chat", "thread", "")
      check data["noAccess"].getBool == not row.readable
      check data["threadName"].getStr == (if row.readable: "Plans" else: "")
      check not data["contentUnavailable"].getBool
      let missing = reader.getInlineThreadDetails("chat", "missing", "")
      check missing["noAccess"].getBool == not row.readable
      check missing["contentUnavailable"].getBool == row.readable

  # A channel of a community the user isn't a member of is open to them, as to
  # spectators, unless token permissions gate it or they are banned (#23379).
  test "a community channel is open to a non-member unless token permissions gate it":
    singletonInstance.userProfile.setFixedData("", "", "me", false, false)
    let events = createEventEmitter()
    let chats = chat_service.Service()
    let communities = community_service.Service()
    let messages = message_service.newService(events, nil, nil, nil, nil, nil, nil)
    let reader = controller.newController(ThreadDetailsDelegate(), events, "section", "current", false,
      nil, communities, chats, messages, nil, nil)
    defer: reader.delete()
    for row in [
      (community: CommunityDto(id: "community", isMember: false), tokenGated: false, noAccess: false),
      (community: CommunityDto(id: "community", isMember: false), tokenGated: true, noAccess: true),
      (community: CommunityDto(id: "community", isMember: false,
        pendingAndBannedMembers: {"me": CommunityMemberPendingBanOrKick.Banned}.toTable),
        tokenGated: false, noAccess: true),
      # A member reads what canView allows.
      (community: CommunityDto(id: "community", isMember: true), tokenGated: false, noAccess: true)]:
      communities.communities["community"] = row.community
      chats.chats["chat"] = ChatDto(id: "chat", name: "Channel", chatType: ChatType.CommunityChat,
        communityId: "community", canView: false, tokenGated: row.tokenGated)
      let data = reader.getInlineThreadDetails("chat", "", "message")
      check data["noAccess"].getBool == row.noAccess
      # A non-member doesn't have the channel's messages: nothing says the message is gone.
      check not data["contentUnavailable"].getBool
