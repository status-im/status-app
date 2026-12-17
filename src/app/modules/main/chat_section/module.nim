import nimqml, tables, chronicles, json, sequtils, strutils, std/strformat, sugar, marshal, std/sets
from seaqt/qtimer import QTimer, create, setSingleShot, start, stop, isActive

import io_interface
import app/core/session_timer
import ../io_interface as delegate_interface
import view, controller, active_item
import model as chats_model
import item as chat_item
import pending_navigation

import app/modules/shared_models/message_item as member_msg_item
import app/modules/shared_models/message_model as member_msg_model
import app/modules/shared_models/user_item as user_item
import app/modules/shared_models/user_model as user_model
import app/modules/shared_models/[token_permissions_model, token_permission_item, token_criteria_item, token_criteria_model, token_permission_chat_list_model, contacts_utils]
import app/modules/shared_models/community_roster_model
import app/modules/shared_models/[member_model, member_item]
import admin_members

import chat_content/module as chat_content_module

import app/global/global_singleton
import app/global/app_signals
import app/core/eventemitter
import app/core/held_resource_qtimer
import app/core/unique_event_emitter
import app/core/notifications/details as notification_details
import app_service/common/types
from app_service/service/community/dto/community import MutedType
import app_service/common/utils as service_common_utils
import app_service/service/settings/service as settings_service
import app_service/service/node_configuration/service as node_configuration_service
import app_service/service/contacts/service as contact_service
import app_service/service/chat/service as chat_service
import app_service/service/network/service as network_service
import app_service/service/community/service as community_service
import app_service/service/message/service as message_service
import app_service/service/mailservers/service as mailservers_service
import app_service/service/wallet_account/service as wallet_account_service
import app_service/service/token/service as token_service
import app_service/service/community_tokens/service as community_tokens_service
import app_service/service/shared_urls/service as shared_urls_service
import app_service/service/contacts/dto/contacts as contacts_dto
import app/core/signals/types

export io_interface

logScope:
  topics = "chat-section-module"

type
  Module* = ref object of io_interface.AccessInterface
    delegate: delegate_interface.AccessInterface
    view: View
    viewVariant: QVariant
    controller: Controller
    chatContentModules: OrderedTable[string, chat_content_module.AccessInterface]
    moduleLoaded: bool
    chatsLoaded: bool
    pendingNavigation: ChatNavigation
    pendingOneToOneChatId: string
    # defers the first-activation model build off the tap handler (seaqt
    # QTimer, auto-destroyed via =destroy)
    initialBuildTimer: QTimer
    # services retained so thread sub-channels can be created on demand
    events: EventEmitter
    settingsService: settings_service.Service
    nodeConfigurationService: node_configuration_service.Service
    contactService: contact_service.Service
    chatService: chat_service.Service
    communityService: community_service.Service
    messageService: message_service.Service
    mailserversService: mailservers_service.Service
    sharedUrlsService: shared_urls_service.Service
    threadChatIds: HashSet[string]
    pendingThreadId: string
    pendingThreadParentChatId: string
    pendingThreadPresentation: string
    pendingThreadMessageId: string
    pendingThreadNavigation: bool
    pendingThreadRefreshRequested: bool
    lastAppliedActiveItemId: string
    # the user opened the landing page: no chat is made active behind it
    landingPageChosen: bool
    # community sections only: the on-demand member roster and its holders
    roster: CommunityRosterModel
    rosterVariant: QVariant
    rosterHolders: HeldResource
    # the service reports the outcome of the latest roster load only
    rosterLoadGeneration: int
    # admin settings only: requests to join, banned and awaiting-address members
    adminMembers: member_model.Model
    adminMembersVariant: QVariant
    adminMembersState: AdminMembers

# Forward declaration
proc clearPendingThreadRestore(self: Module, clearSettings: bool)
proc activateItem(self: Module, itemId: string, landingPageChosen: bool)

proc buildChatSectionUI(
  self: Module,
  communityId: string,
  chats: seq[ChatDto],
  events: UniqueUUIDEventEmitter,
  settingsService: settings_service.Service,
  nodeConfigurationService: node_configuration_service.Service,
  contactService: contact_service.Service,
  chatService: chat_service.Service,
  communityService: community_service.Service,
  messageService: message_service.Service,
  mailserversService: mailservers_service.Service,
  sharedUrlsService: shared_urls_service.Service,
)
proc reevaluateRequiresTokenPermissionToJoin(self: Module)
proc changeCanPostValues*(self: Module, chatId: string, canPost, canView, canPostReactions, viewersCanPostReactions: bool)
proc updateChannelPermissionViewData*(self: Module, chatId: string,
  viewOnlyPermissions, viewAndPostPermissions: ViewOnlyOrViewAndPostPermissionsResponseDto)
method onCommunityCheckPermissionsToJoinResponse*(self: Module, checkPermissionsToJoinResponse: CheckPermissionsToJoinResponseDto)
method onCommunityCheckChannelPermissionsResponse*(self: Module, chatId: string, checkChannelPermissionsResponse: CheckChannelPermissionsResponseDto, failed: bool)
method onCommunityCheckAllChannelsPermissionsResponse*(self: Module, checkAllChannelsPermissionsResponse: CheckAllChannelsPermissionsResponseDto)
method addOrUpdateChat(self: Module,
    chat: ChatDto,
    communityId: string,
    belongsToCommunity: bool,
    events: UniqueUUIDEventEmitter,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    sharedUrlsService: shared_urls_service.Service,
    setChatAsActive: bool = true,
    insertIntoModel: bool = true,
    isSectionBuild: bool = false,
  ): ChatItem
proc updateParentBadgeNotifications(self: Module)
proc setupRoster(self: Module)

proc newModule*(
    delegate: delegate_interface.AccessInterface,
    events: EventEmitter,
    sectionId: string,
    isCommunity: bool,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    walletAccountService: wallet_account_service.Service,
    tokenService: token_service.Service,
    communityTokensService: community_tokens_service.Service,
    sharedUrlsService: shared_urls_service.Service,
    networkService: network_service.Service,
  ): Module =
  result = Module()
  result.delegate = delegate
  result.controller = controller.newController(result, sectionId, isCommunity, events, settingsService,
    nodeConfigurationService, contactService, chatService, communityService, messageService,
    mailserversService, walletAccountService, tokenService, communityTokensService, sharedUrlsService, networkService)
  result.view = view.newView(result)
  result.viewVariant = newQVariant(result.view)
  result.moduleLoaded = false
  result.chatsLoaded = false

  result.events = events
  result.settingsService = settingsService
  result.nodeConfigurationService = nodeConfigurationService
  result.contactService = contactService
  result.chatService = chatService
  result.communityService = communityService
  result.messageService = messageService
  result.mailserversService = mailserversService
  result.sharedUrlsService = sharedUrlsService
  result.threadChatIds = initHashSet[string]()
  result.pendingThreadId = ""
  result.pendingThreadParentChatId = ""
  result.pendingThreadPresentation = ""
  result.pendingThreadMessageId = ""
  result.lastAppliedActiveItemId = ""

  result.chatContentModules = initOrderedTable[string, chat_content_module.AccessInterface]()
  if isCommunity:
    result.setupRoster()

proc rosterContact(self: Module, pubKey: string): RosterContact =
  if pubKey == singletonInstance.userProfile.getPubKey():
    let ensName = singletonInstance.userProfile.getPreferredName()
    return RosterContact(
      known: true,
      displayName: singletonInstance.userProfile.getDisplayName(),
      ensName: ensName,
      ensVerified: ensName.len > 0,
      alias: singletonInstance.userProfile.getUsername(),
      icon: singletonInstance.userProfile.getThumbnailImage(),
    )
  let details = self.controller.cachedContact(pubKey)
  if details.isNil:
    return
  toRosterContact(details[])

proc rosterOrderInputs(self: Module): RosterOrderInputs =
  ## Online members and contacts-cache names for the roster load worker's sort.
  self.roster.captureOrderChanges()
  result.online = self.controller.onlinePubKeys()
  let myPubKey = singletonInstance.userProfile.getPubKey()
  if toOnlineStatus(self.controller.getStatusForContactWithId(myPubKey).statusType) == OnlineStatus.Online:
    result.online.add myPubKey
  for pubKey in self.controller.statusGoContactKeys():
    result.names[pubKey] = self.rosterContact(pubKey).names
  result.names[myPubKey] = self.rosterContact(myPubKey).names

proc setupRoster(self: Module) =
  let m = self
  self.roster = newCommunityRosterModel(RosterLookups(
    myPubKey: singletonInstance.userProfile.getPubKey(),
    contact: proc(pubKey: string): RosterContact = m.rosterContact(pubKey),
    onlineStatus: proc(pubKey: string): OnlineStatus =
      toOnlineStatus(m.controller.getStatusForContactWithId(pubKey).statusType),
    contactImageUrl: proc(pubKey: string, imageClock: uint64): string =
      m.controller.contactImageUrl(pubKey, imageClock),
  ), self.controller.getMySectionId())
  self.rosterVariant = newQVariant(self.roster)
  self.adminMembers = member_model.newModel()
  self.adminMembersVariant = newQVariant(self.adminMembers)
  self.adminMembersState = newAdminMembers(self.adminMembers)
  self.rosterHolders = newHeldResourceWithQTimers("community roster",
    onLoad = proc(generation: int) =
      m.rosterLoadGeneration = generation
      m.controller.loadCommunityRoster(proc(): RosterOrderInputs = m.rosterOrderInputs()),
    onDrop = proc() =
      m.controller.releaseCommunityRoster()
      m.roster.clear()
      debug "community roster released", sectionId = m.controller.getMySectionId()
  )

proc currentUserWalletContainsAddress(self: Module, address: string): bool =
  if (address.len == 0):
    return false
  let accounts = self.controller.getWalletAccounts()
  for acc in accounts:
    if (acc.address == address):
      return true
  return false

# TODO: duplicates in chats and messages
proc buildCommunityMemberMessageItem(self: Module, message: MessageDto): member_msg_item.Item =
  let contactDetails = self.controller.getContactDetails(message.`from`)
  var quotedMessageAuthorDetails = ContactDetails()
  if message.quotedMessage.`from` != "":
    if message.`from` == message.quotedMessage.`from`:
      quotedMessageAuthorDetails = contactDetails
    else:
      quotedMessageAuthorDetails = self.controller.getContactDetails(message.quotedMessage.`from`)

  var transactionContract = message.transactionParameters.contract
  var transactionValue = message.transactionParameters.value
  var isCurrentUser = contactDetails.isCurrentUser
  if message.contentType == ContentType.Transaction:
    (transactionContract, transactionValue) = self.controller.getTransactionDetails(message)
    if message.transactionParameters.fromAddress != "":
      isCurrentUser = self.currentUserWalletContainsAddress(message.transactionParameters.fromAddress)

  return member_msg_model.createMessageItemFromDtos(
    message,
    message.communityId,
    contactDetails,
    isCurrentUser,
    clearText = message.text,
    albumImages = @[],
    albumMessageIds = @[],
    deletedByContactDetails = ContactDetails(),
    quotedMessageAuthorDetails,
    transactionContract,
    transactionValue,
  )

method delete*(self: Module) =
  if not self.rosterHolders.isNil:
    self.rosterHolders.dispose()
    self.controller.releaseCommunityRoster()
    self.rosterVariant.delete
    self.adminMembersVariant.delete
  self.controller.delete
  self.view.delete
  self.viewVariant.delete
  for cModule in self.chatContentModules.values:
    cModule.delete
  self.chatContentModules.clear

method isCommunity*(self: Module): bool =
  return self.controller.isCommunity()

method getMySectionId*(self: Module): string =
  return self.controller.getMySectionId()

proc getUserMemberRole(self: Module, members: seq[ChatMember]): MemberRole =
  for m in members:
    if m.id == singletonInstance.userProfile.getPubKey():
      return m.role
  return MemberRole.None

proc addSubmodule(
    self: Module,
    chatId: string,
    belongToCommunity: bool,
    isUsersListAvailable: bool,
    events: EventEmitter,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    sharedUrlsService: shared_urls_service.Service,
  ) =
  self.chatContentModules[chatId] = chat_content_module.newModule(self, events, self.controller.getMySectionId(), chatId,
    belongToCommunity, isUsersListAvailable, settingsService, nodeConfigurationService, contactService, chatService, communityService,
    messageService, mailserversService, sharedUrlsService)

proc removeSubmodule(self: Module, chatId: string) =
  if(not self.chatContentModules.contains(chatId)):
    return
  self.chatContentModules.del(chatId)

proc updateThreadsBadgeNotifications(self: Module, parentChatIds: seq[string])

