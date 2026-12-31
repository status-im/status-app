import nimqml, tables, json, regex, sequtils, std/strformat, strutils, chronicles, times, oids, uuids, sets

import ../../../app/core/tasks/[qt, threadpool]
import ../../../app/core/signals/types
import ../../../app/core/eventemitter
import ../../../app/global/global_singleton
import ../../../app/global/feature_flags
import ../../../backend/accounts as status_accounts
import ../../../backend/messages as status_go
import ../contacts/service as contact_service
import ../chat/service as chat_service
import ../token/service as token_service
import ../network/service as network_service
import ../wallet_account/service as wallet_account_service
import ../devices/service as devices_service
import ./dto/message as message_dto
import ./dto/pinned_message as pinned_msg_dto
import ./dto/reaction as reaction_dto
import ./dto/thread as thread_dto
import ../chat/dto/chat as chat_dto
import ./dto/pinned_message_update as pinned_msg_update_dto
import ./dto/removed_message as removed_msg_dto
import ./dto/urls_unfurling_plan
import ./dto/link_preview
import std/[monotimes, options]
from seaqt/qtimer import QTimer, create, setSingleShot, onTimeout, start, stop
import ./message_cursor
import ./payment_request_tokens
import ./mention_names

import app_service/common/activity_center
import app_service/common/message as message_common
import app_service/common/conversion as service_conversion
from app_service/common/account_constants import ZERO_ADDRESS

import web3/conversions

export message_dto
export pinned_msg_dto
export reaction_dto
export thread_dto

logScope:
  topics = "messages-service"

const MESSAGES_PER_PAGE* = 20
const MESSAGES_PER_PAGE_MAX* = 40
const InlineLinkCacheLimit* = 256
const InlineLookupPendingLimit = 16
const InlineLookupRetryDelay = initDuration(seconds = 5)

# Signals which may be emitted by this service:
const SIGNAL_MESSAGES_LOADED* = "messagesLoaded"
const SIGNAL_INLINE_MESSAGE_DATA_CHANGED* = "inlineMessageDataChanged"
const SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED* = "chatThreadsForChatsLoaded"
const SIGNAL_CHAT_THREADS_LOADING_FAILED* = "chatThreadsLoadingFailed"
const SIGNAL_CHAT_THREADS_INVALIDATED* = "chatThreadsInvalidated"
const SIGNAL_THREAD_CREATED* = "threadCreated"
const SIGNAL_THREAD_CREATION_FAILED* = "threadCreationFailed"
const SIGNAL_THREAD_EDIT_FINISHED* = "threadEditFinished"
const SIGNAL_THREAD_DELETE_FINISHED* = "threadDeleteFinished"
const SIGNAL_THREAD_FOLLOW_FINISHED* = "threadFollowFinished"
const SIGNAL_PINNED_MESSAGES_LOADED* = "pinnedMessagesLoaded"
const SIGNAL_REACTIONS_FOR_MESSAGE_LOADED* = "signalReactionsForMessageLoaded"
const SIGNAL_FIRST_UNSEEN_MESSAGE_LOADED* = "firstUnseenMessageLoaded"
const SIGNAL_NEW_MESSAGE_RECEIVED* = "newMessageReceived"
const SIGNAL_MESSAGE_PINNED* = "messagePinned"
const SIGNAL_MESSAGE_UNPINNED* = "messageUnpinned"
const SIGNAL_SEARCH_MESSAGES_LOADED* = "searchMessagesLoaded"
const SIGNAL_MESSAGES_MARKED_AS_READ* = "messagesMarkedAsRead"
const SIGNAL_MESSAGE_REACTION_ADDED* = "messageReactionAdded"
const SIGNAL_MESSAGE_REACTION_REMOVED* = "messageReactionRemoved"
const SIGNAL_MESSAGE_REACTION_ACTION_FAILED* = "messageReactionActionFailed"
const SIGNAL_MESSAGE_REACTION_FROM_OTHERS* = "messageReactionFromOthers"
const SIGNAL_MESSAGE_REMOVED* = "messageRemoved"
const SIGNAL_MESSAGES_DELETED* = "messagesDeleted"
const SIGNAL_MESSAGE_DELIVERED* = "messageDelivered"
const SIGNAL_MESSAGE_EDITED* = "messageEdited"
const SIGNAL_ENVELOPE_SENT* = "envelopeSent"
const SIGNAL_ENVELOPE_EXPIRED* = "envelopeExpired"
const SIGNAL_RELOAD_MESSAGES* = "reloadMessages"
const SIGNAL_MESSAGE_HISTORY_INVALIDATED* = "messageHistoryInvalidated"
const SIGNAL_URLS_UNFURLED* = "urlsUnfurled"
const SIGNAL_GET_MESSAGE_FINISHED* = "getMessageFinished"
const SIGNAL_URLS_UNFURLING_PLAN_READY* = "urlsUnfurlingPlanReady"
const SIGNAL_URLS_UNFURLING_PLAN_FAILED* = "urlsUnfurlingPlanFailed"
const SIGNAL_URLS_UNFURL_FAILED* = "urlsUnfurlFailed"
const SIGNAL_MESSAGE_MARKED_AS_UNREAD* = "messageMarkedAsUnread"
const SIGNAL_COMMUNITY_MEMBER_ALL_MESSAGES* = "communityMemberAllMessages"

include async_tasks

type
  MessagesArgs* = ref object of Args
    sectionId*: string
    chatId*: string
    threadId*: string
    chatType*: ChatType
    lastMessageTimestamp*: int
    unviewedMessagesCount*: int
    unviewedMentionsCount*: int
    messages*: seq[MessageDto]

  SearchMessagesArgs* = ref object of MessagesArgs
    requestId*: string
    failed*: bool

  MessagesLoadedArgs* = ref object of Args
    chatId*: string
    threadId*: string
    messages*: seq[MessageDto]
    reactions*: seq[ReactionDto]

  ChatThreadsLoadingFailedArgs* = ref object of Args
    chatId*: string
    summariesRequested*: bool

  ChatThreadsForChatsLoadedArgs* = ref object of Args
    threads*: seq[ThreadDto]
    completedChatIds*: seq[string]
    summariesLoaded*: bool

  ThreadCreatedArgs* = ref object of Args
    chatId*: string
    parentMessageId*: string
    threads*: seq[ThreadDto]

  ThreadDeleteFinishedArgs* = ref object of Args
    chatId*: string
    threadId*: string
    requestId*: string
    error*: string

  ThreadFollowFinishedArgs* = ref object of Args
    chatId*: string
    threadId*: string
    followed*: bool
    error*: string

  ThreadEditFinishedArgs* = ref object of Args
    chatId*: string
    threadId*: string
    requestId*: string
    error*: string

  PinnedMessagesLoadedArgs* = ref object of Args
    chatId*: string
    pinnedMessages*: seq[PinnedMessageDto]
    reactions*: seq[ReactionDto]

  ReactionsLoadedArgs* = ref object of Args
    chatId*: string
    messageId*: string
    reactions*: seq[ReactionDto]

  MessagePinUnpinArgs* = ref object of Args
    chatId*: string
    messageId*: string
    actionInitiatedBy*: string

  MessageMarkMessageAsUnreadArgs* = ref object of Args
    chatId*: string
    threadId*: string
    messageId*: string
    messagesCount*: int
    messagesWithMentionsCount*: int

  MessagesMarkedAsReadArgs* = ref object of Args
    chatId*: string
    threadId*: string
    allMessagesMarked*: bool
    messagesIds*: seq[string]
    messagesCount*: int
    messagesWithMentionsCount*: int

  MessageAddRemoveReactionArgs* = ref object of Args
    chatId*: string
    messageId*: string
    emoji*: string
    reactionId*: string
    reactionFrom*: string

  MessageReactionActionFailedArgs* = ref object of Args
    chatId*: string
    messageId*: string
    emoji*: string
    reactionId*: string
    addAction*: bool
    error*: string

  MessageRemovedArgs* =  ref object of Args
    chatId*: string
    messageId*: string
    deletedBy*: string

  MessagesDeletedArgs* =  ref object of Args
    communityId*: string
    deletedMessages*: Table[string, seq[string]]

  MessageDeliveredArgs* = ref object of Args
    chatId*: string
    messageId*: string

  EnvelopeSentArgs* = ref object of Args
    messagesIds*: seq[string]

  EnvelopeExpiredArgs* = ref object of Args
    messagesIds*: seq[string]

  MessageEditedArgs* = ref object of Args
    chatId*: string
    message*: MessageDto

  UrlsUnfurlingPlanDataArgs* = ref object of Args
    plan*: UrlsUnfurlingPlan
    requestUuid*: string

  LinkPreviewDataArgs* = ref object of Args
    linkPreviews*: Table[string, LinkPreview]
    requestUuid*: string

  UrlsUnfurlingFailedArgs* = ref object of Args
    requestUuid*: string

  ReloadMessagesArgs* = ref object of Args
    communityId*: string

  FirstUnseenMessageLoadedArgs* = ref object of Args
    chatId*: string
    messageId*: string

  GetMessageResult* = ref object of Args
    requestId*: UUID
    messageId*: string
    message*: MessageDto
    error*: string

  CommunityMemberMessagesArgs* = ref object of Args
    communityId*: string
    messages*: seq[MessageDto]

