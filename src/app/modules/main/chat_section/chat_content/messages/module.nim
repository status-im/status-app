import nimqml, chronicles, sequtils, uuids, sets, times, tables, system, options, strutils, json
import std/monotimes
from seaqt/qtimer import QTimer, create, start, stop
import app/core/session_timer
import io_interface
import ../io_interface as delegate_interface
import view, controller, reading_positions
import ../../../../shared_models/[message_model, message_item]
import ../../../../shared_models/link_preview_model
import ../../../../shared_models/thread_model
import ../../../../shared_models/thread_participant_model
import ../../../../../global/global_singleton
import ../../../../../global/feature_flags
import ../../../../../core/eventemitter
import ../../../../../../app_service/service/contacts/dto/contacts
import ../../../../../../app_service/service/contacts/service as contact_service
import ../../../../../../app_service/service/community/service as community_service
import ../../../../../../app_service/service/chat/service as chat_service
import ../../../../../../app_service/service/message/service as message_service
import ../../../../../../app_service/service/message/dto/thread
import ../../../../../../app_service/service/message/thread_permissions
import ../../../../../../app_service/service/mailservers/service as mailservers_service
import ../../../../../../app_service/service/shared_urls/service as shared_urls_service
import ../../../../../../app_service/service/contacts/dto/contact_details
import ../../../../../../app_service/common/types
import ../../../../../global/global_singleton

export io_interface

logScope:
  topics = "messages-module"

const CHAT_IDENTIFIER_MESSAGE_ID = "chat-identifier-message-id"
const CHAT_IDENTIFIER_CLOCK = -2
const FETCH_MORE_MESSAGES_MESSAGE_ID = "fetch-more_messages-message-id"
const FETCH_MORE_MESSAGES_CLOCK = -1
const MESSAGE_LINK_WAIT_SECONDS = 30
const MESSAGE_LINK_RECHECK_INTERVAL_MS = 1000
const THREAD_DELETE_PERMISSION_DENIED = "thread-delete-permission-denied"

type
  FirstUnseenMessageState = tuple
    initialized: bool
    fetching: bool
    scrollToWhenFetched: bool

type
  Module* = ref object of io_interface.AccessInterface
    delegate: delegate_interface.AccessInterface
    view: View
    viewVariant: QVariant
    controller: Controller
    moduleLoaded: bool
    initialMessagesLoaded: bool
    pendingThreadAlbumImages: OrderedTable[string, MessageDto]
    firstUnseenMessageState: FirstUnseenMessageState
    getMessageRequestId: UUID
    pendingMessageLinkId: string
    messageLinkDeadline: MonoTime
    messageLinkTimer: QTimer
    detachMessageLinkTimer: proc()
    threadEditRequestId: string
    threadDeleteRequestId: string
    threadCanView: Option[bool]

method getInlineThreadDetails*(self: Module, chatId, threadId, messageId: string): string =
  return $self.controller.getInlineThreadDetails(chatId, threadId, messageId)

method inlineLinkDataChanged*(self: Module, changes: string) =
  self.view.emitInlineLinkDataChanged(changes)

proc newModule*(delegate: delegate_interface.AccessInterface, events: EventEmitter, sectionId: string, chatId: string,
    belongsToCommunity: bool, contactService: contact_service.Service, communityService: community_service.Service,
    chatService: chat_service.Service, messageService: message_service.Service,
    mailserversService: mailservers_service.Service, sharedUrlsService: shared_urls_service.Service,
    threadId: string = ""):
  Module =
  result = Module()
  result.delegate = delegate
  result.view = view.newView(result, threadId)
  result.viewVariant = newQVariant(result.view)
  result.controller = controller.newController(result, events, sectionId, chatId, belongsToCommunity, contactService,
    communityService, chatService, messageService, mailserversService, sharedUrlsService, threadId = threadId)
  result.moduleLoaded = false
  result.initialMessagesLoaded = false
  result.firstUnseenMessageState = (false, false, false)

# Forward declaration
proc createChatIdentifierItem(self: Module): Item
proc createFetchMoreMessagesItem(self: Module): Item
proc historyEndItems(self: Module): seq[Item]
proc setChatDetails(self: Module, chatDetails: ChatDto)
proc updateLinkPreviewsContacts(self: Module, item: Item, requestFromMailserver: bool)
proc updateLinkPreviewsCommunities(self: Module, item: Item, requestFromMailserver: bool)
proc currentUserWalletContainsAddress(self: Module, address: string): bool
proc updateQuotedImages(self: Module, items: var seq[Item], message: MessageDto)
proc threadSummary(self: Module, thread: ThreadDto): ThreadSummary
proc updateThreadSummary(self: Module, thread: ThreadDto)

method delete*(self: Module) =
  if not self.messageLinkTimer.h.isNil:
    self.messageLinkTimer.stop()
    self.detachMessageLinkTimer()
    self.detachMessageLinkTimer = nil
    self.messageLinkTimer = QTimer()
  self.controller.delete
  self.view.delete
  self.viewVariant.delete

method load*(self: Module) =
  # Pages fetched before this module listened never reached its model.
  self.controller.restartHistory()
  self.controller.init()
  # Sends announced before this chat loaded (a share landing here) are echoed now.
  for args in self.controller.pendingSends():
    self.onSendingStarted(args.sendToken, args.text, args.replyTo, args.contentType,
      args.startNewThread, args.newThreadName)
  self.view.load()

method isLoaded*(self: Module): bool =
  return self.moduleLoaded

method viewDidLoad*(self: Module) =
  if THREADS_ENABLED:
    self.view.setThreadId(self.controller.getMyThreadId())
    self.updateThreadDetails()

    if self.controller.getMyThreadId().len > 0:
      discard self.controller.loadMoreMessages()

  self.updateChatFetchMoreMessages()
  self.updateChatIdentifier()
  self.view.setAmIChatAdmin(self.amIChatAdmin())
  self.view.setIsPinMessageAllowedForMembers(self.pinMessageAllowedForMembers())
  self.moduleLoaded = true
  self.delegate.messagesDidLoad()

method getModuleAsVariant*(self: Module): QVariant =
  return self.viewVariant