proc createThreadItem(self: Module, parentItem: ChatItem, parentChatId: string, threadId: string,
    threadName: string, hasUnreadMessages: bool, notificationsCount: int, archived: bool,
    muted: bool, followed: bool): ChatItem =
  return chat_item.initChatItem(
    id = threadId,
    name = threadName,
    usesDefaultName = false,
    icon = parentItem.icon,
    color = parentItem.color,
    emoji = parentItem.emoji,
    description = "",
    `type` = parentItem.`type`,
    parentItem.memberRole,
    lastMessageTimestamp = 0,
    lastMessageUnparsedText = "",
    hasUnreadMessages = hasUnreadMessages,
    notificationsCount = notificationsCount,
    muted = muted,
    blocked = false,
    active = false,
    position = parentItem.position,
    categoryId = parentItem.categoryId,
    categoryPosition = parentItem.categoryPosition,
    categoryOpened = parentItem.categoryOpened,
    canPost = parentItem.canPost,
    canView = parentItem.canView,
    canPostReactions = parentItem.canPostReactions,
    viewersCanPostReactions = parentItem.viewersCanPostReactions,
    hideIfPermissionsNotMet = parentItem.hideIfPermissionsNotMet,
    isThread = true,
    parentChatId = parentChatId,
    sortTimestamp = parentItem.lastMessageTimestamp,
    archived = archived,
    followed = followed,
  )

proc ensureThreadContentModule(self: Module, threadItem: ChatItem) =
  if not threadItem.isThread or self.chatContentModules.contains(threadItem.id):
    return

  let isUsersListAvailable = threadItem.`type` != ChatType.OneToOne.int
  self.chatContentModules[threadItem.id] = chat_content_module.newModule(
    self, self.events, self.controller.getMySectionId(), threadItem.parentChatId,
    self.controller.isCommunity(), isUsersListAvailable, self.settingsService, self.nodeConfigurationService,
    self.contactService, self.chatService, self.communityService, self.messageService,
    self.mailserversService, self.sharedUrlsService, threadId = threadItem.id)


proc addCategoryItem(self: Module, category: Category, memberRole: MemberRole, communityId: string, insertIntoModel: bool = true): ChatItem =
  let hasUnreadMessages = self.controller.categoryHasUnreadMessages(communityId, category.id)
  result = chat_item.initChatItem(
        id = category.id,
        category.name,
        usesDefaultName = false,
        icon = "",
        color = "",
        emoji = "",
        description = "",
        `type` = chat_item.CATEGORY_TYPE,
        memberRole,
        lastMessageTimestamp = 0,
        lastMessageUnparsedText = "",
        hasUnreadMessages,
        notificationsCount = 0,
        muted = false,
        blocked = false,
        active = false,
        position = -1, # Set position as -1, so that the Category Item is on top of its Channels
        category.id,
        category.position,
        categoryOpened = not category.collapsed,
        hideIfPermissionsNotMet = false,
        missingEncryptionKey = false,
        permissionsCheckOngoing = false,
      )

  if insertIntoModel:
    self.view.chatsModel().appendItem(result)

proc buildChatSectionUI(
    self: Module,
    communityId: string,
    chats: seq[ChatDto],
    events: UniqueUUIDEventEmitter,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    sharedUrlsService: shared_urls_service.Service,
  ) =
  # a chat requested before the build (deep link / switchTo while the build
  # was still pending) wins over the restored last-open chat
  let chatIds = chats.mapIt(it.id)
  var sectionLastOpenChat = self.controller.getActiveChatId()
  if sectionLastOpenChat == "":
    sectionLastOpenChat = singletonInstance.localAccountSettings.getSectionLastOpenChat(self.controller.getMySectionId())
    if self.pendingNavigation.chatId notin chatIds:
      let lastThread = parseLastSectionThread(singletonInstance.localAccountSettings.getSectionLastOpenThread(
        self.controller.getMySectionId()))
      if lastThread.threadId.len > 0:
        self.pendingThreadId = lastThread.threadId
        self.pendingThreadParentChatId = lastThread.parentChatId
        self.pendingThreadPresentation = lastThread.presentation
        sectionLastOpenChat = lastThread.parentChatId
  let queuedThreadLink = self.pendingNavigation.threadId.len > 0 and self.pendingNavigation.messageId.len == 0
  let queuedMessageLink = self.pendingNavigation.fromMessageLink
  let selfChatId = if self.controller.isCommunity(): "" else: self.controller.getMySectionId()
  let navigation = self.pendingNavigation.resolveInitialNavigation(
    chatIds, sectionLastOpenChat, selfChatId)
  var items: seq[ChatItem] = @[]
  let community {.cursor.} = self.controller.getCommunityById(communityId)
  for categoryDto in community.categories:
    # Add items for the categories. We use a special type to identify categories
    items.add(self.addCategoryItem(categoryDto, community.memberRole, communityId))

  for chatDto in chats:
    # Add an empty chat item that has the category info
    items.add(self.addOrUpdateChat(
      chatDto,
      communityId,
      belongsToCommunity = chatDto.communityId.len > 0,
      events,
      settingsService,
      nodeConfigurationService,
      contactService,
      chatService,
      communityService,
      messageService,
      mailserversService,
      sharedUrlsService,
      setChatAsActive = false,
      insertIntoModel = false,
      isSectionBuild = true,
    ))

  self.view.chatsModel.setData(items)
  self.activateItem(navigation.chatId, landingPageChosen = false)
  if navigation.threadId.len > 0:
    if not self.openCommunityChatAndScrollToMessage(navigation.chatId, navigation.messageId, navigation.threadId):
      error "failed to navigate to thread after initial chat build", chatId = navigation.chatId,
        threadId = navigation.threadId
      if queuedThreadLink:
        self.events.emit(SIGNAL_THREAD_LINK_FAILED, Args())
  elif queuedThreadLink:
    self.events.emit(SIGNAL_THREAD_LINK_FAILED, Args())
  elif queuedMessageLink:
    if not navigation.fromMessageLink or not self.openCommunityChatAndScrollToMessage(
        navigation.chatId, navigation.messageId, fromMessageLink = true):
      self.events.emit(SIGNAL_MESSAGE_LINK_FAILED, Args())
  elif navigation.messageId.len > 0:
    self.chatContentModules[navigation.chatId].scrollToMessage(navigation.messageId)
  self.controller.loadChatThreadsForChats(chatIds)

proc createItemFromPublicKey(self: Module, publicKey: string): UserItem =
  let contactDetails = self.controller.getContactDetails(publicKey)

  return createItemFromDto(
    contactDetails,
    toOnlineStatus(self.controller.getStatusForContactWithId(publicKey).statusType),
    contactRequest = ContactRequestState.None,
  )

proc initContactRequestsModel(self: Module) =
  var contactsWhoAddedMe: seq[UserItem]
  let contacts = self.controller.getContacts(ContactsGroup.IncomingPendingContactRequests)
  for c in contacts:
    let item = self.createItemFromPublicKey(c.id)
    contactsWhoAddedMe.add(item)

  self.view.contactRequestsModel().addItems(contactsWhoAddedMe)

proc rebuildCommunityTokenPermissionsModel(self: Module) =
  var tokenPermissionsItems: seq[TokenPermissionItem] = @[]

  let community {.cursor.} = self.controller.getMyCommunity()
  for _, tokenPermission in community.tokenPermissions:
    let chats = community.getCommunityChats(tokenPermission.chatIds)
    let tokenPermissionItem = buildTokenPermissionItem(tokenPermission, chats)
    tokenPermissionsItems.add(tokenPermissionItem)

  self.view.tokenPermissionsModel().setItems(tokenPermissionsItems)
  self.reevaluateRequiresTokenPermissionToJoin()

proc reevaluateRequiresTokenPermissionToJoin(self: Module) =
  var joinPermissionsChanged = false
  let community {.cursor.} = self.controller.getMyCommunity()
  for _, tokenPermission in community.tokenPermissions:
    if tokenPermission.`type` == TokenPermissionType.BecomeMember or
        tokenPermission.`type` == TokenPermissionType.BecomeAdmin or
        tokenPermission.`type` == TokenPermissionType.BecomeTokenMaster:
      joinPermissionsChanged = true
      break
  self.view.setRequiresTokenPermissionToJoin(joinPermissionsChanged)

proc initCommunityTokenPermissionsModel(self: Module) =
  self.rebuildCommunityTokenPermissionsModel()

proc convertPubKeysToJson(self: Module, pubKeys: string): seq[string] =
  return map(parseJson(pubKeys).getElems(), proc(x:JsonNode):string = x.getStr)

proc showPermissionUpdateNotification(self: Module, community: CommunityDto, tokenPermission: CommunityTokenPermissionDto): bool =
  return tokenPermission.state == TokenPermissionState.Approved and (community.isControlNode or not tokenPermission.isPrivate) and community.isMember

method load*(self: Module, buildChats: bool = false) =
  self.controller.init()
  if buildChats:
    self.controller.getChatsAndBuildUI()

  self.view.load()

method onChatsLoaded*(
    self: Module,
    communityId: string,
    chats: seq[ChatDto],
    events: UniqueUUIDEventEmitter,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    sharedUrlsService: shared_urls_service.Service,
  ) =
  self.chatsLoaded = true

  self.buildChatSectionUI(communityId, chats, events, settingsService, nodeConfigurationService,
    contactService, chatService, communityService, messageService, mailserversService, sharedUrlsService)

  if self.pendingOneToOneChatId.len > 0:
    let chatId = self.pendingOneToOneChatId
    self.pendingOneToOneChatId = ""
    if self.chatContentModules.hasKey(chatId):
      self.setActiveItem(chatId)
    else:
      self.controller.createOneToOneChat("", chatId, "")

  if not self.controller.isCommunity():
    # we do this only in case of chat section (not in case of communities)
    self.initContactRequestsModel()
  else:
    self.view.setAmIMember(self.controller.getCommunityById(communityId).joined)
    self.view.setWaitingOnNewCommunityOwnerToConfirmRequestToRejoin(self.controller.waitingOnNewCommunityOwnerToConfirmRequestToRejoin(communityId))
    var requestToJoinState = RequestToJoinState.None
    if self.controller.isMyCommunityRequestPending():
      requestToJoinState = RequestToJoinState.Requested

    self.view.setRequestToJoinState(requestToJoinState)
    self.initCommunityTokenPermissionsModel()

  let activeChatId = self.controller.getActiveChatId()
  let isCurrentSectionActive = self.controller.getIsCurrentSectionActive()
  if isCurrentSectionActive:
    for chatId, cModule in self.chatContentModules:
      if chatId == activeChatId:
        cModule.onMadeActive()

  # The QML section chrome may have finished incubating before this deferred
  # build. Only now is its model safe to reveal.
  self.view.setChatsLoaded()

proc checkIfModuleDidLoad(self: Module) =
  if self.moduleLoaded:
    return

  for cModule in self.chatContentModules.values:
    if(not cModule.isLoaded()):
      return

  self.moduleLoaded = true
  if(self.controller.isCommunity()):
    self.delegate.communitySectionDidLoad()
  else:
    self.delegate.chatSectionDidLoad()

method isLoaded*(self: Module): bool =
  return self.moduleLoaded

method getRosterModel*(self: Module): QVariant =
  if self.rosterVariant.isNil:
    return newQVariant()
  return self.rosterVariant

method onCommunityRosterLoaded*(self: Module, snapshot: sink RosterSnapshot, deltas: seq[RosterDelta]) =
  if self.roster.isNil:
    return
  if not self.rosterHolders.isNil:
    self.rosterHolders.onLoadSucceeded(self.rosterLoadGeneration)
  self.roster.load(snapshot)
  for delta in deltas:
    self.roster.applyDelta(delta)
  debug "community roster loaded", sectionId = self.controller.getMySectionId(),
    members = self.roster.getCount(), heldDeltas = deltas.len

method onCommunityRosterChanged*(self: Module, deltas: seq[RosterDelta]) =
  if self.roster.isNil:
    return
  for delta in deltas:
    self.roster.applyDelta(delta)

method onCommunityRosterLoadFailed*(self: Module) =
  if not self.rosterHolders.isNil:
    self.rosterHolders.onLoadFailed(self.rosterLoadGeneration)

method onRosterMediaServerStarted*(self: Module) =
  if not self.roster.isNil:
    self.roster.iconsChanged()

method onAppBackgrounded*(self: Module) =
  if not self.rosterHolders.isNil:
    self.rosterHolders.onBackgrounded()

method onAppForegrounded*(self: Module) =
  if not self.rosterHolders.isNil:
    self.rosterHolders.onForegrounded()

proc refreshRosterContact(self: Module, pubKey: string) =
  if self.roster.isNil:
    return
  self.roster.contactChanged(pubKey)
  if self.adminMembers.hasMember(pubKey):
    let contactDetails = self.controller.getContactDetails(pubKey)
    self.adminMembers.updateItem(
      pubKey = pubKey,
      displayName = contactDetails.dto.displayName,
      ensName = contactDetails.dto.name,
      isEnsVerified = contactDetails.dto.ensVerified,
      localNickname = contactDetails.dto.localNickname,
      alias = contactDetails.dto.alias,
      icon = contactDetails.icon,
      isContact = contactDetails.dto.isContact,
      isBlocked = contactDetails.dto.isBlocked,
      trustStatus = contactDetails.dto.trustStatus,
      contactRequest = toContactStatus(contactDetails.dto.contactRequestState),
    )