QtObject:
  type Service* = ref object of QObject
    events: EventEmitter
    threadpool: ThreadPool
    chatService: chat_service.Service
    contactService: contact_service.Service
    tokenService: token_service.Service
    walletAccountService: wallet_account_service.Service
    networkService: network_service.Service
    inlineMessageThreads: OrderedTable[string, tuple[chatId, threadId, localChatId: string, retryAt: Option[MonoTime], unavailable: bool]]
    inlineMessageRetryTimer: QTimer
    inlineMessageRetryTarget: ref Service
    inlineMessageRequests: Table[UUID, tuple[key, chatId, messageId: string, superseded: bool]]
    inlineMessageWaitingChats: HashSet[string]
    msgCursor: Table[string, MessageCursor]
    threadMsgCursor: Table[string, MessageCursor]
    pinnedMsgCursor: Table[string, MessageCursor]
    historyGeneration: int
    numOfPinnedMessagesPerChat: Table[string, int] # [chat_id, num_of_pinned_messages]
    chatThreadsByParentIdByChat: Table[string, OrderedTable[string, ThreadDto]]
    chatThreadListsLoadedChats: HashSet[string]
    chatThreadListsLoadingChats: HashSet[string]
    chatThreadSummariesLoadedChats: HashSet[string]
    chatThreadSummariesLoadingChats: HashSet[string]
    chatThreadsRevision: Table[string, int]
    chatThreadSummariesPendingUpdates: Table[string, Table[string, ThreadDto]]
    chatThreadListsPendingUpdates: Table[string, Table[string, ThreadDto]]
    threadMutePending: HashSet[(string, string)]
    threadMuteQueued: Table[(string, string), int]
    # Read-only sentinel returned via `lent` borrow when a thread lookup misses.
    # Mutating it would affect every subsequent miss result.
    emptyThread: ThreadDto

  proc asyncLoadChatThreadsForChats*(self: Service, chatIds: seq[string])
  proc getThreadMessageCursorKey(self: Service, chatId: string, threadId: string): string

  proc delete*(self: Service)
  proc newService*(
    events: EventEmitter,
    threadpool: ThreadPool,
    chatService: chat_service.Service,
    contactService: contact_service.Service,
    tokenService: token_service.Service,
    walletAccountService: wallet_account_service.Service,
    networkService: network_service.Service,
  ): Service =
    new(result, delete)
    result.QObject.setup
    result.events = events
    result.threadpool = threadpool
    result.chatService = chatService
    result.contactService = contactService
    result.tokenService = tokenService
    result.walletAccountService = walletAccountService
    result.networkService = networkService
    result.msgCursor = initTable[string, MessageCursor]()
    result.threadMsgCursor = initTable[string, MessageCursor]()
    result.pinnedMsgCursor = initTable[string, MessageCursor]()
    result.chatThreadsByParentIdByChat = initTable[string, OrderedTable[string, ThreadDto]]()
    result.chatThreadListsLoadedChats = initHashSet[string]()
    result.chatThreadListsLoadingChats = initHashSet[string]()
    result.chatThreadSummariesLoadedChats = initHashSet[string]()
    result.chatThreadSummariesLoadingChats = initHashSet[string]()
    result.chatThreadsRevision = initTable[string, int]()

  proc mergeThreadSummary(existing, incoming: ThreadDto): ThreadDto =
    result = incoming
    if existing.deleted and (not incoming.deleted or existing.deletedClock > incoming.deletedClock):
      return existing
    if existing.muteRevision > incoming.muteRevision:
      # In 1:1 threads, mention counts depend on the mute preference. Do not
      # restore counters computed before a newer preference took effect.
      if existing.muted != incoming.muted:
        result.unviewedMentionsCount = existing.unviewedMentionsCount
      result.muted = existing.muted
      result.muteTill = existing.muteTill
      result.muteRevision = existing.muteRevision
    if incoming.deleted:
      result.messagesCount = 0
      result.participantsCount = 0
      result.participantsPreviewIds = @[]
      result.lastMessage = ThreadLastMessageDto()
      result.unviewedMessagesCount = 0
      result.unviewedMentionsCount = 0
      return
    if result.creatorId.len == 0:
      result.creatorId = existing.creatorId
    if incoming.messagesCount == 0 and existing.messagesCount > 0:
      result.messagesCount = existing.messagesCount
      result.participantsCount = existing.participantsCount
      result.participantsPreviewIds = existing.participantsPreviewIds
      result.lastMessage = existing.lastMessage
      return

    if incoming.participantsCount > 0 and incoming.participantsPreviewIds.len == 0:
      result.participantsPreviewIds = existing.participantsPreviewIds
    if incoming.messagesCount > 0 and incoming.lastMessage.`from`.len == 0:
      result.lastMessage = existing.lastMessage

  proc mergeCachedThread(self: Service, chatId: string, thread: ThreadDto): ThreadDto =
    result = thread
    if self.chatThreadsByParentIdByChat.hasKey(chatId) and
        self.chatThreadsByParentIdByChat[chatId].hasKey(thread.parentMessageId):
      result = mergeThreadSummary(
        self.chatThreadsByParentIdByChat[chatId][thread.parentMessageId], thread)

  proc replaceChatThreadsCache(self: Service, chatId: string, threads: seq[ThreadDto]): seq[ThreadDto] =
    var snapshot = initOrderedTable[string, ThreadDto]()
    for thread in threads:
      if thread.parentMessageId.len > 0:
        snapshot[thread.parentMessageId] = self.mergeCachedThread(chatId, thread)

    # The chat list appends new threads after existing siblings. Preserve that
    # order when refreshing the cache so the share picker can use it too.
    var threadsByParentId = initOrderedTable[string, ThreadDto]()
    for parentId, existing in self.chatThreadsByParentIdByChat.getOrDefault(chatId):
      if snapshot.hasKey(parentId):
        threadsByParentId[parentId] = snapshot[parentId]
      elif existing.deleted:
        # A snapshot started before deletion may omit the tombstone.
        threadsByParentId[parentId] = existing
    for parentId, thread in snapshot:
      if not threadsByParentId.hasKey(parentId):
        threadsByParentId[parentId] = thread

    result = toSeq(threadsByParentId.values)
    self.chatThreadsByParentIdByChat[chatId] = threadsByParentId

  proc cacheThreads(self: Service, chatId: string, threads: seq[ThreadDto]) =
    if not self.chatThreadsByParentIdByChat.hasKey(chatId):
      self.chatThreadsByParentIdByChat[chatId] = initOrderedTable[string, ThreadDto]()

    for thread in threads:
      if thread.parentMessageId.len > 0:
        self.chatThreadsByParentIdByChat[chatId][thread.parentMessageId] =
          self.mergeCachedThread(chatId, thread)
        if chatId in self.chatThreadListsLoadingChats:
          let previousPending = self.chatThreadListsPendingUpdates.getOrDefault(chatId).getOrDefault(thread.parentMessageId)
          self.chatThreadListsPendingUpdates.mgetOrPut(chatId, initTable[string, ThreadDto]())[thread.parentMessageId] =
            mergeThreadSummary(previousPending, thread)
        if chatId in self.chatThreadSummariesLoadingChats:
          let previousPending = self.chatThreadSummariesPendingUpdates.getOrDefault(chatId).getOrDefault(thread.parentMessageId)
          self.chatThreadSummariesPendingUpdates.mgetOrPut(chatId, initTable[string, ThreadDto]())[thread.parentMessageId] =
            mergeThreadSummary(previousPending, thread)

  proc clearChatThreadsCacheForChat(self: Service, chatId: string) =
    self.chatThreadsByParentIdByChat.del(chatId)
    self.chatThreadListsLoadedChats.excl(chatId)
    self.chatThreadListsLoadingChats.excl(chatId)
    self.chatThreadSummariesLoadedChats.excl(chatId)
    self.chatThreadSummariesLoadingChats.excl(chatId)
    self.inlineMessageThreads.del(chatId & ":")
    self.chatThreadSummariesPendingUpdates.del(chatId)
    self.chatThreadListsPendingUpdates.del(chatId)
    self.chatThreadsRevision[chatId] = self.chatThreadsRevision.getOrDefault(chatId) + 1
    self.events.emit(SIGNAL_CHAT_THREADS_INVALIDATED, ChatArgs(chatId: chatId))

  proc loadChatThreadsForChatsIfNeeded*(self: Service, chatIds: seq[string]) =
    if not THREADS_ENABLED:
      return

    var pending: seq[string] = @[]
    var completedThreads: seq[ThreadDto] = @[]
    var completedChatIds: seq[string] = @[]
    for chatId in chatIds:
      if chatId.len == 0 or self.chatThreadListsLoadingChats.contains(chatId):
        continue
      if self.chatThreadListsLoadedChats.contains(chatId):
        completedChatIds.add(chatId)
        if self.chatThreadsByParentIdByChat.hasKey(chatId):
          for _, thread in self.chatThreadsByParentIdByChat[chatId]:
            completedThreads.add(thread)
        continue
      pending.add(chatId)

    if completedChatIds.len > 0:
      self.events.emit(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED,
        ChatThreadsForChatsLoadedArgs(threads: completedThreads, completedChatIds: completedChatIds))

    if pending.len == 0:
      return

    for chatId in pending:
      self.chatThreadListsLoadingChats.incl(chatId)

    self.asyncLoadChatThreadsForChats(pending)

  proc chatHasThreadForParentMessage*(self: Service, chatId: string, parentMessageId: string): bool =
    if chatId.len == 0 or parentMessageId.len == 0:
      return false

    if not self.chatThreadsByParentIdByChat.hasKey(chatId):
      return false

    return self.chatThreadsByParentIdByChat[chatId].hasKey(parentMessageId)

  proc getThreadForParentMessage*(self: Service, chatId: string, parentMessageId: string): ThreadDto =
    if not self.chatThreadsByParentIdByChat.hasKey(chatId):
      return
    return self.chatThreadsByParentIdByChat[chatId].getOrDefault(parentMessageId)

  iterator cachedChatThreads*(self: Service, chatId: string): lent ThreadDto =
    if self.chatThreadsByParentIdByChat.hasKey(chatId):
      for thread in self.chatThreadsByParentIdByChat[chatId].values:
        yield thread

  proc getThreadById*(self: Service, chatId: string, threadId: string): lent ThreadDto =
    if chatId.len == 0 or threadId.len == 0 or
        not self.chatThreadsByParentIdByChat.hasKey(chatId):
      return self.emptyThread
    for parentMessageId in self.chatThreadsByParentIdByChat[chatId].keys:
      if self.chatThreadsByParentIdByChat[chatId][parentMessageId].threadId == threadId:
        return self.chatThreadsByParentIdByChat[chatId][parentMessageId]
    return self.emptyThread

  # Only followed, active threads participate in chat-list and section unread markers.
  proc threadCountsTowardUnread*(thread: ThreadDto): bool =
    THREADS_ENABLED and thread.followed and not thread.archived and not thread.deleted

  proc categoryThreadsHaveUnreadMessages*(self: Service, communityId: string, categoryId: string): bool =
    if self.chatService.isNil or communityId.len == 0 or categoryId.len == 0:
      return false
    for chatId, threadsByParentId in self.chatThreadsByParentIdByChat:
      let chat = self.chatService.getChatById(chatId, showWarning = false)
      if chat.id.len == 0 or chat.communityId != communityId or chat.categoryId != categoryId:
        continue
      for _, thread in threadsByParentId:
        if threadCountsTowardUnread(thread) and
            ((not chat.muted and thread.unviewedMessagesCount > 0) or thread.unviewedMentionsCount > 0):
          return true
    return false

  proc handleThreadsUpdate(self: Service, threads: seq[ThreadDto]) =
    var mergedThreads: seq[ThreadDto]
    for thread in threads:
      if thread.deleted:
        self.threadMsgCursor.del(self.getThreadMessageCursorKey(thread.chatId, thread.threadId))
      if thread.chatId.len > 0 and thread.parentMessageId.len > 0:
        self.cacheThreads(thread.chatId, @[thread])
        mergedThreads.add(self.chatThreadsByParentIdByChat[thread.chatId][thread.parentMessageId])

    self.events.emit(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED,
      ChatThreadsForChatsLoadedArgs(threads: mergedThreads, completedChatIds: @[]))

  proc handleThreadsFromResponse(self: Service, response: JsonNode) =
    if not self.chatService.isNil:
      self.chatService.handleSectionUnreadCountsResponse(response)
    var threadsArr: JsonNode
    if response.getProp("threads", threadsArr) and threadsArr.kind == JArray:
      let threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())
      if threads.len > 0:
        self.handleThreadsUpdate(threads)

  proc isChatCursorInitialized(self: Service, chatId: string): bool =
    return self.msgCursor.hasKey(chatId)

  proc resetMessageCursor*(self: Service, chatId: string) =
    if self.msgCursor.hasKey(chatId):
      self.msgCursor.del(chatId)
    self.pinnedMsgCursor.del(chatId)

  # A page fetched while no messages module listened for the chat never reached
  # a model: the module that loads next starts again from the newest page. A
  # page still in flight reaches it, so its request stays.
  proc restartChatHistory*(self: Service, chatId: string) =
    if self.msgCursor.hasKey(chatId) and not self.msgCursor[chatId].isPending():
      self.msgCursor.del(chatId)

  proc resetAllMessageCursors*(self: Service) =
    self.msgCursor = initTable[string, MessageCursor]()
    self.threadMsgCursor = initTable[string, MessageCursor]()
    self.pinnedMsgCursor = initTable[string, MessageCursor]()

  proc invalidateResyncedHistory(self: Service) =
    inc self.historyGeneration
    self.resetAllMessageCursors()
    self.events.emit(SIGNAL_MESSAGE_HISTORY_INVALIDATED, Args())

  proc getThreadMessageCursorKey(self: Service, chatId: string, threadId: string): string =
    return chatId & ":" & threadId

  proc initOrGetThreadMessageCursor(self: Service, chatId: string, threadId: string): MessageCursor =
    let key = self.getThreadMessageCursorKey(chatId, threadId)
    if not self.threadMsgCursor.hasKey(key):
      self.threadMsgCursor[key] = initMessageCursor(value="", pending=false, mostRecent=false)
    return self.threadMsgCursor[key]

  proc resetThreadMessageCursorsForChat*(self: Service, chatId: string) =
    var keys = newSeq[string]()
    for key in self.threadMsgCursor.keys:
      if key.startsWith(chatId & ":"):
        keys.add(key)
    for key in keys:
      self.threadMsgCursor.del(key)

  # True once loading has reached the chat's (or the thread's) oldest stored
  # message. Asking creates no cursor: an initialized one changes how received
  # messages are handled.
  proc isHistoryExhausted*(self: Service, chatId: string, threadId: string = ""): bool =
    if threadId.len > 0:
      let key = self.getThreadMessageCursorKey(chatId, threadId)
      return self.threadMsgCursor.hasKey(key) and self.threadMsgCursor[key].isMostRecent()
    return self.msgCursor.hasKey(chatId) and self.msgCursor[chatId].isMostRecent()

  proc initOrGetMessageCursor(self: Service, chatId: string): MessageCursor =
    if(not self.msgCursor.hasKey(chatId)):
      self.msgCursor[chatId] = initMessageCursor(value="", pending=false, mostRecent=false)
    return self.msgCursor[chatId]

  proc initOrGetPinnedMessageCursor(self: Service, chatId: string): MessageCursor =
    if(not self.pinnedMsgCursor.hasKey(chatId)):
      self.pinnedMsgCursor[chatId] = initMessageCursor(value="", pending=false, mostRecent=false)

    return self.pinnedMsgCursor[chatId]

  proc checkPaymentRequestsInMessage(self: Service, message: var MessageDto, cache: var PaymentRequestTokenCache) =
    let tokenService = self.tokenService
    let unresolved = resolvePaymentRequestTokens(message.paymentRequests, cache,
      proc(symbol: string, chainId: int): TokenItem = tokenService.getTokenBySymbolOnChain(symbol, chainId))
    for symbol in unresolved:
      error "token is nil", symbol, procName="checkPaymentRequestsInMessage"

  proc checkPaymentRequestsInMessages*(self: Service, messages: var seq[MessageDto]) =
    var cache: PaymentRequestTokenCache
    for message in messages.mitems:
      self.checkPaymentRequestsInMessage(message, cache)

  proc checkPaymentRequestsInPinnedMessages*(self: Service, pinnedMessages: var seq[PinnedMessageDto]) =
    var cache: PaymentRequestTokenCache
    for pinnedMessage in pinnedMessages.mitems:
      self.checkPaymentRequestsInMessage(pinnedMessage.message, cache)

  proc asyncLoadMoreMessagesForChat*(self: Service, chatId: string, limit = MESSAGES_PER_PAGE): bool =
    if (chatId.len == 0):
      error "empty chat id", procName="asyncLoadMoreMessagesForChat"
      return false

    let msgCursor = self.initOrGetMessageCursor(chatId)

    if msgCursor.isPending():
      return true

    if msgCursor.isMostRecent():
      return false

    let msgCursorValue = msgCursor.getValue()
    msgCursor.setPending()

    let arg = AsyncFetchChatMessagesTaskArg(
      tptr: asyncFetchChatMessagesTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadMoreMessagesForChat",
      chatId: chatId,
      msgCursor: msgCursorValue,
      historyGeneration: self.historyGeneration,
      limit: if(limit <= MESSAGES_PER_PAGE_MAX): limit else: MESSAGES_PER_PAGE_MAX
    )

    self.threadpool.startLocalRead(arg)
    return true

  proc asyncLoadChatThreadsForChats*(self: Service, chatIds: seq[string]) =
    if chatIds.len == 0:
      return

    var revisions: seq[int]
    for chatId in chatIds:
      revisions.add(self.chatThreadsRevision.getOrDefault(chatId))
    let arg = AsyncFetchChatThreadsForChatsTaskArg(
      tptr: asyncFetchChatThreadsForChatsTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadChatThreadsForChats",
      chatIds: chatIds,
      chatRevisions: revisions,
    )

    self.threadpool.startLocalRead(arg)

  proc asyncLoadChatThreadSummaries*(self: Service, chatId: string, forceReload: bool = false,
      notifyIfCached: bool = true) =
    if not THREADS_ENABLED or chatId.len == 0 or chatId in self.chatThreadSummariesLoadingChats:
      return
    if not forceReload and chatId in self.chatThreadSummariesLoadedChats:
      if not notifyIfCached:
        return
      var threads: seq[ThreadDto]
      for _, thread in self.chatThreadsByParentIdByChat.getOrDefault(chatId):
        threads.add(thread)
      self.events.emit(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED,
        ChatThreadsForChatsLoadedArgs(threads: threads, completedChatIds: @[chatId], summariesLoaded: true))
      return
    # Empty message IDs reserve a cache entry for per-chat summary retries.
    let retryAt = self.inlineMessageThreads.getOrDefault(chatId & ":").retryAt
    if not forceReload and retryAt.isSome and getMonoTime() < retryAt.get:
      return
    self.chatThreadSummariesLoadingChats.incl(chatId)
    self.threadpool.startLocalRead(AsyncFetchChatThreadsForChatsTaskArg(
      tptr: asyncFetchChatThreadsForChatsTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadChatThreadsForChats",
      chatIds: @[chatId],
      includeSummaries: true,
      chatRevisions: @[self.chatThreadsRevision.getOrDefault(chatId)],
    ))

  proc asyncLoadMoreMessagesForThread*(self: Service, chatId: string, threadId: string,
      limit = MESSAGES_PER_PAGE): bool =
    if chatId.len == 0 or threadId.len == 0:
      error "empty chat id or thread id", procName="asyncLoadMoreMessagesForThread"
      return false

    if self.getThreadById(chatId, threadId).deleted:
      return false
    let msgCursor = self.initOrGetThreadMessageCursor(chatId, threadId)
    if msgCursor.isPending():
      return true

    if msgCursor.isMostRecent():
      return false

    let msgCursorValue = msgCursor.getValue()
    msgCursor.setPending()

    let arg = AsyncFetchChatMessagesTaskArg(
      tptr: asyncFetchChatMessagesTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadMoreMessagesForThread",
      chatId: chatId,
      threadId: threadId,
      parentMessageId: threadId,
      msgCursor: msgCursorValue,
      historyGeneration: self.historyGeneration,
      limit: if(limit <= MESSAGES_PER_PAGE_MAX): limit else: MESSAGES_PER_PAGE_MAX,
    )

    self.threadpool.startLocalRead(arg)
    return true

  proc asyncEditThread*(self: Service, chatId, threadId, name, requestId: string) =
    if chatId.len == 0 or threadId.len == 0 or requestId.len == 0:
      error "invalid thread edit identifiers", chatId, threadId, requestId
      self.events.emit(SIGNAL_THREAD_EDIT_FINISHED,
        ThreadEditFinishedArgs(chatId: chatId, threadId: threadId, requestId: requestId,
          error: "edit-thread: invalid request"))
      return
    self.threadpool.start(AsyncEditThreadTaskArg(
      tptr: asyncEditThreadTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncEditThread",
      chatId: chatId,
      threadId: threadId,
      name: name,
      requestId: requestId,
    ))

  proc asyncSetThreadFollowed*(self: Service, chatId, threadId: string, followed: bool) =
    if chatId.len == 0 or threadId.len == 0:
      error "invalid thread follow identifiers", chatId, threadId
      self.events.emit(SIGNAL_THREAD_FOLLOW_FINISHED,
        ThreadFollowFinishedArgs(chatId: chatId, threadId: threadId, followed: followed,
          error: "follow-thread: invalid request"))
      return
    self.threadpool.start(AsyncSetThreadFollowedTaskArg(
      tptr: asyncSetThreadFollowedTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncSetThreadFollowed",
      chatId: chatId,
      threadId: threadId,
      followed: followed,
    ))

  proc asyncDeleteThread*(self: Service, chatId, threadId, requestId: string) =
    if chatId.len == 0 or threadId.len == 0 or requestId.len == 0:
      error "invalid thread deletion identifiers", chatId, threadId, requestId
      self.events.emit(SIGNAL_THREAD_DELETE_FINISHED,
        ThreadDeleteFinishedArgs(chatId: chatId, threadId: threadId, requestId: requestId,
          error: "delete-thread: invalid request"))
      return
    self.threadpool.start(AsyncDeleteThreadTaskArg(
      tptr: asyncDeleteThreadTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncDeleteThread",
      chatId: chatId,
      threadId: threadId,
      requestId: requestId,
    ))

  proc asyncCreateThread*(self: Service, chatId: string, parentMessageId: string) =
    if chatId.len == 0 or parentMessageId.len == 0:
      error "empty chat id or parent message id", procName="asyncCreateThread"
      return

    let arg = AsyncCreateThreadTaskArg(
      tptr: asyncCreateThreadTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncCreateThread",
      chatId: chatId,
      parentMessageId: parentMessageId,
    )

    self.threadpool.start(arg)

  proc onAsyncLoadReactionsForMessage*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "load reactions for message response is not a json object")

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var chatId: string
      discard responseObj.getProp("chatId", chatId)

      var messageId: string
      discard responseObj.getProp("messageId", messageId)

     # handling reactions
      var reactions: seq[ReactionDto]
      var reactionsArr: JsonNode
      if responseObj.getProp("reactions", reactionsArr):
        reactions = map(
          reactionsArr.getElems(),
          proc(x: JsonNode): ReactionDto =
            result = x.toReactionDto()
        )

      let data = ReactionsLoadedArgs(chatId: chatId, messageId: messageId, reactions: reactions)

      self.events.emit(SIGNAL_REACTIONS_FOR_MESSAGE_LOADED, data)
    except Exception as e:
      error "Error load reactions for message async", msg = e.msg

  proc asyncLoadReactionsForMessage*(self: Service, chatId: string, messageId: string) =
    if chatId.len == 0 or messageId.len == 0:
      error "empty chat id or message id", procName="asyncLoadReactionsForMessage"
      return

    let arg = AsyncFetchReactionsForMessageTaskArg(
      tptr: asyncFetchReactionsForMessageTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadReactionsForMessage",
      chatId: chatId,
      messageId: messageId
    )

    self.threadpool.startLocalRead(arg)

  proc asyncLoadPinnedMessagesForChat*(self: Service, chatId: string) =
    if (chatId.len == 0):
      error "empty chat id", procName="asyncLoadPinnedMessagesForChat"
      return

    let pinnedMsgCursor = self.initOrGetPinnedMessageCursor(chatId)
    if not pinnedMsgCursor.isFetchable():
      return

    let pinnedMsgCursorValue = pinnedMsgCursor.getValue()
    pinnedMsgCursor.setPending()

    let arg = AsyncFetchChatMessagesTaskArg(
      tptr: asyncFetchPinnedChatMessagesTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadPinnedMessagesForChat",
      chatId: chatId,
      msgCursor: pinnedMsgCursorValue,
      historyGeneration: self.historyGeneration,
      limit: MESSAGES_PER_PAGE_MAX
    )

    self.threadpool.startLocalRead(arg)

  proc asyncLoadInitialMessagesForChat*(self: Service, chatId: string) =
    if self.isChatCursorInitialized(chatId):
      let data = MessagesLoadedArgs(chatId: chatId,
        threadId: "",
        messages: @[],
        reactions: @[])

      self.events.emit(SIGNAL_MESSAGES_LOADED, data)
      return

    discard self.asyncLoadMoreMessagesForChat(chatId)

  proc asyncLoadCommunityMemberAllMessages*(self: Service, communityId: string, memberPublicKey: string) =
    let arg = AsyncLoadCommunityMemberAllMessagesTaskArg(
      communityId: communityId,
      memberPubKey: memberPublicKey,
      tptr: asyncLoadCommunityMemberAllMessagesTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncLoadCommunityMemberAllMessages"
    )

    self.threadpool.start(arg)

  proc handleMessagesUpdate(self: Service, chats: var seq[ChatDto], messages: var seq[MessageDto]) =
    # We included `chats` in this condition cause that's the form how `status-go` sends updates.
    # The first element from the `receivedData.chats` array contains details about the chat a messages received in
    # `receivedData.messages` refer to.
    if(chats.len == 0):
      error "error: received `chats` array for handling messages update is empty"
      return

    if (not chats[0].active):
      return

    self.checkPaymentRequestsInMessages(messages)

    for i in 0 ..< chats.len:
      let chatId = chats[i].id

      if(chats[i].chatType == ChatType.Unknown):
        error "error: new message with an unknown chat type received", chatId=chatId
        continue

      if self.chatService.getChatById(chats[i].id, showWarning = false).id == "":
        # Chat is not present in the chat cache. We need to add it first
        self.chatService.updateOrAddChat(chats[i])
        self.events.emit(SIGNAL_CHAT_UPDATE, ChatUpdateArgs(chats: chats))

      var chatMessages: seq[MessageDto]
      var threadMessagesByThread = initTable[string, seq[MessageDto]]()
      for msg in messages:
        if(msg.localChatId != chatId):
          continue

        # Ignore messages older than current chat cursor
        if self.isChatCursorInitialized(chatId):
          let currentChatCursor = self.initOrGetMessageCursor(chatId)
          let msgCursorValue = initCursorValue(msg.id, msg.clock)
          if(not currentChatCursor.isLessThan(msgCursorValue)):
            currentChatCursor.makeObsolete()
            continue

        if msg.editedAt > 0:
          let data = MessageEditedArgs(chatId: msg.localChatId, message: msg)
          self.events.emit(SIGNAL_MESSAGE_EDITED, data)
        elif msg.threadId.len > 0:
          if not threadMessagesByThread.hasKey(msg.threadId):
            threadMessagesByThread[msg.threadId] = @[]
          threadMessagesByThread[msg.threadId].add(msg)
        else:
          chatMessages.add(msg)

      let data = MessagesArgs(
        sectionId: if chats[i].communityId.len != 0: chats[i].communityId else: singletonInstance.userProfile.getPubKey(),
        chatId: chatId,
        threadId: "",
        chatType: chats[i].chatType,
        lastMessageTimestamp: chats[i].timestamp.int,
        unviewedMessagesCount: chats[i].unviewedMessagesCount,
        unviewedMentionsCount: chats[i].unviewedMentionsCount,
        messages: chatMessages
      )
      self.events.emit(SIGNAL_NEW_MESSAGE_RECEIVED, data)

      for threadId, threadMessages in threadMessagesByThread:
        let threadData = MessagesArgs(
          sectionId: if chats[i].communityId.len != 0: chats[i].communityId else: singletonInstance.userProfile.getPubKey(),
          chatId: chatId,
          threadId: threadId,
          chatType: chats[i].chatType,
          lastMessageTimestamp: chats[i].timestamp.int,
          unviewedMessagesCount: chats[i].unviewedMessagesCount,
          unviewedMentionsCount: chats[i].unviewedMentionsCount,
          messages: threadMessages
        )
        self.events.emit(SIGNAL_NEW_MESSAGE_RECEIVED, threadData)

  proc getNumOfPinnedMessages*(self: Service, chatId: string): int =
    if(self.numOfPinnedMessagesPerChat.hasKey(chatId)):
      return self.numOfPinnedMessagesPerChat[chatId]
    return 0

  proc handlePinnedMessagesUpdate(self: Service, pinnedMessages: var seq[PinnedMessageUpdateDto]) =
    for pm in pinnedMessages:
      var chatId: string = ""
      if (self.numOfPinnedMessagesPerChat.contains(pm.localChatId)):
        # In 1-1 chats, the message's chatId is the localChatId
        chatId = pm.localChatId
      elif (self.numOfPinnedMessagesPerChat.contains(pm.chatId)):
        chatId = pm.chatId

      let data = MessagePinUnpinArgs(chatId: chatId, messageId: pm.messageId, actionInitiatedBy: pm.pinnedBy)
      if(pm.pinned):
        if (chatId != "" and pm.pinnedBy != singletonInstance.userProfile.getPubKey()):
          self.numOfPinnedMessagesPerChat[chatId] = self.getNumOfPinnedMessages(chatId) + 1
        self.events.emit(SIGNAL_MESSAGE_PINNED, data)
      else:
        if (chatId != "" and pm.pinnedBy != singletonInstance.userProfile.getPubKey()):
          self.numOfPinnedMessagesPerChat[chatId] = self.getNumOfPinnedMessages(chatId) - 1
        self.events.emit(SIGNAL_MESSAGE_UNPINNED, data)

  proc handleRemovedMessagesUpdate(self: Service, removedMessages: seq[RemovedMessageDto]) =
    for rm in removedMessages:
      let data = MessageRemovedArgs(chatId: rm.chatId, messageId: rm.messageId, deletedBy: rm.deletedBy)
      self.events.emit(SIGNAL_MESSAGE_REMOVED, data)

  proc handleDeletedMessagesUpdate(self: Service, deletedMessages: Table[string, seq[string]], communityId: string) =
      let data = MessagesDeletedArgs(deletedMessages: deletedMessages, communityId: communityId)
      self.events.emit(SIGNAL_MESSAGES_DELETED, data)

  proc handleEmojiReactionsUpdate(self: Service, emojiReactions: seq[ReactionDto]) =
    for r in emojiReactions:
      let data = MessageAddRemoveReactionArgs(chatId: r.localChatId, messageId: r.messageId,
      reactionId: r.id, reactionFrom: r.`from`, emoji: r.emoji)
      self.events.emit(SIGNAL_MESSAGE_REACTION_FROM_OTHERS, data)

  proc handleMessagesReload(self: Service, communityId: string) =
    var keys = newSeq[string]()
    for k in self.msgCursor.keys:
      if k.startsWith(communityId):
        keys.add(k)
    for k in keys:
      self.msgCursor.del(k)

    keys = @[]
    for k in self.threadMsgCursor.keys:
      if k.startsWith(communityId):
        keys.add(k)
    for k in keys:
      self.threadMsgCursor.del(k)

    keys = @[]
    for k in self.pinnedMsgCursor.keys:
      if k.startsWith(communityId):
        keys.add(k)
    for k in keys:
      self.pinnedMsgCursor.del(k)

    keys = @[]
    for k in self.chatThreadsByParentIdByChat.keys:
      if k.startsWith(communityId):
        keys.add(k)
    for k in keys:
      self.clearChatThreadsCacheForChat(k)

    self.events.emit(SIGNAL_RELOAD_MESSAGES, ReloadMessagesArgs(communityId: communityId))

  proc allMessagesMarkedRead(self: Service, chatId: string, threadId: string,
      threadsJson: JsonNode, activityCenterNotifications: JsonNode) =
    var threads: seq[ThreadDto]
    if threadsJson != nil and threadsJson.kind == JArray:
      for jsonThread in threadsJson:
        threads.add(jsonThread.toThreadDto)
    if threads.len > 0:
      self.handleThreadsUpdate(threads)

    let data = MessagesMarkedAsReadArgs(chatId: chatId, threadId: threadId, allMessagesMarked: true)
    self.events.emit(SIGNAL_MESSAGES_MARKED_AS_READ, data)
    checkAndEmitACNotificationsFromResponse(self.events, activityCenterNotifications)

  proc armInlineMessageRetry(self: Service)

  proc onInlineMessageRetry(self: Service) =
    let now = getMonoTime()
    var expired: seq[string]
    var chats: HashSet[string]
    for key, cached in self.inlineMessageThreads:
      if cached.retryAt.isSome and cached.retryAt.get <= now:
        expired.add(key)
        chats.incl(cached.chatId)
    for key in expired:
      self.inlineMessageThreads.del(key)
    self.armInlineMessageRetry()
    for chatId in chats:
      self.events.emit(SIGNAL_INLINE_MESSAGE_DATA_CHANGED, ChatArgs(chatId: chatId))

  proc armInlineMessageRetry(self: Service) =
    var nextRetry = none(MonoTime)
    for cached in self.inlineMessageThreads.values:
      if cached.retryAt.isSome and (nextRetry.isNone or cached.retryAt.get < nextRetry.get):
        nextRetry = cached.retryAt
    if nextRetry.isNone:
      if not self.inlineMessageRetryTimer.h.isNil:
        self.inlineMessageRetryTimer.stop()
      return
    if self.inlineMessageRetryTimer.h.isNil:
      self.inlineMessageRetryTimer = QTimer.create()
      self.inlineMessageRetryTimer.setSingleShot(true)
      new(self.inlineMessageRetryTarget)
      let target = self.inlineMessageRetryTarget
      target[] = self
      self.inlineMessageRetryTimer.onTimeout(proc() {.closure, raises: [].} =
        let service = target[]
        if service.isNil:
          return
        try:
          service.onInlineMessageRetry()
        except Exception as e:
          error "inline message retry failed", msg = e.msg)
    let delayMs = max(1'i64, (nextRetry.get - getMonoTime()).inMilliseconds + 1)
    self.inlineMessageRetryTimer.start(delayMs.cint)

  proc cacheInlineMessage(self: Service, key, chatId, threadId: string, retryAt: Option[MonoTime] = none(MonoTime),
      unavailable = false, localChatId = "") =
    var retryChanged = retryAt.isSome or self.inlineMessageThreads.getOrDefault(key).retryAt.isSome
    self.inlineMessageThreads.del(key)
    if self.inlineMessageThreads.len >= InlineLinkCacheLimit:
      var oldest: string
      for candidate in self.inlineMessageThreads.keys:
        oldest = candidate
        break
      retryChanged = retryChanged or self.inlineMessageThreads[oldest].retryAt.isSome
      self.inlineMessageThreads.del(oldest)
    self.inlineMessageThreads[key] = (chatId, threadId, localChatId, retryAt, unavailable)
    if retryChanged: self.armInlineMessageRetry()

  proc updateInlineMessageThreads(self: Service, chatId: string, messages: seq[MessageDto]) =
    if self.inlineMessageThreads.len == 0 and self.inlineMessageRequests.len == 0:
      return
    var linkChatIds = @[chatId]
    if not self.chatService.isNil and
        self.chatService.getChatById(chatId, showWarning = false).chatType == ChatType.OneToOne:
      let ownChatId = singletonInstance.userProfile.getPubKey()
      if ownChatId.len > 0 and chatId != ownChatId:
        linkChatIds.add(ownChatId)
    for linkChatId in linkChatIds:
      var changed = false
      for message in messages:
        let key = linkChatId & ":" & message.id
        let cached = self.inlineMessageThreads.getOrDefault(key)
        let unavailable = message.deleted or message.deletedForMe
        var pending: seq[UUID]
        for requestId, request in self.inlineMessageRequests:
          if request.key == key:
            pending.add(requestId)
        for requestId in pending:
          self.inlineMessageRequests[requestId].superseded = true
        if (self.inlineMessageThreads.hasKey(key) or pending.len > 0) and
            (cached.localChatId != chatId or cached.retryAt.isSome or cached.threadId != message.threadId or
              cached.unavailable != unavailable):
          self.cacheInlineMessage(key, linkChatId, message.threadId, unavailable = unavailable, localChatId = chatId)
          changed = true
      if changed:
        self.events.emit(SIGNAL_INLINE_MESSAGE_DATA_CHANGED, ChatArgs(chatId: linkChatId))

  proc isLocalDirectMessageChat*(self: Service, chatId: string): bool =
    let chat = self.chatService.getChatById(chatId, showWarning = false)
    return chat.id.len > 0 and chat.active and chat.chatType == ChatType.OneToOne

  proc inlineMessageLocalChatId*(self: Service, chatId, messageId: string): string =
    return self.inlineMessageThreads.getOrDefault(chatId & ":" & messageId).localChatId

  proc inlineMessageUnavailable*(self: Service, chatId, messageId: string): bool =
    # An unset cache entry is still pending, not unavailable.
    let cached = self.inlineMessageThreads.getOrDefault(chatId & ":" & messageId)
    return cached.unavailable or cached.retryAt.isSome

  proc inlineThreadUnavailable*(self: Service, chatId, threadId: string): bool =
    let thread = self.getThreadById(chatId, threadId)
    return thread.deleted or
      ((chatId in self.chatThreadSummariesLoadedChats or self.inlineMessageUnavailable(chatId, "")) and
        thread.threadId.len == 0)

  proc init*(self: Service) =
    self.events.on(SIGNAL_MESSAGES_LOADED) do(e: Args):
      let args = MessagesLoadedArgs(e)
      self.updateInlineMessageThreads(args.chatId, args.messages)
    self.events.on(SIGNAL_NEW_MESSAGE_RECEIVED) do(e: Args):
      let args = MessagesArgs(e)
      self.updateInlineMessageThreads(args.chatId, args.messages)
    self.events.on(SIGNAL_MESSAGE_EDITED) do(e: Args):
      let args = MessageEditedArgs(e)
      self.updateInlineMessageThreads(args.chatId, @[args.message])

    self.events.on(SIGNAL_MESSAGE_REMOVED) do(e: Args):
      let args = MessageRemovedArgs(e)
      self.updateInlineMessageThreads(args.chatId, @[MessageDto(id: args.messageId, deleted: true)])
    self.events.on(SIGNAL_MESSAGES_DELETED) do(e: Args):
      let args = MessagesDeletedArgs(e)
      for chatId, messageIds in args.deletedMessages:
        self.updateInlineMessageThreads(chatId, messageIds.mapIt(MessageDto(id: it, deleted: true)))

    self.events.on(chat_service.SIGNAL_CHAT_THREADS_UPDATED) do(e: Args):
      let args = chat_service.ChatThreadsUpdatedArgs(e)
      self.handleThreadsUpdate(args.threads)

    self.events.on(SignalType.MessageDelivered.event) do(e: Args):
      let receivedData = MessageDeliveredSignal(e)
      let data = MessageDeliveredArgs(chatId: receivedData.chatId, messageId: receivedData.messageId)
      self.events.emit(SIGNAL_MESSAGE_DELIVERED, data)

    self.events.on(SignalType.NotificationConversationRead.event) do(e: Args):
      let receivedData = NotificationConversationReadSignal(e)
      if receivedData.chatId.len == 0:
        error "notification conversation read signal without chat id"
        return
      let res = receivedData.response{"result"}
      self.allMessagesMarkedRead(receivedData.chatId, receivedData.threadId, res{"threads"},
        res{"activityCenterNotifications"})

    self.events.on(SignalType.EnvelopeSent.event) do(e: Args):
      let receivedData = EnvelopeSentSignal(e)
      let data = EnvelopeSentArgs(messagesIds: receivedData.messageIds)
      self.events.emit(SIGNAL_ENVELOPE_SENT, data)

    self.events.on(SignalType.EnvelopeExpired.event) do(e: Args):
      let receivedData = EnvelopeExpiredSignal(e)
      let data = EnvelopeExpiredArgs(messagesIds: receivedData.messageIds)
      self.events.emit(SIGNAL_ENVELOPE_EXPIRED, data)

    self.events.on(SIGNAL_APPEND_CHAT_MESSAGES) do(e: Args):
      let args = AppendChatMessagesArgs(e)

      if args.messages != nil and args.messages.kind != JNull:
        var messages: seq[MessageDto]
        messages = map(args.messages.getElems(), proc(x: JsonNode): MessageDto = x.toMessageDto())

        self.checkPaymentRequestsInMessages(messages)

        self.events.emit(SIGNAL_MESSAGES_LOADED, MessagesLoadedArgs(
          chatId: args.chatId,
          threadId: "",
          messages: messages,
          reactions: @[],
        ))

    self.events.on(SignalType.Message.event) do(e: Args):
      var receivedData = MessageSignal(e)

      # Handling thread updates
      if (receivedData.threads.len > 0):
        self.handleThreadsUpdate(receivedData.threads)
      # Handling messages updates
      if (receivedData.messages.len > 0 and receivedData.chats.len > 0):
        self.handleMessagesUpdate(receivedData.chats, receivedData.messages)
      # Handling pinned messages updates
      if (receivedData.pinnedMessages.len > 0):
        self.handlePinnedMessagesUpdate(receivedData.pinnedMessages)
      # Handling removed messages updates
      if (receivedData.removedMessages.len > 0):
        self.handleRemovedMessagesUpdate(receivedData.removedMessages)
      # Handling deleted messages updates
      if (receivedData.deletedMessages.len > 0):
        self.handleDeletedMessagesUpdate(receivedData.deletedMessages, "")
      # Handling emoji reactions updates
      if (receivedData.emojiReactions.len > 0):
        self.handleEmojiReactionsUpdate(receivedData.emojiReactions)

    self.events.on(SignalType.DownloadingHistoryArchivesFinished.event) do(e: Args):
      var receivedData = HistoryArchivesSignal(e)
      self.handleMessagesReload(receivedData.communityId)

    self.events.on(SignalType.DiscordCommunityImportFinished.event) do(e: Args):
      var receivedData = DiscordCommunityImportFinishedSignal(e)
      self.handleMessagesReload(receivedData.communityId)

    self.events.on(SignalType.DiscordChannelImportFinished.event) do(e: Args):
      var receivedData = DiscordChannelImportFinishedSignal(e)
      self.resetMessageCursor(receivedData.channelId)
      discard self.asyncLoadMoreMessagesForChat(receivedData.channelId)

    self.events.on(SIGNAL_CHAT_HISTORY_CLEARED) do(e: Args):
      self.clearChatThreadsCacheForChat(ChatArgs(e).chatId)

    self.events.on(SIGNAL_CHAT_LEFT) do(e: Args):
      var chatArg = ChatArgs(e)
      self.resetMessageCursor(chatArg.chatId)
      self.resetThreadMessageCursorsForChat(chatArg.chatId)
      self.clearChatThreadsCacheForChat(chatArg.chatId)

    self.events.on(SignalType.LocalMessageBackupDone.event) do(e: Args):
      self.resetAllMessageCursors()

    self.events.on(devices_service.SIGNAL_DEVICE_RESYNC_COMPLETED) do(e: Args):
      self.invalidateResyncedHistory()

  proc getTransactionDetails*(self: Service, message: MessageDto): (string, string) =
    let chainIds = self.networkService.getCurrentNetworksChainIds()
    var token = self.tokenService.getTokenByChainAddress(chainIds[0], ZERO_ADDRESS)

    if message.transactionParameters.contract != "":
      for chainId in chainIds:
        let tokenFound = self.tokenService.getTokenByChainAddress(chainId, message.transactionParameters.contract)
        if tokenFound.isNil:
          continue

        token = tokenFound
        break

    if token.isNil:
      # Defensive: the native anchor above resolves synchronously (getTokenByChainAddress
      # synthesizes native tokens), so this should not happen; guard the deref anyway in
      # case neither the native nor a contract token is available (nil-first).
      return ("", message.transactionParameters.value)

    let tokenStr = $(Json.encode(token))
    var weiStr = service_conversion.wei2Eth(message.transactionParameters.value, token.decimals)
    weiStr.trimZeros()
    return (tokenStr, weiStr)

  proc onAsyncLoadPinnedMessagesForChat*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "load pinned messages response is not a json object")

      if responseObj{"historyGeneration"}.getInt() != self.historyGeneration:
        return

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var chatId: string
      discard responseObj.getProp("chatId", chatId)

      let pinnedMsgCursor = self.initOrGetPinnedMessageCursor(chatId)
      # handling pinned messages
      var pinnedMsgCursorValue: string
      if(responseObj.getProp("pinnedMessagesCursor", pinnedMsgCursorValue)):
        pinnedMsgCursor.setValue(pinnedMsgCursorValue)

      var pinnedMsgArr: JsonNode
      var pinnedMessages: seq[PinnedMessageDto]
      if(responseObj.getProp("pinnedMessages", pinnedMsgArr)):
        pinnedMessages = map(pinnedMsgArr.getElems(), proc(x: JsonNode): PinnedMessageDto = x.toPinnedMessageDto())

      # set initial number of pinned messages
      self.numOfPinnedMessagesPerChat[chatId] = pinnedMessages.len

     # handling reactions
      var reactions: seq[ReactionDto]
      var reactionsArr: JsonNode
      if responseObj.getProp("reactions", reactionsArr):
        reactions = map(
          reactionsArr.getElems(),
          proc(x: JsonNode): ReactionDto =
            result = x.toReactionDto()
        )

      self.checkPaymentRequestsInPinnedMessages(pinnedMessages)

      let data = PinnedMessagesLoadedArgs(chatId: chatId, pinnedMessages: pinnedMessages, reactions: reactions)

      self.events.emit(SIGNAL_PINNED_MESSAGES_LOADED, data)
    except Exception as e:
      error "Error load pinned messages for chat async", msg = e.msg
      # notify view, this is important
      self.events.emit(SIGNAL_PINNED_MESSAGES_LOADED, PinnedMessagesLoadedArgs())

  proc onAsyncLoadMoreMessagesForChat*(self: Service, response: string) {.slot.} =
    var chatId: string = ""
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "load more messages response is not a json object")

      if responseObj{"historyGeneration"}.getInt() != self.historyGeneration:
        return

      # before the error: a failed request is answered for its chat too
      discard responseObj.getProp("chatId", chatId)

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      let msgCursor = self.initOrGetMessageCursor(chatId)
      if msgCursor.getValue() == "":
        # this is the first time we load messages for this chat
        # we need to load pinned messages as well
        self.asyncLoadPinnedMessagesForChat(chatId)

      # handling messages
      var msgCursorValue: string
      if responseObj.getProp("messagesCursor", msgCursorValue):
        msgCursor.setValue(msgCursorValue)

      var messagesArr: JsonNode
      var messages: seq[MessageDto]
      if responseObj.getProp("messages", messagesArr):
        messages = map(messagesArr.getElems(), proc(x: JsonNode): MessageDto = x.toMessageDto())

      self.checkPaymentRequestsInMessages(messages)

      var threadsArr: JsonNode
      if responseObj.getProp("threads", threadsArr):
        let threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())
        self.handleThreadsUpdate(threads)

      # handling reactions
      var reactionsArr: JsonNode
      var reactions: seq[ReactionDto]
      if responseObj.getProp("reactions", reactionsArr):
        reactions = map(
          reactionsArr.getElems(),
          proc(x: JsonNode): ReactionDto =
            result = x.toReactionDto()
        )

      let data = MessagesLoadedArgs(
        chatId: chatId,
        threadId: "",
        messages: messages,
        reactions: reactions,
      )

      self.events.emit(SIGNAL_MESSAGES_LOADED, data)
    except Exception as e:
      error "Erorr load more messages for chat async", msg = e.msg
      # The request is over: the next one may retry the page, and the view,
      # waiting for an answer, gets an empty one.
      if self.msgCursor.hasKey(chatId):
        self.msgCursor[chatId].clearPending()
      self.events.emit(SIGNAL_MESSAGES_LOADED,
        MessagesLoadedArgs(chatId: chatId, threadId: "", messages: @[], reactions: @[]))

  proc onAsyncLoadChatThreadsForChats*(self: Service, response: string) {.slot.} =
    var chatIds: seq[string] = @[]
    var includeSummaries = false
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "load chat threads response is not a json object")

      var chatIdsArr: JsonNode
      if responseObj.getProp("chatIds", chatIdsArr):
        chatIds = map(chatIdsArr.getElems(), proc(x: JsonNode): string = x.getStr())

      includeSummaries = responseObj{"includeSummaries"}.getBool()
      # A batched response may contain both current and invalidated chats.
      chatIds = chatIds.filterIt(self.chatThreadsRevision.getOrDefault(it) ==
        responseObj{"chatRevisions", it}.getInt())
      # A lightweight request can finish after the richer summary snapshot.
      # Its older list must not replace that snapshot or invalidate its cache.
      if not includeSummaries:
        for chatId in chatIds:
          if chatId in self.chatThreadSummariesLoadedChats:
            self.chatThreadListsLoadingChats.excl(chatId)
            self.chatThreadListsPendingUpdates.del(chatId)
        chatIds = chatIds.filterIt(it notin self.chatThreadSummariesLoadedChats)
      if chatIds.len == 0:
        return
      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var threads: seq[ThreadDto]
      var threadsArr: JsonNode
      if responseObj.getProp("threads", threadsArr):
        threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())

      threads = threads.filterIt(it.chatId in chatIds)
      var threadsByChat = initTable[string, seq[ThreadDto]]()
      for thread in threads:
        if thread.chatId.len > 0:
          threadsByChat.mgetOrPut(thread.chatId, @[]).add(thread)

      # Updates received after the request began take precedence over its snapshot.
      for chatId in chatIds:
        var merged = initOrderedTable[string, ThreadDto]()
        for thread in threadsByChat.getOrDefault(chatId):
          merged[thread.parentMessageId] = thread
        let pending = if includeSummaries: self.chatThreadSummariesPendingUpdates.getOrDefault(chatId)
                      else: self.chatThreadListsPendingUpdates.getOrDefault(chatId)
        for parentId, thread in pending:
          merged[parentId] = mergeThreadSummary(merged.getOrDefault(parentId), thread)
        threadsByChat[chatId] = @[]
        for _, thread in merged:
          threadsByChat[chatId].add(thread)

      # Settle every requested chat, including those with no threads, so they leave the
      # loading set without waiting for a per-chat success event.
      threads = @[]
      for chatId in chatIds:
        let chatThreads = threadsByChat.getOrDefault(chatId, @[])
        threads.add(self.replaceChatThreadsCache(chatId, chatThreads))
        self.chatThreadListsLoadedChats.incl(chatId)
        if includeSummaries:
          self.chatThreadSummariesLoadingChats.excl(chatId)
          self.chatThreadSummariesPendingUpdates.del(chatId)
          self.chatThreadSummariesLoadedChats.incl(chatId)
          self.inlineMessageThreads.del(chatId & ":")
          self.armInlineMessageRetry()
        else:
          self.chatThreadListsLoadingChats.excl(chatId)
          self.chatThreadListsPendingUpdates.del(chatId)
          self.chatThreadSummariesLoadedChats.excl(chatId)
      self.events.emit(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED,
        ChatThreadsForChatsLoadedArgs(threads: threads, completedChatIds: chatIds,
          summariesLoaded: includeSummaries))
    except Exception as e:
      for chatId in chatIds:
        if includeSummaries:
          self.chatThreadSummariesLoadingChats.excl(chatId)
          self.chatThreadSummariesLoadedChats.excl(chatId)
          self.cacheInlineMessage(chatId & ":", chatId, "", some(getMonoTime() + InlineLookupRetryDelay))
          self.chatThreadSummariesPendingUpdates.del(chatId)
        else:
          self.chatThreadListsLoadingChats.excl(chatId)
          self.chatThreadListsPendingUpdates.del(chatId)
        self.events.emit(SIGNAL_CHAT_THREADS_LOADING_FAILED,
          ChatThreadsLoadingFailedArgs(chatId: chatId, summariesRequested: includeSummaries))
      error "error loading chat threads for chats", msg = e.msg

  proc onAsyncLoadMoreMessagesForThread*(self: Service, response: string) {.slot.} =
    var threadId: string = ""
    var chatId: string = ""
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "load thread messages response is not a json object")

      if responseObj{"historyGeneration"}.getInt() != self.historyGeneration:
        return

      discard responseObj.getProp("chatId", chatId)
      discard responseObj.getProp("threadId", threadId)

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      if self.getThreadById(chatId, threadId).deleted:
        return
      let msgCursor = self.initOrGetThreadMessageCursor(chatId, threadId)

      var msgCursorValue: string
      if responseObj.getProp("messagesCursor", msgCursorValue):
        msgCursor.setValue(msgCursorValue)

      var messagesArr: JsonNode
      var messages: seq[MessageDto]
      if responseObj.getProp("messages", messagesArr):
        messages = map(messagesArr.getElems(), proc(x: JsonNode): MessageDto = x.toMessageDto())

      self.checkPaymentRequestsInMessages(messages)

      var reactionsArr: JsonNode
      var reactions: seq[ReactionDto]
      if responseObj.getProp("reactions", reactionsArr):
        reactions = map(
          reactionsArr.getElems(),
          proc(x: JsonNode): ReactionDto =
            result = x.toReactionDto()
        )

      self.events.emit(SIGNAL_MESSAGES_LOADED,
        MessagesLoadedArgs(chatId: chatId, threadId: threadId, messages: messages, reactions: reactions))
    except Exception as e:
      error "error loading thread messages", msg = e.msg
      if chatId.len > 0 and threadId.len > 0:
        let key = self.getThreadMessageCursorKey(chatId, threadId)
        if self.threadMsgCursor.hasKey(key):
          # Clear the cursor for this thread so that we can try to load it again later
          self.threadMsgCursor.del(key)
        self.events.emit(SIGNAL_MESSAGES_LOADED,
          MessagesLoadedArgs(chatId: chatId, threadId: threadId, messages: @[], reactions: @[]))

  proc setThreadMuted*(self: Service, chatId, threadId: string, interval: int)

  proc onAsyncThreadMute*(self: Service, response: string) {.slot.} =
    var key: (string, string)
    try:
      let responseObj = response.parseJson
      key = (responseObj{"chatId"}.getStr(), responseObj{"threadId"}.getStr())
      let errorString = responseObj{"error"}.getStr()
      if errorString.len > 0:
        raise newException(ValueError, errorString)
      # Only revisioned backend events change state. A delayed RPC completion
      # must not replay an earlier preference over a newer mute or expiry.
    except CatchableError as e:
      error "error muting thread", msg = e.msg
    finally:
      self.threadMutePending.excl(key)
      if self.threadMuteQueued.hasKey(key):
        let interval = self.threadMuteQueued[key]
        self.threadMuteQueued.del(key)
        self.setThreadMuted(key[0], key[1], interval)

  proc setThreadMuted*(self: Service, chatId, threadId: string, interval: int) =
    if not THREADS_ENABLED or chatId.len == 0 or threadId.len == 0:
      return
    let key = (chatId, threadId)
    if key in self.threadMutePending:
      self.threadMuteQueued[key] = interval
      return
    self.threadMutePending.incl(key)
    self.threadpool.start(AsyncThreadMuteTaskArg(
      tptr: asyncThreadMuteTask, vptr: cast[uint](self.vptr),
      slot: "onAsyncThreadMute", chatId: chatId, threadId: threadId, interval: interval))

  proc onAsyncEditThread*(self: Service, response: string) {.slot.} =
    var args = ThreadEditFinishedArgs()
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(ValueError, "edit thread response is not a json object")
      if not self.chatService.isNil:
        self.chatService.handleSectionUnreadCountsResponse(responseObj)
      discard responseObj.getProp("chatId", args.chatId)
      discard responseObj.getProp("threadId", args.threadId)
      discard responseObj.getProp("requestId", args.requestId)
      args.error = responseObj{"error"}.getStr()
      if args.error.len == 0:
        let threadsArr = responseObj{"threads"}
        if threadsArr.isNil or threadsArr.kind != JArray:
          raise newException(ValueError, "edit thread response is missing thread metadata")
        let threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())
        if not threads.anyIt(it.chatId == args.chatId and it.threadId == args.threadId and
            it.parentMessageId.len > 0 and it.name.len > 0):
          raise newException(ValueError, "edit thread response is missing the edited thread")
        self.handleThreadsUpdate(threads)
    except CatchableError as e:
      args.error = e.msg
    if args.error.len > 0:
      error "error editing thread", chatId = args.chatId, threadId = args.threadId, msg = args.error
    self.events.emit(SIGNAL_THREAD_EDIT_FINISHED, args)

  proc onAsyncSetThreadFollowed*(self: Service, response: string) {.slot.} =
    var args = ThreadFollowFinishedArgs()
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(ValueError, "follow thread response is not a json object")
      if not self.chatService.isNil:
        self.chatService.handleSectionUnreadCountsResponse(responseObj)
      discard responseObj.getProp("chatId", args.chatId)
      discard responseObj.getProp("threadId", args.threadId)
      discard responseObj.getProp("followed", args.followed)
      args.error = responseObj{"error"}.getStr()
      if args.error.len == 0:
        let threadsArr = responseObj{"threads"}
        if threadsArr.isNil or threadsArr.kind != JArray:
          raise newException(ValueError, "follow thread response is missing thread metadata")
        let threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())
        if not threads.anyIt(it.chatId == args.chatId and it.threadId == args.threadId and
            it.parentMessageId.len > 0):
          raise newException(ValueError, "follow thread response is missing the thread")
        self.handleThreadsUpdate(threads)
    except CatchableError as e:
      args.error = e.msg
    if args.error.len > 0:
      error "error updating thread follow state", chatId = args.chatId, threadId = args.threadId,
        followed = args.followed, msg = args.error
    self.events.emit(SIGNAL_THREAD_FOLLOW_FINISHED, args)

  proc onAsyncDeleteThread*(self: Service, response: string) {.slot.} =
    var args = ThreadDeleteFinishedArgs()
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(ValueError, "delete thread response is not a json object")
      if not self.chatService.isNil:
        self.chatService.handleSectionUnreadCountsResponse(responseObj)
      discard responseObj.getProp("chatId", args.chatId)
      discard responseObj.getProp("threadId", args.threadId)
      discard responseObj.getProp("requestId", args.requestId)
      args.error = responseObj{"error"}.getStr()
      if args.error.len == 0:
        let threadsArr = responseObj{"threads"}
        if threadsArr.isNil or threadsArr.kind != JArray:
          raise newException(ValueError, "delete thread response is missing thread metadata")
        let threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())
        if not threads.anyIt(it.chatId == args.chatId and it.threadId == args.threadId and
            it.parentMessageId.len > 0 and it.deleted):
          raise newException(ValueError, "delete thread response is missing the deleted thread")
        let chats = responseObj{"chats"}
        if not self.chatService.isNil and not chats.isNil and chats.kind == JArray:
          self.chatService.parseChatsInMessengerResponse(chats.getElems().mapIt(chat_dto.toChatDto(it)))
        self.handleThreadsUpdate(threads)
    except CatchableError as e:
      args.error = e.msg
    if args.error.len > 0:
      error "error deleting thread", chatId = args.chatId, threadId = args.threadId, msg = args.error
    self.events.emit(SIGNAL_THREAD_DELETE_FINISHED, args)

  proc onAsyncCreateThread*(self: Service, response: string) {.slot.} =
    var chatId: string = ""
    var parentMessageId: string = ""
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "create thread response is not a json object")
      if not self.chatService.isNil:
        self.chatService.handleSectionUnreadCountsResponse(responseObj)

      discard responseObj.getProp("chatId", chatId)
      discard responseObj.getProp("parentMessageId", parentMessageId)

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)


      var threads: seq[ThreadDto]
      var threadsArr: JsonNode
      if responseObj.getProp("threads", threadsArr):
        threads = map(threadsArr.getElems(), proc(x: JsonNode): ThreadDto = x.toThreadDto())

      self.cacheThreads(chatId, threads)

      self.events.emit(SIGNAL_THREAD_CREATED,
        ThreadCreatedArgs(chatId: chatId, parentMessageId: parentMessageId, threads: threads))
    except Exception as e:
      error "error creating thread", msg = e.msg
      if chatId.len > 0:
        self.events.emit(SIGNAL_THREAD_CREATION_FAILED,
          ThreadCreatedArgs(chatId: chatId, parentMessageId: parentMessageId, threads: @[]))

  proc onAsyncLoadCommunityMemberAllMessages*(self: Service, response: string) {.slot.} =
    try:
      let rpcResponseObj = response.parseJson
      let errorString = rpcResponseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      if rpcResponseObj{"messages"}.kind == JNull:
        return
      if rpcResponseObj{"messages"}.kind != JArray:
        raise newException(RpcException, "invalid messages type in response")

      var communityId: string
      discard rpcResponseObj.getProp("communityId", communityId)

      var messages = map(rpcResponseObj{"messages"}.getElems(), proc(x: JsonNode): MessageDto = x.toMessageDto())
      if messages.len > 0:
        self.checkPaymentRequestsInMessages(messages)

      let data = CommunityMemberMessagesArgs(communityId: communityId, messages: messages)
      self.events.emit(SIGNAL_COMMUNITY_MEMBER_ALL_MESSAGES, data)

    except Exception as e:
      error "error: ", procName="onAsyncLoadCommunityMemberAllMessages", errName = e.name, errDesription = e.msg

  proc onAsyncAddReaction*(self: Service, response: string) {.slot.} =
    var chatId, messageId, emoji: string
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "add reaction response is not a json object")

      discard responseObj.getProp("chatId", chatId)
      discard responseObj.getProp("messageId", messageId)
      discard responseObj.getProp("emoji", emoji)

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var reactionsArr: JsonNode
      var reactions: seq[ReactionDto]
      if responseObj.getProp("emojiReactions", reactionsArr):
        reactions = map(reactionsArr.getElems(), proc(x: JsonNode): ReactionDto = x.toReactionDto())

      var reactionId: string
      if reactions.len > 0:
        reactionId = reactions[0].id

      let data = MessageAddRemoveReactionArgs(chatId: chatId, messageId: messageId,
        reactionId: reactionId, emoji: emoji)
      self.events.emit(SIGNAL_MESSAGE_REACTION_ADDED, data)

    except Exception as e:
      error "error: ", procName="onAsyncAddReaction", errName = e.name, errDesription = e.msg
      let data = MessageReactionActionFailedArgs(
        chatId: chatId,
        messageId: messageId,
        emoji: emoji,
        addAction: true,
        error: e.msg
      )
      self.events.emit(SIGNAL_MESSAGE_REACTION_ACTION_FAILED, data)

  proc addReactionAsync*(self: Service, chatId: string, messageId: string, emoji: string) =
    if chatId.len == 0 or messageId.len == 0 or emoji.len == 0:
      let err = "empty chat id, message id or emoji"
      error "error adding a reaction", err, procName="addReactionAsync"
      self.events.emit(
        SIGNAL_MESSAGE_REACTION_ACTION_FAILED,
        MessageReactionActionFailedArgs(chatId: chatId, messageId: messageId, emoji: emoji, addAction: true, error: err)
      )
      return

    let arg = AsyncAddReactionTaskArg(
      tptr: asyncAddReactionTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncAddReaction",
      chatId: chatId,
      messageId: messageId,
      emoji: emoji
    )

    self.threadpool.start(arg)

  proc onAsyncRemoveReaction*(self: Service, response: string) {.slot.} =
    var reactionId, chatId, messageId, emoji: string
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "remove reaction response is not a json object")

      discard responseObj.getProp("reactionId", reactionId)
      discard responseObj.getProp("chatId", chatId)
      discard responseObj.getProp("messageId", messageId)
      discard responseObj.getProp("emoji", emoji)

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      let data = MessageAddRemoveReactionArgs(chatId: chatId, messageId: messageId, emoji: emoji,
      reactionId: reactionId)
      self.events.emit(SIGNAL_MESSAGE_REACTION_REMOVED, data)

    except Exception as e:
      error "error: ", procName="onAsyncRemoveReaction", errName = e.name, errDesription = e.msg
      let data = MessageReactionActionFailedArgs(
        chatId: chatId,
        messageId: messageId,
        emoji: emoji,
        reactionId: reactionId,
        addAction: false,
        error: e.msg
      )
      self.events.emit(SIGNAL_MESSAGE_REACTION_ACTION_FAILED, data)

  proc removeReactionAsync*(self: Service, reactionId: string, chatId: string, messageId: string, emoji: string) =
    if reactionId.len == 0 or chatId.len == 0 or messageId.len == 0 or emoji.len == 0:
      let err = "empty reaction id, chat id, message id or emoji"
      error "error removing a reaction", err, procName="removeReactionAsync"
      self.events.emit(
        SIGNAL_MESSAGE_REACTION_ACTION_FAILED,
        MessageReactionActionFailedArgs(
          chatId: chatId,
          messageId: messageId,
          emoji: emoji,
          reactionId: reactionId,
          addAction: false,
          error: err
        )
      )
      return

    let arg = AsyncRemoveReactionTaskArg(
      tptr: asyncRemoveReactionTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncRemoveReaction",
      reactionId: reactionId,
      chatId: chatId,
      messageId: messageId,
      emoji: emoji
    )

    self.threadpool.start(arg)

  proc pinUnpinMessage*(self: Service, chatId: string, messageId: string, pin: bool) =
    try:
      let response = status_go.pinUnpinMessage(chatId, messageId, pin)

      let errorString = response.result{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var pinMessagesObj: JsonNode
      if response.result.getProp("pinMessages", pinMessagesObj):
        let pinnedMessagesArr = pinMessagesObj.getElems()
        if pinnedMessagesArr.len > 0: # an array is returned
          let pinMessageObj = pinnedMessagesArr[0]
          var doneBy: string
          discard pinMessageObj.getProp("from", doneBy)
          let data = MessagePinUnpinArgs(chatId: chatId, messageId: messageId, actionInitiatedBy: doneBy)
          var pinned = false
          if pinMessageObj.getProp("pinned", pinned):
            if pinned and pin:
              self.numOfPinnedMessagesPerChat[chatId] = self.getNumOfPinnedMessages(chatId) + 1
              self.events.emit(SIGNAL_MESSAGE_PINNED, data)
          else:
            if not pinned and not pin:
              self.numOfPinnedMessagesPerChat[chatId] = self.getNumOfPinnedMessages(chatId) - 1
              self.events.emit(SIGNAL_MESSAGE_UNPINNED, data)
          discard self.chatService.processMessengerResponse(response)

    except Exception as e:
      error "error: ", procName="pinUnpinMessage", errName = e.name, errDesription = e.msg

  proc asyncMarkMessageAsUnread*(self: Service, chatId: string, messageId: string) =
    if (chatId.len == 0):
      error "empty chat id", procName="asyncMarkMessageAsUnread"
      return

    let arg = AsyncMarkMessageAsUnreadTaskArg(
      tptr: asyncMarkMessageAsUnreadTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncMarkMessageAsUnread",
      messageId: messageId,
      chatId: chatId
    )
    self.threadpool.start(arg)

  proc getMessageByMessageId*(self: Service, messageId: string): GetMessageResult =
    try:
      result = GetMessageResult()
      let msgResponse = status_go.getMessageByMessageId(messageId)
      if not msgResponse.error.isNil:
        let error = Json.decode($msgResponse.error, RpcError)
        raise newException(RpcException, "Error resending chat message: " & error.message)

      result.message = msgResponse.result.toMessageDto()
      if result.message.id.len == 0:
        result.error = "message with id: " & messageId & " doesn't exist"
        return
    except Exception as e:
      result.error = e.msg
      error "error: ", procName="getMessageByMessageId", errName = e.name, errDesription = e.msg

  proc finishInlineMessageRead(self: Service, data: GetMessageResult) =
    if not self.inlineMessageRequests.hasKey(data.requestId):
      return
    let target = self.inlineMessageRequests[data.requestId]
    self.inlineMessageRequests.del(data.requestId)
    if not target.superseded:
      # A legacy DM link contains the peer key from the copier's perspective.
      let matchesChat = data.message.localChatId == target.chatId or
        (not self.chatService.isNil and target.chatId == singletonInstance.userProfile.getPubKey() and
          self.isLocalDirectMessageChat(data.message.localChatId))
      let valid = data.error.len == 0 and data.message.id == target.messageId and matchesChat
      if valid:
        self.cacheInlineMessage(target.key, target.chatId, data.message.threadId,
          unavailable = data.message.deleted or data.message.deletedForMe, localChatId = data.message.localChatId)
      else:
        self.cacheInlineMessage(target.key, target.chatId, "", some(getMonoTime() + InlineLookupRetryDelay))
    if not target.superseded or not self.inlineMessageThreads.hasKey(target.key):
      self.events.emit(SIGNAL_INLINE_MESSAGE_DATA_CHANGED, ChatArgs(chatId: target.chatId))
    # Copy before emitting: callbacks may register interest again.
    let waiting = toSeq(self.inlineMessageWaitingChats)
    self.inlineMessageWaitingChats.clear()
    for chatId in waiting:
      self.events.emit(SIGNAL_INLINE_MESSAGE_DATA_CHANGED, ChatArgs(chatId: chatId))

  proc onAsyncGetMessageById*(self: Service, response: string) {.slot.} =
    var requestId: UUID
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(RpcException, "getMessageById response is not an json object")
      requestId = parseUUID(responseObj["requestId"].getStr)
      var signalData = GetMessageResult(
        requestId: requestId,
        messageId: responseObj["messageId"].getStr,
        error: responseObj["error"].getStr,
      )
      if signalData.error == "":
        signalData.message = responseObj["message"].toMessageDto()
      if signalData.message.id.len == 0:
        signalData.error = "message doesn't exist"
      self.finishInlineMessageRead(signalData)
      self.events.emit(SIGNAL_GET_MESSAGE_FINISHED, signalData)
    except Exception as e:
      error "response processing failed", procName="asyncGetMessageByMessageId", errName = e.name, errDesription = e.msg
      let failed = GetMessageResult(requestId: requestId, error: e.msg)
      self.finishInlineMessageRead(failed)
      self.events.emit(SIGNAL_GET_MESSAGE_FINISHED, failed)

  proc asyncGetMessageById*(self: Service, messageId: string): UUID =
    let requestId = genUUID()
    let arg = AsyncGetMessageByMessageIdTaskArg(
      tptr: asyncGetMessageByMessageIdTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncGetMessageById",
      requestId: $requestId,
      messageId: messageId,
    )
    self.threadpool.startLocalRead(arg)
    return requestId

  proc inlineMessageThreadId*(self: Service, chatId, messageId: string): string =
    if chatId.len == 0 or messageId.len == 0:
      return ""
    let key = chatId & ":" & messageId
    let now = getMonoTime()
    if self.inlineMessageThreads.hasKey(key):
      let cached = self.inlineMessageThreads[key]
      if cached.retryAt.isNone:
        self.cacheInlineMessage(key, chatId, cached.threadId, unavailable = cached.unavailable, localChatId = cached.localChatId)
        return cached.threadId
      if now < cached.retryAt.get:
        return ""
    for request in self.inlineMessageRequests.values:
      if request.key == key:
        return ""
    if self.inlineMessageRequests.len >= InlineLookupPendingLimit:
      if self.inlineMessageWaitingChats.len < InlineLinkCacheLimit:
        self.inlineMessageWaitingChats.incl(chatId)
      return ""
    try:
      let requestId = self.asyncGetMessageById(messageId)
      self.inlineMessageRequests[requestId] = (key, chatId, messageId, false)
    except CatchableError:
      self.cacheInlineMessage(key, chatId, "", some(now + InlineLookupRetryDelay))

  proc onAsyncSearchMessages*(self: Service, response: string) {.slot.} =
    var chatId = ""
    var requestId = ""
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "search messages response is not an json object")

      discard responseObj.getProp("requestId", requestId)
      let rpcError = responseObj{"error"}
      if not rpcError.isNil and rpcError.kind != JNull:
        case rpcError.kind
        of JString:
          if rpcError.getStr().len > 0:
            raise newException(CatchableError, rpcError.getStr())
        of JObject:
          let message = rpcError{"message"}.getStr()
          raise newException(CatchableError, if message.len > 0: message else: "Search RPC failed")
        else:
          raise newException(CatchableError, "Search RPC failed")

      discard responseObj.getProp("chatId", chatId)

      var messagesObj: JsonNode
      if (not responseObj.getProp("messages", messagesObj)):
        raise newException(CatchableError, "search messages response doesn't contain messages property")

      var messagesArray: JsonNode
      if (not messagesObj.getProp("messages", messagesArray)):
        raise newException(CatchableError, "search messages response doesn't contain messages array")

      if (messagesArray.kind notin {JArray, JNull}):
        raise newException(CatchableError, "expected messages json array is neither of JArray nor JNull type")

      var messages = map(messagesArray.getElems(), proc(x: JsonNode): MessageDto = x.toMessageDto())
      messages = messages.filterIt(it.threadId.len == 0 or not self.getThreadById(it.localChatId, it.threadId).deleted)

      let data = SearchMessagesArgs(chatId: chatId, messages: messages, requestId: requestId)
      self.events.emit(SIGNAL_SEARCH_MESSAGES_LOADED, data)
    except Exception as e:
      error "error: ", procName="onAsyncSearchMessages", errDescription = e.msg
      self.events.emit(SIGNAL_SEARCH_MESSAGES_LOADED, SearchMessagesArgs(chatId: chatId, requestId: requestId, failed: true))

  proc asyncSearchMessages*(self: Service, chatId: string, searchTerm: string, caseSensitive: bool) =
    ## Asynchronous search for messages which contain the searchTerm and belong to the chat with chatId.
    if (chatId.len == 0):
      error "error: empty channel id set for fetching more messages", procName="asyncSearchMessages"
      return

    if (searchTerm.len == 0):
      error "the searched term cannot be empty", procName="asyncSearchMessages"
      return

    let arg = AsyncSearchMessagesInChatTaskArg(
      tptr: asyncSearchMessagesInChatTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncSearchMessages",
      chatId: chatId,
      searchTerm: searchTerm,
      caseSensitive: caseSensitive
    )
    self.threadpool.startLocalRead(arg)

  proc asyncSearchMessages*(self: Service, communityIds: seq[string], chatIds: seq[string], searchTerm: string,
    caseSensitive: bool, threadId: string = "", requestId: string = "") =
    ## Asynchronous search for messages which contain the searchTerm and belong to any chat/channel from chatIds array
    ## or any channel of community from communityIds array.

    if (communityIds.len == 0 and chatIds.len == 0):
      error "either community ids or chat ids or both must be set", procName="asyncSearchMessages"
      return

    if (searchTerm.len == 0):
      error "the searched term cannot be empty", procName="asyncSearchMessages"
      return

    if threadId.len > 0 and (chatIds.len != 1 or communityIds.len > 0):
      error "thread search requires exactly one parent chat", procName="asyncSearchMessages"
      return

    let arg = AsyncSearchMessagesInChatsAndCommunitiesTaskArg(
      tptr: asyncSearchMessagesInChatsAndCommunitiesTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncSearchMessages",
      communityIds: communityIds,
      chatIds: chatIds,
      threadId: threadId,
      searchTerm: searchTerm,
      requestId: requestId,
      caseSensitive: caseSensitive
    )
    self.threadpool.startLocalRead(arg)

  proc onMarkAllMessagesRead*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      if (responseObj.kind != JObject):
        raise newException(CatchableError, "mark all messages read response is not an json object")

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var chatId: string
      discard responseObj.getProp("chatId", chatId)

      var threadId: string
      discard responseObj.getProp("threadId", threadId)

      self.allMessagesMarkedRead(chatId, threadId, responseObj{"threads"},
        responseObj{"activityCenterNotifications"})
    except Exception as e:
      error "error: ", procName="onMarkAllMessagesRead", errDesription = e.msg

  proc markAllMessagesRead*(self: Service, chatId: string, threadId: string = "") =
    if (chatId.len == 0):
      error "empty chat id", procName="markAllMessagesRead"
      return

    let arg = AsyncMarkAllMessagesReadTaskArg(
      tptr: asyncMarkAllMessagesReadTask,
      vptr: cast[uint](self.vptr),
      slot: "onMarkAllMessagesRead",
      chatId: chatId,
      threadId: threadId
    )

    self.threadpool.start(arg)

  proc onAsyncMarkMessageAsUnread*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson

      if responseObj.kind != JObject:
        raise newException(RpcException, "markMessageAsUnread response is not a json object")

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var chatId, threadId, messageId: string
      var count, countWithMentions: int

      discard responseObj.getProp("chatId", chatId)
      discard responseObj.getProp("messageId", messageId)
      discard responseObj.getProp("messagesCount", count)
      discard responseObj.getProp("messagesWithMentionsCount", countWithMentions)

      let threads = responseObj{"threads"}
      if not threads.isNil and threads.kind == JArray and threads.len > 0:
        # status-go returns the updated thread only for a thread reply.
        let thread = threads[0].toThreadDto()
        threadId = thread.threadId
        self.handleThreadsUpdate(@[thread])
      else:
        self.chatService.updateUnreadMessage(chatId, count, countWithMentions)

      let data = MessageMarkMessageAsUnreadArgs(
        chatId: chatId,
        threadId: threadId,
        messageId: messageId,
        messagesCount: count,
        messagesWithMentionsCount: countWithMentions
      )

      self.events.emit(SIGNAL_MESSAGE_MARKED_AS_UNREAD, data)
      checkAndEmitACNotificationsFromResponse(self.events, responseObj{"activityCenterNotifications"})

    except Exception as e:
      error "error: ", procName="markMessageAsUnread", errName = e.name, errDesription = e.msg

  proc onMarkCertainMessagesRead*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var chatId: string
      discard responseObj.getProp("chatId", chatId)

      var messagesIdsArr: JsonNode
      var messagesIds: seq[string]
      if(responseObj.getProp("messagesIds", messagesIdsArr)):
        for id in messagesIdsArr:
          messagesIds.add(id.getStr)

      var count: int
      discard responseObj.getProp("count", count)

      if count < len(messagesIds):
        warn "warning: ", procName="onMarkCertainMessagesRead", errDescription="not all messages has been marked as read"

      var countWithMentions: int
      discard responseObj.getProp("countWithMentions", countWithMentions)

      let data = MessagesMarkedAsReadArgs(
        chatId: chatId,
        allMessagesMarked: false,
        messagesIds: messagesIds,
        messagesCount: count,
        messagesWithMentionsCount: countWithMentions)
      self.events.emit(SIGNAL_MESSAGES_MARKED_AS_READ, data)
      checkAndEmitACNotificationsFromResponse(self.events, responseObj{"activityCenterNotifications"})
    except Exception as e:
      error "error: ", procName="onMarkCertainMessagesRead", errDesription = e.msg

  proc markCertainMessagesRead*(self: Service, chatId: string, messagesIds: seq[string]) =
    if (chatId.len == 0):
      error "empty chat id", procName="markCertainMessagesRead"
      return

    let arg = AsyncMarkCertainMessagesReadTaskArg(
      tptr: asyncMarkCertainMessagesReadTask,
      vptr: cast[uint](self.vptr),
      slot: "onMarkCertainMessagesRead",
      chatId: chatId,
      messagesIds: messagesIds
    )

    self.threadpool.start(arg)

  proc getAsyncFirstUnseenMessageId*(self: Service, chatId: string) =
    let arg = AsyncGetFirstUnseenMessageIdForTaskArg(
      tptr: asyncGetFirstUnseenMessageIdForTaskArg,
      vptr: cast[uint](self.vptr),
      slot: "onGetFirstUnseenMessageIdFor",
      chatId: chatId,
    )

    self.threadpool.startLocalRead(arg)

  proc onGetFirstUnseenMessageIdFor*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson

      let errorString = responseObj{"error"}.getStr()
      if errorString != "":
        raise newException(CatchableError, errorString)

      var chatId: string
      discard responseObj.getProp("chatId", chatId)

      var messageId = ""
      discard responseObj.getProp("messageId", messageId)

      self.events.emit(SIGNAL_FIRST_UNSEEN_MESSAGE_LOADED, FirstUnseenMessageLoadedArgs(chatId: chatId, messageId: messageId))
    except Exception as e:
      error "error: ", procName="onGetFirstUnseenMessageIdFor", errName = e.name, errDesription = e.msg

  proc onAsyncGetTextURLsToUnfurl*(self: Service, responseString: string) {.slot.} =
    let response = responseString.parseJson()
    if response.kind != JObject:
      warn "expected response is not a json object", methodName = "onAsyncGetTextURLsToUnfurl"
      self.events.emit(SIGNAL_URLS_UNFURLING_PLAN_FAILED, UrlsUnfurlingFailedArgs(requestUuid: ""))
      return
    let errMessage = response{"error"}.getStr()
    if errMessage != "":
      error "asyncGetTextURLsToUnfurl failed", errMessage
      self.events.emit(SIGNAL_URLS_UNFURLING_PLAN_FAILED, UrlsUnfurlingFailedArgs(requestUuid: response{"requestUuid"}.getStr))
      return

    let args = UrlsUnfurlingPlanDataArgs(
      plan: toUrlUnfurlingPlan(response{"response"}),
      requestUuid: response{"requestUuid"}.getStr
    )
    self.events.emit(SIGNAL_URLS_UNFURLING_PLAN_READY, args)

  proc asyncGetTextURLsToUnfurl*(self: Service, text: string): string =
    let uuid = $genUUID()
    let arg = AsyncGetTextURLsToUnfurlTaskArg(
      tptr: asyncGetTextURLsToUnfurlTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncGetTextURLsToUnfurl",
      text: text,
      requestUuid: uuid,
    )
    self.threadpool.start(arg)
    return uuid

  proc onAsyncUnfurlUrlsFinished*(self: Service, response: string) {.slot.}=
    let responseObj = response.parseJson
    if responseObj.kind != JObject:
      warn "expected response is not a json object", methodName = "onAsyncUnfurlUrlsFinished"
      self.events.emit(SIGNAL_URLS_UNFURL_FAILED, UrlsUnfurlingFailedArgs(requestUuid: ""))
      return

    let errMessage = responseObj{"error"}.getStr
    if errMessage != "":
      error "asyncUnfurlUrls failed", errMessage
      self.events.emit(SIGNAL_URLS_UNFURL_FAILED, UrlsUnfurlingFailedArgs(requestUuid: responseObj{"requestUuid"}.getStr))
      return

    var requestedUrlsArr: JsonNode
    var requestedUrls: seq[string]
    if responseObj.getProp("requestedUrls", requestedUrlsArr):
      requestedUrls = map(requestedUrlsArr.getElems(), proc(x: JsonNode): string = x.getStr)

    let unfurlResponse = responseObj["response"]

    var linkPreviews: Table[string, LinkPreview]
    var linkPreviewsArr: JsonNode
    var statusLinkPreviewsArr: JsonNode

    if unfurlResponse.getProp("linkPreviews", linkPreviewsArr):
      for element in linkPreviewsArr.getElems():
        let linkPreview = element.toLinkPreview(true)
        linkPreviews[linkPreview.url] = linkPreview

    if unfurlResponse.getProp("statusLinkPreviews", statusLinkPreviewsArr):
      for element in statusLinkPreviewsArr.getElems():
        let linkPreview = element.toLinkPreview(false)
        linkPreviews[linkPreview.url] = linkPreview

    for url in requestedUrls:
      if not linkPreviews.hasKey(url):
        linkPreviews[url] = initLinkPreview(url)

    let args = LinkPreviewDataArgs(
      linkPreviews: linkPreviews,
      requestUuid: responseObj["requestUuid"].getStr
    )
    self.events.emit(SIGNAL_URLS_UNFURLED, args)

  proc asyncUnfurlUrls*(self: Service, urls: seq[string]): string =
    if len(urls) == 0:
      return ""
    let uuid = $genUUID()
    let arg = AsyncUnfurlUrlsTaskArg(
      tptr: asyncUnfurlUrlsTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncUnfurlUrlsFinished",
      urls: urls,
      requestUuid: uuid,
    )
    self.threadpool.start(arg)
    return uuid

