import nimqml
import json, strutils, chronicles, sequtils, tables, std/algorithm
import io_interface
import ../io_interface as delegate_interface
import view, controller
import ./chat_postability
import ./models/[result_model, result_item, chat_search_item, chat_search_model, location_menu_model, location_menu_item, location_menu_sub_item, location_menu_sub_model]
import ../../shared_models/message_item
from ../../shared_models/section_item import SectionType

import ../../../global/global_singleton
import ../../../global/feature_flags
import app/core/eventemitter
import app_service/common/types
import app_service/service/contacts/service as contact_service
import app_service/service/chat/service as chat_service
import app_service/service/community/service as community_service
import app_service/service/message/service as message_service

export io_interface

logScope:
  topics = "app-search-module"

# Constants used in this module
const SEARCH_MENU_LOCATION_CHAT_SECTION_NAME = "Chat"
const SEARCH_RESULT_COMMUNITIES_SECTION_NAME = "Communities"
const SEARCH_RESULT_CHATS_SECTION_NAME = "Chats"
const SEARCH_RESULT_CHANNELS_SECTION_NAME = "Channels"
const SEARCH_RESULT_MESSAGES_SECTION_NAME = "Messages"

type
  Module* = ref object of io_interface.AccessInterface
    delegate: delegate_interface.AccessInterface
    view: View
    viewVariant: QVariant
    controller: Controller
    moduleLoaded: bool
    chatsLoaded: bool
    communitiesLoaded: bool
    threadLocationChatId: string
    switcherOpen: bool
    sharePickerOpen: bool
    switcherParents: Table[string, ChatSearchItem]

proc newModule*(delegate: delegate_interface.AccessInterface, events: EventEmitter, contactsService: contact_service.Service,
  chatService: chat_service.Service, communityService: community_service.Service, messageService: message_service.Service):
  Module =
  result = Module()
  result.delegate = delegate
  result.view = view.newView(result)
  result.viewVariant = newQVariant(result.view)
  result.controller = controller.newController(result, events, contactsService, chatService, communityService,
  messageService)
  result.moduleLoaded = false

method delete*(self: Module) =
  self.view.delete
  self.viewVariant.delete
  self.controller.delete

method load*(self: Module) =
  self.controller.init()
  self.view.load()

method isLoaded*(self: Module): bool =
  return self.moduleLoaded

method viewDidLoad*(self: Module) =
  self.moduleLoaded = true
  self.delegate.appSearchDidLoad()

method getModuleAsVariant*(self: Module): QVariant =
  return self.viewVariant

proc getChatSubItems(self: Module, chats: seq[ChatDto], categories: seq[Category] = @[]): seq[location_menu_sub_item.SubItem] =
  var highestPosition = 0
  var categoryChats: OrderedTable[int, seq[ChatDto]] = initOrderedTable[int, seq[ChatDto]]()

  for chatDto in chats:
    if not chatDto.canView and not chatDto.missingEncryptionKey:
      continue
    
    var chatName = chatDto.name
    var chatImage = chatDto.icon
    var colorId: int = 0
    let isOneToOneChat = chatDto.chatType == ChatType.OneToOne
    if isOneToOneChat:
      (chatName, chatImage, _) = self.controller.getOneToOneChatNameAndImage(chatDto.id)
      colorId = self.controller.getColorId(chatDto.id)
    elif chatDto.chatType == ChatType.CommunityChat:
      if chatDto.categoryId != "":
        for cat in categories:
          if cat.id == chatDto.categoryId:
            if not categoryChats.hasKey(cat.position):
              categoryChats[cat.position] = @[]
            categoryChats[cat.position].add(chatDto)
            break
        continue
      else:
        if chatDto.position > highestPosition:
          highestPosition = chatDto.position

    let subItem = location_menu_sub_item.initSubItem(
      chatDto.id,
      chatName,
      image = if (chatImage != ""): chatImage else: chatDto.emoji,
      icon = "",
      chatDto.color,
      isOneToOneChat,
      isImage = chatImage != "",
      chatDto.position,
      chatDto.timestamp.int,
      colorId,
    )
    result.add(subItem)

  # Add category chats by adjusting the position by taking into account the category position
  let sortedKeys = toSeq(categoryChats.keys).sorted()
  for categoryPosition in sortedKeys:
    highestPosition.inc()
    for chat in categoryChats[categoryPosition]:
      let chatPosition = chat.position + highestPosition
      result.add(location_menu_sub_item.initSubItem(
        chat.id,
        chat.name,
        chat.emoji,
        icon = "",
        chat.color,
        isUserIcon = false,
        isImage = false,
        chatPosition,
        chat.timestamp.int,
      ))
    highestPosition += categoryChats[categoryPosition].len

