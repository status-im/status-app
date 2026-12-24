import nimqml, tables, std/strformat, json, sequtils, system
import std/[monotimes, times]
import ../../../../app_service/common/types
import ../../../../app_service/service/chat/dto/chat
import item
import app/modules/shared_models/model_utils

type
  ModelRole {.pure.} = enum
    Id = UserRole + 1
    Name
    UsesDefaultName
    MemberRole
    Icon
    Color
    ColorId
    Emoji
    Description
    Type
    LastMessageTimestamp
    SortTimestamp
    LastMessageUnparsedText
    HasUnreadMessages
    NotificationsCount
    Muted
    Blocked
    Active
    Position
    CategoryId
    CategoryPosition
    Highlight
    CategoryOpened
    TrustStatus
    OnlineStatus
    IsCategory
    Locked
    RequiresPermissions
    CanPost
    CanView
    CanPostReactions
    ViewersCanPostReactions
    HideIfPermissionsNotMet
    ShouldBeHiddenBecausePermissionsAreNotMet #this is a complex role which depends on other roles
                                              #(MemberRole , HideIfPermissionsNotMet, canPost and canView)
    MissingEncryptionKey
    PermissionsCheckOngoing
    Hidden # derived category visibility
    IsThread
    ParentChatId
    Archived
    Followed
    HasFollowedThreads
    ThreadsCollapsed
    HiddenByCollapsedThreads

const PermissionCheckStaleAfter* = initDuration(seconds = 30)