# The name a mention shows in plain text, without the "@": named like the message's
# mention pills, the message's own mentionedNames included
proc mentionName(self: Service, mention: string, mentionedNames: Table[string, string]): string =
  if isSystemMention(mention):
    for (tag, systemMention) in SystemTagMapping:
      if systemMention == "@" & mention:
        return tag[1 .. ^1]
    return mention
  let publicKey =
    if isCompressedPubKey(mention): status_accounts.decompressPk(mention).result
    else: mention
  let contactService = self.contactService
  let me = MentionSelf(pubKey: singletonInstance.userProfile.getPubKey(),
    name: singletonInstance.userProfile.getName())
  return mentionDisplayName(contactService.cachedContact(publicKey), mentionedNames, publicKey,
    proc(pubKey: string): string = contactService.generateAlias(pubKey), me)

# The plain text of the message, for notifications.
# If the message is a sticker or an image with no text, it returns IMAGE_PLACEHOLDER_TEXT.
proc getMessagesParsedPlainText*(self: Service, message: MessageDto): string =
  if message.contentType == ContentType.BridgeMessage:
    return message.bridgeMessage.content
  if message.contentType == ContentType.Sticker or (message.contentType == ContentType.Image and len(message.text) == 0):
    return IMAGE_PLACEHOLDER_TEXT

  return plainText(message.parsedText,
    proc(mention: string): string = self.mentionName(mention, message.mentionedNames))

