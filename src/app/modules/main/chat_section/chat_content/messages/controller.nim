import chronicles, uuids, times, tables, json
import io_interface
import app/global/app_signals

import ../../../../../../app/global/global_singleton
import ../../../../../../app_service/service/contacts/service as contact_service
import ../../../../../../app_service/service/community/service as community_service
import ../../../../../../app_service/service/chat/service as chat_service
import ../../../../../../app_service/service/message/service as message_service
import ../../../../../../app_service/service/message/dto/thread
import ../../../../../../app_service/service/mailservers/service as mailservers_service
import ../../../../../../app_service/service/wallet_account/service as wallet_account_service
import ../../../../../../app_service/service/shared_urls/service as shared_urls_service
import ../../../../../core/eventemitter
import ../../../../../core/signals/types as signal_types
import ../../../../../core/unique_event_emitter

logScope:
  topics = "messages-controller"

type
  Controller* = ref object of RootObj
    delegate: io_interface.AccessInterface
    events: UniqueUUIDEventEmitter
    sectionId: string
    chatId: string
    threadId: string
    belongsToCommunity: bool
    searchedMessageId: string
    loadingMessagesPerPageFactor: int
    contactService: contact_service.Service
    communityService: community_service.Service
    chatService: chat_service.Service
    messageService: message_service.Service
    mailserversService: mailservers_service.Service
    sharedUrlsService: shared_urls_service.Service

proc newController*(delegate: io_interface.AccessInterface, events: EventEmitter, sectionId: string, chatId: string,
    belongsToCommunity: bool, contactService: contact_service.Service, communityService: community_service.Service,
    chatService: chat_service.Service, messageService: message_service.Service,
    mailserversService: mailservers_service.Service, sharedUrlsService: shared_urls_service.Service,
    threadId: string = ""): Controller =
  result = Controller()
  result.delegate = delegate
  result.events = initUniqueUUIDEventEmitter(events)
  result.sectionId = sectionId
  result.chatId = chatId
  result.threadId = threadId
  result.loadingMessagesPerPageFactor = 1
  result.belongsToCommunity = belongsToCommunity
  result.contactService = contactService
  result.communityService = communityService
  result.chatService = chatService
  result.messageService = messageService
  result.mailserversService = mailserversService
  result.sharedUrlsService = sharedUrlsService

proc delete*(self: Controller) =
  self.events.disconnect()