proc createMessageItemsFromMessageDtos(self: Module, messages: seq[MessageDto], reactions: seq[ReactionDto] = @[]): seq[Item] =
  for message in messages:
    # https://github.com/status-im/status-app/issues/7632 will introduce deleteFroMe feature.
    # Now we just skip deleted messages
    if message.deletedForMe:
      continue

    var albumModelIndex = -1
    var albumPageIndex = -1
    var albumItem: Item
    var albumImages, albumMessageIds: seq[string]
    if message.contentType == ContentType.Image and message.albumId.len > 0:
      let model = self.view.model()
      if message.outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED:
        model.itemExpired(message.id)
      albumModelIndex = model.findIndexForAlbumId(message.albumId)
      if albumModelIndex >= 0:
        albumItem = model.items[albumModelIndex]
      else:
        self.updateQuotedImages(result, message)
        for index, item in result:
          if item.albumId == message.albumId:
            albumPageIndex = index
            albumItem = item
            break

      if not albumItem.isNil:
        let thread = self.controller.getThreadForParentMessage(message.id)
        let isRoot = message.startsThread or thread.threadId.len > 0
        if not isRoot or albumItem.hasMessageMetadata(message.id):
          if albumModelIndex >= 0:
            discard model.updateAlbumIfExists(message.albumId, message.image, message.id, message.startsThread)
            if thread.threadId.len > 0:
              self.updateThreadSummary(thread)
          elif message.id notin albumItem.albumMessageIds:
            albumItem.albumMessageIds = albumItem.albumMessageIds & @[message.id]
            albumItem.albumMessageImages = albumItem.albumMessageImages & @[message.image]
          continue

        # Build the representative from the root DTO and keep the images
        # already collected from other members of the album.
        albumImages = albumItem.albumMessageImages
        albumMessageIds = albumItem.albumMessageIds
        if message.id notin albumMessageIds:
          albumImages.add(message.image)
          albumMessageIds.add(message.id)

    let sender = self.controller.getContactDetails(message.`from`)

    var quotedMessageAuthorDetails = ContactDetails()
    if message.quotedMessage.`from` != "":
      if(message.`from` == message.quotedMessage.`from`):
        quotedMessageAuthorDetails = sender
      else:
        quotedMessageAuthorDetails = self.controller.getContactDetails(message.quotedMessage.`from`)

    var deletedByContactDetails = ContactDetails()
    if message.deletedBy != "":
      if(message.`from` == message.deletedBy):
        deletedByContactDetails = sender
      else:
        deletedByContactDetails = self.controller.getContactDetails(message.deletedBy)

    # remove a message which has replace parameters filled
    let index = self.view.model().findIndexForMessageId(message.replace)
    if(index != -1):
      self.view.model().removeItem(message.replace)

    var transactionContract = message.transactionParameters.contract
    var transactionValue = message.transactionParameters.value
    var isCurrentUser = sender.isCurrentUser
    if(message.contentType == ContentType.Transaction):
      (transactionContract, transactionValue) = self.controller.getTransactionDetails(message)
      if message.transactionParameters.fromAddress != "":
        isCurrentUser = self.currentUserWalletContainsAddress(message.transactionParameters.fromAddress)

    var item = message_model.createMessageItemFromDtos(
      message,
      message.communityId,
      sender,
      isCurrentUser,
      clearText = message.text,
      albumImages = albumImages,
      albumMessageIds = albumMessageIds,
      deletedByContactDetails,
      quotedMessageAuthorDetails,
      transactionContract,
      transactionValue,
    )

    item.hasThread = self.controller.hasThreadForParentMessage(message.id)
    if item.hasThread:
      let thread = self.controller.getThreadForParentMessage(message.id)
      if thread.threadId.len > 0:
        item.threadSummary = self.threadSummary(thread)

    self.updateLinkPreviewsContacts(item, requestFromMailserver = item.seen)
    self.updateLinkPreviewsCommunities(item, requestFromMailserver = item.seen)

    if message.editedAt != 0:
      item.isEdited = true

    if(message.contentType == ContentType.Gap):
      item.gapFrom = message.gapParameters.`from`
      item.gapTo = message.gapParameters.to

    if albumItem != nil:
      item.inheritAlbumReactions(albumItem)
    if albumModelIndex >= 0:
      self.view.model().replaceAlbumRepresentative(albumModelIndex, item)
    elif albumPageIndex >= 0:
      result[albumPageIndex] = item
    else:
      result.add(item)

  if reactions.len > 0:
    let model = self.view.model()
    var newItemsById = initTable[string, Item]()
    for item in result:
      newItemsById[item.id] = item
    for reaction in reactions:
      var item = newItemsById.getOrDefault(reaction.messageId)
      if item.isNil:
        let index = model.findIndexForMessageId(reaction.messageId)
        if index < 0 or model.items[index].id != reaction.messageId:
          continue
        item = model.items[index]
      let author = self.controller.getContactById(reaction.`from`)
      if item.shouldAddReaction(reaction.emoji, reaction.`from`):
        let isOwnReaction = reaction.`from` == singletonInstance.userProfile.getPubKey()
        item.addReaction(reaction.emoji, isOwnReaction, reaction.`from`, author.userDefaultDisplayName(), reaction.id)


proc createFetchMoreMessagesItem(self: Module): Item =
  let chatDto = self.controller.getChatDetails()
  result = message_model.createMessageItemFromDtos(
    message = MessageDto(
      id: FETCH_MORE_MESSAGES_MESSAGE_ID,
      clock: FETCH_MORE_MESSAGES_CLOCK,
      contentType: ContentType.FetchMoreMessagesButton,
    ),
    communityId = "",
    sender = ContactDetails(
      dto: ContactsDto(
        id: chatDto.id,
      ),
    ),
    isCurrentUser = false,
    clearText = "",
  )