proc buildLocationMenuForCommunity(self: Module, community: CommunityDto): location_menu_item.Item =
  var item = location_menu_item.initItem(
    community.id,
    community.name,
    community.images.thumbnail,
    icon="",
    community.color
  )

  var subItems = self.getChatSubItems(community.chats, community.categories)
  item.setSubItems(subItems)

  return item

method prepareLocationMenuModel*(self: Module) =
  var items: seq[location_menu_item.Item]

  # Personal Section
  let myPubKey = singletonInstance.userProfile.getPubKey()
  var personalItem = location_menu_item.initItem(
    value = myPubKey,
    text = SEARCH_MENU_LOCATION_CHAT_SECTION_NAME,
    image = "",
    icon = "chat",
  )

  var subItems = self.getChatSubItems(self.controller.getChatsForPersonalSection())
  personalItem.setSubItems(subItems)
  items.add(personalItem)

  # Community sections
  for c in self.controller.joinedAndSpectatedCommunities():
    if c.joined:
      items.add(self.buildLocationMenuForCommunity(c))

  self.view.locationMenuModel().setItems(items)

method prepareThreadLocationsForSection*(self: Module, sectionId: string) =
  if not THREADS_ENABLED:
    return
  let section = self.view.locationMenuModel().getItemForValue(sectionId)
  if not section.isNil:
    self.controller.loadThreadLocationsForChats(section.subItems.chatIds())

method onActiveChatChange*(self: Module, sectionId: string, chatId: string, threadId: string = "") =
  self.controller.setActiveSectionIdAndChatId(sectionId, chatId, threadId)

method setSearchLocation*(self: Module, location: string, subLocation: string, threadId: string = "") =
  self.controller.setSearchLocation(location, subLocation, if THREADS_ENABLED: threadId else: "")

method prepareThreadLocationMenuModel*(self: Module, chatId: string) =
  self.threadLocationChatId = chatId
  self.view.threadLocationMenuModel().setItems(@[])
  self.view.setThreadLocationsState(THREADS_ENABLED and chatId.len > 0, false)
  if THREADS_ENABLED and chatId.len > 0:
    self.controller.loadThreadLocations(chatId)

proc rebuildSwitcherThreads(self: Module)