proc init*(self: Controller) =
  for event in [SIGNAL_CHAT_THREADS_INVALIDATED, SIGNAL_INLINE_MESSAGE_DATA_CHANGED]:
    self.events.on(event) do(e: Args):
      self.delegate.inlineLinkDataChanged($(%* {"chats": [ChatArgs(e).chatId], "communities": []}))

  self.events.on(SIGNAL_CHAT_MEMBER_REMOVED) do(e: Args):
    self.delegate.inlineLinkDataChanged($(%* {"chats": [ChatMemberRemovedArgs(e).chatId], "communities": []}))

  self.events.on(SIGNAL_CHAT_MEMBERS_CHANGED) do(e: Args):
    self.delegate.inlineLinkDataChanged($(%* {"chats": [ChatMembersChangedArgs(e).chatId], "communities": []}))

  self.events.on(SIGNAL_CHAT_MEMBERS_ADDED) do(e: Args):
    self.delegate.inlineLinkDataChanged($(%* {"chats": [ChatMembersAddedArgs(e).chatId], "communities": []}))

  self.events.on(SignalType.MediaServerStarted.event) do(e: Args):
    let args = MediaServerStartedSignal(e)
    self.delegate.onMediaServerStarted(args.port)

  self.events.on(SIGNAL_MESSAGES_LOADED) do(e:Args):
    let args = MessagesLoadedArgs(e)
    if self.chatId != args.chatId:
      return
    if self.threadId != args.threadId:
      return

    self.delegate.newMessagesLoaded(args.messages, args.reactions)

  self.events.on(SIGNAL_MESSAGE_HISTORY_INVALIDATED) do(e: Args):
    self.delegate.reloadMessageHistory()

  self.events.on(SIGNAL_NEW_MESSAGE_RECEIVED) do(e: Args):
    var args = MessagesArgs(e)
    if self.chatId != args.chatId:
      return
    if self.threadId != args.threadId and args.threadId.len > 0:
      return
    self.delegate.messagesAdded(args.messages)

  self.events.on(SIGNAL_SENDING_SUCCESS) do(e:Args):
    let args = MessageSendingSuccess(e)
    if self.chatId != args.chat.id:
      return
    if args.message.threadId == self.threadId:
      self.delegate.onSendingMessageSuccess(args.message)
    elif args.message.threadId.len == 0 and args.message.albumId.len > 0:
      self.delegate.messagesAdded(@[args.message])

  self.events.on(SIGNAL_SENDING_STARTED) do(e: Args):
    let args = SendingStartedArgs(e)
    if self.chatId != args.chatId or self.threadId != args.threadId:
      return
    self.delegate.onSendingStarted(args.sendToken, args.text, args.replyTo, args.contentType,
      args.startNewThread, args.newThreadName)

  self.events.on(SIGNAL_SENDING_FINISHED) do(e: Args):
    let args = SendingFinishedArgs(e)
    if self.chatId != args.chatId or self.threadId != args.threadId:
      return
    self.delegate.onSendingFinished(args.sendToken)

  self.events.on(SIGNAL_SENDING_FAILED) do(e:Args):
    let args = MessageSendingFailure(e)
    if self.chatId != args.chatId or self.threadId != args.threadId:
      return
    self.delegate.onSendingMessageError(args.error)

  self.events.on(SIGNAL_ENVELOPE_SENT) do(e:Args):
    let args = EnvelopeSentArgs(e)
    self.delegate.onEnvelopeSent(args.messagesIds)

  self.events.on(SIGNAL_ENVELOPE_EXPIRED) do(e:Args):
    let args = EnvelopeExpiredArgs(e)
    self.delegate.onEnvelopeExpired(args.messagesIds)

  self.events.on(SIGNAL_MESSAGE_DELIVERED) do(e:Args):
    let args = MessageDeliveredArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onMessageDelivered(args.messageId)

  self.events.on(SIGNAL_MESSAGE_PINNED) do(e:Args):
    let args = MessagePinUnpinArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onPinMessage(args.messageId, args.actionInitiatedBy)

  self.events.on(SIGNAL_MESSAGE_UNPINNED) do(e:Args):
    let args = MessagePinUnpinArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onUnpinMessage(args.messageId)

  self.events.on(SIGNAL_MESSAGE_MARKED_AS_UNREAD) do(e:Args):
    let args = MessageMarkMessageAsUnreadArgs(e)
    if self.chatId != args.chatId:
      return
    if self.threadId == args.threadId:
      self.delegate.onMarkMessageAsUnread(args.messageId)
    elif args.threadId.len == 0 and args.messageId == self.threadId:
      # The thread ID is the root message ID, including after cache eviction.
      self.delegate.onThreadRootMarkedAsUnread(args.messageId)

  self.events.on(SIGNAL_MESSAGE_REACTION_ADDED) do(e:Args):
    let args = MessageAddRemoveReactionArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onReactionAdded(args.messageId, args.emoji, args.reactionId)

  self.events.on(SIGNAL_MESSAGE_REACTION_REMOVED) do(e:Args):
    let args = MessageAddRemoveReactionArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onReactionRemoved(args.messageId, args.emoji, args.reactionId)

  self.events.on(SIGNAL_MESSAGE_REACTION_ACTION_FAILED) do(e:Args):
    let args = MessageReactionActionFailedArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onReactionActionFailed(args.messageId, args.emoji, args.reactionId, args.addAction, args.error)

  self.events.on(SIGNAL_MESSAGE_REACTION_FROM_OTHERS) do(e:Args):
    let args = MessageAddRemoveReactionArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.toggleReactionFromOthers(args.messageId, args.emoji, args.reactionId, args.reactionFrom)

  self.events.on(SIGNAL_MESSAGES_MARKED_AS_READ) do(e: Args):
    let args = MessagesMarkedAsReadArgs(e)
    if self.chatId != args.chatId:
      return
    if self.threadId != args.threadId:
      return
    if args.allMessagesMarked:
      self.delegate.markAllMessagesRead()
    else:
      self.delegate.markMessagesAsRead(args.messagesIds)

  self.events.on(SIGNAL_CONTACT_NICKNAME_CHANGED) do(e: Args):
    var args = ContactArgs(e)
    self.delegate.updateContactDetails(args.contactId)

  self.events.on(SIGNAL_CONTACT_UNTRUSTWORTHY) do(e: Args):
    var args = TrustArgs(e)
    self.delegate.updateContactDetails(args.publicKey)

  self.events.on(SIGNAL_CONTACT_TRUSTED) do(e: Args):
    var args = TrustArgs(e)
    self.delegate.updateContactDetails(args.publicKey)

  self.events.on(SIGNAL_REMOVED_TRUST_STATUS) do(e: Args):
    var args = TrustArgs(e)
    self.delegate.updateContactDetails(args.publicKey)

  self.events.on(SIGNAL_CONTACT_UPDATED) do(e: Args):
    var args = ContactArgs(e)
    self.delegate.updateContactDetails(args.contactId)

  self.events.on(SIGNAL_CONTACT_ADDED) do(e: Args):
    var args = ContactArgs(e)
    self.delegate.updateContactDetails(args.contactId)

  self.events.on(SIGNAL_CONTACT_REMOVED) do(e: Args):
    var args = ContactRemovedArgs(e)
    self.delegate.updateContactDetails(args.contactId)

  self.events.on(SIGNAL_CONTACT_BLOCKED) do(e: Args):
    var args = ContactArgs(e)
    self.delegate.updateContactDetails(args.contactId)

  self.events.on(SIGNAL_LOGGEDIN_USER_NAME_CHANGED) do(e: Args):
    self.delegate.updateContactDetails(singletonInstance.userProfile.getPubKey())

  self.events.on(SIGNAL_LOGGEDIN_USER_IMAGE_CHANGED) do(e: Args):
    self.delegate.updateContactDetails(singletonInstance.userProfile.getPubKey())

  self.events.on(SIGNAL_MESSAGE_REMOVED) do(e: Args):
    let args = MessageRemovedArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onMessageRemoved(args.messageId, args.deletedBy)

  self.events.on(SIGNAL_MESSAGES_DELETED) do(e: Args):
    let args = MessagesDeletedArgs(e)
    if self.chatId in args.deletedMessages:
      self.delegate.onMessagesDeleted(args.deletedMessages[self.chatId])

  self.events.on(SIGNAL_MESSAGE_EDITED) do(e: Args):
    let args = MessageEditedArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onMessageEdited(args.message)

  self.events.on(SIGNAL_CHAT_HISTORY_CLEARED) do (e: Args):
    var args = ChatArgs(e)
    if self.chatId != args.chatId:
      return
    self.delegate.onHistoryCleared()

  self.events.on(SIGNAL_CHAT_MEMBER_UPDATED) do(e: Args):
    self.delegate.inlineLinkDataChanged($(%* {"chats": [ChatMemberUpdatedArgs(e).chatId], "communities": []}))
    let args = ChatMemberUpdatedArgs(e)
    if args.chatId != self.chatId:
      return
    self.delegate.onChatMemberUpdated(args.id, args.role, args.joined)

  self.events.on(SIGNAL_MAILSERVER_SYNCED) do(e: Args):
    let args = MailserverSyncedArgs(e)
    if args.chatId != self.chatId:
      return
    self.delegate.onMailserverSynced(args.syncedFrom)

  self.events.on(SIGNAL_COMMUNITIES_UPDATE) do(e: Args):
    let args = CommunitiesArgs(e)
    for community in args.communities:
      self.delegate.updateCommunityDetails(community)

  self.events.on(SIGNAL_FIRST_UNSEEN_MESSAGE_LOADED) do(e: Args):
    let args = FirstUnseenMessageLoadedArgs(e)
    if args.chatId != self.chatId:
      return
    self.delegate.onFirstUnseenMessageLoaded(args.messageId)

  self.events.on(SIGNAL_GET_MESSAGE_FINISHED) do(e: Args):
    let args = GetMessageResult(e)
    self.delegate.onGetMessageById(args.requestId, args.messageId, args.message, args.error)

  self.events.on(SIGNAL_THREAD_CREATED) do(e: Args):
    let args = ThreadCreatedArgs(e)
    if self.chatId != args.chatId or self.threadId.len > 0:
      return
    self.delegate.onThreadCreated(args.parentMessageId, args.threads)

  self.events.on(SIGNAL_THREAD_CREATION_FAILED) do(e: Args):
    let args = ThreadCreatedArgs(e)
    if self.chatId != args.chatId or self.threadId.len > 0:
      return
    self.delegate.onThreadCreationFailed()

  self.events.on(SIGNAL_CHAT_THREADS_FOR_CHATS_LOADED) do(e: Args):
    let args = ChatThreadsForChatsLoadedArgs(e)
    var chatIds: seq[string]
    for chatId in args.completedChatIds:
      if chatId notin chatIds: chatIds.add(chatId)
    for thread in args.threads:
      if thread.chatId notin chatIds: chatIds.add(thread.chatId)
    self.delegate.inlineLinkDataChanged($(%* {"chats": chatIds, "communities": []}))
    if self.threadId.len > 0:
      for thread in args.threads:
        if thread.chatId == self.chatId and thread.threadId == self.threadId:
          self.delegate.updateThreadDetails()
          break
      return
    var chatThreads: seq[ThreadDto] = @[]
    for thread in args.threads:
      if thread.chatId == self.chatId:
        chatThreads.add(thread)
    let listLoaded = args.summariesLoaded and self.chatId in args.completedChatIds
    if chatThreads.len > 0 or listLoaded:
      self.delegate.onChatThreadsLoaded(chatThreads, listLoaded)

  self.events.on(SIGNAL_CHAT_THREADS_LOADING_FAILED) do(e: Args):
    let args = ChatThreadsLoadingFailedArgs(e)
    if args.summariesRequested:
      self.delegate.inlineLinkDataChanged($(%* {"chats": [args.chatId], "communities": []}))
    if self.chatId != args.chatId:
      return
    self.delegate.onChatThreadsLoadingFailed(args.summariesRequested)

  self.events.on(SIGNAL_THREAD_DELETE_FINISHED) do(e: Args):
    let args = ThreadDeleteFinishedArgs(e)
    if self.chatId == args.chatId and (self.threadId == args.threadId or self.threadId.len == 0):
      self.delegate.onThreadDeleteFinished(args.requestId, args.error)

  self.events.on(SIGNAL_THREAD_EDIT_FINISHED) do(e: Args):
    let args = ThreadEditFinishedArgs(e)
    if self.chatId == args.chatId and self.threadId == args.threadId:
      self.delegate.onThreadEditFinished(args.requestId, args.error)