method holdRoster*(self: Module) =
  if not self.rosterHolders.isNil:
    self.rosterHolders.acquire()

method releaseRosterHold*(self: Module) =
  if not self.rosterHolders.isNil:
    self.rosterHolders.release()

method getAdminMembersModel*(self: Module): QVariant =
  if self.adminMembersVariant.isNil:
    return newQVariant()
  return self.adminMembersVariant

method refreshAdminMembers*(self: Module, membership: AdminMembership,
    buildItem: proc(entry: AdminMemberEntry): MemberItem) =
  if self.roster.isNil:
    return
  let roster = self.roster
  discard self.adminMembersState.refresh(membership, buildItem,
    proc(states: Table[string, MembershipRequestState]) = roster.setMembershipStates(states))

method isAdminMembersLoaded*(self: Module): bool =
  not self.adminMembersState.isNil and self.adminMembersState.isLoaded()

method releaseAdminMembers*(self: Module) =
  if not self.adminMembersState.isNil:
    self.adminMembersState.release()

method addAdminMember*(self: Module, item: MemberItem) =
  if self.isAdminMembersLoaded() and not self.adminMembers.hasMember(item.pubKey):
    self.adminMembers.addItem(item)
    self.adminMembersState.invalidate()

method removeAdminMember*(self: Module, pubKey: string) =
  if self.isAdminMembersLoaded():
    self.adminMembers.removeItemById(pubKey)
    self.adminMembersState.invalidate()

method setAdminMemberLoading*(self: Module, pubKey: string, declining: bool, loading: bool) =
  if not self.isAdminMembersLoaded():
    return
  if declining:
    self.adminMembers.updateDeclineLoadingState(pubKey, loading)
  else:
    self.adminMembers.updateLoadingState(pubKey, loading)

method hasAdminMember*(self: Module, pubKey: string): bool =
  self.isAdminMembersLoaded() and self.adminMembers.hasMember(pubKey)

method updateMembershipStatus*(self: Module, pubKey: string, state: MembershipRequestState) =
  if self.roster.isNil:
    return
  self.roster.setMembershipState(pubKey, state)
  if self.isAdminMembersLoaded():
    self.adminMembers.updateMembershipStatus(pubKey, state)
    self.adminMembersState.invalidate()

method setMembersAirdropAddresses*(self: Module, addresses: Table[string, string]) =
  if self.roster.isNil:
    return
  for pubKey, address in addresses.pairs:
    self.roster.setAirdropAddress(pubKey, address)

method viewDidLoad*(self: Module) =
  self.checkIfModuleDidLoad()

method chatContentDidLoad*(self: Module) =
  self.checkIfModuleDidLoad()

method getActiveChatId*(self: Module): string =
  self.controller.getActiveChatId()

proc activateItem(self: Module, itemId: string, landingPageChosen: bool) =
  # Explicit channel selection supersedes a queued link navigation.
  self.pendingNavigation.clear()
  if self.pendingThreadNavigation:
    self.clearPendingThreadRestore(clearSettings = false)
  self.landingPageChosen = landingPageChosen
  self.controller.setActiveItem(itemId)

method setActiveItem*(self: Module, itemId: string) =
  # an empty id from outside the module is the user opening the landing page
  self.activateItem(itemId, landingPageChosen = itemId.len == 0)

method isChatThread*(self: Module, chatId: string): bool =
  return self.threadChatIds.contains(chatId)

method openThreadPanel*(self: Module, threadId: string, threadName: string,
    parentChatId: string) =
  let threadItem = self.view.chatsModel().getItemById(threadId)
  if threadItem.isNil or not threadItem.isThread or threadItem.parentChatId != parentChatId:
    error "openThreadPanel: unknown thread", threadId, parentChatId
    return

  self.pendingNavigation.clear()
  if self.pendingThreadNavigation:
    self.clearPendingThreadRestore(clearSettings = false)
  self.ensureThreadContentModule(threadItem)
  self.view.setOpenThread(threadId, threadName, parentChatId)
  singletonInstance.localAccountSettings.setSectionLastOpenThread(
    self.controller.getMySectionId(), threadId, parentChatId, THREAD_PRESENTATION_SIDE_PANEL)

method closeThreadPanel*(self: Module) =
  if self.view.getOpenThreadId().len == 0:
    return
  self.view.setOpenThread("", "", "")
  singletonInstance.localAccountSettings.removeSectionLastOpenThread(
    self.controller.getMySectionId())

method openThreadAsChat*(self: Module, parentChatId: string, threadId: string, threadName: string, parentMessageId: string,
    setActive: bool = false, hasUnreadMessages: bool = false, notificationsCount: int = 0) =
  if threadId.len == 0:
    return

  if self.controller.getThreadById(parentChatId, threadId).deleted:
    return

  # If the thread row already exists, just update it and activate it if needed.
  if not self.view.chatsModel().getItemById(threadId).isNil:
    self.view.chatsModel().changeMutedOnItemById(threadId, self.controller.getThreadById(parentChatId, threadId).muted)
    self.view.chatsModel().updateFollowedById(threadId, self.controller.getThreadById(parentChatId, threadId).followed)
    self.view.chatsModel().updateNotificationsForItemById(threadId, hasUnreadMessages, notificationsCount)
    if self.chatContentModules.contains(threadId):
      self.chatContentModules[threadId].onNotificationsUpdated(hasUnreadMessages, notificationsCount)
    if setActive:
      self.setActiveItem(threadId)
    return

  let parentItem = self.view.chatsModel().getItemById(parentChatId)
  if parentItem.isNil:
    error "openThreadAsChat: unknown parent chat", parentChatId, methodName="openThreadAsChat"
    return

  let parentIndex = self.view.chatsModel().getItemIdxById(parentChatId)
  if parentIndex == -1:
    error "openThreadAsChat: unknown parent chat index", parentChatId, methodName="openThreadAsChat"
    return

  let thread = self.controller.getThreadById(parentChatId, threadId)
  let threadItem = self.createThreadItem(parentItem, parentChatId, threadId, threadName,
    hasUnreadMessages, notificationsCount, thread.archived, thread.muted, thread.followed)
  self.view.chatsModel().appendItemAfterParent(threadItem, parentIndex)
  self.threadChatIds.incl(threadId)
  if setActive:
    self.setActiveItem(threadId)

proc clearPendingThreadRestore(self: Module, clearSettings: bool) =
  self.pendingThreadId = ""
  self.pendingThreadParentChatId = ""
  self.pendingThreadPresentation = ""
  self.pendingThreadMessageId = ""
  self.pendingThreadNavigation = false
  self.pendingThreadRefreshRequested = false
  if clearSettings:
    singletonInstance.localAccountSettings.removeSectionLastOpenThread(
      self.controller.getMySectionId())

proc failPendingThreadNavigation(self: Module) =
  let notify = self.pendingThreadNavigation and self.pendingThreadMessageId.len == 0
  self.clearPendingThreadRestore(clearSettings = false)
  if notify:
    self.events.emit(SIGNAL_THREAD_LINK_FAILED, Args())

method requestThreadLinkRefresh*(self: Module, chatId: string) {.base.} =
  self.controller.refreshChatThreadsForLink(chatId)

method onChatThreadsInvalidated*(self: Module, chatId: string) =
  if self.pendingNavigation.chatId == chatId and self.pendingNavigation.threadId.len > 0:
    let notify = self.pendingNavigation.messageId.len == 0
    self.pendingNavigation.clear()
    if notify:
      self.events.emit(SIGNAL_THREAD_LINK_FAILED, Args())
  if self.pendingThreadNavigation and self.pendingThreadParentChatId == chatId:
    self.failPendingThreadNavigation()

method onChatThreadsForChatsLoaded*(self: Module, threads: seq[ThreadDto],
    completedChatIds: seq[string], summariesLoaded: bool = false) =
  if not self.chatsLoaded:
    return

  var threadsByChat = initOrderedTable[string, seq[ThreadDto]]()
  for thread in threads:
    if thread.threadId.len == 0 or thread.parentMessageId.len == 0:
      continue
    # The signal is global; other sections' chats are none of our business.
    if not self.doesTopLevelChatExist(thread.chatId):
      continue
    threadsByChat.mgetOrPut(thread.chatId, @[]).add(thread)

  for parentChatId, parentThreads in threadsByChat:
    let parentItem = self.view.chatsModel().getItemById(parentChatId)
    if parentItem.isNil:
      continue

    var items: seq[ChatItem] = @[]
    var pendingThreadIds = initHashSet[string]()
    for thread in parentThreads:
      if thread.deleted:
        if self.pendingThreadId == thread.threadId:
          self.clearPendingThreadRestore(clearSettings = true)
        if self.view.getOpenThreadId() == thread.threadId:
          self.closeThreadPanel()
        if self.controller.getActiveChatId() == thread.threadId:
          self.setActiveItem(parentChatId)
        self.view.chatsModel().removeItemById(thread.threadId)
        self.threadChatIds.excl(thread.threadId)
        # Cached modules also receive the tombstone, clearing loaded replies
        # and rejecting subsequent operations.
        continue
      if not self.view.chatsModel().getItemById(thread.threadId).isNil:
        self.view.chatsModel().updateArchivedById(thread.threadId, thread.archived)
        self.view.chatsModel().changeMutedOnItemById(thread.threadId, thread.muted)
        self.view.chatsModel().updateFollowedById(thread.threadId, thread.followed)
        self.view.renameThreadItem(thread.threadId, thread.name)
        if self.view.getOpenThreadId() == thread.threadId:
          self.view.setOpenThread(thread.threadId, thread.name, parentChatId)
        self.view.chatsModel().updateNotificationsForItemById(thread.threadId,
          thread.unviewedMessagesCount > 0, thread.unviewedMentionsCount)
        if self.chatContentModules.contains(thread.threadId):
          self.chatContentModules[thread.threadId].onThreadRenamed(thread.name)
          self.chatContentModules[thread.threadId].onNotificationsUpdated(
            thread.unviewedMessagesCount > 0, thread.unviewedMentionsCount)
        continue
      if pendingThreadIds.contains(thread.threadId):
        continue
      pendingThreadIds.incl(thread.threadId)
      items.add(self.createThreadItem(parentItem, parentChatId, thread.threadId, thread.name,
        thread.unviewedMessagesCount > 0, thread.unviewedMentionsCount, thread.archived, thread.muted, thread.followed))

    self.view.chatsModel().appendItemsAfterParent(items, parentChatId)
    for item in items:
      self.threadChatIds.incl(item.id)

  if threadsByChat.len > 0:
    self.updateThreadsBadgeNotifications(toSeq(threadsByChat.keys))

  let pendingNavigation = self.pendingThreadNavigation
  let pendingMessageNavigation = self.pendingThreadMessageId.len > 0
  let pendingThreadUpdated = (pendingNavigation or pendingMessageNavigation) and completedChatIds.len == 0 and threads.anyIt(
    it.chatId == self.pendingThreadParentChatId and it.threadId == self.pendingThreadId)
  if self.pendingThreadId.len == 0 or
      (self.pendingThreadParentChatId notin completedChatIds and not pendingThreadUpdated):
    return

  if pendingNavigation and self.pendingThreadMessageId.len == 0 and
      self.pendingThreadParentChatId in completedChatIds and not threads.anyIt(
        it.chatId == self.pendingThreadParentChatId and it.threadId == self.pendingThreadId and
          it.parentMessageId.len > 0):
    if not self.pendingThreadRefreshRequested:
      # A cached list may predate a shared link. Refresh once, coalescing with
      # an in-flight summary request, before reporting the thread unavailable.
      self.pendingThreadRefreshRequested = true
      self.requestThreadLinkRefresh(self.pendingThreadParentChatId)
    elif summariesLoaded:
      warn "Unable to resolve thread link"
      self.failPendingThreadNavigation()
    # A lightweight completion cannot settle the forced summary refresh.
    return

  let threadItem = self.view.chatsModel().getItemById(self.pendingThreadId)
  if threadItem.isNil or not threadItem.isThread or
      threadItem.parentChatId != self.pendingThreadParentChatId:
    # A cached list may predate a search result or notification. Wait for its metadata
    # without discarding the previously saved thread.
    if not pendingNavigation:
      self.clearPendingThreadRestore(clearSettings = true)
    elif self.pendingThreadMessageId.len == 0 and self.pendingThreadParentChatId in completedChatIds:
      warn "Unable to resolve thread link"
      self.failPendingThreadNavigation()
    return

  let parentItem = self.view.chatsModel().getItemById(self.pendingThreadParentChatId)
  if self.pendingThreadNavigation and (parentItem.isNil or not parentItem.canView):
    self.failPendingThreadNavigation()
    return

  let presentation = self.pendingThreadPresentation
  let messageId = self.pendingThreadMessageId
  self.clearPendingThreadRestore(clearSettings = false)
  if presentation == THREAD_PRESENTATION_SELECTED_CHAT:
    if pendingNavigation:
      self.closeThreadPanel()
    self.setActiveItem(threadItem.id)
    if messageId.len > 0 and self.chatContentModules.contains(threadItem.id):
      self.chatContentModules[threadItem.id].scrollToMessage(messageId)
  else:
    self.openThreadPanel(threadItem.id, threadItem.name,
      threadItem.parentChatId)