proc createChatIdentifierItem(self: Module): Item =
  let chatDto = self.controller.getChatDetails()
  var chatName = chatDto.name
  var smallImage = ""
  var chatIcon = ""
  var senderIsAdded = false
  if chatDto.chatType == ChatType.OneToOne:
    let sender = self.controller.getContactDetails(chatDto.id)
    senderIsAdded = sender.dto.added
    (chatName, smallImage, chatIcon) = self.controller.getOneToOneChatNameAndImage()

  result = message_model.createMessageItemFromDtos(
    message = MessageDto(
      id: CHAT_IDENTIFIER_MESSAGE_ID,
      clock: CHAT_IDENTIFIER_CLOCK,
      contentType: ContentType.ChatIdentifier,
      seen: true,
    ),
    communityId = "",
    sender = ContactDetails(
    defaultDisplayName: chatName,
    icon: chatIcon,
    dto: ContactsDto(
      id: chatDto.id,
      added: senderIsAdded,
    ),
  ),
    isCurrentUser = false,
    clearText = "",
  )

# The rows standing for the start of the conversation - the chat identifier
# (the welcome banner) and, above it, the fetch-more row - are shown only once
# loading has reached the oldest stored message. Shown earlier, they would
# claim the conversation starts there, and every older page would arrive
# under them.
proc historyEndItems(self: Module): seq[Item] =
  if not self.controller.isHistoryExhausted():
    return
  # A thread starts directly with its parent message, no channel welcome header
  if self.controller.getMyThreadId().len > 0:
    return
  if self.controller.getChatDetails().hasMoreMessagesToRequest():
    result.add(self.createFetchMoreMessagesItem())
  result.add(self.createChatIdentifierItem())

proc clearMessageSearch(self: Module) =
  self.getMessageRequestId = default(UUID)
  self.controller.clearSearchedMessageId()
  self.controller.resetLoadingMessagesPerPageFactor()
  self.view.setMessageSearchOngoing(false)
  self.reevaluateViewLoadingState()

proc clearPendingMessageLink(self: Module) =
  self.pendingMessageLinkId = ""
  if not self.messageLinkTimer.h.isNil:
    self.messageLinkTimer.stop()

proc checkIfMessageLoadedAndScroll(self: Module) =
  let searchedMessageId = self.controller.getSearchedMessageId()
  let messageId = if searchedMessageId.len > 0: searchedMessageId else: self.pendingMessageLinkId
  if messageId.len == 0:
    return

  let index = self.view.model().findIndexForMessageId(messageId)
  if index == -1:
    if searchedMessageId.len > 0:
      self.controller.increaseLoadingMessagesPerPageFactor()
      if not self.controller.loadMoreMessages():
        self.clearMessageSearch()
    return

  if messageId == self.pendingMessageLinkId:
    self.clearPendingMessageLink()
  self.clearMessageSearch()
  # Kept until the view takes it: a dropped section's view is built later.
  self.view.readingPositions().setJump(messageId)
  self.view.emitScrollToMessageSignal(index)

proc currentUserWalletContainsAddress(self: Module, address: string): bool =
  if (address.len == 0):
    return false
  let accounts = self.controller.getWalletAccounts()
  for acc in accounts:
    if (acc.address == address):
      return true
  return false

method reevaluateViewLoadingState*(self: Module) =
  let inThreadMode = self.controller.getMyThreadId().len > 0
  let loading = not self.initialMessagesLoaded or
                (not inThreadMode and (not self.firstUnseenMessageState.initialized or
                self.firstUnseenMessageState.fetching)) or
                self.view.getMessageSearchOngoing()
  self.view.setLoading(loading)

method newMessagesLoaded*(self: Module, messages: seq[MessageDto], reactions: seq[ReactionDto]) =
  if self.controller.getThread().deleted:
    return
  let threadId = self.controller.getMyThreadId()
  let filtered = if THREADS_ENABLED: messages.filterIt(it.threadId == threadId) else: messages

  # The page that reaches the oldest message brings the history end rows
  # along; it may be empty.
  let endItems = self.historyEndItems()
  let endMissing = endItems.len > 0 and
                   self.view.model().findIndexForMessageId(CHAT_IDENTIFIER_MESSAGE_ID) == -1

  if filtered.len > 0 or endMissing:
    var viewItems = if filtered.len > 0: self.createMessageItemsFromMessageDtos(filtered, reactions)
                    else: @[]

    viewItems.add(endItems)
    self.view.model().removeItem(FETCH_MORE_MESSAGES_MESSAGE_ID)
    self.view.model().removeItem(CHAT_IDENTIFIER_MESSAGE_ID)
    # Add new loaded messages
    self.view.model().insertItemsBasedOnClock(viewItems)

    if filtered.len > 0:
      self.view.model().resetNewMessagesMarker()

  if self.pendingThreadAlbumImages.len > 0:
    let model = self.view.model()
    let rootIndex = model.findIndexForMessageId(self.controller.getThread().parentMessageId)
    if rootIndex >= 0:
      let albumId = model.items[rootIndex].albumId
      for image in self.pendingThreadAlbumImages.values:
        if image.albumId == albumId:
          discard model.updateAlbumIfExists(albumId, image.image, image.id)
    self.pendingThreadAlbumImages.clear()
  self.initialMessagesLoaded = true
  # Empty or filtered pages must also advance or finish a pending message search.
  self.checkIfMessageLoadedAndScroll()
  self.reevaluateViewLoadingState()
  self.view.emitMoreMessagesLoadedSignal()

method reloadMessageHistory*(self: Module) =
  self.initialMessagesLoaded = false
  self.pendingThreadAlbumImages.clear()
  self.view.model().clear()
  for args in self.controller.pendingSends():
    self.onSendingStarted(args.sendToken, args.text, args.replyTo, args.contentType,
      args.startNewThread, args.newThreadName)
  discard self.controller.loadMoreMessages()
  self.reevaluateViewLoadingState()

method messagesAdded*(self: Module, messages: seq[MessageDto]) =
  let thread = self.controller.getThread()
  if thread.deleted:
    return
  let threadId = self.controller.getMyThreadId()
  if THREADS_ENABLED and threadId.len > 0:
    # Remaining images can reach the parent chat after the thread was opened.
    let model = self.view.model()
    let rootIndex = model.findIndexForMessageId(thread.parentMessageId)
    let albumId = if rootIndex >= 0: model.items[rootIndex].albumId else: ""
    for message in messages:
      if message.threadId.len != 0 or message.albumId.len == 0 or message.deleted or message.deletedForMe:
        continue
      if message.albumId == albumId:
        discard model.updateAlbumIfExists(albumId, message.image, message.id)
      elif rootIndex < 0 and not self.initialMessagesLoaded:
        self.pendingThreadAlbumImages[message.id] = message
  let filtered = if THREADS_ENABLED: messages.filterIt(it.threadId == threadId) else: messages

  if filtered.len == 0:
    return

  let items = self.createMessageItemsFromMessageDtos(filtered)

  self.view.model().insertItemsBasedOnClock(items)
  self.checkIfMessageLoadedAndScroll()