method onThreadLocationsLoaded*(self: Module, threads: seq[ThreadDto], completedChatIds: seq[string]) =
  if (self.switcherOpen or self.sharePickerOpen) and (completedChatIds.anyIt(self.switcherParents.hasKey(it)) or
      threads.anyIt(self.switcherParents.hasKey(it.chatId))):
    self.rebuildSwitcherThreads()

  for thread in threads:
    if thread.deleted:
      self.view.searchResultModel().removeItems(self.controller.forgetThreadResults(thread.chatId, thread.threadId))
      if thread.chatId == self.threadLocationChatId:
        self.view.threadLocationMenuModel().removeItemForValue(thread.threadId)

  var availability = initTable[string, bool]()
  for chatId in completedChatIds:
    availability[chatId] = false
  for thread in threads:
    if not thread.deleted and availability.hasKey(thread.chatId):
      availability[thread.chatId] = true
  self.view.locationMenuModel().updateThreadAvailability(availability)

  if self.threadLocationChatId.len == 0 or self.threadLocationChatId notin completedChatIds:
    return
  var items: seq[location_menu_sub_item.SubItem]
  for thread in threads:
    if thread.deleted or thread.chatId != self.threadLocationChatId:
      continue
    items.add(location_menu_sub_item.initSubItem(thread.threadId, thread.name, "", "thread", "",
      false, false, 0, 0))
  items.sort(proc(a, b: location_menu_sub_item.SubItem): int =
    result = cmp(a.text.toLower, b.text.toLower)
    if result == 0:
      result = cmp(a.value, b.value))
  self.view.threadLocationMenuModel().setItems(items)
  self.view.setThreadLocationsState(false, false)

method onThreadLocationsFailed*(self: Module, chatId: string) =
  if chatId == self.threadLocationChatId:
    self.view.setThreadLocationsState(false, true)

method getSearchLocationObject*(self: Module, chatId: string = "", threadId: string = ""): string =
  var sectionId = self.controller.activeSectionId()
  let parentChatId = if chatId.len > 0: chatId else: self.controller.activeChatId()
  let selectedThreadId = if threadId.len > 0: threadId
    elif chatId.len == 0: self.controller.activeThreadId()
    else: ""
  var thread: ThreadDto
  if THREADS_ENABLED and selectedThreadId.len > 0:
    thread = self.controller.getThreadById(parentChatId, selectedThreadId)

  if parentChatId.len > 0:
    let chat = self.controller.getChatDetails("", parentChatId)
    if chat.id.len > 0:
      sectionId = if chat.communityId.len > 0: chat.communityId else: singletonInstance.userProfile.getPubKey()

  var jsonObject = %* { "location": "", "subLocation": "", "thread": "" }
  let item = self.view.locationMenuModel().getItemForValue(sectionId)
  if not item.isNil:
    jsonObject["location"] = item.toJsonNode()
    let subItem = item.getSubItemForValue(parentChatId)
    if not subItem.isNil:
      jsonObject["subLocation"] = subItem.toJsonNode()
      if THREADS_ENABLED and selectedThreadId.len > 0:
        jsonObject["thread"] = %* { "value": selectedThreadId,
          "text": thread.name }
  return Json.encode(jsonObject)

method searchMessages*(self: Module, searchTerm: string) =
  if (searchTerm.len == 0):
    self.controller.invalidateSearch()
    self.view.searchResultModel().clear()
    self.view.emitAppSearchCompletedSignal()
    return

  self.controller.searchMessages(searchTerm)

proc getResultItemFromChats(self: Module, sectionId: string, chats: seq[ChatDto], sectionName: string): seq[result_item.Item] =
  if self.controller.searchThreadId().len > 0:
    return
  if (self.controller.searchSubLocation().len == 0 and self.controller.searchLocation().len == 0) or
      self.controller.searchLocation() == sectionId:
    
    let searchTerm = self.controller.searchTerm().toLower
    for chatDto in chats:
      if chatDto.isHiddenChat:
        continue

      var chatName = chatDto.name
      var chatImage = chatDto.icon
      var colorId: int = 0
      let isOneToOneChat = chatDto.chatType == ChatType.OneToOne
      if(isOneToOneChat):
        (chatName, chatImage, _) = self.controller.getOneToOneChatNameAndImage(chatDto.id)
        colorId = self.controller.getColorId(chatDto.id)

      var rawChatName = chatName
      if(chatName.startsWith("@")):
        rawChatName = chatName[1 ..^ 1]

      if rawChatName.toLower.contains(searchTerm):
        let item = result_item.initItem(
          chatDto.id,
          content="",
          time="",
          titleId=chatDto.id,
          title=chatName,
          SEARCH_RESULT_CHANNELS_SECTION_NAME,
          chatImage,
          chatDto.color,
          badgePrimaryText="",
          badgeSecondaryText="",
          chatImage,
          chatDto.color,
          false,
          isOneToOneChat,
          colorId)

        self.controller.addResultItemDetails(chatDto.id, sectionId, chatDto.id)
        result.add(item)