proc deleteMessage*(self: Service, messageId: string) =
  try:
    let response = status_go.deleteMessageAndSend(messageId)

    let chats = response.result{"chats"}
    if not self.chatService.isNil and not chats.isNil and chats.kind == JArray:
      self.chatService.parseChatsInMessengerResponse(chats.getElems().mapIt(chat_dto.toChatDto(it)))
    self.handleThreadsFromResponse(response.result)

    var removesMessagesObj: JsonNode
    if(not response.result.getProp("removedMessages", removesMessagesObj) or removesMessagesObj.kind != JArray):
      error "error: ", procName="removeMessage", errDesription = "no messages remove or it's not an array"
      return

    let removedMessagesArr = removesMessagesObj.getElems()
    if(removedMessagesArr.len == 0): # an array is returned
      error "error: ", procName="removeMessage", errDesription = "array has no message to remove"
      return

    let removedMessageObj = removedMessagesArr[0]
    var chat_Id, message_Id: string
    if not removedMessageObj.getProp("chatId", chat_Id) or not removedMessageObj.getProp("messageId", message_Id):
      error "error: ", procName="removeMessage", errDesription = "there is no set chat id or message id in response"
      return

    let data = MessageRemovedArgs(
      chatId: chat_Id,
      messageId: message_Id,
      deletedBy: singletonInstance.userProfile.getPubKey(),
    )
    self.events.emit(SIGNAL_MESSAGE_REMOVED, data)

  except Exception as e:
    error "error: ", procName="deleteMessage", errName = e.name, errDesription = e.msg