method removeNewMessagesMarker*(self: Module)

method onSendingMessageSuccess*(self: Module, message: MessageDto) =
  self.messagesAdded(@[message])
  self.view.emitSendingMessageSuccessSignal()
  self.removeNewMessagesMarker()

const PENDING_MESSAGE_ID_PREFIX = "pending-"

proc pendingMessageId(sendToken: string): string =
  PENDING_MESSAGE_ID_PREFIX & sendToken

# Optimistic echo: the text message shows as "sending" from local data before
# status-go has stored it; onSendingFinished drops it in the same call chain
# that inserts the real one (send success), or on failure.
method onSendingStarted*(self: Module, sendToken, text, replyTo: string, contentType: int,
    startNewThread: bool, newThreadName: string) =
  let chatDto = self.controller.getChatDetails()
  let now = int64(epochTime() * 1000)
  var dto = MessageDto(
    id: pendingMessageId(sendToken),
    startsThread: startNewThread,
    chatId: chatDto.id,
    localChatId: chatDto.id,
    threadId: self.controller.getMyThreadId(),
    communityId: chatDto.communityId,
    `from`: singletonInstance.userProfile.getPubKey(),
    text: text,
    clock: now,
    timestamp: now,
    seen: true,
    outgoingStatus: PARSED_TEXT_OUTGOING_STATUS_SENDING,
    responseTo: if startNewThread: "" else: replyTo,
    contentType: toContentType(contentType),
  )
  if startNewThread:
    let items = self.createMessageItemsFromMessageDtos(@[dto])
    if items.len > 0:
      items[0].hasThread = true
      items[0].threadSummary = ThreadSummary(
        title: if newThreadName.strip().len > 0: newThreadName else: text,
        messagesCount: 1,
        lastMessageSenderId: items[0].senderId,
        lastMessageSenderName: items[0].senderDisplayName,
        lastMessageSenderImage: items[0].senderIcon,
        lastMessageSenderColorId: items[0].senderColorId,
        lastMessageText: text, lastMessageTimestamp: now)
      self.view.model().insertItemsBasedOnClock(items)
      self.checkIfMessageLoadedAndScroll()
  else:
    self.messagesAdded(@[dto])

method onSendingFinished*(self: Module, sendToken: string) =
  self.view.model().removeItem(pendingMessageId(sendToken))

method onSendingMessageError*(self: Module, error: string) =
  self.view.emitSendingMessageErrorSignal(error)

method onEnvelopeSent*(self: Module, messagesIds: seq[string]) =
  for messageId in messagesIds:
    self.view.model().itemSent(messageId)

method onEnvelopeExpired*(self: Module, messagesIds: seq[string]) =
  for messageId in messagesIds:
    self.view.model().itemExpired(messageId)

method onMessageDelivered*(self: Module, messageId: string) =
  self.view.model().itemDelivered(messageId)

method loadMoreMessages*(self: Module) =
  # Nothing left to fetch starts no request, so nothing would ever answer it.
  if not self.controller.loadMoreMessages():
    self.view.emitMoreMessagesLoadedSignal()

method toggleReaction*(self: Module, messageId: string, emoji: string) =
  let item = self.view.model().getItemWithMessageId(messageId)
  if item.isNil:
    return

  let myPublicKey = singletonInstance.userProfile.getPubKey()
  let myName = singletonInstance.userProfile.getName()
  if item.shouldAddReaction(emoji, myPublicKey):
    self.view.model().addReaction(messageId, emoji, didIReactWithThisEmoji = true, myPublicKey, myName, $genUUID())
    self.controller.addReaction(messageId, emoji)
  else:
    let reactionId = item.getReactionId(emoji, myPublicKey)
    self.view.model().removeReaction(messageId, emoji, reactionId, didIRemoveThisReaction = true)
    self.controller.removeReaction(messageId, emoji, reactionId)

method onReactionAdded*(self: Module, messageId: string, emoji: string, reactionId: string) =
  let myPublicKey = singletonInstance.userProfile.getPubKey()
  if self.view.model().updateReactionId(messageId, emoji, myPublicKey, reactionId):
    return

  let myName = singletonInstance.userProfile.getName()
  self.view.model().addReaction(messageId, emoji, didIReactWithThisEmoji = true, myPublicKey, myName, reactionId)

method onReactionRemoved*(self: Module, messageId: string, emoji: string, reactionId: string) =
  self.view.model().removeReaction(messageId, emoji, reactionId, didIRemoveThisReaction = true)

method onReactionActionFailed*(self: Module, messageId: string, emoji: string, reactionId: string,
  addAction: bool, error: string) =
  let myPublicKey = singletonInstance.userProfile.getPubKey()

  if addAction:
    let item = self.view.model().getItemWithMessageId(messageId)
    if not item.isNil:
      let optimisticReactionId = item.getReactionId(emoji, myPublicKey)
      if optimisticReactionId != "":
        self.view.model().removeReaction(messageId, emoji, optimisticReactionId, didIRemoveThisReaction = true)
  else:
    if reactionId != "":
      let myName = singletonInstance.userProfile.getName()
      self.view.model().addReaction(messageId, emoji, didIReactWithThisEmoji = true, myPublicKey, myName, reactionId)

  self.view.emitReactionActionFailedSignal(addAction, error)

