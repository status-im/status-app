import app/modules/shared_models/model_utils
import nimqml, tables
when defined(QT_MODEL_SPY):
  import app/modules/shared/qt_model_spy
import chat_search_item
import ../io_interface

type
  ModelRole {.pure.} = enum
    ChatId = UserRole + 1
    Name
    Color
    ColorId
    Icon
    SectionId
    SectionName
    Emoji
    ChatType
    LastMessageUnparsedText
    LastMessageTimestamp
    LastOwnMessageTimestamp
    CanPost
    MembersCount
    OnlineStatus
    ThreadId
    Archived
    ParentChatName
    CommunityThumbnail

QtObject:
  type Model* = ref object of QAbstractListModel
    items: seq[ChatSearchItem]
    delegate: io_interface.AccessInterface
    ready: bool
    rowCountRequested: bool
    built: bool

  proc setup(self: Model)
  proc delete(self: Model)
  proc newModel*(delegate: io_interface.AccessInterface): Model =
    new(result, delete)
    result.setup
    result.delegate = delegate
    result.ready = false
    result.rowCountRequested = false
    result.built = false

  proc getItemIndexById*(self: Model, chatId: string): int =
    for i, item in self.items:
      if item.chatId == chatId:
        return i
    return -1

  proc setItems*(self: Model, items: seq[ChatSearchItem]) =
    # A view may have pulled `rowCount` before the chats were loaded: a build
    # after that must reset the attached views. A build from the first
    # `rowCount` needs no reset.
    if self.built:
      when defined(QT_MODEL_SPY):
        recordBeginResetModel()
      self.beginResetModel()
      self.items = items
      self.endResetModel()
      when defined(QT_MODEL_SPY):
        recordEndResetModel()
    else:
      self.items = items
      self.built = true

  proc addItem*(self: Model, item: ChatSearchItem) =
    if not self.built:
      return
    if self.getItemIndexById(item.chatId) != -1:
      return  # ChatSearchItem already exists, do not add it again
    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete
    self.beginInsertRows(parentModelIndex, self.items.len, self.items.len)
    self.items.add(item)
    self.endInsertRows()

  proc removeItemByIndex*(self: Model, index: int) =
    if index < 0 or index >= self.items.len:
      return

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete
    self.beginRemoveRows(parentModelIndex, index, index)
    self.items.delete(index)
    self.endRemoveRows()

  proc removeItemById*(self: Model, chatId: string) =
    let index = self.getItemIndexById(chatId)
    if index == -1:
      return
    self.removeItemByIndex(index)

  method rowCount*(self: Model, index: QModelIndex = nil): int =
    if not self.ready:
      self.rowCountRequested = true
    elif not self.built:
      self.delegate.buildChatSearchModel()
      self.built = true
    return self.items.len

  proc onEverythingLoaded*(self: Model) =
    self.ready = true
    if self.rowCountRequested and not self.built:
      # views already attached to the empty model; setItems must reset them
      self.built = true
      self.delegate.buildChatSearchModel()

  method roleNames*(self: Model): Table[int, string] =
    {
      ModelRole.ChatId.int:"chatId",
      ModelRole.Name.int:"name",
      ModelRole.Color.int:"color",
      ModelRole.ColorId.int:"colorId",
      ModelRole.Icon.int:"icon",
      ModelRole.SectionId.int:"sectionId",
      ModelRole.SectionName.int:"sectionName",
      ModelRole.Emoji.int:"emoji",
      ModelRole.ChatType.int:"chatType",
      ModelRole.LastMessageUnparsedText.int:"lastMessageUnparsedText",
      ModelRole.LastMessageTimestamp.int:"lastMessageTimestamp",
      ModelRole.LastOwnMessageTimestamp.int:"lastOwnMessageTimestamp",
      ModelRole.CanPost.int:"canPost",
      ModelRole.MembersCount.int:"membersCount",
      ModelRole.OnlineStatus.int:"onlineStatus",
      ModelRole.ThreadId.int:"threadId",
      ModelRole.Archived.int:"archived",
      ModelRole.ParentChatName.int:"parentChatName",
      ModelRole.CommunityThumbnail.int:"communityThumbnail",
    }.toTable

  method data*(self: Model, index: QModelIndex, role: int): QVariant =
    guardModelData(index, self.items.len, role, ModelRole)

    let item = self.items[index.row]

    let enumRole = role.ModelRole

    case enumRole:
      of ModelRole.ChatId:
        result = newQVariant(item.chatId)
      of ModelRole.Name:
        result = newQVariant(item.name)
      of ModelRole.Color:
        result = newQVariant(item.color)
      of ModelRole.ColorId:
        result = newQVariant(item.colorId)
      of ModelRole.Icon:
        result = newQVariant(item.icon)
      of ModelRole.SectionId:
        result = newQVariant(item.sectionId)
      of ModelRole.SectionName:
        result = newQVariant(item.sectionName)
      of ModelRole.Emoji:
        result = newQVariant(item.emoji)
      of ModelRole.ChatType:
        result = newQVariant(item.chatType)
      of ModelRole.LastMessageUnparsedText:
        result = newQVariant(item.lastMessageUnparsedText)
      of ModelRole.LastMessageTimestamp:
        result = newQVariant(item.lastMessageTimestamp)
      of ModelRole.LastOwnMessageTimestamp:
        result = newQVariant(item.lastOwnMessageTimestamp)
      of ModelRole.CanPost:
        result = newQVariant(item.canPost)
      of ModelRole.MembersCount:
        result = newQVariant(item.membersCount)
      of ModelRole.OnlineStatus:
        result = newQVariant(item.onlineStatus)
      of ModelRole.ThreadId:
        result = newQVariant(item.threadId)
      of ModelRole.Archived:
        result = newQVariant(item.archived)
      of ModelRole.ParentChatName:
        result = newQVariant(item.parentChatName)
      of ModelRole.CommunityThumbnail:
        result = newQVariant(item.communityThumbnail)

  proc updateChatItem*(self:Model, chatId, name, color, icon, emoji: string) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(name)
      updateRole(color)
      updateRole(icon)
      updateRole(emoji)

  proc updateCommunityOnChatItem(self: Model, chatId, sectionName, communityThumbnail: string) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(sectionName)
      updateRole(communityThumbnail)

  proc updateLastMessageUnparsedTextOnChatItem*(self:Model, chatId, lastMessageUnparsedText: string) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(lastMessageUnparsedText)

  proc updateLastMessageTimestampOnChatItem*(self:Model, chatId: string, lastMessageTimestamp: int) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(lastMessageTimestamp)

  proc updateLastOwnMessageTimestampOnChatItem*(self:Model, chatId: string, lastOwnMessageTimestamp: int) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(lastOwnMessageTimestamp)

  proc updateCanPostOnChatItem*(self:Model, chatId: string, canPost: bool) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(canPost)

  proc updateMembersCountOnChatItem*(self: Model, chatId: string, membersCount: int) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(membersCount)

  proc updateOnlineStatusOnChatItem*(self: Model, chatId: string, onlineStatus: int) =
    updateItemRolesAndNotify self.getItemIndexById(chatId):
      updateRole(onlineStatus)

  proc updateCommunityOnChats*(self: Model, sectionId, sectionName, communityThumbnail: string) =
    for item in self.items:
      if item.sectionId == sectionId:
        self.updateCommunityOnChatItem(item.chatId, sectionName, communityThumbnail)

  proc setup(self: Model) =
    self.QAbstractListModel.setup

  proc delete(self: Model) =
    self.QAbstractListModel.delete