proc getMySectionId*(self: Controller): string =
  return self.sectionId

proc getMyChatId*(self: Controller): string =
  return self.chatId

proc getMyThreadId*(self: Controller): string =
  return self.threadId

proc setThreadId*(self: Controller, threadId: string) =
  self.threadId = threadId

proc createThread*(self: Controller, parentMessageId: string) =
  if parentMessageId.len == 0:
    return
  self.messageService.asyncCreateThread(self.chatId, parentMessageId)

proc hasThreadForParentMessage*(self: Controller, parentMessageId: string): bool =
  return self.messageService.chatHasThreadForParentMessage(self.chatId, parentMessageId)

proc pendingSends*(self: Controller): seq[SendingStartedArgs] =
  return self.chatService.pendingSendsForChat(self.chatId, self.threadId)

proc getThreadForParentMessage*(self: Controller, parentMessageId: string): ThreadDto =
  return self.messageService.getThreadForParentMessage(self.chatId, parentMessageId)

proc getThread*(self: Controller): lent ThreadDto =
  self.messageService.getThreadById(self.chatId, self.threadId)

proc setThreadMutedById*(self: Controller, threadId: string, interval: int) =
  self.messageService.setThreadMuted(self.chatId, threadId, interval)

proc getThreadById*(self: Controller, threadId: string): lent ThreadDto =
  self.messageService.getThreadById(self.chatId, threadId)