method toggleReactionFromOthers*(self: Module, messageId: string, emoji: string, reactionId: string,
  reactionFrom: string) =
  let item = self.view.model().getItemWithMessageId(messageId)
  if(item.isNil):
    info "message with this id is not loaded yet ", msgId=messageId, methodName="toggleReactionFromOthers"
    return
  if(item.shouldAddReaction(emoji, reactionFrom)):
    let userWhoAddedThisReaction = self.controller.getContactById(reactionFrom)
    self.view.model().addReaction(messageId, emoji, didIReactWithThisEmoji = false,
    userWhoAddedThisReaction.id, userWhoAddedThisReaction.userDefaultDisplayName(), reactionId)
  else:
    self.view.model().removeReaction(messageId, emoji, reactionId, didIRemoveThisReaction = false)

method pinUnpinMessage*(self: Module, messageId: string, pin: bool) =
  self.controller.pinUnpinMessage(messageId, pin)

method markMessageAsUnread*(self: Module, messageId: string) =
  self.controller.markMessageAsUnread(messageId)

method onPinMessage*(self: Module, messageId: string, actionInitiatedBy: string) =
  self.view.model().pinUnpinMessage(messageId, true, actionInitiatedBy)

method onUnpinMessage*(self: Module, messageId: string) =
  self.view.model().pinUnpinMessage(messageId, false, "")

method onMarkMessageAsUnread*(self: Module, messageId: string) =
  self.view.model().markMessageAsUnread(messageId)

method onThreadRootMarkedAsUnread*(self: Module, messageId: string) =
  self.view.model().markMessageAsUnseen(messageId)

method getSectionId*(self: Module): string =
  return self.controller.getMySectionId()

method getChatId*(self: Module): string =
  return self.controller.getMyChatId()

method getThreadId*(self: Module): string =
  return self.controller.getMyThreadId()

method setThreadId*(self: Module, threadId: string) =
  if self.controller.getMyThreadId() == threadId:
    return

  self.controller.setThreadId(threadId)
  self.view.setThreadId(threadId)
  self.threadEditRequestId = ""
  self.threadDeleteRequestId = ""
  self.view.setThreadDeletePending(false)
  self.view.setThreadEditPending(false)
  self.updateThreadDetails()
  self.initialMessagesLoaded = false
  self.pendingThreadAlbumImages.clear()
  self.view.model().clear()

  self.updateChatFetchMoreMessages()
  self.updateChatIdentifier()
  discard self.controller.loadMoreMessages()
  self.reevaluateViewLoadingState()

proc canManageThread(self: Module, thread: ThreadDto, chat: ChatDto): bool =
  let publicKey = singletonInstance.userProfile.getPubKey()
  if chat.chatType == ChatType.CommunityChat:
    return thread_permissions.canEditThread(thread, chat, publicKey,
      self.controller.getCommunityDetails(), self.threadCanView)
  return thread_permissions.canEditThread(thread, chat, publicKey, CommunityDto())

proc refreshThreadDetails(self: Module, thread: ThreadDto, chat: ChatDto) =
  let canEdit = self.canManageThread(thread, chat)
  let parentName = if chat.chatType == ChatType.OneToOne:
      self.controller.getOneToOneChatNameAndImage().name
    else:
      chat.name

  # The view setters can emit Qt signals. Snapshot the values before calling them.
  let (name, muted, muteTill, deleted, followed) =
    (thread.name, thread.muted, thread.muteTill, thread.deleted, thread.followed)
  self.view.setThreadMute(muted, muteTill)
  self.view.setThreadDetails(name, parentName, canEdit, deleted, followed)
  if deleted:
    self.view.model().clear()
    self.view.setMessageSearchOngoing(false)

method updateThreadDetails*(self: Module) =
  if not THREADS_ENABLED or self.controller.getMyThreadId().len == 0:
    self.view.setThreadMute(false, 0)
    self.view.setThreadDetails("", "", false)
    return

  self.refreshThreadDetails(self.controller.getThread(), self.controller.getChatDetails())

method updateThreadCanView*(self: Module, canView: bool) =
  self.threadCanView = some(canView)
  self.updateThreadDetails()

method setThreadMutedById*(self: Module, threadId: string, interval: int) =
  if not THREADS_ENABLED or threadId.len == 0:
    return
  self.controller.setThreadMutedById(threadId, interval)

method setThreadMuted*(self: Module, interval: int) =
  self.setThreadMutedById(self.controller.getMyThreadId(), interval)

method canManageThreadById*(self: Module, threadId: string): bool =
  if not THREADS_ENABLED or threadId.len == 0:
    return false

  return self.canManageThread(self.controller.getThreadById(threadId),
    self.controller.getChatDetails())

method setThreadFollowedById*(self: Module, threadId: string, followed: bool) =
  if not THREADS_ENABLED or threadId.len == 0:
    return
  self.controller.setThreadFollowed(threadId, followed)

method deleteThreadById*(self: Module, threadId: string) =
  if self.threadDeleteRequestId.len > 0 or self.threadEditRequestId.len > 0:
    return
  if not self.canManageThreadById(threadId):
    self.view.emitThreadDeleteFinished(THREAD_DELETE_PERMISSION_DENIED)
    return
  self.threadDeleteRequestId = $genUUID()
  self.view.setThreadDeletePending(true)
  self.controller.deleteThread(threadId, self.threadDeleteRequestId)

method deleteThread*(self: Module) =
  self.deleteThreadById(self.controller.getMyThreadId())

method onThreadDeleteFinished*(self: Module, requestId, error: string) =
  if requestId.len == 0 or requestId != self.threadDeleteRequestId:
    return
  self.threadDeleteRequestId = ""
  self.view.setThreadDeletePending(false)
  self.view.emitThreadDeleteFinished(error)

method editThread*(self: Module, name: string) =
  if self.threadEditRequestId.len > 0 or self.threadDeleteRequestId.len > 0:
    return
  self.updateThreadDetails()
  if not self.view.getCanEditThread():
    error "thread edit permission denied", threadId = self.controller.getMyThreadId()
    self.view.emitThreadEditFinished("only the thread creator or an admin can edit this thread")
    return
  self.threadEditRequestId = $genUUID()
  self.view.setThreadEditPending(true)
  self.controller.editThread(name, self.threadEditRequestId)

method onThreadEditFinished*(self: Module, requestId, error: string) =
  if requestId != self.threadEditRequestId or requestId.len == 0:
    return
  self.threadEditRequestId = ""
  self.view.setThreadEditPending(false)
  self.view.emitThreadEditFinished(error)