method onSearchMessagesDone*(self: Module, messages: seq[MessageDto], failed = false) =
  self.controller.clearResultItemDetails()
  if failed:
    self.view.searchResultModel().clear()
    self.view.emitAppSearchCompletedSignal(failed = true)
    return

  var items: seq[result_item.Item]
  var resultThreads = initTable[(string, string), ThreadDto]()

  # Add Personal section chats
  let myPubKey = singletonInstance.userProfile.getPubKey()
  let personalItems = self.getResultItemFromChats(myPubKey, self.controller.getChatsForPersonalSection(), SEARCH_RESULT_CHATS_SECTION_NAME)
  var channels = personalItems

  # Add Communities
  let searchTerm = self.controller.searchTerm().toLower
  for community in self.controller.joinedAndSpectatedCommunities():
    if self.controller.searchLocation().len == 0 and self.controller.searchThreadId().len == 0 and
        community.name.toLower.contains(searchTerm):
      let item = result_item.initItem(
        community.id,
        content="",
        time="",
        titleId=community.id,
        title=community.name,
        SEARCH_RESULT_COMMUNITIES_SECTION_NAME,
        community.images.thumbnail,
        community.color,
        badgePrimaryText="",
        badgeSecondaryText="",
        community.images.thumbnail,
        community.color,
        badgeIsLetterIdenticon=false)

      self.controller.addResultItemDetails(community.id, community.id)
      items.add(item)

    # Add channels
    let communityChatItems = self.getResultItemFromChats(community.id, community.chats, SEARCH_RESULT_CHANNELS_SECTION_NAME)
    if communityChatItems.len > 0:
      channels.add(communityChatItems)

  # Add channels in order as requested by the design
  items.add(channels)

  # Add messages
  for m in messages:
    if m.contentType notin [
        ContentType.Message,
        ContentType.ContactRequest,
        ContentType.DiscordMessage,
        ContentType.BridgeMessage,
        ContentType.Image,
      ]:
      continue

    let chatId = if m.localChatId.len > 0: m.localChatId else: m.chatId
    let chatDto = self.controller.getChatDetails("", chatId)
    if chatDto.id.len == 0:
      continue
    let community {.cursor.} = self.controller.getCommunityById(chatDto.communityId)
    if chatDto.chatType == ChatType.CommunityChat and not community.getCommunityChat(chatDto.id).canView:
      continue
    let resultThreadId = if THREADS_ENABLED:
      (if self.controller.searchThreadId().len > 0: self.controller.searchThreadId() else: m.threadId)
      else: ""
    let threadKey = (chatId, resultThreadId)
    if resultThreadId.len > 0 and not resultThreads.hasKey(threadKey):
      resultThreads[threadKey] = self.controller.getThreadById(chatId, resultThreadId)
    let resultThread = resultThreads.getOrDefault(threadKey)
    var (senderName, senderImage, _) = self.controller.getContactNameAndImage(m.`from`)
    if(m.`from` == singletonInstance.userProfile.getPubKey()):
      senderName = "You"

    let messageText = m.unparsedText
    let colorId = self.controller.getColorId(m.`from`)

    if(chatDto.communityId.len == 0):
      var chatName = chatDto.name
      var chatImage = chatDto.icon
      if(chatDto.chatType == ChatType.OneToOne):
        (chatName, chatImage, _) = self.controller.getOneToOneChatNameAndImage(chatDto.id)
      let item = result_item.initItem(m.id, messageText, $m.timestamp, m.`from`, senderName,
        SEARCH_RESULT_MESSAGES_SECTION_NAME, senderImage, chatDto.color, chatName, resultThread.name, chatImage,
        chatDto.color, false, true, colorId)

      self.controller.addResultItemDetails(m.id, singletonInstance.userProfile.getPubKey(),
        chatDto.id, m.id, resultThreadId)
      items.add(item)
    else:
      let channelName = "#" & chatDto.name & (if resultThread.name.len > 0: " › " & resultThread.name else: "")
      let item = result_item.initItem(m.id, messageText, $m.timestamp, m.`from`, senderName,
        SEARCH_RESULT_MESSAGES_SECTION_NAME, senderImage, chatDto.color,
        community.name,
        channelName,
        community.images.thumbnail,
        community.color, false, true, colorId)

      self.controller.addResultItemDetails(m.id, chatDto.communityId, chatDto.id, m.id, resultThreadId)
      items.add(item)

  self.view.searchResultModel().set(items)
  self.view.emitAppSearchCompletedSignal()