method onChatThreadsLoadingFailed*(self: Module, chatId: string, summariesRequested: bool = false) =
  if summariesRequested and not self.pendingThreadRefreshRequested:
    return
  if chatId == self.pendingThreadParentChatId:
    if self.pendingThreadNavigation:
      if self.pendingThreadRefreshRequested and not summariesRequested:
        return
      self.failPendingThreadNavigation()
      return
    warn "preserving pending thread restoration after thread list load failure", chatId

proc updateActiveChatMembership*(self: Module) =
  let activeChatId = self.controller.getActiveChatId()
  let activeChatItem = self.view.chatsModel().getItemById(activeChatId)
  let membershipChatId = if not activeChatItem.isNil and activeChatItem.isThread:
      activeChatItem.parentChatId
    else:
      activeChatId
  let chat = self.controller.getChatDetails(membershipChatId)

  if chat.chatType == ChatType.PrivateGroupChat:
    let amIMember = any(chat.members, proc (member: ChatMember): bool = member.id == singletonInstance.userProfile.getPubKey())
    self.view.setAmIMember(amIMember)

method activeItemSet*(self: Module, itemId: string) =
  if self.pendingNavigation.threadId.len > 0 and itemId != self.pendingNavigation.chatId:
    self.pendingNavigation.clear()
  if self.pendingThreadNavigation and itemId != self.pendingThreadParentChatId:
    self.clearPendingThreadRestore(clearSettings = false)
  let mySectionId = self.controller.getMySectionId()
  if itemId == "":
    self.view.activeItem().resetActiveItemData()
    self.view.chatsModel().setActiveItem("")
    for chatContentModule in self.chatContentModules.values:
      chatContentModule.onMadeInactive()
    # behind the landing page the last chat is kept, for the next start
    if not self.landingPageChosen:
      singletonInstance.localAccountSettings.removeSectionChatRecord(mySectionId)
    self.lastAppliedActiveItemId = ""
    self.delegate.onActiveChatChange(mySectionId, "", "")
    return

  # requested before the deferred first build — the pending id is picked up
  # by buildChatSectionUI when it runs
  if not self.chatsLoaded:
    return

  let chat_item = self.view.chatsModel().getItemById(itemId)
  if chat_item.isNil:
    # Should never be here
    error "chat-view unexisting item id: ", itemId, methodName="activeItemSet"
    return

  self.ensureThreadContentModule(chat_item)
  if not self.chatContentModules.contains(itemId):
    error "chat-view missing chat content module", itemId, methodName="activeItemSet"
    return

  if not self.chatContentModules[itemId].isLoaded:
    self.chatContentModules[itemId].load(chat_item)

  # update view maintained by this module
  self.view.activeItemSet(chat_item)
  self.view.chatsModel().setActiveItem(itemId)
  if not chat_item.isThread:
    if self.pendingThreadId.len > 0 and itemId != self.pendingThreadParentChatId:
      self.clearPendingThreadRestore(clearSettings = true)
    elif self.pendingThreadId.len == 0 and itemId != self.lastAppliedActiveItemId:
      self.closeThreadPanel()
      singletonInstance.localAccountSettings.removeSectionLastOpenThread(mySectionId)

  self.lastAppliedActiveItemId = itemId
  self.updateActiveChatMembership()

  let activeChatId = self.controller.getActiveChatId()

  # # update child modules
  for chatId, chatContentModule in self.chatContentModules:
    if chatId == activeChatId:
      chatContentModule.onMadeActive()
    else:
      chatContentModule.onMadeInactive()

  # save last open chat in settings for restore on the next app launch
  singletonInstance.localAccountSettings.setSectionLastOpenChat(mySectionId, activeChatId)
  if chat_item.isThread:
    singletonInstance.localAccountSettings.setSectionLastOpenThread(mySectionId,
      chat_item.id, chat_item.parentChatId, THREAD_PRESENTATION_SELECTED_CHAT)

  # notify parent module about active chat/channel
  self.delegate.onActiveChatChange(mySectionId,
    if chat_item.isThread: chat_item.parentChatId else: activeChatId,
    if chat_item.isThread: activeChatId else: "")

  if self.controller.isCommunity():
    let community {.cursor.} = self.controller.getMyCommunity()
    if community.id != "" and not community.isPrivilegedUser:
      let (channel, startCheck) = self.view.chatsModel().prepareChannelPermissionCheck(chat_item)
      if channel.isNil:
        return
      if startCheck:
        self.controller.asyncCheckChannelPermissions(mySectionId, channel.id)

      self.updateChannelPermissionViewData(channel.id,
        ViewOnlyOrViewAndPostPermissionsResponseDto(satisfied: channel.canView),
        ViewOnlyOrViewAndPostPermissionsResponseDto(satisfied: channel.canPost))

method getModuleAsVariant*(self: Module): QVariant =
  return self.viewVariant

method getChatContentModule*(self: Module, chatId: string): QVariant =
  let chatItem = self.view.chatsModel().getItemById(chatId)
  if chatItem.isNil:
    error "getChatContentModule: unexisting chat key", chatId, methodName="getChatContentModule"
    return

  self.ensureThreadContentModule(chatItem)
  if(not self.chatContentModules.contains(chatId)):
    error "getChatContentModule: unexisting chat key", chatId, methodName="getChatContentModule"
    return

  # A thread can be displayed in the side panel without becoming the active chat.
  # Load requested modules lazily so their messages and input state are available.
  if not self.chatContentModules[chatId].isLoaded:
    self.chatContentModules[chatId].load(chatItem)

  return self.chatContentModules[chatId].getModuleAsVariant()

proc updateParentBadgeNotifications(self: Module) =
  let (unviewedMessagesCount, unviewedMentionsCount) = self.controller.sectionUnreadMessagesAndMentionsCount()
  self.delegate.onNotificationsUpdated(
    self.controller.getMySectionId(),
    unviewedMessagesCount > 0 or unviewedMentionsCount > 0,
    unviewedMentionsCount
  )

# Category models are available only after the section's chat UI is built.
proc updateThreadsBadgeNotifications(self: Module, parentChatIds: seq[string]) =
  if not self.isCommunity:
    return
  let communityId = self.controller.getMySectionId()
  var categoryIds = initHashSet[string]()
  for chatId in parentChatIds:
    let categoryId = self.controller.getChatDetails(chatId).categoryId
    if categoryId.len > 0:
      categoryIds.incl(categoryId)
  for categoryId in categoryIds:
    self.view.chatsModel().setCategoryHasUnreadMessages(categoryId,
      self.controller.categoryHasUnreadMessages(communityId, categoryId))

proc updateChatLocked(self: Module, communityChat: ChatDto) =
  if not self.controller.isCommunity():
    return
  self.view.chatsModel().setItemLocked(communityChat.id, communityChat.tokenGated and not communityChat.canPost)

proc updatePermissionsRequiredOnChat(self: Module, communityChat: ChatDto) =
  if not self.controller.isCommunity():
    return
  self.view.chatsModel().setItemPermissionsRequired(communityChat.id, communityChat.tokenGated)

proc updateBadgeNotifications(self: Module, chat: ChatDto, hasUnreadMessages: bool, unviewedMentionsCount: int) =
  let chatId = chat.id

  if self.chatsLoaded:
    self.view.chatsModel().updateNotificationsForItemById(chatId, hasUnreadMessages, unviewedMentionsCount)

    if self.chatContentModules.contains(chatId):
      self.chatContentModules[chatId].onNotificationsUpdated(hasUnreadMessages, unviewedMentionsCount)

    if self.isCommunity:
      let community {.cursor.} = self.controller.getMyCommunity()
      let communityChat {.cursor.} = community.getCommunityChat(chatId)

      if communityChat.categoryId != "":
        let hasUnreadMessages = self.controller.categoryHasUnreadMessages(communityChat.communityId, communityChat.categoryId)
        self.view.chatsModel().setCategoryHasUnreadMessages(communityChat.categoryId, hasUnreadMessages)

  self.updateParentBadgeNotifications()

method updateLastMessage*(self: Module, chatId: string, lastMessageTimestamp: int, lastMessage: MessageDto) =
  self.view.chatsModel().updateLastMessageOnItemById(
    chatId,
    lastMessage.lastMessageUnparsedText,
    lastMessageTimestamp,
  )

# permission checks and delegate notification shared by both activation paths
proc completeActiveSectionChange(self: Module) =
  if self.isCommunity():
    let community {.cursor.} = self.controller.getMyCommunity()
    if not community.isPrivilegedUser:
      if not community.joined:
        self.controller.asyncCheckPermissionsToJoin()
      else:
        # We do not care about the combinations when we do satisfy
        self.onCommunityCheckPermissionsToJoinResponse(CheckPermissionsToJoinResponseDto(
          satisfied: true
        ))

  let activeChatId = self.controller.getActiveChatId()
  let activeItem = self.view.chatsModel().getItemById(activeChatId)
  let isThread = not activeItem.isNil and activeItem.isThread
  self.delegate.onActiveChatChange(self.controller.getMySectionId(),
    if isThread: activeItem.parentChatId else: activeChatId,
    if isThread: activeChatId else: "")

proc onInitialChatsBuildTimeout(self: Module) =
  if self.chatsLoaded:
    return
  # switched away before the timer fired; the build runs on next activation
  if not self.controller.getIsCurrentSectionActive():
    return
  # buildChatSectionUI activates the pending/restored chat itself
  self.controller.getChatsAndBuildUI()
  # the persisted last-open chat may no longer exist — mirror the loaded
  # path's fallback, and before completeActiveSectionChange so the
  # active-chat notification carries the repaired id
  if self.controller.getActiveChatId() == "":
    self.setFirstChannelAsActive()
  self.completeActiveSectionChange()

# Fallback only: the build normally runs when the UI reports the
# section-switch animation settled (onSectionTransitionSettled). The timer
# covers hosts that never send the notification.
const INITIAL_CHATS_BUILD_DELAY_MS = 700

proc scheduleInitialChatsBuild(self: Module) =
  if self.initialBuildTimer.h.isNil:
    self.initialBuildTimer = QTimer.create()
    self.initialBuildTimer.setSingleShot(true)
    let m = self
    self.initialBuildTimer.onSessionTimeout("initial chats build",
      proc() = m.onInitialChatsBuildTimeout())
  self.initialBuildTimer.start(INITIAL_CHATS_BUILD_DELAY_MS)

method onSectionTransitionSettled*(self: Module) =
  # the section-switch animation is over — run the deferred first build now
  # instead of waiting for the fallback timer
  if self.chatsLoaded:
    return
  if self.initialBuildTimer.h.isNil or not self.initialBuildTimer.isActive():
    return
  self.initialBuildTimer.stop()
  self.onInitialChatsBuildTimeout()

method onActiveSectionChange*(self: Module, sectionId: string) =
  if sectionId != self.controller.getMySectionId():
    self.pendingNavigation.clear()
    if self.pendingThreadNavigation:
      self.clearPendingThreadRestore(clearSettings = false)
    self.controller.setIsCurrentSectionActive(false)
    return
  self.controller.setIsCurrentSectionActive(true)

  if not self.chatsLoaded:
    # First activation: defer the model build off the tap handler so the
    # section chrome (and the switch animation) appear instantly; the chats
    # arrive one timer tick later behind the loading state the views handle.
    self.scheduleInitialChatsBuild()
    return

  let activeChatId = self.controller.getActiveChatId()
  if activeChatId == "":
    if not self.landingPageChosen:
      self.setFirstChannelAsActive()
  else:
    self.setActiveItem(activeChatId)

  self.completeActiveSectionChange()

method chatsModel*(self: Module): chats_model.Model =
  return self.view.chatsModel()