method createThread*(self: Module, parentMessageId: string) =
  if self.controller.hasThreadForParentMessage(parentMessageId):
    let thread = self.controller.getThreadForParentMessage(parentMessageId)
    if thread.deleted:
      return
    if thread.threadId.len > 0:
      self.delegate.openThreadAsChat(thread.threadId, thread.name, thread.parentMessageId,
        setActive = false,
        hasUnreadMessages = thread.unviewedMessagesCount > 0,
        notificationsCount = thread.unviewedMentionsCount)
      self.view.emitThreadOpenRequestedSignal(thread.threadId, thread.name)
      return

  self.controller.createThread(parentMessageId)

method onThreadCreated*(self: Module, parentMessageId: string, threads: seq[ThreadDto]) =
  if threads.len == 0:
    return

  var selectedThread = threads[0]
  if parentMessageId.len > 0:
    for thread in threads:
      if thread.parentMessageId == parentMessageId:
        selectedThread = thread
        break

  self.updateThreadSummary(selectedThread)

  # Prepare the thread module without changing the selected parent chat.
  self.delegate.openThreadAsChat(selectedThread.threadId, selectedThread.name, selectedThread.parentMessageId,
    setActive = false, hasUnreadMessages = selectedThread.unviewedMessagesCount > 0,
    notificationsCount = selectedThread.unviewedMentionsCount)
  self.view.emitThreadOpenRequestedSignal(selectedThread.threadId, selectedThread.name)

method onChatThreadsLoadingFailed*(self: Module, summariesRequested: bool = false) =
  if summariesRequested:
    self.view.setThreadsState(false, true)
  self.view.emitChatThreadsLoadingFailedSignal()

method onThreadCreationFailed*(self: Module) =
  self.view.emitThreadCreationFailedSignal()

proc threadSummary(self: Module, thread: ThreadDto): ThreadSummary =
  var summary: ThreadSummary
  summary.threadId = thread.threadId
  summary.originalMessageId = thread.parentMessageId
  summary.title = thread.name
  summary.deleted = thread.deleted
  summary.followed = thread.followed
  if thread.deleted:
    let actor = self.controller.getContactDetails(thread.deletedBy)
    summary.lastMessageSenderId = thread.deletedBy
    summary.lastMessageSenderName = actor.defaultDisplayName
    summary.lastMessageSenderImage = actor.icon
    summary.lastMessageSenderColorId = actor.colorId
    summary.lastMessageTimestamp = thread.deletedAt
    return summary
  summary.messagesCount = thread.messagesCount
  summary.muted = thread.muted
  summary.hasUnreadMessages = thread.unviewedMessagesCount > 0
  summary.notificationCount = thread.unviewedMentionsCount
  summary.participantsCount = thread.participantsCount

  for participantId in thread.participantsPreviewIds:
    let contact = self.controller.getContactDetails(participantId)
    summary.participants.add(thread_participant_model.Participant(
      id: participantId,
      name: contact.defaultDisplayName,
      image: contact.icon,
      colorId: contact.colorId,
    ))

  if thread.lastMessage.`from`.len > 0:
    let sender = self.controller.getContactDetails(thread.lastMessage.`from`)
    summary.lastMessageSenderId = thread.lastMessage.`from`
    summary.lastMessageSenderName = sender.defaultDisplayName
    summary.lastMessageSenderImage = sender.icon
    summary.lastMessageSenderColorId = sender.colorId
    summary.lastMessageText = thread.lastMessage.text
    summary.lastMessageTimestamp = thread.lastMessage.timestamp

  return summary

proc updateThreadSummary(self: Module, thread: ThreadDto, parentIndex: int) =
  let parentLoaded = parentIndex >= 0
  let showInInfo = self.view.hasThreadsModel()
  if showInInfo or (parentLoaded and (thread.deleted or thread.messagesCount > 0)):
    let summary = self.threadSummary(thread)
    if showInInfo:
      self.view.threadsModel().upsert(summary)
    if parentLoaded and (thread.deleted or thread.messagesCount > 0):
      self.view.model().setThreadSummary(parentIndex, summary)
  if parentLoaded:
    self.view.model().setHasThread(parentIndex, true)

proc updateThreadSummary(self: Module, thread: ThreadDto) =
  self.updateThreadSummary(thread, self.view.model().findIndexForMessageId(thread.parentMessageId))

method loadChatThreads*(self: Module) =
  self.controller.loadChatThreads()

method onChatThreadsLoaded*(self: Module, threads: seq[ThreadDto], listLoaded: bool = false) =
  if self.controller.getMyThreadId().len > 0:
    return
  # A complete snapshot can arrive synchronously from the service cache.
  if listLoaded:
    discard self.view.threadsModel()
  var parentIndices = initTable[string, int]()
  for i, item in self.view.model().items:
    if item.id.len > 0 and not parentIndices.hasKey(item.id):
      parentIndices[item.id] = i
    if item.albumId.len > 0:
      for messageId in item.albumMessageIds:
        if messageId.len > 0 and not parentIndices.hasKey(messageId):
          parentIndices[messageId] = i
  for thread in threads:
    self.updateThreadSummary(thread, parentIndices.getOrDefault(thread.parentMessageId, -1))
  if listLoaded:
    self.view.threadsModel().retain(threads.mapIt(it.threadId))
    self.view.setThreadsState(false, false)

method getChatType*(self: Module): int =
  let chatDto = self.controller.getChatDetails()
  return chatDto.chatType.int

method getChatColor*(self: Module): string =
  let chatDto = self.controller.getChatDetails()
  return chatDto.color

method getChatIcon*(self: Module): string =
  let chatDto = self.controller.getChatDetails()
  return chatDto.icon

method amIChatAdmin*(self: Module): bool =
  if not self.controller.belongsToCommunity():
    for member in self.controller.getChatDetails().members:
      if (member.id == singletonInstance.userProfile.getPubKey()):
        # TODO untangle this. There is no special roles for group chats
        return member.role == MemberRole.Owner or member.role == MemberRole.Admin or member.role == MemberRole.TokenMaster
    return false
  else:
    return self.controller.getCommunityDetails().isPrivilegedUser