method resultItemClicked*(self: Module, itemId: string) =
  self.controller.resultItemClicked(itemId)

method updateSearchLocationIfPointToChatWithId*(self: Module, chatId: string) =
  if self.controller.activeChatId() == chatId:
    self.controller.setSearchLocation(self.controller.activeSectionId(), "")

proc canShowChatPreview(self: Module, chat: ChatDto): bool =
  if chat.chatType == ChatType.CommunityChat:
    return self.controller.getCommunityById(chat.communityId).getCommunityChat(chat.id).canView
  return chat.id.len > 0

proc refreshCommunityChatPreview(self: Module, chat: ChatDto) =
  let canRead = self.canShowChatPreview(chat)
  if not canRead:
    self.view.searchResultModel().removeItems(self.controller.forgetChannelMessageResults(chat.id))
  let preview = if canRead:
    self.controller.getChatDetails("", chat.id).lastMessage.lastMessageUnparsedText
  else:
    ""
  self.view.chatSearchModel().updateLastMessageUnparsedTextOnChatItem(chat.id, preview)

proc createChatSearchItem(self: Module, chat: ChatDto, personalChatSectionId, personalChatSectionName: string): ChatSearchItem =
  let isCommunity = chat.chatType == ChatType.CommunityChat and chat.communityId != ""

  # skip hidden chats
  if isCommunity:
    let community {.cursor.} = self.controller.getCommunityById(chat.communityId)
    if not community.hasCommunityChat(chat.id):
      return nil
    if community.getCommunityChat(chat.id).isHiddenChat:
      return nil

  var chatName = chat.name
  var chatImage = chat.icon
  var colorId: int = 0
  var sectionId = personalChatSectionId
  var sectionName = personalChatSectionName
  var contactRequestState = ContactRequestState.None
  if chat.chatType == ChatType.OneToOne:
    # TODO find a way to populate the chat with the contact details and use as single source of truth
    let contactDetails = self.controller.getContactDetails(chat.id)
    contactRequestState = contactDetails.dto.contactRequestState
    chatName = contactDetails.defaultDisplayName
    chatImage = contactDetails.icon
    colorId = self.controller.getColorId(chat.id)
  elif chat.chatType == ChatType.CommunityChat:
    sectionId = chat.communityId
    sectionName = self.delegate.getSectionName(sectionId)

  var onlineStatus = OnlineStatus.Inactive.int
  if chat.chatType == ChatType.OneToOne:
    onlineStatus = toOnlineStatus(self.controller.getStatusForContactWithId(chat.id).statusType).int

  result = chat_search_item.initItem(
    chat.id,
    chatName,
    chat.color,
    colorId,
    chatImage,
    sectionId,
    sectionName,
    chat.emoji,
    chat.chatType.int,
    lastMessageUnparsedText = (if self.canShowChatPreview(chat): chat.lastMessage.lastMessageUnparsedText else: ""),
    lastMessageTimestamp = chat.timestamp.int,
    # Fallback for chats that predate the lastOwnMessageTimestamp column
    lastOwnMessageTimestamp = max(chat.lastOwnMessageTimestamp.int,
      if chat.lastMessage.`from` == singletonInstance.userProfile.getPubKey(): chat.timestamp.int else: 0),
    # Post rights for channels live on the community's own chat record
    canPost =
      if isCommunity:
        self.controller.getCommunityById(chat.communityId).getCommunityChat(chat.id).canPost
      else:
        canPostInChat(chat, contactRequestState, singletonInstance.userProfile.getPubKey()),
    membersCount = chat.members.len,
    onlineStatus = onlineStatus,
  )
  if isCommunity:
    result.communityThumbnail = self.controller.getCommunityById(chat.communityId).images.thumbnail