proc getChatItemFromChatDto(
    self: Module,
    chatDto: ChatDto,
    communityId: string,
    setChatAsActive: bool = true,
    ): ChatItem =

  let hasNotification = chatDto.unviewedMessagesCount > 0
  let notificationsCount = chatDto.unviewedMentionsCount

  var chatName = chatDto.name
  var chatImage = chatDto.icon
  var blocked = false
  var usesDefaultName = false
  var colorId: int = 0
  var onlineStatus = OnlineStatus.Inactive
  var categoryPosition = -1

  if chatDto.chatType == ChatType.OneToOne:
    let contactDetails = self.controller.getContactDetails(chatDto.id)
    chatName = contactDetails.defaultDisplayName
    usesDefaultName = resolveUsesDefaultName(
      contactDetails.dto.localNickname,
      contactDetails.dto.name,
      contactDetails.dto.displayName,
    )
    chatImage = contactDetails.icon
    blocked = contactDetails.dto.isBlocked()
    colorId = self.controller.getColorId(chatDto.id)
    onlineStatus = toOnlineStatus(self.controller.getStatusForContactWithId(chatDto.id).statusType)

  elif chatDto.chatType == ChatType.PrivateGroupChat:
    chatImage = chatDto.icon

  var memberRole = self.getUserMemberRole(chatDto.members)

  let community {.cursor.} = self.controller.getCommunityById(communityId)

  if chatDto.chatType != ChatType.PrivateGroupChat:
    memberRole = community.memberRole

  if memberRole == MemberRole.None and len(chatDto.communityId) != 0:
    memberRole = community.memberRole

  var categoryOpened = true

  if chatDto.categoryId != "":
    let category = self.controller.getCommunityCategoryDetails(communityId, chatDto.categoryId)
    if category.id == "":
      error "No category found for chat", chatName=chatDto.name, categoryId=chatDto.categoryId
    else:
      categoryOpened = not category.collapsed
      categoryPosition = category.position

  var canPost = true
  var canView = true
  var canPostReactions = true
  var hideIfPermissionsNotMet = false
  var viewersCanPostReactions = true
  var missingEncryptionKey = false
  var tokenGated = false
  if self.controller.isCommunity:
    # NOTE: workaround for new community chat, which is delivered in chatDto before the community will know about that
    if community.hasCommunityChat(chatDto.id):
      let communityChat {.cursor.} = community.getCommunityChat(chatDto.id)
      # Some properties are only available on CommunityChat (they are useless for normal chats)
      canPost = communityChat.canPost
      canView = communityChat.canView
      canPostReactions = communityChat.canPostReactions
      hideIfPermissionsNotMet = communityChat.hideIfPermissionsNotMet
      viewersCanPostReactions = communityChat.viewersCanPostReactions
      missingEncryptionKey = communityChat.missingEncryptionKey
      tokenGated = communityChat.tokenGated
    else:
      canPost = chatDto.canPost
      canView = chatDto.canView
      canPostReactions = chatDto.canPostReactions
      hideIfPermissionsNotMet = chatDto.hideIfPermissionsNotMet
      viewersCanPostReactions = chatDto.viewersCanPostReactions
      missingEncryptionKey = chatDto.missingEncryptionKey

  result = chat_item.initChatItem(
    chatDto.id,
    chatName,
    usesDefaultName,
    chatImage,
    chatDto.color,
    chatDto.emoji,
    chatDto.description,
    chatDto.chatType.int,
    memberRole,
    chatDto.timestamp.int,
    chatDto.lastMessage.lastMessageUnparsedText,
    hasNotification,
    notificationsCount,
    chatDto.muted,
    blocked,
    setChatAsActive,
    chatDto.position,
    chatDto.categoryId,
    categoryPosition,
    colorId,
    chatDto.highlight,
    categoryOpened,
    onlineStatus = onlineStatus,
    locked = tokenGated and not canPost,
    requiresPermissions = tokenGated,
    canPost = canPost,
    canView = canView,
    canPostReactions = canPostReactions,
    viewersCanPostReactions = viewersCanPostReactions,
    hideIfPermissionsNotMet = hideIfPermissionsNotMet,
    missingEncryptionKey = missingEncryptionKey,
    permissionsCheckOngoing = false,
  )
  result.threadsCollapsed = self.chatService.areThreadsCollapsed(chatDto.id)

proc addNewChat(
    self: Module,
    chatItem: ChatItem,
    chatDto: ChatDto,
    belongsToCommunity: bool,
    events: EventEmitter,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    sharedUrlsService: shared_urls_service.Service,
    setChatAsActive: bool = true,
    insertIntoModel: bool = true,
    isSectionBuild: bool = false,
  ) =

  let isUsersListAvailable = chatDto.chatType != ChatType.OneToOne

  self.addSubmodule(
    chatDto.id,
    belongsToCommunity,
    isUsersListAvailable,
    events,
    settingsService,
    nodeConfigurationService,
    contactService,
    chatService,
    communityService,
    messageService,
    mailserversService,
    sharedUrlsService,
  )

  if insertIntoModel:
    self.view.chatsModel().appendItem(chatItem)
  if activatesWhenAdded(setChatAsActive, isSectionBuild, self.chatContentModules.len):
    self.setActiveItem(chatItem.id)

method switchToChannel*(self: Module, channelName: string) =
  if(not self.controller.isCommunity()):
    return
  let chats = self.controller.getAllChats(self.controller.getMySectionId())
  for c in chats:
    if c.name == channelName:
      self.setActiveItem(c.id)
      return

method doesCatOrChatExist*(self: Module, id: string): bool =
  return self.view.chatsModel().isItemWithIdAdded(id)

method doesTopLevelChatExist*(self: Module, chatId: string): bool =
  return self.view.chatsModel().isItemWithIdAdded(chatId)

method removeCommunityChat*(self: Module, chatId: string) =
  if(not self.chatContentModules.contains(chatId)):
    return
  self.controller.removeCommunityChat(chatId)

method onCommunityCategoryEdited*(self: Module, cat: Category, chats: seq[ChatDto]) =
  # Update category itself
  self.view.chatsModel().updateCategoryDetailsById(
    cat.id,
    cat.name,
    cat.position
  )
  self.view.chatsModel().reorderChats(chats)

method onCommunityCategoryCreated*(self: Module, cat: Category, chats: seq[ChatDto], communityId: string) =
  if (self.doesCatOrChatExist(cat.id)):
    return

  discard self.addCategoryItem(cat, self.controller.getMyCommunity().memberRole, communityId)
  self.view.chatsModel().reorderChats(chats)

method onCommunityCategoryDeleted*(self: Module, cat: Category, chats: seq[ChatDto]) =
  self.view.chatsModel().removeCategory(cat.id, chats)

method setFirstChannelAsActive*(self: Module) =
  let selfChatId = if self.controller.isCommunity(): "" else: self.controller.getMySectionId()
  for chatItem in self.view.chatsModel().items():
    if chatItem.`type` != CATEGORY_TYPE and chatItem.id != selfChatId and
        (selfChatId.len == 0 or not chatItem.isThread or chatItem.parentChatId != selfChatId):
      self.setActiveItem(chatItem.id)
      return
  self.activateItem("", landingPageChosen = false)

method onReorderChat*(self: Module, updatedChat: ChatDto) =
  self.view.chatsModel().reorderChats(@[updatedChat])

method onReorderChats*(self: Module, updatedChats: seq[ChatDto]) =
  self.view.chatsModel().reorderChats(updatedChats)

method onReorderCategory*(self: Module, catId: string, position: int) =
  self.view.chatsModel().reorderCategoryById(catId, position)

method onCategoryNameChanged*(self: Module, category: Category) =
  self.view.chatsModel().renameCategory(category.id, category.name)

proc removeThreadsForParent(self: Module, parentChatId: string) =
  var threadIds: seq[string]
  for item in self.view.chatsModel().items:
    if item.isThread and item.parentChatId == parentChatId:
      threadIds.add(item.id)

  for threadId in threadIds:
    self.view.chatsModel().removeItemById(threadId)
    self.removeSubmodule(threadId)
    self.threadChatIds.excl(threadId)

method onCommunityChannelDeletedOrChatLeft*(self: Module, chatId: string) =
  if self.view.chatsModel().getItemById(chatId).isNil:
    return
  let savedThread = parseLastSectionThread(singletonInstance.localAccountSettings.getSectionLastOpenThread(
    self.controller.getMySectionId()))
  if savedThread.threadId == chatId or savedThread.parentChatId == chatId:
    self.clearPendingThreadRestore(clearSettings = true)
  if self.view.getOpenThreadId() == chatId or self.view.getOpenThreadParentChatId() == chatId:
    self.closeThreadPanel()
  if self.isChatThread(chatId):
    self.threadChatIds.excl(chatId)
  else:
    self.removeThreadsForParent(chatId)
  self.view.chatsModel().removeItemById(chatId)
  self.removeSubmodule(chatId)

  let activeChatId = self.controller.getActiveChatId()
  if activeChatId.len > 0 and self.view.chatsModel().getItemById(activeChatId).isNil:
    self.setFirstChannelAsActive()

  self.updateParentBadgeNotifications()

proc refreshHiddenBecauseNotPermittedState(self: Module) =
  self.view.refreshAllChannelsAreHiddenBecauseNotPermittedChanged()

  let activeChatItem = self.view.chatsModel().activeItem()
  if activeChatItem == nil:
    # every channel was hidden: open the first one that is back, unless a chat waits for the section to open
    if self.controller.isCommunity() and not self.landingPageChosen and self.controller.getActiveChatId().len == 0:
      let firstNotHiddenItemId = self.view.chatsModel().firstNotHiddenItemId()
      if firstNotHiddenItemId.len > 0:
        self.activateItem(firstNotHiddenItemId, landingPageChosen = false)
    return

  let activeItemShouldBeHidden = self.view.chatsModel().itemShouldBeHiddenBecauseNotPermitted(activeChatItem)
  if activeItemShouldBeHidden:
    self.activateItem(self.view.chatsModel().firstNotHiddenItemId(), landingPageChosen = false)

method onCommunityChannelEdited*(self: Module, chat: ChatDto) =
  if(not self.chatContentModules.contains(chat.id)):
    return
  self.view.chatsModel().reorderChats(@[chat])
  self.changeCanPostValues(chat.id, chat.canPost, chat.canView, chat.canPostReactions, chat.viewersCanPostReactions)
  discard self.view.chatsModel().updateCommunityItemDetailsById(chat.id, chat.name, chat.description, chat.emoji, chat.color, chat.hideIfPermissionsNotMet)
  self.refreshHiddenBecauseNotPermittedState()

method switchToOrCreateOneToOneChat*(self: Module, chatId: string): bool =
  # One To One chat is available only in the `Chat` section
  if (self.controller.getMySectionId() != singletonInstance.userProfile.getPubKey()):
    return false

  if (self.delegate.getActiveSectionId() != self.controller.getMySectionId()):
    self.delegate.setActiveSectionById(self.controller.getMySectionId())

  if not self.chatsLoaded:
    self.pendingNavigation.clear()
    self.pendingOneToOneChatId = chatId
    return true

  if(self.chatContentModules.hasKey(chatId)):
    self.setActiveItem(chatId)
  else:
    self.controller.createOneToOneChat("", chatId, "")
  return self.controller.getActiveChatId() == chatId

method createOneToOneChat*(self: Module, communityID: string, chatId: string, ensName: string) =
  if self.controller.isCommunity():
     # initiate chat creation in the `Chat` section module.
     self.controller.switchToOrCreateOneToOneChat(chatId, ensName)
     return

  # Adding this call here we have the same as we had before (didn't inspect what are all cases when this
  # `createOneToOneChat` is called), but I am sure that after checking all cases and inspecting them, this can be improved.
  discard self.switchToOrCreateOneToOneChat(chatId)

method leaveChat*(self: Module, chatId: string) =
  self.controller.leaveChat(chatId)

method muteChat*(self: Module, chatId: string, interval: int) =
  self.controller.muteChat(chatId, interval)

method unmuteChat*(self: Module, chatId: string) =
  let item = self.view.chatsModel().getItemById(chatId)
  if not item.isNil and item.isThread:
    self.messageService.setThreadMuted(item.parentChatId, chatId, MutedType.Unmuted.int)
    return
  self.controller.unmuteChat(chatId)

method muteCategory*(self: Module, categoryId: string, interval: int) =
  self.controller.muteCategory(categoryId, interval)

method unmuteCategory*(self: Module, categoryId: string) =
  self.controller.unmuteCategory(categoryId)

method onCategoryMuted*(self: Module, categoryId: string) =
  self.view.chatsModel().changeMutedOnItemByCategoryId(categoryId, true)

method onCategoryUnmuted*(self: Module, categoryId: string) =
  self.view.chatsModel().changeMutedOnItemByCategoryId(categoryId, false)

method changeMutedOnChat*(self: Module, chatId: string, muted: bool) =
  self.view.chatsModel().changeMutedOnItemById(chatId, muted)
  self.updateParentBadgeNotifications()

proc changeCanPostValues*(self: Module, chatId: string, canPost, canView, canPostReactions, viewersCanPostReactions: bool) =
  discard self.view.chatsModel().changeCanPostValues(chatId, canPost, canView, canPostReactions, viewersCanPostReactions)
  for threadItem in self.view.chatsModel().items:
    if threadItem.isThread and threadItem.parentChatId == chatId and self.chatContentModules.contains(threadItem.id):
      self.chatContentModules[threadItem.id].onParentChatPermissionsUpdated(canPost, canView, canPostReactions)

proc updateChatsRequiredPermissions(self: Module, communityChats: seq[ChatDto]) =
  for communityChat in communityChats:
    self.updatePermissionsRequiredOnChat(communityChat)

proc displayTokenPermissionChangeNotification(self: Module, title: string, message: string, community: CommunityDto, tokenPermission: CommunityTokenPermissionDto) =
  if self.showPermissionUpdateNotification(community, tokenPermission):
    singletonInstance.globalEvents.showCommunityTokenPermissionCreatedNotification(community.id, title, message)