method pinMessageAllowedForMembers*(self: Module): bool =
  if(self.controller.belongsToCommunity()):
    return self.controller.getCommunityDetails().adminSettings.pinMessageAllMembersEnabled
  return false

method getNumberOfPinnedMessages*(self: Module): int =
  return self.controller.getNumOfPinnedMessages()

method updateContactDetails*(self: Module, contactId: string) =
  let updatedContact = self.controller.getContactDetails(contactId)
  if self.view.hasThreadsModel():
    self.view.threadsModel().updateContact(contactId, updatedContact.defaultDisplayName,
      updatedContact.icon, updatedContact.colorId)
  let chatDto = self.controller.getChatDetails()

  if chatDto.chatType == ChatType.OneToOne and chatDto.id == contactId:
    self.updateChatIdentifier()

  for item in self.view.model().modelContactUpdateIterator(contactId):
    if item.senderId == contactId:
      item.updateSenderDetails(updatedContact)

    if item.quotedMessageAuthorDetails.dto.id == contactId:
      item.updateQuotedAuthorDetails(updatedContact)

    item.linkPreviewModel.setContactInfo(updatedContact)

method onMediaServerStarted*(self: Module, port: int) =
  self.view.model().updateMediaServerPort(port)

method deleteMessage*(self: Module, messageId: string) =
  self.controller.deleteMessage(messageId)

method onMessageRemoved*(self: Module, messageId, removedBy: string) =
  self.pendingThreadAlbumImages.del(messageId)
  var removedByValue = removedBy
  if removedBy == "":
    # removedBy is empty if it was removed by the sender
    let messageItem = self.view.model().getItemWithMessageId(messageId)
    if(messageItem.isNil):
      return
    if messageItem.id == "":
      return
    removedByValue = messageItem.senderId
  var removedByContactDetails = self.controller.getContactDetails(removedByValue)
  self.view.model().messageRemoved(messageId, removedByValue, removedByContactDetails)

method onMessagesDeleted*(self: Module, messageIds: seq[string]) =
  for messageId in messageIds:
    self.pendingThreadAlbumImages.del(messageId)
    self.view.model().removeItem(messageId)

method editMessage*(self: Module, messageId: string, updatedMsg: string) =
  self.controller.editMessage(messageId, updatedMsg)

method onMessageEdited*(self: Module, message: MessageDto) =
  let itemBeforeChange = self.view.model().getItemWithMessageId(message.id)
  if(itemBeforeChange.isNil):
    # We received the edited message before we received the real message. Just show the final message as is
    self.messagesAdded(@[message])
    return

  let updatedText = message.unparsedText

  self.view.model().updateEditedMsg(
    message.id,
    updatedText,
    message.contentType,
    message.mentioned,
    message.links,
    message.mentionedNames,
    )

method onHistoryCleared*(self: Module) =
  if self.view.hasThreadsModel():
    self.view.threadsModel().retain(@[])
    self.view.setThreadsState(false, false)
  self.view.model().clear()
  # Add ChatIdentifier back after model is cleared, so that the chat screen is not blank
  if self.controller.getMyThreadId().len == 0:
    self.view.model().insertItemBasedOnClock(self.createChatIdentifierItem())

method updateChatIdentifier*(self: Module) =
  let chatDto = self.controller.getChatDetails()
  self.setChatDetails(chatDto)
  if self.controller.getMyThreadId().len > 0:
    return
  let item = self.createChatIdentifierItem()
  if not self.view.model().updateChatIdentifier(item) and self.controller.isHistoryExhausted():
    self.view.model().insertItemBasedOnClock(item)

method updateChatFetchMoreMessages*(self: Module) =
  self.view.model().removeItem(FETCH_MORE_MESSAGES_MESSAGE_ID)

  if self.controller.isHistoryExhausted() and self.controller.getMyThreadId().len == 0 and
      self.controller.getChatDetails().hasMoreMessagesToRequest():
    self.view.model().insertItemBasedOnClock(self.createFetchMoreMessagesItem())

proc switchToMessage*(self: Module, messageId: string) =
  let index = self.view.model().findIndexForMessageId(messageId)
  if index != -1:
    self.controller.clearSearchedMessageId()
    self.view.emitSwitchToMessageSignal(index)
  else:
    self.controller.setSearchedMessageId(messageId)

proc requestMessageSearch(self: Module, messageId: string, showLoading: bool) =
  self.getMessageRequestId = self.controller.asyncGetMessageById(messageId)
  if showLoading:
    self.controller.setSearchedMessageId(messageId)
  self.view.setMessageSearchOngoing(showLoading)

proc onMessageLinkTimer(self: Module) =
  if getMonoTime() >= self.messageLinkDeadline:
    self.clearPendingMessageLink()
    self.clearMessageSearch()
    self.controller.notifyMessageLinkTimedOut()
  elif self.getMessageRequestId == default(UUID) and self.controller.getSearchedMessageId().len == 0:
    self.requestMessageSearch(self.pendingMessageLinkId, showLoading = false)

method scrollToMessage*(self: Module, messageId: string, fromMessageLink = false) =
  if messageId.len == 0 or (not fromMessageLink and self.view.getMessageSearchOngoing()):
    return

  self.clearPendingMessageLink()
  self.clearMessageSearch()
  if fromMessageLink:
    self.pendingMessageLinkId = messageId
    self.messageLinkDeadline = getMonoTime() + initDuration(seconds = MESSAGE_LINK_WAIT_SECONDS)
    if self.messageLinkTimer.h.isNil:
      self.messageLinkTimer = QTimer.create()
      # The seaqt slot outlives the timer; detach it from this module on delete.
      var target = self
      self.detachMessageLinkTimer = proc() = target = nil
      self.messageLinkTimer.onSessionTimeout("message link timeout", proc() =
        if not target.isNil:
          target.onMessageLinkTimer())
    self.messageLinkTimer.start(MESSAGE_LINK_RECHECK_INTERVAL_MS)
    self.checkIfMessageLoadedAndScroll()
    if self.pendingMessageLinkId.len == 0:
      return
  self.requestMessageSearch(messageId, showLoading = not fromMessageLink)