QtObject:
  type
    Model* = ref object of QAbstractListModel
      items: seq[ChatItem]
      permissionCheckStarts: Table[string, MonoTime]

  proc delete*(self: Model)
  proc setup(self: Model)
  proc newModel*(): Model =
    new(result, delete)
    result.setup

  proc `$`*(self: Model): string =
    for i in 0 ..< self.items.len:
      result &= fmt"""
      [{i}]:({$self.items[i]})
      """

  proc countChanged(self: Model) {.signal.}

  proc getCount*(self: Model): int {.slot.} =
    self.items.len

  QtProperty[int] count:
    read = getCount
    notify = countChanged

  method rowCount*(self: Model, index: QModelIndex = nil): int =
    return self.items.len

  proc items*(self: Model): seq[ChatItem] =
    return self.items

  proc categoryShouldBeHiddenBecauseNotPermitted(self: Model, categoryId: string): bool =
    var catHasNoChannels = true
    for i in 0 ..< self.items.len:
      if not self.items[i].isCategory and self.items[i].categoryId == categoryId:
        catHasNoChannels = false
        if not self.items[i].hideBecausePermissionsAreNotMet():
          return false
    if catHasNoChannels:
      return false
    return true

  proc itemShouldBeHiddenBecauseNotPermitted*(self: Model, item: ChatItem): bool =
    let isRegularUser = item.memberRole != MemberRole.Owner and item.memberRole != MemberRole.Admin and item.memberRole != MemberRole.TokenMaster
    if not isRegularUser:
      return false
    if item.isCategory:
      return self.categoryShouldBeHiddenBecauseNotPermitted(item.id)
    else:
      return item.hideBecausePermissionsAreNotMet()

  proc firstNotHiddenItemId*(self: Model): string =
    for i in 0 ..< self.items.len:
      if not self.items[i].isCategory and not self.itemShouldBeHiddenBecauseNotPermitted(self.items[i]):
        return self.items[i].id
    return ""

  method roleNames(self: Model): Table[int, string] =
    {
      ModelRole.Id.int:"itemId",
      ModelRole.Name.int:"name",
      ModelRole.UsesDefaultName.int:"usesDefaultName",
      ModelRole.MemberRole.int:"memberRole",
      ModelRole.Icon.int:"icon",
      ModelRole.Color.int:"color",
      ModelRole.ColorId.int:"colorId",
      ModelRole.Emoji.int:"emoji",
      ModelRole.Description.int:"description",
      ModelRole.Type.int:"type",
      ModelRole.LastMessageTimestamp.int:"lastMessageTimestamp",
      ModelRole.SortTimestamp.int:"sortTimestamp",
      ModelRole.LastMessageUnparsedText.int:"lastMessageUnparsedText",
      ModelRole.HasUnreadMessages.int:"hasUnreadMessages",
      ModelRole.NotificationsCount.int:"notificationsCount",
      ModelRole.Muted.int:"muted",
      ModelRole.Blocked.int:"blocked",
      ModelRole.Active.int:"active",
      ModelRole.Position.int:"position",
      ModelRole.CategoryId.int:"categoryId",
      ModelRole.HideIfPermissionsNotMet.int:"hideIfPermissionsNotMet",
      ModelRole.CategoryPosition.int:"categoryPosition",
      ModelRole.Highlight.int:"highlight",
      ModelRole.CategoryOpened.int:"categoryOpened",
      ModelRole.TrustStatus.int:"trustStatus",
      ModelRole.OnlineStatus.int:"onlineStatus",
      ModelRole.IsCategory.int:"isCategory",
      ModelRole.Locked.int:"locked",
      ModelRole.RequiresPermissions.int:"requiresPermissions",
      ModelRole.CanPost.int:"canPost",
      ModelRole.CanView.int:"canView",
      ModelRole.CanPostReactions.int:"canPostReactions",
      ModelRole.ViewersCanPostReactions.int:"viewersCanPostReactions",
      ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet.int:"shouldBeHiddenBecausePermissionsAreNotMet",
      ModelRole.MissingEncryptionKey.int:"missingEncryptionKey",
      ModelRole.PermissionsCheckOngoing.int:"permissionsCheckOngoing",
      ModelRole.Hidden.int:"hidden",
      ModelRole.IsThread.int:"isThread",
      ModelRole.ParentChatId.int:"parentChatId",
      ModelRole.Archived.int:"archived",
      ModelRole.Followed.int:"followed",
      ModelRole.HasFollowedThreads.int:"hasFollowedThreads",
      ModelRole.ThreadsCollapsed.int:"threadsCollapsed",
      ModelRole.HiddenByCollapsedThreads.int:"hiddenByCollapsedThreads",
    }.toTable

  method data(self: Model, index: QModelIndex, role: int): QVariant =
    guardModelData(index, self.items.len, role, ModelRole)

    let item = self.items[index.row]
    let enumRole = role.ModelRole

    case enumRole:
    of ModelRole.Id:
      result = newQVariant(item.id)
    of ModelRole.Name:
      result = newQVariant(item.name)
    of ModelRole.UsesDefaultName:
      result = newQVariant(item.usesDefaultName)
    of ModelRole.MemberRole:
      result = newQVariant(item.memberRole.int)
    of ModelRole.Icon:
      result = newQVariant(item.icon)
    of ModelRole.Color:
      result = newQVariant(item.color)
    of ModelRole.ColorId:
      result = newQVariant(item.colorId)
    of ModelRole.Emoji:
      result = newQVariant(item.emoji)
    of ModelRole.Description:
      result = newQVariant(item.description)
    of ModelRole.Type:
      result = newQVariant(item.`type`)
    of ModelRole.LastMessageTimestamp:
      result = newQVariant(item.lastMessageTimestamp)
    of ModelRole.SortTimestamp:
      result = newQVariant(item.sortTimestamp)
    of ModelRole.LastMessageUnparsedText:
      result = newQVariant(item.lastMessageUnparsedText)
    of ModelRole.HasUnreadMessages:
      result = newQVariant(item.hasUnreadMessages)
    of ModelRole.NotificationsCount:
      result = newQVariant(item.notificationsCount)
    of ModelRole.Muted:
      result = newQVariant(item.muted)
    of ModelRole.Blocked:
      result = newQVariant(item.blocked)
    of ModelRole.Active:
      result = newQVariant(item.active)
    of ModelRole.Position:
      result = newQVariant(item.position)
    of ModelRole.CategoryId:
      result = newQVariant(item.categoryId)
    of ModelRole.CategoryPosition:
      result = newQVariant(item.categoryPosition)
    of ModelRole.Highlight:
      result = newQVariant(item.highlight)
    of ModelRole.CategoryOpened:
      result = newQVariant(item.categoryOpened)
    of ModelRole.TrustStatus:
      result = newQVariant(item.trustStatus.int)
    of ModelRole.OnlineStatus:
      result = newQVariant(item.onlineStatus.int)
    of ModelRole.IsCategory:
      result = newQVariant(item.isCategory)
    of ModelRole.Locked:
      result = newQVariant(item.locked)
    of ModelRole.RequiresPermissions:
      result = newQVariant(item.requiresPermissions)
    of ModelRole.CanPost:
      result = newQVariant(item.canPost)
    of ModelRole.CanView:
      result = newQVariant(item.canView)
    of ModelRole.CanPostReactions:
      result = newQVariant(item.canPostReactions)
    of ModelRole.ViewersCanPostReactions:
      result = newQVariant(item.viewersCanPostReactions)
    of ModelRole.HideIfPermissionsNotMet:
      result = newQVariant(item.hideIfPermissionsNotMet)
    of ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet:
      return newQVariant(self.itemShouldBeHiddenBecauseNotPermitted(item))
    of ModelRole.MissingEncryptionKey:
      return newQVariant(item.missingEncryptionKey)
    of ModelRole.PermissionsCheckOngoing:
      return newQVariant(item.permissionsCheckOngoing)
    of ModelRole.Hidden:
      return newQVariant(item.hidden)
    of ModelRole.IsThread:
      return newQVariant(item.isThread)
    of ModelRole.ParentChatId:
      return newQVariant(item.parentChatId)
    of ModelRole.Archived:
      return newQVariant(item.archived)
    of ModelRole.Followed:
      return newQVariant(item.followed)
    of ModelRole.HasFollowedThreads:
      return newQVariant(item.hasFollowedThreads)
    of ModelRole.ThreadsCollapsed:
      return newQVariant(item.threadsCollapsed)
    of ModelRole.HiddenByCollapsedThreads:
      return newQVariant(item.hiddenByCollapsedThreads)

  proc getItemIdxById(items: seq[ChatItem], id: string): int =
    var idx = 0
    for it in items:
      if(it.id == id):
        return idx
      idx.inc
    return -1

  proc getItemIdxById*(self: Model, id: string): int =
    return getItemIdxById(self.items, id)

  proc isFollowedThread(item: ChatItem): bool =
    item.isThread and item.followed and not item.archived

  proc refreshHasFollowedThreads(self: Model, parentId: string) =
    let ind = self.getItemIdxById(parentId)
    if ind == -1:
      return
    let hasFollowedThreads = self.items.anyIt(it.parentChatId == parentId and it.isFollowedThread)
    updateRolesAndNotify:
      updateRole(hasFollowedThreads)

  proc setData*(self: Model, items: seq[ChatItem]) =
    self.beginResetModel()
    self.items = items
    var parents: Table[string, int]
    for ind, item in self.items:
      if not item.isCategory and not item.isThread:
        self.items[ind].hasFollowedThreads = false
        parents[item.id] = ind
    for ind, item in self.items:
      if item.isThread:
        let parentIndex = parents.getOrDefault(item.parentChatId, -1)
        if parentIndex >= 0:
          self.items[ind].threadsCollapsed = self.items[parentIndex].threadsCollapsed
          if item.isFollowedThread:
            self.items[parentIndex].hasFollowedThreads = true
    self.endResetModel()

    self.countChanged()

  proc insertItems(self: Model, index: int, items: openArray[ChatItem], parentIndex: int) =
    let parent = if parentIndex >= 0: self.items[parentIndex] else: nil
    let modelIndex = newQModelIndex()
    defer: modelIndex.delete

    self.beginInsertRows(modelIndex, index, index + items.len - 1)
    for offset, item in items:
      var newItem = item
      if not parent.isNil:
        newItem.threadsCollapsed = parent.threadsCollapsed
      self.items.insert(newItem, index + offset)
    self.endInsertRows()

    if not parent.isNil and items.anyIt(it.isFollowedThread):
      self.refreshHasFollowedThreads(parent.id)
    self.countChanged()

  # IMPORTANT: if you call this function for a chat with a category, make sure the category is appended first
  proc appendItem*(self: Model, item: ChatItem, ignoreCategory: bool = false) =
    var indexToInsertTo = item.position
    if item.isCategory:
      indexToInsertTo = item.categoryPosition
    elif item.categoryId != "":
      if ignoreCategory:
        # We don't care about the category position, just position it at the end
        indexToInsertTo = self.items.len
      else:
        let categoryIdx = self.getItemIdxById(item.categoryId)
        if categoryIdx == -1:
          return
        indexToInsertTo = categoryIdx + item.position + 1

    if indexToInsertTo < 0:
      indexToInsertTo = 0
    elif indexToInsertTo >= self.items.len + 1:
      indexToInsertTo = self.items.len

    let parentIndex = if item.isThread: self.getItemIdxById(item.parentChatId) else: -1
    self.insertItems(indexToInsertTo, [item], parentIndex)

  proc appendItemAfterParent*(self: Model, item: ChatItem, parentIndex: int) =
    if parentIndex < 0 or parentIndex >= self.items.len:
      return

    self.insertItems(parentIndex + 1, [item], parentIndex)

  proc appendItemsAfterParent*(self: Model, items: seq[ChatItem], parentId: string) =
    if items.len == 0:
      return

    let parentIndex = self.getItemIdxById(parentId)
    if parentIndex == -1:
      return

    var indexToInsertTo = parentIndex + 1
    while indexToInsertTo < self.items.len and self.items[indexToInsertTo].isThread and
        self.items[indexToInsertTo].parentChatId == parentId:
      inc indexToInsertTo

    self.insertItems(indexToInsertTo, items, parentIndex)

  proc setThreadsCollapsed*(self: Model, parentId: string, collapsed: bool) =
    let parentIndex = self.getItemIdxById(parentId)
    if parentIndex == -1:
      return
    let parent = self.items[parentIndex]
    if parent.isCategory or parent.isThread or parent.threadsCollapsed == collapsed:
      return
    for ind, item in self.items:
      if ind == parentIndex or (item.isThread and item.parentChatId == parentId):
        updateRolesAndNotify:
          let wasHidden = item.hiddenByCollapsedThreads
          updateRoleWithValue(threadsCollapsed, collapsed)
          if item.hiddenByCollapsedThreads != wasHidden:
            roles.add(ModelRole.HiddenByCollapsedThreads.int)

  proc changeCategoryOpened*(self: Model, categoryId: string, opened: bool) {.slot.} =
    for ind in 0 ..< self.items.len:
      if self.items[ind].categoryId == categoryId:
        updateRolesAndNotify:
          updateRoleWithValue(categoryOpened, opened)
          if roles.len > 0:
            roles.add(ModelRole.Hidden.int) # depends on categoryOpened

  # This function only refreshes ShouldBeHiddenBecausePermissionsAreNotMet.
  # Then itemShouldBeHiddenBecauseNotPermitted() is used in data() to determined whether category is hidden or not.
  proc updateHiddenFlagForCategory(self: Model, id: string) =
    if id == "":
      return
    let index = self.getItemIdxById(id)
    if index == -1:
      return
    if not self.items[index].isCategory:
      return
    notifyRangeRolesChanged(index, index, @[ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet.int])

  proc removeItemByIndex(self: Model, idx: int) =
    if idx == -1:
      return

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    let removed = self.items[idx]
    self.beginRemoveRows(parentModelIndex, idx, idx)
    self.items.delete(idx)
    self.endRemoveRows()

    if removed.isFollowedThread:
      self.refreshHasFollowedThreads(removed.parentChatId)
    self.countChanged()

  proc removeItemById*(self: Model, id: string) =
    let idx = self.getItemIdxById(id)
    if idx != -1:
      self.removeItemByIndex(idx)

  proc getItemAtIndex*(self: Model, index: int): ChatItem =
    if(index < 0 or index >= self.items.len):
      return

    return self.items[index]

  proc isItemWithIdAdded*(self: Model, id: string): bool =
    for it in self.items:
      if(it.id == id):
        return true
    return false

  proc getItemById*(self: Model, id: string): ChatItem =
    for it in self.items:
      if(it.id == id):
        return it

  proc setCategoryHasUnreadMessages*(self: Model, categoryId: string, unread: bool) =
    updateItemRolesAndNotify self.getItemIdxById(categoryId):
      updateRoleWithValue(hasUnreadMessages, unread)

  proc setActiveItem*(self: Model, id: string) =
    for ind in 0 ..< self.items.len:
      let isChannelToSetActive = (self.items[ind].id == id)
      if self.items[ind].active != isChannelToSetActive:
        updateRolesAndNotify:
          let wasHidden = self.items[ind].hiddenByCollapsedThreads
          updateRoleWithValue(active, isChannelToSetActive)
          if roles.len > 0:
            roles.add(ModelRole.Hidden.int) # depends on active
          if self.items[ind].hiddenByCollapsedThreads != wasHidden:
            roles.add(ModelRole.HiddenByCollapsedThreads.int)

  proc activeItem*(self: Model): ChatItem =
    for i in 0 ..< self.items.len:
      if self.items[i].active:
        return self.items[i]

  proc setItemLocked*(self: Model, id: string, locked: bool) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(locked)

  proc setItemPermissionsRequired*(self: Model, id: string, value: bool) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRoleWithValue(requiresPermissions, value)

  proc getItemPermissionsRequired*(self: Model, id: string): bool =
    let index = self.getItemIdxById(id)
    if index == -1:
      return false

    return self.items[index].requiresPermissions

  proc updateMuted(self: Model, ind: int, muted: bool) =
    updateRolesAndNotify:
      let wasHidden = self.items[ind].hiddenByCollapsedThreads
      updateRole(muted)
      if roles.len > 0:
        roles.add(ModelRole.Hidden.int) # depends on muted
      if self.items[ind].hiddenByCollapsedThreads != wasHidden:
        roles.add(ModelRole.HiddenByCollapsedThreads.int)

  proc changeMutedOnItemById*(self: Model, id: string, muted: bool) =
    let ind = self.getItemIdxById(id)
    if ind != -1:
      self.updateMuted(ind, muted)

  proc changeCanPostValues*(self: Model, id: string, canPost, canView, canPostReactions, viewersCanPostReactions: bool): seq[int] =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(canView)
      updateRole(canPost)
      updateRole(canPostReactions)
      updateRole(viewersCanPostReactions)
      if roles.len > 0:
        roles.add(ModelRole.HideIfPermissionsNotMet.int) # depends on canPost, canView
        roles.add(ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet.int) # depends on hideIfPermissionsNotMet
        result = roles # return roles so that we can use it in tests

    for ind in 0 ..< self.items.len:
      if self.items[ind].isThread and self.items[ind].parentChatId == id:
        updateRolesAndNotify:
          updateRoleWithValue(canView, canView)
          updateRoleWithValue(canPost, canPost)
          updateRoleWithValue(canPostReactions, canPostReactions)
          updateRoleWithValue(viewersCanPostReactions, viewersCanPostReactions)
          if roles.len > 0:
            roles.add(ModelRole.HideIfPermissionsNotMet.int) # depends on canPost, canView
            roles.add(ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet.int) # depends on hideIfPermissionsNotMet

  proc changeMutedOnItemByCategoryId*(self: Model, categoryId: string, muted: bool) =
    for ind in 0 ..< self.items.len:
      if self.items[ind].categoryId == categoryId and self.items[ind].muted != muted:
        self.updateMuted(ind, muted)

  proc allChannelsAreHiddenBecauseNotPermitted*(self: Model): bool =
    for i in 0 ..< self.items.len:
      if not self.items[i].isCategory and not self.itemShouldBeHiddenBecauseNotPermitted(self.items[i]):
        return false
    return true

  proc changeBlockedOnItemById*(self: Model, id: string, blocked: bool) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(blocked)

  proc updateUserItemDetailsById*(self: Model, id, name: string, usesDefaultName: bool, icon: string, trustStatus: TrustStatus) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(name)
      updateRole(icon)
      updateRole(trustStatus)
      updateRole(usesDefaultName)

  proc updateCommunityItemDetailsById*(self: Model, id, name, description, emoji, color: string, hideIfPermissionsNotMet: bool): seq[int] =
    let ind = self.getItemIdxById(id)
    if ind == -1:
      return

    let hidePolicyChanged = self.items[ind].hideIfPermissionsNotMet != hideIfPermissionsNotMet
    var rolesChanged = false
    updateRolesAndNotify rolesChanged:
      updateRole(name)
      updateRole(description)
      updateRole(emoji)
      updateRole(color)
      if hidePolicyChanged:
        roles.add(ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet.int)
      updateRole(hideIfPermissionsNotMet)
      if roles.len > 0:
        result = roles # return roles so that we can use it in tests

    if hidePolicyChanged:
      for ind, item in self.items:
        if item.isThread and item.parentChatId == id:
          let wasHidden = self.itemShouldBeHiddenBecauseNotPermitted(item)
          updateRolesAndNotify:
            updateRoleWithValue(hideIfPermissionsNotMet, hideIfPermissionsNotMet)
            if wasHidden != self.itemShouldBeHiddenBecauseNotPermitted(self.items[ind]):
              roles.add(ModelRole.ShouldBeHiddenBecausePermissionsAreNotMet.int)

    if rolesChanged:
      self.updateHiddenFlagForCategory(self.items[ind].categoryId)

  proc updateNameColorIconOnGroupItemById*(self: Model, id, name, color, icon: string) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(name)
      updateRole(color)
      updateRole(icon)

  proc updateCategoryDetailsById*(
      self: Model,
      categoryId,
      name: string,
      newCategoryPosition: int,
    ) =
    updateItemRolesAndNotify self.getItemIdxById(categoryId):
      updateRole(name)
      updateRoleWithValue(categoryPosition, newCategoryPosition)

  proc updateChannelPlacement(self: Model, ind: int, position: int, categoryId: string,
      categoryPosition: int, categoryOpened: bool) =
    updateRolesAndNotify:
      updateRole(position)
      updateRole(categoryId)
      updateRole(categoryPosition)
      updateRole(categoryOpened)
      if ModelRole.CategoryOpened.int in roles:
        roles.add(ModelRole.Hidden.int)

  proc reorderChats*(self: Model, updatedChats: seq[ChatDto]) =
    for chat in updatedChats:
      let parent = self.getItemById(chat.id)
      if parent.isNil or parent.isCategory or parent.isThread:
        continue

      var categoryPosition = -1
      var categoryOpened = true
      if chat.categoryId.len > 0:
        let category = self.getItemById(chat.categoryId)
        if category.isNil or not category.isCategory:
          continue
        categoryPosition = category.categoryPosition
        categoryOpened = category.categoryOpened

      for ind, item in self.items:
        if item == parent or (item.isThread and item.parentChatId == parent.id):
          self.updateChannelPlacement(ind, chat.position, chat.categoryId,
            categoryPosition, categoryOpened)

  proc removeCategory*(self: Model, categoryId: string, chats: seq[ChatDto]) =
    self.removeItemById(categoryId)
    self.reorderChats(chats)

  proc renameCategory*(self: Model, categoryId, name: string) =
    updateItemRolesAndNotify self.getItemIdxById(categoryId):
      updateRole(name)

  proc renameItemById*(self: Model, id, name: string) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(name)
      if roles.len > 0:
        roles.add(ModelRole.UsesDefaultName.int)

  proc updateItemOnlineStatusById*(self: Model, id: string, onlineStatus: OnlineStatus) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(onlineStatus)

  proc updateArchivedById*(self: Model, id: string, archived: bool) =
    let ind = self.getItemIdxById(id)
    if ind == -1:
      return
    let item = self.items[ind]
    let wasFollowed = item.isFollowedThread
    updateRolesAndNotify:
      updateRole(archived)
    if wasFollowed != item.isFollowedThread:
      self.refreshHasFollowedThreads(item.parentChatId)

  proc updateFollowedById*(self: Model, id: string, followed: bool) =
    let ind = self.getItemIdxById(id)
    if ind == -1:
      return
    let item = self.items[ind]
    let wasFollowed = item.isFollowedThread
    updateRolesAndNotify:
      let wasHidden = item.hiddenByCollapsedThreads
      updateRole(followed)
      if item.hiddenByCollapsedThreads != wasHidden:
        roles.add(ModelRole.HiddenByCollapsedThreads.int)
    if wasFollowed != item.isFollowedThread:
      self.refreshHasFollowedThreads(item.parentChatId)

  proc updateNotificationsForItemById*(self: Model, id: string, hasUnreadMessages: bool,
      notificationsCount: int) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      let wasHidden = self.items[ind].hiddenByCollapsedThreads
      updateRole(hasUnreadMessages)
      updateRole(notificationsCount)
      if roles.len > 0:
        roles.add(ModelRole.Hidden.int) # depends on hasUnreadMessages/notificationsCount
      if self.items[ind].hiddenByCollapsedThreads != wasHidden:
        roles.add(ModelRole.HiddenByCollapsedThreads.int)

  proc updateLastMessageOnItemById*(self: Model, id: string, lastMessageUnparsedText: string, lastMessageTimestamp: int) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(lastMessageUnparsedText)
      updateRole(lastMessageTimestamp)
      # Thread activity updates its preview, while its parent sets the sidebar order.
      if not self.items[ind].isThread:
        updateRoleWithValue(sortTimestamp, lastMessageTimestamp)

    for ind in 0 ..< self.items.len:
      if self.items[ind].isThread and self.items[ind].parentChatId == id:
        updateRolesAndNotify:
          updateRoleWithValue(sortTimestamp, lastMessageTimestamp)

  proc reorderCategoryById*(
      self: Model,
      categoryId: string,
      position: int,
    ) =
    for ind in 0 ..< self.items.len:
      let item = self.items[ind]
      if item.categoryId != categoryId:
        continue
      updateRolesAndNotify:
        updateRoleWithValue(categoryPosition, position)

  proc clearItems*(self: Model) =
    self.beginResetModel()
    self.items = @[]
    self.endResetModel()

  proc getItemByIdAsJson*(self: Model, id: string): JsonNode =
    let index = self.getItemIdxById(id)
    if index == -1:
      return

    return self.items[index].toJsonNode()

  proc updateMissingEncryptionKey*(self: Model, id: string, missingEncryptionKey: bool) =
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(missingEncryptionKey)

  proc updatePermissionsCheckOngoing*(self: Model, id: string, permissionsCheckOngoing: bool,
      now = getMonoTime()) =
    if permissionsCheckOngoing:
      self.permissionCheckStarts[id] = now
    else:
      self.permissionCheckStarts.del(id)
    updateItemRolesAndNotify self.getItemIdxById(id):
      updateRole(permissionsCheckOngoing)

  proc prepareChannelPermissionCheck*(self: Model, selected: ChatItem,
      now = getMonoTime()): tuple[channel: ChatItem, startCheck: bool] =
    # A followed thread shares its parent channel's permissions and in-flight check.
    result.channel = if selected.isThread: self.getItemById(selected.parentChatId) else: selected
    let channel = result.channel
    if channel.isNil or channel.missingEncryptionKey or (channel.canView and channel.canPost):
      return
    # A check that never answered must not block the channel for the rest of the session.
    if channel.permissionsCheckOngoing and channel.id in self.permissionCheckStarts and
        now - self.permissionCheckStarts[channel.id] < PermissionCheckStaleAfter:
      return

    self.updatePermissionsCheckOngoing(channel.id, true, now)
    result.startCheck = true

  proc delete*(self: Model) =
    self.QAbstractListModel.delete

  proc setup(self: Model) =
    self.QAbstractListModel.setup