proc editMessage*(self: Service, messageId: string, msg: string) =
  try:
    let allKnownContacts = self.contactService.getContactsByGroup(ContactsGroup.AllKnownContacts)
    let processedMsg = message_common.replaceMentionsWithPubKeys(allKnownContacts, msg)

    let response = status_go.editMessage(messageId, processedMsg)

    self.handleThreadsFromResponse(response.result)

    var messagesArr: JsonNode
    var messages: seq[MessageDto]
    if(response.result.getProp("messages", messagesArr) and messagesArr.kind == JArray):
      messages = map(messagesArr.getElems(), proc(x: JsonNode): MessageDto = x.toMessageDto())

    if(messages.len == 0):
      error "error: ", procName="editMessage", errDesription = "messages array is empty"
      return

    if messages[0].editedAt <= 0:
      error "error: ", procName="editMessage", errDesription = "message is not edited"
      return

    let data = MessageEditedArgs(chatId: messages[0].chatId, message: messages[0])
    self.events.emit(SIGNAL_MESSAGE_EDITED, data)

  except Exception as e:
    error "error: ", procName="editMessage", errName = e.name, errDesription = e.msg

proc getWalletAccounts*(self: Service): seq[wallet_account_service.WalletAccountDto] =
  return self.walletAccountService.getWalletAccounts()