method onCommunityTokenPermissionDeleted*(self: Module, communityId: string, tokenPermission: CommunityTokenPermissionDto) =
  self.view.tokenPermissionsModel.removeItemWithId(tokenPermission.id)
  self.reevaluateRequiresTokenPermissionToJoin()
  let community {.cursor.} = self.controller.getMyCommunity()
  let communityChats = community.getCommunityChats(tokenPermission.chatIds)

  self.updateChatsRequiredPermissions(communityChats)
  self.displayTokenPermissionChangeNotification("Community permission deleted", "A token permission has been removed", community, tokenPermission)

method onCommunityTokenPermissionCreated*(self: Module, communityId: string, tokenPermission: CommunityTokenPermissionDto) =
  let community {.cursor.} = self.controller.getMyCommunity()
  let communityChats = community.getCommunityChats(tokenPermission.chatIds)
  let tokenPermissionItem = buildTokenPermissionItem(tokenPermission, communityChats)

  self.updateChatsRequiredPermissions(communityChats)
  self.view.tokenPermissionsModel.addItem(tokenPermissionItem)
  self.reevaluateRequiresTokenPermissionToJoin()
  self.displayTokenPermissionChangeNotification("Community permission created", "A token permission has been added", community, tokenPermission)

# Returns true if there was an update
proc updateTokenPermissionModel*(self: Module, permissions: Table[string, CheckPermissionsResultDto]): bool =
  var thereWasAnUpdate = false
  for id, criteriaResult in permissions:
    if self.controller.getMyCommunity().tokenPermissions.hasKey(id):
      let tokenPermissionItem = self.view.tokenPermissionsModel.getItemById(id)
      if tokenPermissionItem.id == "":
        continue

      var updatedTokenCriteriaItems: seq[TokenCriteriaItem] = @[]
      var permissionSatisfied = true
      var aCriteriaChanged = false

      for index, tokenCriteriaItem in tokenPermissionItem.getTokenCriteria().getItems():
        let criteriaMet = criteriaResult.criteria[index]

        if tokenCriteriaItem.criteriaMet != criteriaMet:
          aCriteriaChanged = true

        let updatedTokenCriteriaItem = initTokenCriteriaItem(
          tokenCriteriaItem.symbol,
          tokenCriteriaItem.name,
          tokenCriteriaItem.amount,
          tokenCriteriaItem.decimals,
          tokenCriteriaItem.`type`,
          tokenCriteriaItem.ensPattern,
          criteriaResult.criteria[index],
          tokenCriteriaItem.addresses
        )

        if criteriaResult.criteria[index] == false:
          permissionSatisfied = false

        updatedTokenCriteriaItems.add(updatedTokenCriteriaItem)

      if not aCriteriaChanged:
        continue

      thereWasAnUpdate = true
      let updatedTokenPermissionItem = initTokenPermissionItem(
          tokenPermissionItem.id,
          tokenPermissionItem.`type`,
          updatedTokenCriteriaItems,
          tokenPermissionItem.getChatList().getItems(),
          tokenPermissionItem.isPrivate,
          permissionSatisfied,
          tokenPermissionItem.state
      )
      self.view.tokenPermissionsModel().updateItem(id, updatedTokenPermissionItem)

  return thereWasAnUpdate

proc updateCommunityPermissionsView*(self: Module) =
  let tokenPermissionsItems = self.view.tokenPermissionsModel().getItems()

  let memberPermissions = filter(tokenPermissionsItems, tokenPermissionsItem =>
    tokenPermissionsItem.getType() == TokenPermissionType.BecomeMember.int)

  let adminPermissions = filter(tokenPermissionsItems, tokenPermissionsItem =>
    tokenPermissionsItem.getType() == TokenPermissionType.BecomeAdmin.int)

  let tokenMasterPermissions = filter(tokenPermissionsItems, tokenPermissionsItem =>
    tokenPermissionsItem.getType() == TokenPermissionType.BecomeTokenMaster.int)

  # multiple permissions of the same type act as logical OR
  # so if at least one of them is fulfilled we can mark the view
  # as all lights green
  let memberRequirementMet = memberPermissions.len() > 0 and any(memberPermissions,
    proc (item: TokenPermissionItem): bool = item.tokenCriteriaMet)

  let adminRequirementMet = adminPermissions.len() > 0 and any(adminPermissions, proc (item: TokenPermissionItem): bool = item.tokenCriteriaMet)

  let tmRequirementMet = tokenMasterPermissions.len() > 0 and any(tokenMasterPermissions, proc (item: TokenPermissionItem): bool = item.tokenCriteriaMet)


  let requiresPermissionToJoin = memberPermissions.len() > 0

  let tokenRequirementsMet = if requiresPermissionToJoin:
      tmRequirementMet or adminRequirementMet or memberRequirementMet
    else:
      true

  self.view.setAllTokenRequirementsMet(tokenRequirementsMet)
  self.view.setRequiresTokenPermissionToJoin(requiresPermissionToJoin)

proc updateChannelPermissionViewData*(
    self: Module,
    chatId: string,
    viewOnlyPermissions: ViewOnlyOrViewAndPostPermissionsResponseDto,
    viewAndPostPermissions: ViewOnlyOrViewAndPostPermissionsResponseDto,
  ) =

  let viewOnlyUpdated = self.updateTokenPermissionModel(viewOnlyPermissions.permissions)
  let viewAndPostUpdated = self.updateTokenPermissionModel(viewAndPostPermissions.permissions)
  if viewOnlyUpdated or viewAndPostUpdated:
    let community {.cursor.} = self.controller.getMyCommunity()
    let communityChat {.cursor.} = community.getCommunityChat(chatId)
    self.updatePermissionsRequiredOnChat(communityChat)
    self.updateChatLocked(communityChat)

  self.refreshHiddenBecauseNotPermittedState()

method onCommunityCheckPermissionsToJoinResponse*(self: Module, checkPermissionsToJoinResponse: CheckPermissionsToJoinResponseDto) =
  self.view.setAllTokenRequirementsMet(checkPermissionsToJoinResponse.satisfied)
  discard self.updateTokenPermissionModel(checkPermissionsToJoinResponse.permissions)
  self.updateCommunityPermissionsView()
  self.setPermissionsToJoinCheckOngoing(false)

method onCommunityTokenPermissionUpdated*(self: Module, communityId: string, tokenPermission: CommunityTokenPermissionDto) =
  let community {.cursor.} = self.controller.getMyCommunity()
  let chats = community.getCommunityChats(tokenPermission.chatIds)
  let tokenPermissionItem = buildTokenPermissionItem(tokenPermission, chats)
  self.view.tokenPermissionsModel.updateItem(tokenPermission.id, tokenPermissionItem)
  self.reevaluateRequiresTokenPermissionToJoin()

  if self.showPermissionUpdateNotification(community, tokenPermission):
    singletonInstance.globalEvents.showCommunityTokenPermissionUpdatedNotification(communityId, "Community permission updated", "A token permission has been updated")

method onCommunityTokenPermissionCreationOrUpdateSucceeded*(self: Module, communityId: string) =
  self.view.setPermissionSaveInProgress(false)
  self.view.permissionSavedSuccessfully()

method onCommunityTokenPermissionCreationFailed*(self: Module, communityId: string) =
  singletonInstance.globalEvents.showCommunityTokenPermissionCreationFailedNotification(communityId, "Failed to create community permission", "Something went wrong")
  self.view.setPermissionSaveInProgress(false)
  self.view.setErrorSavingPermission("Failed to create permission. Please try again.")

method onCommunityTokenPermissionUpdateFailed*(self: Module, communityId: string) =
  singletonInstance.globalEvents.showCommunityTokenPermissionUpdateFailedNotification(communityId, "Failed to update community permission", "Something went wrong")
  self.view.setPermissionSaveInProgress(false)
  self.view.setErrorSavingPermission("Failed to update permission. Please try again.")

method onCommunityTokenPermissionDeletionFailed*(self: Module, communityId: string) =
  singletonInstance.globalEvents.showCommunityTokenPermissionDeletionFailedNotification(communityId, "Failed to delete community permission", "Something went wrong")

method onCommunityCheckChannelPermissionsResponse*(self: Module, chatId: string, checkChannelPermissionsResponse: CheckChannelPermissionsResponseDto, failed: bool) =
  if not failed and self.controller.getMyCommunity().id != "":
    self.updateChannelPermissionViewData(chatId, checkChannelPermissionsResponse.viewOnlyPermissions, checkChannelPermissionsResponse.viewAndPostPermissions)
  self.view.chatsModel().updatePermissionsCheckOngoing(chatId, false)

method onCommunityCheckAllChannelsPermissionsResponse*(self: Module, checkAllChannelsPermissionsResponse: CheckAllChannelsPermissionsResponseDto) =
  if self.controller.getMyCommunity().id == "":
    return

  for chatId, permissionResult in checkAllChannelsPermissionsResponse.channels:
    self.updateChannelPermissionViewData(chatId, permissionResult.viewOnlyPermissions, permissionResult.viewAndPostPermissions)

method onKickedFromCommunity*(self: Module) =
  self.view.setAmIMember(false)
  let communityId = self.controller.getMySectionId()
  self.view.setWaitingOnNewCommunityOwnerToConfirmRequestToRejoin(self.controller.waitingOnNewCommunityOwnerToConfirmRequestToRejoin(communityId))

method onJoinedCommunity*(self: Module) =
  self.rebuildCommunityTokenPermissionsModel()
  self.view.setAmIMember(true)
  self.view.setWaitingOnNewCommunityOwnerToConfirmRequestToRejoin(false)
  self.view.setRequestToJoinState(RequestToJoinState.None)

method onMarkAllMessagesRead*(self: Module, chat: ChatDto, threadId: string = "") =
  if threadId.len > 0:
    # The thread summary in the read response has already updated the row.
    return

  self.updateBadgeNotifications(chat, hasUnreadMessages=false, unviewedMentionsCount=0)

method onMarkMessageAsUnread*(self: Module, chat: ChatDto) =
  self.updateBadgeNotifications(chat, hasUnreadMessages=true, chat.unviewedMentionsCount)

method onSectionMutedChanged*(self: Module) =
  self.updateParentBadgeNotifications()

method markAllMessagesRead*(self: Module, chatId: string, threadId: string = "") =
  self.controller.markAllMessagesRead(chatId, threadId)

method onThreadFollowFinished*(self: Module, parentChatId: string, threadId: string,
    followed: bool, error: string) =
  let threadItem = self.view.chatsModel().getItemById(threadId)
  if threadItem.isNil or not threadItem.isThread or threadItem.parentChatId != parentChatId:
    return
  if error.len > 0:
    self.view.emitThreadFollowFailed(threadId, followed, error)
    return
  # An unfollowed thread leaves the chat list, so stop showing it as the selected chat.
  if not followed and self.controller.getActiveChatId() == threadId:
    self.setActiveItem(parentChatId)

method clearChatHistory*(self: Module, chatId: string) =
  self.controller.clearChatHistory(chatId)

method acceptContactRequest*(self: Module, publicKey: string, contactRequestId: string) =
  self.controller.acceptContactRequest(publicKey, contactRequestId)

method onContactAdded*(self: Module, publicKey: string, frombackup: bool = false) =
  self.refreshRosterContact(publicKey)
  self.view.contactRequestsModel().removeItemById(publicKey)

  let contact = self.controller.getContactById(publicKey)
  if contact.isContact and not frombackup:
    discard self.switchToOrCreateOneToOneChat(publicKey)

method acceptAllContactRequests*(self: Module) =
  let pubKeys = self.view.contactRequestsModel().getItemIds()
  for pk in pubKeys:
    self.acceptContactRequest(pk, "")

method dismissContactRequest*(self: Module, publicKey: string, contactRequestId: string) =
  self.controller.dismissContactRequest(publicKey, contactRequestId)

method onContactRejected*(self: Module, publicKey: string) =
  self.refreshRosterContact(publicKey)
  self.view.contactRequestsModel().removeItemById(publicKey)

method dismissAllContactRequests*(self: Module) =
  let pubKeys = self.view.contactRequestsModel().getItemIds()
  for pk in pubKeys:
    self.dismissContactRequest(pk, "")

method blockContact*(self: Module, publicKey: string) =
  self.controller.blockContact(publicKey)

method onContactBlocked*(self: Module, publicKey: string) =
  self.refreshRosterContact(publicKey)
  self.view.contactRequestsModel().removeItemById(publicKey)
  self.view.chatsModel().changeBlockedOnItemById(publicKey, blocked=true)
  self.onCommunityChannelDeletedOrChatLeft(publicKey)

method onContactUnblocked*(self: Module, publicKey: string) =
  self.view.chatsModel().changeBlockedOnItemById(publicKey, blocked=false)
  self.onContactDetailsUpdated(publicKey)