proc rebuildSwitcherThreads(self: Module) =
  var items: seq[ChatSearchItem]
  for chatId, parent in self.switcherParents:
    for thread in self.controller.cachedChatThreads(chatId):
      if not thread.deleted and thread.threadId.len > 0:
        items.add(initThreadItem(parent, thread.threadId, thread.name, thread.archived))
  self.view.switcherThreadModel().setItems(items)

proc refreshSwitcherParents(self: Module) =
  if not (self.switcherOpen or self.sharePickerOpen):
    return

  let sectionId = self.delegate.getSectionId(SectionType.Chat)
  let sectionName = self.delegate.getSectionName(sectionId)
  var parents: Table[string, ChatSearchItem]
  var newParentIds: seq[string]
  for chat in self.controller.getAllChats():
    if chat.chatType == ChatType.CommunityChat:
      let community {.cursor.} = self.controller.getCommunityById(chat.communityId)
      if not (community.joined or community.spectated) or not community.getCommunityChat(chat.id).canView:
        continue
    elif not chat.isActivePersonalChat():
      continue

    let parent = self.createChatSearchItem(chat, sectionId, sectionName)
    if parent.isNil:
      continue
    parents[chat.id] = parent
    if not self.switcherParents.hasKey(chat.id):
      newParentIds.add(chat.id)

  self.switcherParents = parents
  self.rebuildSwitcherThreads()
  self.controller.loadThreadLocationsForChats(newParentIds)

proc updateThreadPickerState(self: Module) =
  if self.switcherOpen or self.sharePickerOpen:
    self.refreshSwitcherParents()
  else:
    self.switcherParents.clear()
    self.view.switcherThreadModel().setItems(@[])

method setSwitcherOpen*(self: Module, open: bool) =
  self.switcherOpen = open and THREADS_ENABLED
  self.updateThreadPickerState()

method setSharePickerOpen*(self: Module, open: bool) =
  self.sharePickerOpen = open and THREADS_ENABLED
  self.updateThreadPickerState()

method onSwitcherThreadsInvalidated*(self: Module, chatId: string) =
  if self.switcherParents.hasKey(chatId):
    self.rebuildSwitcherThreads()
    self.controller.loadThreadLocations(chatId)

method buildChatSearchModel*(self: Module) =
  var items: seq[ChatSearchItem] = @[]

  let personalChatSectionId = self.delegate.getSectionId(SectionType.Chat)
  let personalChatSectionName = self.delegate.getSectionName(personalChatSectionId)

  for chat in self.controller.getAllChats():
    let item = self.createChatSearchItem(chat, personalChatSectionId, personalChatSectionName)
    if item == nil:
      continue
    items.add(item)

  self.view.chatSearchModel().setItems(items)

method onEverythingLoaded*(self: Module) =
  self.view.chatSearchModel().onEverythingLoaded()