proc resendChatMessage*(self: Service, messageId: string): string =
  try:
    let response = status_go.resendChatMessage(messageId)

    if response.error != nil:
        let error = Json.decode($response.error, RpcError)
        raise newException(RpcException, "Error resending chat message: " & error.message)

    return
  except Exception as e:
    error "error: ", procName="resendChatMessage", errName = e.name, errDesription = e.msg
    return fmt"{e.name}: {e.msg}"

# TODO: would be nice to make it async but in this case we will need to show come spinner in the UI during deleting the message
proc deleteCommunityMemberMessages*(self: Service, communityId: string, memberPubKey: string, messageId: string, chatId: string) =
  try:
    let response = status_go.deleteCommunityMemberMessages(communityId, memberPubKey, messageId, chatId)
    if not self.chatService.isNil:
      self.chatService.handleSectionUnreadCountsResponse(response.result)

    let errorString = response.result{"error"}.getStr()
    if errorString != "":
      raise newException(CatchableError, errorString)

    var deletedMessages = initTable[string, seq[string]]()
    if response.result.contains("deletedMessages"):
      let deletedMessagesObj = response.result["deletedMessages"]
      for chatId, messageIdsArrayJson in deletedMessagesObj:
        if not deletedMessages.hasKey(chatId):
          deletedMessages[chatId] = @[]
        for messageId in messageIdsArrayJson:
          deletedMessages[chatId].add(messageId.getStr())

      self.handleDeletedMessagesUpdate(deletedMessages, communityId)

  except Exception as e:
    error "error: ", procName="deleteCommunityMemberMessages", errName = e.name, errDesription = e.msg

proc delete*(self: Service) =
  if not self.inlineMessageRetryTimer.h.isNil:
    # Invalidate any pending callback before releasing the timer.
    self.inlineMessageRetryTarget[] = nil
    self.inlineMessageRetryTarget = nil
    self.inlineMessageRetryTimer.stop()
    self.inlineMessageRetryTimer = default(QTimer)
  self.QObject.delete