method onContactDetailsUpdated*(self: Module, publicKey: string) =
  if(self.controller.isCommunity()):
    self.refreshRosterContact(publicKey)
    return
  let contactDetails = self.controller.getContactDetails(publicKey)
  if (contactDetails.dto.isContactRequestReceived() and
    not contactDetails.dto.isContactRequestSent() and
    not contactDetails.dto.isBlocked() and
    not self.view.contactRequestsModel().isContactWithIdAdded(publicKey)):
      let item = self.createItemFromPublicKey(publicKey)
      self.view.contactRequestsModel().addItem(item)
      singletonInstance.globalEvents.showNewContactRequestNotification("New Contact Request",
      fmt "{contactDetails.defaultDisplayName} added you as contact",
        singletonInstance.userProfile.getPubKey())

  let chatName = contactDetails.defaultDisplayName
  let chatImage = contactDetails.icon
  let trustStatus = contactDetails.dto.trustStatus
  let usesUsedDefaultName = resolveUsesDefaultName(
    contactDetails.dto.localNickname,
    contactDetails.dto.name,
    contactDetails.dto.displayName,
  )
  self.view.chatsModel().updateUserItemDetailsById(publicKey, chatName, usesUsedDefaultName, chatImage, trustStatus)

method onNewMessagesReceived*(self: Module, sectionIdMsgBelongsTo: string, chatIdMsgBelongsTo: string, displayChatId: string,
    chatTypeMsgBelongsTo: ChatType, lastMessageTimestamp: int, unviewedMessagesCount: int, unviewedMentionsCount: int,
    message: MessageDto) =
  self.updateLastMessage(displayChatId, lastMessageTimestamp, message)

  # Any type of message coming from ourselves should never be shown as notification
  # and no need in badge notification update
  let myPK = singletonInstance.userProfile.getPubKey()
  if myPK == message.from:
    return

  let chatDetails = self.controller.getChatDetails(chatIdMsgBelongsTo)
  let community {.cursor.} = self.controller.getMyCommunity()

  if chatDetails.chatType == ChatType.CommunityChat and not community.getCommunityChat(chatDetails.id).canView:
    return

  if (chatDetails.muted or community.muted):
    # No need to send a notification
    return

  let countsTowardCategory = displayChatId == chatIdMsgBelongsTo or
    threadCountsTowardUnread(self.controller.getThreadById(chatIdMsgBelongsTo, displayChatId))
  if chatDetails.categoryId != "" and countsTowardCategory:
    self.view.chatsModel().setCategoryHasUnreadMessages(chatDetails.categoryId, true)

  if displayChatId == chatIdMsgBelongsTo:
    self.view.chatsModel().updateNotificationsForItemById(displayChatId, unviewedMessagesCount > 0, unviewedMentionsCount)
    if self.chatContentModules.contains(displayChatId):
      self.chatContentModules[displayChatId].onNotificationsUpdated(unviewedMessagesCount > 0, unviewedMentionsCount)

  # Muting suppresses ordinary activity; mentions and replies to us still notify.
  if THREADS_ENABLED and message.threadId.len > 0 and
      self.messageService.getThreadById(chatIdMsgBelongsTo, message.threadId).muted and
      not (message.isPersonalMention(myPK) or message.isGlobalMention() or
        (message.responseTo.len > 0 and message.quotedMessage.`from` == myPK)):
    return

  # Prepare notification
  var notificationType = notification_details.NotificationType.NewMessage
  if message.isPersonalMention(myPK):
    notificationType = notification_details.NotificationType.NewMessageWithPersonalMention
  elif message.isGlobalMention():
    notificationType = notification_details.NotificationType.NewMessageWithGlobalMention
  elif message.contentType in [SystemMessagePinnedMessage,
                              SystemMessageMutualEventSent,
                              SystemMessageMutualEventAccepted,
                              SystemMessageMutualEventRemoved,
                              SystemMessageGroup]:
    # Don't show notifications for system messages
    return

  var senderDisplayName: string =
    if message.contentType == ContentType.BridgeMessage:
      message.bridgeMessage.userName
    else:
      self.controller.getContactDetails(message.`from`).defaultDisplayName

  let plainText = self.controller.getMessagesParsedPlainText(message)

  var notificationTitle = senderDisplayName
  let threadName = if message.threadId.len > 0:
      self.messageService.getThreadById(chatIdMsgBelongsTo, message.threadId).name
    else:
      ""

  case chatDetails.chatType:
    of ChatType.PrivateGroupChat:
      let conversationName = if threadName.len > 0: chatDetails.name & " Ξ" & threadName else: chatDetails.name
      notificationTitle.add(fmt" ({conversationName})")
    of ChatType.CommunityChat:
      let channelName = if threadName.len > 0: "#" & chatDetails.name & " Ξ" & threadName else: "#" & chatDetails.name
      if (chatDetails.categoryId.len == 0):
        notificationTitle.add(fmt" ({channelName})")
      else:
        let categoryDetails = self.controller.getCommunityCategoryDetails(chatDetails.communityId, chatDetails.categoryId)
        notificationTitle.add(fmt" ({channelName}, {categoryDetails.name})")
    else:
      discard

  let messageBelongsToActiveSection = sectionIdMsgBelongsTo == self.controller.getMySectionId() and
    self.controller.getMySectionId() == self.delegate.getActiveSectionId()
  let messageBelongsToActiveChat = self.controller.getActiveChatId() == displayChatId

  singletonInstance.globalEvents.showMessageNotification(notificationTitle, plainText, sectionIdMsgBelongsTo,
    self.controller.isCommunity(), messageBelongsToActiveSection, chatIdMsgBelongsTo, messageBelongsToActiveChat,
    message.id, message.threadId, notificationType.int, chatTypeMsgBelongsTo == ChatType.OneToOne,
    chatTypeMsgBelongsTo == ChatType.PrivateGroupChat)

method addGroupMembers*(self: Module, chatId: string, pubKeys: string) =
  self.controller.addGroupMembers(chatId, self.convertPubKeysToJson(pubKeys))

method removeMemberFromGroupChat*(self: Module, communityID: string, chatId: string, pubKey: string) =
  self.controller.removeMemberFromGroupChat(communityID, chatId, pubKey)

method removeMembersFromGroupChat*(self: Module, communityID: string, chatId: string, pubKeys: string) =
  self.controller.removeMembersFromGroupChat(communityID, chatId, self.convertPubKeysToJson(pubKeys))

method renameGroupChat*(self: Module, chatId: string, newName: string) =
  self.controller.renameGroupChat(chatId, newName)

method updateGroupChatDetails*(self: Module, chatId: string, newGroupName: string, newGroupColor: string, newGroupImageJson: string) =
  self.controller.updateGroupChatDetails(chatId, newGroupName, newGroupColor, newGroupImageJson)

method makeAdmin*(self: Module, communityID: string, chatId: string, pubKey: string) =
  self.controller.makeAdmin(communityID, chatId, pubKey)

method createGroupChat*(self: Module, communityID: string, groupName: string, pubKeys: string) =
  self.controller.createGroupChat(communityID, groupName, self.convertPubKeysToJson(pubKeys))

method createGroupChat*(self: Module, groupName: string, pubKeys: seq[string]) =
  self.controller.createGroupChat("", groupName, pubKeys)

method onChatRenamed*(self: Module, chatId: string, newName: string) =
  self.view.chatsModel().renameItemById(chatId, newName)
  self.view.tokenPermissionsModel().renameChatById(chatId, newName)

method onGroupChatDetailsUpdated*(self: Module, chatId, newName, newColor, newImage: string) =
  self.view.chatsModel().updateNameColorIconOnGroupItemById(chatId, newName, newColor, newImage)

method acceptRequestToJoinCommunity*(self: Module, requestId: string, communityId: string) =
  self.controller.acceptRequestToJoinCommunity(requestId, communityId)

method declineRequestToJoinCommunity*(self: Module, requestId: string, communityId: string) =
  self.controller.declineRequestToJoinCommunity(requestId, communityId)

method onAcceptRequestToJoinFailedNoPermission*(self: Module, communityId: string, memberKey: string, requestId: string) =
  let community {.cursor.} = self.controller.getMyCommunity()
  let contact = self.controller.getContactById(memberKey)
  self.view.emitOpenNoPermissionsToJoinPopupSignal(community.name, contact.displayName,  community.id, requestId)

method isCommunityChannelNameTaken*(self: Module, name, excludedChannelId: string): bool =
  self.controller.isCommunityChannelNameTaken(name, excludedChannelId)

method createCommunityChannel*(self: Module, name, description, emoji, color, categoryId: string, viewersCanPostReactions: bool, hideIfPermissionsNotMet: bool): CommunityChannelSaveResult =
  self.controller.createCommunityChannel(name, description, emoji, color, categoryId, viewersCanPostReactions, hideIfPermissionsNotMet)

method editCommunityChannel*(self: Module, channelId, name, description, emoji, color,
    categoryId: string, position: int, viewersCanPostReactions: bool, hideIfPermissionsNotMet: bool): CommunityChannelSaveResult =
  self.controller.editCommunityChannel(channelId, name, description, emoji, color, categoryId,
    position, viewersCanPostReactions, hideIfPermissionsNotMet)

method createCommunityCategory*(self: Module, name: string, channels: seq[string]) =
  self.controller.createCommunityCategory(name, channels)

method editCommunityCategory*(self: Module, categoryId: string, name: string, channels: seq[string]) =
  self.controller.editCommunityCategory(categoryId, name, channels)

method deleteCommunityCategory*(self: Module, categoryId: string) =
  self.controller.deleteCommunityCategory(categoryId)

method leaveCommunity*(self: Module) =
  self.controller.leaveCommunity()

method removeUserFromCommunity*(self: Module, pubKey: string) =
  self.controller.removeUserFromCommunity(pubKey)

method banUserFromCommunity*(self: Module, pubKey: string, deleteAllMessages: bool) =
  self.controller.banUserFromCommunity(pubkey, deleteAllMessages)

method unbanUserFromCommunity*(self: Module, pubKey: string) =
  self.controller.unbanUserFromCommunity(pubkey)

method editCommunity*(self: Module, name: string,
                        description, introMessage, outroMessage: string,
                        access: int, color: string, tags: string,
                        logoJsonStr: string,
                        bannerJsonStr: string,
                        historyArchiveSupportEnabled: bool,
                        pinMessageAllMembersEnabled: bool) =
  self.controller.editCommunity(name, description, introMessage, outroMessage, access, color, tags, logoJsonStr,
                                bannerJsonStr, historyArchiveSupportEnabled, pinMessageAllMembersEnabled)

method exportCommunity*(self: Module): string =
  self.controller.exportCommunity()

method setCommunityMuted*(self: Module, mutedType: int) =
  self.controller.setCommunityMuted(mutedType)

method shareCommunityToUsers*(self: Module, pubKeysJSON: string, inviteMessage: string): string =
  result = self.controller.shareCommunityToUsers(pubKeysJSON, inviteMessage)

method prepareEditCategoryModel*(self: Module, categoryId: string) =
  self.view.editCategoryChannelsModel().clearItems()
  let communityId = self.controller.getMySectionId()
  let chats = self.controller.getChats(communityId, categoryId="")
  for chat in chats:
    let chatDto = self.controller.getChatDetails(chat.id)
    let chatItem = chat_item.initChatItem(
      chatDto.id,
      chatDto.name,
      usesDefaultName = false,
      icon="",
      chatDto.color,
      chatDto.emoji,
      chatDto.description,
      chatDto.chatType.int,
      memberRole=MemberRole.None,
      lastMessageTimestamp=(-1),
      lastMessageUnparsedText = "", # Last message text is not needed in edit category model
      hasUnreadMessages=false,
      notificationsCount=0,
      chatDto.muted,
      blocked=false,
      active=false,
      chatDto.position,
      categoryId = "",
      hideIfPermissionsNotMet=false,
      missingEncryptionKey=false,
      permissionsCheckOngoing=false,
    )
    self.view.editCategoryChannelsModel().appendItem(chatItem)
  let catChats = self.controller.getChats(communityId, categoryId)
  for chat in catChats:
    let chatDto = self.controller.getChatDetails(chat.id)
    let chatItem = chat_item.initChatItem(
      chatDto.id,
      chatDto.name,
      usesDefaultName = false,
      icon="",
      chatDto.color,
      chatDto.emoji,
      chatDto.description,
      chatDto.chatType.int,
      memberRole=MemberRole.None,
      lastMessageTimestamp=(-1),
      lastMessageUnparsedText = "", # Last message text is not needed in edit category model
      hasUnreadMessages=false,
      notificationsCount=0,
      chatDto.muted,
      blocked=false,
      active=false,
      chatDto.position,
      categoryId,
      hideIfPermissionsNotMet=false,
      missingEncryptionKey=false,
      permissionsCheckOngoing=false,
    )
    self.view.editCategoryChannelsModel().appendItem(chatItem, ignoreCategory = true)

method reorderCommunityCategories*(self: Module, categoryId: string, categoryPosition: int) =
  var finalPosition = categoryPosition
  if finalPosition < 0:
    finalPosition = 0

  self.controller.reorderCommunityCategories(categoryId, finalPosition)

method toggleCollapsedCommunityCategoryAsync*(self: Module, categoryId: string, collapsed: bool) =
  self.controller.toggleCollapsedCommunityCategoryAsync(categoryId, collapsed)