method onGetMessageById*(self: Module, requestId: UUID, messageId: string, message: MessageDto, errorMessage: string) =
  if self.getMessageRequestId != requestId:
    return

  if errorMessage.len > 0:
    if messageId != self.pendingMessageLinkId:
      error "attempted to scroll to a not fetched message", errorMessage, messageId, chatId = self.controller.getMyChatId()
    self.clearMessageSearch()
    return

  if messageId == self.pendingMessageLinkId:
    if message.localChatId.len > 0 and message.localChatId != self.controller.getMyChatId():
      self.clearMessageSearch()
      return
    self.getMessageRequestId = default(UUID)
    self.controller.setSearchedMessageId(messageId)

  if message.contentType == ContentType.ContactIdentityVerification:
    warn "attempted to scroll to a non-visual message", messageId, contentType = $message.contentType
    self.clearMessageSearch()
    return

  self.checkIfMessageLoadedAndScroll()

method fillGaps*(self: Module, messageId: string) =
  self.controller.fillGaps(messageId)

method leaveChat*(self: Module) =
  self.controller.leaveChat()

method onChatMemberUpdated*(self: Module, publicKey: string, memberRole: MemberRole, joined: bool) =
  let chatDto = self.controller.getChatDetails()
  if(chatDto.chatType != ChatType.PrivateGroupChat):
    return

  let myPublicKey = singletonInstance.userProfile.getPubKey()
  if(publicKey != myPublicKey):
    return

  self.updateChatIdentifier()

method onMailserverSynced*(self: Module, syncedFrom: int64) =
  let chatDto = self.controller.getChatDetails()
  if (not chatDto.hasMoreMessagesToRequest(syncedFrom)):
    self.view.model().removeItem(FETCH_MORE_MESSAGES_MESSAGE_ID)

method resendChatMessage*(self: Module, messageId: string): string =
  return self.controller.resendChatMessage(messageId)

method resetNewMessagesMarker*(self: Module) =
  self.firstUnseenMessageState.fetching = true
  self.firstUnseenMessageState.scrollToWhenFetched = false
  self.controller.getAsyncFirstUnseenMessageId()

method resetKeepUnread*(self: Module) =
  self.view.setKeepUnread(false)

method resetAndScrollToNewMessagesMarker*(self: Module) =
  self.firstUnseenMessageState.fetching = true
  self.firstUnseenMessageState.scrollToWhenFetched = true
  self.controller.getAsyncFirstUnseenMessageId()

method removeNewMessagesMarker*(self: Module) =
  self.view.model().setFirstUnseenMessageId("")
  self.view.model().resetNewMessagesMarker()

method markAllMessagesRead*(self: Module) =
  self.view.model().markAllAsSeen()

method markMessagesAsRead*(self: Module, messages: seq[string]) =
  self.view.model().markAsSeen(messages)

method updateCommunityDetails*(self: Module, community: CommunityDto) =
  if community.id == self.getSectionId():
    self.view.setAmIChatAdmin(community.isPrivilegedUser)
    self.view.setIsPinMessageAllowedForMembers(community.adminSettings.pinMessageAllMembersEnabled)
    self.updateThreadDetails()

  for item in self.view.model().items:
    item.linkPreviewModel.setCommunityInfo(community)

proc setChatDetails(self: Module, chatDetails: ChatDto) =
  self.updateThreadDetails()
  self.view.setChatColor(chatDetails.color)
  self.view.setChatIcon(chatDetails.icon)
  self.view.setChatType(chatDetails.chatType.int)

proc updateQuotedImages(self: Module, items: var seq[Item], message: MessageDto) =
  for i in 0 ..< items.len:
    let item = items[i]

    if len(message.quotedMessage.albumImages) > 0 and not message.deleted:
      var quotedAlbumImages = item.quotedMessageAlbumMessageImages
      quotedAlbumImages.add(message.quotedMessage.albumImages)
      item.quotedMessageAlbumMessageImages = quotedAlbumImages

method isFirstUnseenMessageInitialized*(self: Module): bool =
  return self.firstUnseenMessageState.initialized

method onFirstUnseenMessageLoaded*(self: Module, messageId: string) =
  self.view.model().setFirstUnseenMessageId(messageId)
  self.view.model().resetNewMessagesMarker()
  if self.firstUnseenMessageState.scrollToWhenFetched:
    self.scrollToMessage(messageId)
  self.firstUnseenMessageState.initialized = true
  self.firstUnseenMessageState.fetching = false
  self.reevaluateViewLoadingState()

method forceLinkPreviewsLocalData*(self: Module, messageId: string) =
  let item = self.view.model().getItemWithMessageId(messageId)
  debug "forceLinkPreviewsLocalData", messageId, itemFound = $(item != nil)
  if item == nil:
    return
  self.updateLinkPreviewsContacts(item, requestFromMailserver = true)
  self.updateLinkPreviewsCommunities(item, requestFromMailserver = true)

proc updateLinkPreviewsContacts(self: Module, item: Item, requestFromMailserver: bool) =
  for contactId in item.linkPreviewModel.getContactIds().items:
    let contact = self.controller.getContactDetails(contactId)

    if contact.dto.displayName != "":
      item.linkPreviewModel.setContactInfo(contact)

    if not requestFromMailserver:
      continue

    debug "updateLinkPreviewsContacts: contact not found, requesting from mailserver", contactId
    item.linkPreviewModel.onContactDataRequested(contactId)
    self.controller.requestContactInfo(contactId)

proc updateLinkPreviewsCommunities(self: Module, item: Item, requestFromMailserver: bool) =
  for communityId, url in item.linkPreviewModel.getCommunityLinks().pairs:
    let community {.cursor.} = self.controller.getCommunityById(communityId)
    if community.id != "":
      item.linkPreviewModel.setCommunityInfo(community)

    if not requestFromMailserver:
      continue

    debug "updateLinkPreviewsCommunites: requesting from mailserver", communityId
    let urlData = self.controller.parseSharedUrl(url)
    item.linkPreviewModel.onCommunityInfoRequested(communityId)
    self.controller.requestCommunityInfo(communityId, useDatabase = false, initDuration(minutes = 10))