method updateChatItems*(self: Module, updatedChats: seq[ChatDto]) =
  self.refreshSwitcherParents()
  for chat in updatedChats:
    if chat.chatType == ChatType.CommunityChat:
      self.refreshCommunityChatPreview(chat)
    let index = self.view.chatSearchModel().getItemIndexById(chat.id)

    if not chat.active and index == -1:
      # If the chat is not active and not in the model, we skip it
      continue

    # Chat is active and not in the model, so we add it
    if chat.active and index == -1:
      let item = self.createChatSearchItem(chat, self.delegate.getSectionId(SectionType.Chat),
        self.delegate.getSectionName(self.delegate.getSectionId(SectionType.Chat)))
      if item == nil:
        continue
      self.view.chatSearchModel().addItem(item)
      continue

    if not chat.active and index > -1:
      # If the chat is not active and in the model, we remove it
      self.view.chatSearchModel().removeItemByIndex(index)
      continue

    if chat.lastOwnMessageTimestamp > 0:
      self.view.chatSearchModel().updateLastOwnMessageTimestampOnChatItem(chat.id, chat.lastOwnMessageTimestamp.int)
    if chat.chatType == ChatType.OneToOne:
      # 1-1 chat properties are updated when a contact is updated, so we can skip it here
      continue
    self.view.chatSearchModel().updateChatItem(chat.id, chat.name, chat.color, chat.icon, chat.emoji)
    self.view.chatSearchModel().updateCanPostOnChatItem(chat.id,
      canPostInChat(chat, ContactRequestState.None, singletonInstance.userProfile.getPubKey()))
    self.view.chatSearchModel().updateMembersCountOnChatItem(chat.id, chat.members.len)

method contactsStatusUpdated*(self: Module, statusUpdates: seq[StatusUpdateDto]) =
  for s in statusUpdates:
    self.view.chatSearchModel().updateOnlineStatusOnChatItem(s.publicKey, toOnlineStatus(s.statusType).int)

method contactUpdated*(self: Module, contactId: string) =
  let contactDetails = self.controller.getContactDetails(contactId)
  self.view.chatSearchModel().updateChatItem(contactId, contactDetails.defaultDisplayName, color = "",
    contactDetails.icon, emoji = "")
  self.view.chatSearchModel().updateCanPostOnChatItem(contactId,
    canPostInOneToOne(contactDetails.dto.contactRequestState, contactId, singletonInstance.userProfile.getPubKey()))

method communityEdited*(self: Module, community: CommunityDto) =
  self.refreshSwitcherParents()
  self.view.chatSearchModel().updateCommunityOnChats(community.id, community.name, community.images.thumbnail)

method chatAdded*(self: Module, chat: ChatDto) =
  self.refreshSwitcherParents()
  let personalChatSectionId = self.delegate.getSectionId(SectionType.Chat)
  let personalChatSectionName = self.delegate.getSectionName(personalChatSectionId)

  let item = self.createChatSearchItem(chat, personalChatSectionId, personalChatSectionName)
  if item == nil:
    return
  self.view.chatSearchModel().addItem(item)

method chatRemoved*(self: Module, chatId: string) =
  if self.switcherParents.hasKey(chatId):
    self.switcherParents.del(chatId)
    self.rebuildSwitcherThreads()
  self.view.chatSearchModel().removeItemById(chatId)

method updateLastOwnMessageTimestamp*(self: Module, chatId: string, lastOwnMessageTimestamp: int) =
  if lastOwnMessageTimestamp > 0:
    self.view.chatSearchModel().updateLastOwnMessageTimestampOnChatItem(chatId, lastOwnMessageTimestamp)

method updateLastMessage*(self: Module, chatId: string, lastMessage: MessageDto, lastMessageTimestamp: int) =
  self.view.chatSearchModel().updateLastMessageUnparsedTextOnChatItem(
    chatId,
    (if self.canShowChatPreview(self.controller.getChatDetails("", chatId)): lastMessage.lastMessageUnparsedText else: ""),
  )
  if lastMessageTimestamp > 0:
    self.view.chatSearchModel().updateLastMessageTimestampOnChatItem(chatId, lastMessageTimestamp)