method toggleCollapsedThreads*(self: Module, chatId: string, collapsed: bool) =
  let model = self.view.chatsModel()
  let item = model.getItemById(chatId)
  if item.isNil or item.isCategory or item.isThread or item.threadsCollapsed == collapsed:
    return
  self.chatService.saveThreadsCollapsedAsync(chatId, collapsed)

method onThreadsCollapseSaved*(self: Module, chatId: string, collapsed: bool) =
  self.view.chatsModel().setThreadsCollapsed(chatId, collapsed)

method reorderCommunityChat*(self: Module, categoryId: string, chatId: string, toPosition: int) =
  self.controller.reorderCommunityChat(categoryId, chatId, toPosition + 1)

method setLoadingHistoryMessagesInProgress*(self: Module, isLoading: bool) =
  self.view.setLoadingHistoryMessagesInProgress(isLoading)

method addOrUpdateChat(self: Module,
    chat: ChatDto,
    communityId: string,
    belongsToCommunity: bool,
    events: UniqueUUIDEventEmitter,
    settingsService: settings_service.Service,
    nodeConfigurationService: node_configuration_service.Service,
    contactService: contact_service.Service,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    messageService: message_service.Service,
    mailserversService: mailservers_service.Service,
    sharedUrlsService: shared_urls_service.Service,
    setChatAsActive: bool = true,
    insertIntoModel: bool = true,
    isSectionBuild: bool = false,
  ): ChatItem =
  let sectionId = self.controller.getMySectionId()
  if belongsToCommunity and sectionId != chat.communityId or
    not belongsToCommunity and sectionId != singletonInstance.userProfile.getPubKey():
    return

  if not isSectionBuild:
    self.updateBadgeNotifications(chat, chat.unviewedMessagesCount > 0, chat.unviewedMentionsCount)

  if not self.chatsLoaded:
    return

  let activeChatId = self.controller.getActiveChatId()
  if chat.id == activeChatId:
    self.updateActiveChatMembership()

  result = self.getChatItemFromChatDto(chat, communityId, setChatAsActive)

  if self.doesCatOrChatExist(chat.id):
    if self.chatContentModules.contains(chat.id):
      self.chatContentModules[chat.id].onChatUpdated(result)

    self.changeMutedOnChat(chat.id, chat.muted)
    self.changeCanPostValues(chat.id, result.canPost, result.canView, result.canPostReactions, result.viewersCanPostReactions)
    self.view.chatsModel().setItemPermissionsRequired(chat.id, result.requiresPermissions)
    self.view.chatsModel().setItemLocked(chat.id, result.locked)
    self.view.chatsModel().updateMissingEncryptionKey(chat.id, result.missingEncryptionKey)
    if (chat.chatType == ChatType.PrivateGroupChat):
      self.onGroupChatDetailsUpdated(chat.id, chat.name, chat.color, chat.icon)
    elif (chat.chatType != ChatType.OneToOne):
      self.onChatRenamed(chat.id, chat.name)
    return

  self.addNewChat(
      result,
      chat,
      belongsToCommunity,
      events.eventsEmitter(),
      settingsService,
      nodeConfigurationService,
      contactService,
      chatService,
      communityService,
      messageService,
      mailserversService,
      sharedUrlsService,
      setChatAsActive,
      insertIntoModel,
      isSectionBuild,
    )

method contactsStatusUpdated*(self: Module, statusUpdates: seq[StatusUpdateDto]) =
  for s in statusUpdates:
    let status = toOnlineStatus(s.statusType)
    self.view.chatsModel().updateItemOnlineStatusById(s.publicKey, status)
    if not self.roster.isNil:
      self.roster.onlineStatusChanged(s.publicKey)

method createOrEditCommunityTokenPermission*(self: Module, permissionId: string, permissionType: int, tokenCriteriaJson: string, channelIDs: seq[string], isPrivate: bool) =

  var tokenPermission = CommunityTokenPermissionDto()
  tokenPermission.id = permissionId
  tokenPermission.isPrivate = isPrivate
  tokenPermission.`type` = TokenPermissionType(permissionType)
  tokenPermission.chatIDs = channelIDs

  if tokenPermission.`type` != TokenPermissionType.View and tokenPermission.`type` != TokenPermissionType.ViewAndPost:
    tokenPermission.chatIDs = @[]

  let emitUnexistingKeyError = proc(key: string) =
    error "unexisting key: ", key, methodName="createOrEditCommunityTokenPermission"
    let communityId = self.controller.getMySectionId()
    if permissionId == "":
      self.onCommunityTokenPermissionCreationFailed(communityId)
      return
    self.onCommunityTokenPermissionUpdateFailed(communityId)

  var toSave: seq[SaveCriterion]
  let tokenCriteriaJsonObj = tokenCriteriaJson.parseJson
  for tokenCriteria in tokenCriteriaJsonObj:
    let key = tokenCriteria{"key"}.getStr() # can be group key or token key or community token key or collectible key
    var contractAddresses = initTable[int, string]()
    var tokenCriteriaDto = tokenCriteria.toTokenCriteriaDto
    tokenCriteriaDto.amountInWei = tokenCriteria{"amount"}.getStr

    # The worker resolves ERC20 chains from the token group.
    if tokenCriteriaDto.`type` == TokenType.ERC20:
      toSave.add(SaveCriterion(key: key, criterion: tokenCriteriaDto))
      continue

    if tokenCriteriaDto.`type` != TokenType.ENS:
      if not service_common_utils.isTokenKey(key):
        # handle token group
        var tokens = self.controller.getTokensByGroupKey(key)
        if tokens.len == 0:
          # fallback to get token by key or group key from all tokens
          let token = self.controller.getTokenByKeyOrGroupKeyFromAllTokens(key)
          if not token.isNil:
            tokens = @[token]
        if tokens.len == 0:
          emitUnexistingKeyError(key)
          return
        for token in tokens:
          contractAddresses[token.chainId] = token.address
        tokenCriteriaDto.applyResolvedTokenData(tokens[^1].name, tokens[^1].symbol, tokens[^1].decimals,
          tokenCriteria.hasOwnTokenData)
      else:
        let tokenKey = service_common_utils.communityKeyToTokenKey(key)
        let token = self.controller.getTokenByKey(tokenKey)
        if token.isNil:
          if not tokenCriteriaDto.applyUnresolvedTokenKey(key):
            emitUnexistingKeyError(key)
            return
          contractAddresses = tokenCriteriaDto.contractAddresses
        else:
          contractAddresses[token.chainId] = token.address
          tokenCriteriaDto.applyResolvedTokenData(token.name, token.symbol, token.decimals,
            tokenCriteria.hasOwnTokenData)

    tokenCriteriaDto.contractAddresses = contractAddresses
    toSave.add(SaveCriterion(key: key, criterion: tokenCriteriaDto))

  self.controller.createOrEditCommunityTokenPermission(tokenPermission, toSave)

method deleteCommunityTokenPermission*(self: Module, permissionId: string) =
  self.controller.deleteCommunityTokenPermission(permissionId)

method collectCommunityMetricsMessagesTimestamps*(self: Module, intervals: string) =
  self.controller.collectCommunityMetricsMessagesTimestamps(intervals)

method setCommunityMetrics*(self: Module, metrics: CommunityMetricsDto) =
  self.view.setCommunityMetrics($$metrics)

method collectCommunityMetricsMessagesCount*(self: Module, intervals: string) =
  self.controller.collectCommunityMetricsMessagesCount(intervals)

method getPermissionsToJoinCheckOngoing*(self: Module): bool =
  self.view.getPermissionsCheckOngoing()

method setPermissionsToJoinCheckOngoing*(self: Module, value: bool) =
  self.view.setPermissionsCheckOngoing(value)

method getChannelsPermissionsCheckOngoing*(self: Module): bool =
  for id, chat_item in self.view.chatsModel().items():
    if self.view.chatsModel().getItemPermissionsRequired(chat_item.id):
      return chat_item.permissionsCheckOngoing
  return false

method setChannelsPermissionsCheckOngoing*(self: Module, value: bool) =
  for id, chat_item in self.view.chatsModel().items():
    if self.view.chatsModel().getItemPermissionsRequired(chat_item.id):
      self.view.chatsModel().updatePermissionsCheckOngoing(chat_item.id, true)

method onWaitingOnNewCommunityOwnerToConfirmRequestToRejoin*(self: Module) =
  self.view.setWaitingOnNewCommunityOwnerToConfirmRequestToRejoin(true)

method loadCommunityMemberMessages*(self: Module, communityId: string, memberPubKey: string) =
  self.view.getMemberMessagesModel().clear()
  self.controller.loadCommunityMemberMessages(communityId, memberPubKey)

method onCommunityMemberMessagesLoaded*(self: Module, messages: seq[MessageDto]) =
  var viewItems: seq[member_msg_item.Item]
  for message in messages:
    let item = self.buildCommunityMemberMessageItem(message)
    viewItems.add(item)

  if viewItems.len == 0:
    return

  self.view.getMemberMessagesModel().insertItemsBasedOnClock(viewItems)

method deleteCommunityMemberMessages*(self: Module, memberPubKey: string, messageId: string, chatId: string) =
  self.controller.deleteCommunityMemberMessages(memberPubKey, messageId, chatId)

method onCommunityMemberMessagesDeleted*(self: Module, deletedMessages: seq[string]) =
  if self.view.getMemberMessagesModel().rowCount > 0:
    for deletedMessageId in deletedMessages:
      self.view.getMemberMessagesModel().removeItem(deletedMessageId)

method communityContainsChat*(self: Module, chatId: string): bool =
  return self.view.chatsModel().isItemWithIdAdded(chatId)

method scrollToMessageInOpenThreadPanel*(self: Module, chatId, threadId, messageId: string): bool =
  if not THREADS_ENABLED or threadId.len == 0 or messageId.len == 0 or
      self.view.getOpenThreadId() != threadId or self.view.getOpenThreadParentChatId() != chatId or
      self.controller.getActiveChatId() != chatId:
    return false

  let parentItem = self.view.chatsModel().getItemById(chatId)
  let content = self.chatContentModules.getOrDefault(threadId)
  if parentItem.isNil or not parentItem.canView or content.isNil:
    return false

  self.pendingNavigation.clear()
  if self.pendingThreadNavigation:
    self.clearPendingThreadRestore(clearSettings = false)
  if not content.isLoaded():
    content.load(self.view.chatsModel().getItemById(threadId))
  content.scrollToMessage(messageId)
  return true

method openCommunityChatAndScrollToMessage*(self: Module, chatId: string, messageId: string,
    threadId: string = "", fromMessageLink = false): bool =
  if chatId.len == 0 or (threadId.len > 0 and not THREADS_ENABLED):
    return false

  if self.pendingThreadNavigation:
    self.clearPendingThreadRestore(clearSettings = false)

  if not self.chatsLoaded:
    self.pendingOneToOneChatId = ""
    self.pendingNavigation = ChatNavigation(chatId: chatId, messageId: messageId, threadId: threadId,
      fromMessageLink: fromMessageLink)
    return true

  self.pendingNavigation.clear()
  let parentItem = self.view.chatsModel().getItemById(chatId)
  if parentItem.isNil:
    return false

  if self.pendingThreadId.len > 0:
    self.clearPendingThreadRestore(clearSettings = false)

  var conversationId = chatId
  if THREADS_ENABLED and threadId.len > 0:
    if parentItem.isThread or not parentItem.canView:
      return false
    let existingThread = self.view.chatsModel().getItemById(threadId)
    if not existingThread.isNil and (not existingThread.isThread or existingThread.parentChatId != chatId):
      return false
    let thread = self.controller.getThreadById(chatId, threadId)
    if thread.deleted:
      self.setActiveItem(chatId)
      return false
    if thread.threadId.len == 0:
      self.setActiveItem(chatId)
      self.pendingThreadId = threadId
      self.pendingThreadParentChatId = chatId
      self.pendingThreadPresentation = THREAD_PRESENTATION_SELECTED_CHAT
      self.pendingThreadMessageId = messageId
      self.pendingThreadNavigation = true
      self.controller.loadChatThreadsForChats(@[chatId])
      return true
    self.openThreadAsChat(chatId, threadId, thread.name, thread.parentMessageId,
      hasUnreadMessages = thread.unviewedMessagesCount > 0,
      notificationsCount = thread.unviewedMentionsCount)
    conversationId = threadId

  if self.view.chatsModel().getItemById(conversationId).isNil:
    return false

  if THREADS_ENABLED and threadId.len > 0:
    self.closeThreadPanel()
  self.setActiveItem(conversationId)
  if conversationId notin self.chatContentModules or (fromMessageLink and not parentItem.canView):
    return false
  if messageId.len > 0:
    self.chatContentModules[conversationId].scrollToMessage(messageId, fromMessageLink)
  return true

method updateRequestToJoinState*(self: Module, state: RequestToJoinState) =
  self.view.setRequestToJoinState(state)

method communityMemberReevaluationStatusUpdated*(self: Module, status: CommunityMemberReevaluationStatus) =
  self.view.setCommunityMemberReevaluationStatus(status.int)

method markAllReadInCommunity*(self: Module) =
  self.controller.markAllReadInCommunity()