proc deleteThread*(self: Controller, threadId, requestId: string) =
  self.messageService.asyncDeleteThread(self.chatId, threadId, requestId)

proc setThreadFollowed*(self: Controller, threadId: string, followed: bool) =
  self.messageService.asyncSetThreadFollowed(self.chatId, threadId, followed)

proc editThread*(self: Controller, name, requestId: string) =
  self.messageService.asyncEditThread(self.chatId, self.threadId, name, requestId)

proc getChatDetails*(self: Controller): lent ChatDto =
  return self.chatService.getChatById(self.chatId)

proc getCommunityDetails*(self: Controller): lent CommunityDto =
  return self.communityService.getCommunityById(self.sectionId)

proc getCommunityById*(self: Controller, communityId: string): lent CommunityDto =
  return self.communityService.getCommunityById(communityId)

proc requestCommunityInfo*(self: Controller, communityId: string, useDatabase: bool,
    requiredTimeSinceLastRequest: Duration) =
  self.communityService.requestCommunityInfo(communityId, importing = false,
    useDatabase, requiredTimeSinceLastRequest)

proc getOneToOneChatNameAndImage*(self: Controller):
    tuple[name: string, image: string, largeImage: string] =
  return self.chatService.getOneToOneChatNameAndImage(self.chatId)

proc belongsToCommunity*(self: Controller): bool =
  return self.belongsToCommunity

proc restartHistory*(self: Controller) =
  if self.threadId.len == 0:
    self.messageService.restartChatHistory(self.chatId)

proc loadMoreMessages*(self: Controller): bool =
  let limit = self.loadingMessagesPerPageFactor * MESSAGES_PER_PAGE
  # TODO is it possible to just extend the existing messages API?
  if self.threadId.len > 0:
    return self.messageService.asyncLoadMoreMessagesForThread(self.chatId, self.threadId, limit)
  return self.messageService.asyncLoadMoreMessagesForChat(self.chatId, limit)

proc isHistoryExhausted*(self: Controller): bool =
  return self.messageService.isHistoryExhausted(self.chatId, self.threadId)

proc addReaction*(self: Controller, messageId: string, emoji: string) =
  self.messageService.addReactionAsync(self.chatId, messageId, emoji)

proc removeReaction*(self: Controller, messageId: string, emoji: string, reactionId: string) =
  self.messageService.removeReactionAsync(reactionId, self.chatId, messageId, emoji)

proc pinUnpinMessage*(self: Controller, messageId: string, pin: bool) =
  self.messageService.pinUnpinMessage(self.chatId, messageId, pin)

proc markMessageAsUnread*(self: Controller, messageId: string) =
  self.messageService.asyncMarkMessageAsUnread(self.chatId, messageId)

proc getContactById*(self: Controller, contactId: string): ContactsDto =
  return self.contactService.getContactById(contactId)

proc getContactDetails*(self: Controller, contactId: string): ContactDetails =
  return self.contactService.getContactDetails(contactId)

proc requestContactInfo*(self: Controller, contactId: string) =
  self.contactService.requestContactInfo(contactId)

proc getNumOfPinnedMessages*(self: Controller): int =
  return self.messageService.getNumOfPinnedMessages(self.chatId)

proc deleteMessage*(self: Controller, messageId: string) =
  self.messageService.deleteMessage(messageId)

proc editMessage*(self: Controller, messageId: string, updatedMsg: string) =
  self.messageService.editMessage(messageId, updatedMsg)

proc getSearchedMessageId*(self: Controller): string =
  return self.searchedMessageId

proc setSearchedMessageId*(self: Controller, searchedMessageId: string) =
  self.searchedMessageId = searchedMessageId

proc clearSearchedMessageId*(self: Controller) =
  self.setSearchedMessageId("")

proc getAsyncFirstUnseenMessageId*(self: Controller) =
  self.messageService.getAsyncFirstUnseenMessageId(self.chatId)

proc getLoadingMessagesPerPageFactor*(self: Controller): int =
  return self.loadingMessagesPerPageFactor

proc increaseLoadingMessagesPerPageFactor*(self: Controller) =
  self.loadingMessagesPerPageFactor = self.loadingMessagesPerPageFactor + 1

proc resetLoadingMessagesPerPageFactor*(self: Controller) =
  self.loadingMessagesPerPageFactor = 1

proc fillGaps*(self: Controller, messageId: string) =
  self.mailserversService.fillGaps(self.chatId, messageId)

proc getTransactionDetails*(self: Controller, message: MessageDto): (string,string) =
  return self.messageService.getTransactionDetails(message)

proc getWalletAccounts*(self: Controller): seq[wallet_account_service.WalletAccountDto] =
  return self.messageService.getWalletAccounts()

proc leaveChat*(self: Controller) =
  self.chatService.leaveChat(self.chatId)

proc resendChatMessage*(self: Controller, messageId: string): string =
  return self.messageService.resendChatMessage(messageId)

proc asyncGetMessageById*(self: Controller, messageId: string): UUID =
  return self.messageService.asyncGetMessageById(messageId)

proc notifyMessageLinkTimedOut*(self: Controller) =
  self.events.emit(SIGNAL_MESSAGE_LINK_FAILED, ActiveSectionChatArgs(sectionId: self.sectionId, chatId: self.chatId))

proc parseSharedUrl*(self: Controller, url: string): UrlDataDto =
  return self.sharedUrlsService.parseSharedUrl(url)

proc getInlineThreadDetails*(self: Controller, chatId, threadId, messageId: string): JsonNode =
  var localChatId = chatId
  let ownKeyLink = messageId.len > 0 and chatId == singletonInstance.userProfile.getPubKey()
  var resolvedThreadId = threadId
  if ownKeyLink:
    resolvedThreadId = self.messageService.inlineMessageThreadId(chatId, messageId)
    localChatId = self.messageService.inlineMessageLocalChatId(chatId, messageId)
    if localChatId.len == 0:
      return %* {"contentUnavailable": self.messageService.inlineMessageUnavailable(chatId, messageId)}
    if not self.messageService.isLocalDirectMessageChat(localChatId):
      return %* {"contentUnavailable": true}

  let chat = self.chatService.getChatById(localChatId, showWarning = false)
  var canRead = chat.id.len > 0 and chat.active and chat.chatType == ChatType.OneToOne
  # A channel of a community the user isn't a member of is open to them, as to
  # spectators, unless token permissions gate it or they are banned. Its
  # messages aren't here to look at, so only that it is open is known.
  var openToNonMember = false
  if chat.chatType == ChatType.CommunityChat:
    let community {.cursor.} = self.communityService.getCommunityById(chat.communityId)
    if community.isMember:
      canRead = community.getCommunityChat(chat.id).canView
    elif community.id.len == 0:
      canRead = false
    else:
      let pubKey = singletonInstance.userProfile.getPubKey()
      let banned = community.pendingAndBannedMembers.hasKey(pubKey) and
        community.pendingAndBannedMembers[pubKey].isBanned
      openToNonMember = not chat.tokenGated and not banned
  elif chat.chatType == ChatType.PrivateGroupChat:
    var member = false
    for item in chat.members:
      if item.id == singletonInstance.userProfile.getPubKey(): member = true
    canRead = chat.id.len > 0 and chat.active and member
  if messageId.len > 0 and canRead and not ownKeyLink:
    resolvedThreadId = self.messageService.inlineMessageThreadId(chatId, messageId)
  if resolvedThreadId.len > 0 and canRead:
    self.messageService.asyncLoadChatThreadSummaries(localChatId, notifyIfCached = false)
  let thread = self.messageService.getThreadById(localChatId, resolvedThreadId)
  # Reuse the existing reads and summary cache; no extra lookup for availability.
  let contentUnavailable = canRead and (
    (messageId.len > 0 and self.messageService.inlineMessageUnavailable(chatId, messageId)) or
    (resolvedThreadId.len > 0 and self.messageService.inlineThreadUnavailable(localChatId, resolvedThreadId)))
  return %* {"localChatId": localChatId, "threadId": resolvedThreadId,
    "threadName": (if canRead: thread.name else: ""), "noAccess": chat.id.len > 0 and not canRead and not openToNonMember,
    "contentUnavailable": contentUnavailable or (chat.id.len == 0 and (messageId.len > 0 or threadId.len > 0))}

proc loadChatThreads*(self: Controller) =
  self.messageService.asyncLoadChatThreadSummaries(self.chatId)
