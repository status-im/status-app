import unittest
import std/[json, tables, monotimes, times]
import nimqml
from seaqt/QtCore/gen_qabstractitemmodel import nil
from seaqt/QtCore/gen_qabstractitemmodel_types import nil

import app/modules/main/chat_section/[model, Item]

import app_service/common/types
import app_service/service/chat/dto/chat

proc createTestChatItem(id: string, catId: string = "", isCategory: bool = false,
  categoryOpened: bool = true, isThread: bool = false, parentChatId: string = ""): ChatItem =
  discard
  return initChatItem(
      id = id,
      name = "",
      usesDefaultName = true,
      icon = "",
      color = "",
      emoji = "",
      description = "",
      `type` = if isCategory: CATEGORY_TYPE else: 0,
      memberRole = MemberRole.None,
      lastMessageTimestamp = 0,
      lastMessageUnparsedText = "",
      hasUnreadMessages = false,
      notificationsCount = 0,
      muted = false,
      blocked = false,
      active = false,
      position = 0,
      categoryId = catId,
      categoryOpened = categoryOpened,
      isThread = isThread,
      parentChatId = parentChatId,
    )

let chatA = createTestChatItem("0xa")
let chatB = createTestChatItem("0xb")
let chatC = createTestChatItem("0xc", catId = "0xcatA")
let catA = createTestChatItem("0xcatA", catId = "0xcatA", isCategory = true)

suite "empty member model":
  let model = newModel()

  test "initial size":
    require(model.rowCount() == 0)

suite "updating chat items":
  setup:
    let model = newModel()
    model.setData(@[chatA, catA, chatB])
    check(model.rowCount() == 3)

  test "archive updates preserve identity and notify only the archive role":
    var thread = createTestChatItem("thread", isThread = true, parentChatId = "parent")
    check not thread.archived
    check not thread.toJsonNode()["archived"].getBool()
    model.appendItem(thread)
    var archiveRole: cint
    for role, name in model.roleNames():
      if name == "archived": archiveRole = role.cint
    check archiveRole != 0
    let qtModel = gen_qabstractitemmodel_types.QAbstractItemModel(h: model.vptr, owned: false)
    var changed: seq[seq[cint]]
    var resets = 0
    gen_qabstractitemmodel.onDataChanged(qtModel,
      proc(topLeft, bottomRight: gen_qabstractitemmodel_types.QModelIndex, roles: openArray[cint]) =
        changed.add(@roles))
    gen_qabstractitemmodel.onModelReset(qtModel, proc() = inc resets)
    for archived in [true, false]:
      model.updateArchivedById("thread", archived)
      model.updateArchivedById("thread", archived)
      check thread.archived == archived
      check thread.toJsonNode()["archived"].getBool() == archived
      let index = model.createIndex(model.getItemIdxById("thread"), 0, nil)
      let value = model.data(index, archiveRole.int)
      check value.boolVal == archived
      value.delete()
      index.delete()
      check model.getItemById("thread") == thread
      check model.rowCount() == 4
    check changed == @[@[archiveRole], @[archiveRole]]
    check resets == 0

  test "thread rename preserves parent and unread counters":
    var thread = createTestChatItem("thread", isThread = true, parentChatId = "parent")
    thread.hasUnreadMessages = true
    thread.notificationsCount = 2
    model.appendItem(thread)
    model.renameItemById("thread", "Renamed thread")
    check thread.name == "Renamed thread"
    check thread.parentChatId == "parent"
    check thread.isThread
    check thread.hasUnreadMessages
    check thread.notificationsCount == 2

  test "followed threads start and reuse the parent channel's permission check":
    let channel = createTestChatItem("channel")
    channel.canPost = false
    var thread = createTestChatItem("thread", isThread = true, parentChatId = channel.id)
    thread.followed = true
    model.appendItem(channel)
    model.appendItem(thread)

    check model.prepareChannelPermissionCheck(channel) == (channel, true)
    check model.prepareChannelPermissionCheck(thread) == (channel, false)
    check channel.permissionsCheckOngoing
    check not thread.permissionsCheckOngoing

    model.updatePermissionsCheckOngoing(channel.id, false)
    check model.prepareChannelPermissionCheck(thread) == (channel, true)
    check model.prepareChannelPermissionCheck(channel) == (channel, false)
    check channel.permissionsCheckOngoing
    check not thread.permissionsCheckOngoing

  test "a permission check that never answers is started again once stale":
    let channel = createTestChatItem("channel")
    channel.canPost = false
    model.appendItem(channel)

    let start = getMonoTime()
    check model.prepareChannelPermissionCheck(channel, start) == (channel, true)
    check model.prepareChannelPermissionCheck(channel,
      start + PermissionCheckStaleAfter - initDuration(seconds = 1)) == (channel, false)
    check model.prepareChannelPermissionCheck(channel, start + PermissionCheckStaleAfter) == (channel, true)
    check channel.permissionsCheckOngoing

  test "a permission check started elsewhere is reused until stale":
    let channel = createTestChatItem("channel")
    channel.canPost = false
    model.appendItem(channel)

    let earlier = getMonoTime()
    discard model.prepareChannelPermissionCheck(channel, earlier)
    model.updatePermissionsCheckOngoing(channel.id, false)
    let start = earlier + PermissionCheckStaleAfter * 2
    model.updatePermissionsCheckOngoing(channel.id, true, start)

    check model.prepareChannelPermissionCheck(channel, start + initDuration(seconds = 1)) == (channel, false)
    check model.prepareChannelPermissionCheck(channel, start + PermissionCheckStaleAfter) == (channel, true)

  test "update can post values":
    # Call with the same values, so nothing should change
    var updatedRoles = model.changeCanPostValues(
        id = "0xa",
        canPost = true,
        canView = true,
        canPostReactions = true,
        viewersCanPostReactions = true,
      )
    check(updatedRoles.len() == 0)

    # Call with two updated value
    updatedRoles = model.changeCanPostValues(
        id = "0xa",
        canPost = false,
        canView = false,
        canPostReactions = true,
        viewersCanPostReactions = true,
      )
    # Four roles should be updated because there are collateral updates
    check(updatedRoles.len() == 4)

    let item = model.getItemById("0xa")
    check(item.canPost == false)
    check(item.canView == false)

  test "parent permissions update thread children":
    let parent = createTestChatItem("0xparent")
    let thread = createTestChatItem("0xthread", isThread = true, parentChatId = parent.id)
    let unrelatedThread = createTestChatItem("0xunrelated", isThread = true, parentChatId = "0xother")
    thread.canPost = false
    thread.canView = false
    thread.canPostReactions = false
    thread.viewersCanPostReactions = false
    model.setData(@[parent, thread, unrelatedThread])

    discard model.changeCanPostValues(
      id = parent.id,
      canPost = true,
      canView = true,
      canPostReactions = true,
      viewersCanPostReactions = true,
    )

    check(thread.canPost == true)
    check(thread.canView == true)
    check(thread.canPostReactions == true)
    check(thread.viewersCanPostReactions == true)
    check(unrelatedThread.canPost == true)

    discard model.changeCanPostValues(
      id = parent.id,
      canPost = false,
      canView = false,
      canPostReactions = false,
      viewersCanPostReactions = false,
    )

    check(parent.canPost == false)
    check(thread.canPost == false)
    check(thread.canView == false)
    check(thread.canPostReactions == false)
    check(thread.viewersCanPostReactions == false)
    check(unrelatedThread.canPost == true)

  test "update item details by id":
    # Don't touch hideIfPermissionsNotMet
    var updatedRoles = model.updateCommunityItemDetailsById(
        id = "0xa",
        name = "Chat A",
        description = "Desc A",
        emoji = "emojiA",
        color = "#FF0000",
        hideIfPermissionsNotMet = false,
      )
    check(updatedRoles.len() == 4)

    # Only update hideIfPermissionsNotMet
    updatedRoles = model.updateCommunityItemDetailsById(
        id = "0xa",
        name = "Chat A",
        description = "Desc A",
        emoji = "emojiA",
        color = "#FF0000",
        hideIfPermissionsNotMet = true,
      )
    # Two roles because hideIfPermissionsNotMet has a collateral role update
    check(updatedRoles.len() == 2)

  test "channel hide policy updates existing threads and their visibility role":
    let parent = createTestChatItem("channel")
    let thread = createTestChatItem("thread", isThread = true, parentChatId = parent.id)
    let unrelatedThread = createTestChatItem("other-thread", isThread = true, parentChatId = "other-channel")
    let viewableThread = createTestChatItem("viewable-thread", isThread = true, parentChatId = parent.id)
    model.setData(@[parent, thread, viewableThread, unrelatedThread])
    discard model.changeCanPostValues(parent.id, false, false, false, false)
    viewableThread.canView = true

    var visibilityRole: cint
    var hidePolicyRole: cint
    for role, name in model.roleNames():
      if name == "shouldBeHiddenBecausePermissionsAreNotMet":
        visibilityRole = role.cint
      if name == "hideIfPermissionsNotMet":
        hidePolicyRole = role.cint
    require visibilityRole != 0
    require hidePolicyRole != 0
    let qtModel = gen_qabstractitemmodel_types.QAbstractItemModel(h: model.vptr, owned: false)
    var visibilityRows, hidePolicyRows: seq[int]
    gen_qabstractitemmodel.onDataChanged(qtModel,
      proc(topLeft, bottomRight: gen_qabstractitemmodel_types.QModelIndex, roles: openArray[cint]) =
        if visibilityRole in roles:
          visibilityRows.add(gen_qabstractitemmodel.row(topLeft).int)
        if hidePolicyRole in roles:
          hidePolicyRows.add(gen_qabstractitemmodel.row(topLeft).int))

    for hide in [true, false]:
      visibilityRows.setLen(0)
      hidePolicyRows.setLen(0)
      discard model.updateCommunityItemDetailsById(parent.id, "", "", "", "", hide)
      check model.itemShouldBeHiddenBecauseNotPermitted(parent) == hide
      check model.itemShouldBeHiddenBecauseNotPermitted(thread) == hide
      check viewableThread.hideIfPermissionsNotMet == hide
      check not model.itemShouldBeHiddenBecauseNotPermitted(viewableThread)
      check not unrelatedThread.hideIfPermissionsNotMet
      check visibilityRows == @[model.getItemIdxById(parent.id), model.getItemIdxById(thread.id)]
      check hidePolicyRows == @[model.getItemIdxById(parent.id), model.getItemIdxById(thread.id),
        model.getItemIdxById(viewableThread.id)]

  test "append a chat to category and change the opened state":
    # Append a chat to a category
    model.appendItem(chatC)
    check(model.rowCount() == 4)

    # Check if the chat is now under the category
    let index = model.getItemIdxById("0xc")
    # Index is 2 because the category is at index 1 and the chat is appended after it
    check(index == 2)

    # Check that the category is opened at the start
    var cat = model.getItemById("0xcatA")
    check(cat.categoryOpened == true)

    # Change the category's opened state to false, it will affect the chat as well
    model.changeCategoryOpened("0xcatA", false)
    cat = model.getItemById("0xcatA")
    check(cat.categoryOpened == false)
    let chat = model.getItemById("0xc")
    check(chat.categoryOpened == false)

  test "thread sort timestamps follow the parent when either receives a message":
    let parent = createTestChatItem("0xparent")
    let thread = initChatItem(
      id = "0xthread",
      name = "",
      usesDefaultName = true,
      icon = "",
      color = "",
      emoji = "",
      description = "",
      `type` = 0,
      memberRole = MemberRole.None,
      lastMessageTimestamp = 0,
      lastMessageUnparsedText = "",
      hasUnreadMessages = false,
      notificationsCount = 0,
      muted = false,
      blocked = false,
      active = false,
      position = 0,
      isThread = true,
      parentChatId = parent.id,
    )
    model.setData(@[parent, thread])

    model.updateLastMessageOnItemById("0xparent", "new message", 123)

    check(parent.sortTimestamp == 123)
    check(thread.sortTimestamp == 123)

    model.updateLastMessageOnItemById(thread.id, "thread reply", 456)

    check(thread.lastMessageTimestamp == 456)
    check(parent.sortTimestamp == 123)
    check(thread.sortTimestamp == 123)

  test "thread batches follow their parent in source order":
    let parent = createTestChatItem("0xparent")
    let otherChat = createTestChatItem("0xother")
    let firstThread = createTestChatItem("0xthread1", isThread = true, parentChatId = parent.id)
    let secondThread = createTestChatItem("0xthread2", isThread = true, parentChatId = parent.id)
    let laterThread = createTestChatItem("0xthread3", isThread = true, parentChatId = parent.id)
    model.setData(@[parent, otherChat])

    model.appendItemsAfterParent(@[firstThread, secondThread], parent.id)
    check(model.getItemIdxById(parent.id) == 0)
    check(model.getItemIdxById(firstThread.id) == 1)
    check(model.getItemIdxById(secondThread.id) == 2)
    check(model.getItemIdxById(otherChat.id) == 3)

    model.appendItemsAfterParent(@[laterThread], parent.id)
    check(model.getItemIdxById(laterThread.id) == 3)
    check(model.getItemIdxById(otherChat.id) == 4)

  test "existing threads follow their channel through category changes":
    let parent = createTestChatItem("parent")
    let thread = createTestChatItem("thread", isThread = true, parentChatId = parent.id)
    let sibling = createTestChatItem("sibling", isThread = true, parentChatId = parent.id)
    let otherParent = createTestChatItem("other-parent")
    let otherThread = createTestChatItem("other-thread", isThread = true, parentChatId = otherParent.id)
    let openCategory = createTestChatItem("open", catId = "open", isCategory = true)
    let closedCategory = createTestChatItem("closed", catId = "closed", isCategory = true,
      categoryOpened = false)
    model.setData(@[parent, thread, sibling, otherParent, otherThread, openCategory, closedCategory])
    model.updateCategoryDetailsById(openCategory.id, "Open", 0)
    model.updateCategoryDetailsById(closedCategory.id, "Closed", 1)
    model.updateNotificationsForItemById(thread.id, hasUnreadMessages = true, notificationsCount = 2)

    model.reorderChats(@[
      ChatDto(id: parent.id, categoryId: openCategory.id, position: 1),
      ChatDto(id: otherParent.id, categoryId: openCategory.id, position: 2),
    ])
    for item in [parent, thread, sibling]:
      check item.categoryId == openCategory.id
      check item.categoryPosition == 0
      check item.position == 1
      check item.categoryOpened

    model.reorderChats(@[ChatDto(id: parent.id, categoryId: closedCategory.id, position: 3)])
    for item in [parent, thread, sibling]:
      check item.categoryId == closedCategory.id
      check item.categoryPosition == 1
      check item.position == 3
      check not item.categoryOpened
    check sibling.hidden
    check not thread.hidden
    check otherThread.categoryId == openCategory.id
    check otherThread.position == 2

    model.reorderChats(@[ChatDto(id: parent.id, categoryId: closedCategory.id, position: 4)])
    check thread.position == 4
    check sibling.position == 4

    model.removeCategory(closedCategory.id, @[
      ChatDto(id: parent.id, position: 5),
      ChatDto(id: otherParent.id, categoryId: openCategory.id, position: 2),
    ])
    for item in [parent, thread, sibling]:
      check item.categoryId == ""
      check item.categoryPosition == -1
      check item.position == 5
      check item.categoryOpened
      check not item.hidden
    check otherThread.categoryId == openCategory.id
    check model.getItemById(thread.id) == thread
    check thread.hasUnreadMessages
    check thread.notificationsCount == 2
    check model.getItemIdxById(thread.id) == model.getItemIdxById(parent.id) + 1

  test "thread batches remain with their own parent":
    let firstParent = createTestChatItem("0xparent1")
    let secondParent = createTestChatItem("0xparent2")
    let firstThread = createTestChatItem("0xthread1", isThread = true, parentChatId = firstParent.id)
    let secondThread = createTestChatItem("0xthread2", isThread = true, parentChatId = secondParent.id)
    model.setData(@[firstParent, secondParent])

    model.appendItemsAfterParent(@[firstThread], firstParent.id)
    model.appendItemsAfterParent(@[secondThread], secondParent.id)

    check(model.getItemIdxById(firstParent.id) == 0)
    check(model.getItemIdxById(firstThread.id) == 1)
    check(model.getItemIdxById(secondParent.id) == 2)
    check(model.getItemIdxById(secondThread.id) == 3)

suite "hidden role (chat list virtualization)":
  setup:
    # fresh items per test — ChatItem is a ref, shared globals leak state
    let model = newModel()
    model.setData(@[createTestChatItem("0xa"),
                    createTestChatItem("0xcatA", catId = "0xcatA", isCategory = true)])
    model.appendItem(createTestChatItem("0xc", catId = "0xcatA"))
    check(model.rowCount() == 3)

  test "chat in a closed category is hidden, category and uncategorized chats are not":
    check(model.getItemById("0xc").hidden == false)

    model.changeCategoryOpened("0xcatA", false)
    check(model.getItemById("0xc").hidden == true)
    check(model.getItemById("0xcatA").hidden == false)
    check(model.getItemById("0xa").hidden == false)

    model.changeCategoryOpened("0xcatA", true)
    check(model.getItemById("0xc").hidden == false)

  test "thread inherits collapsed category visibility":
    let thread = createTestChatItem("0xthread", catId = "0xcatA", categoryOpened = false,
      isThread = true, parentChatId = "0xc")
    model.appendItem(thread)

    check(thread.hidden == true)

    model.changeCategoryOpened("0xcatA", true)
    check(thread.hidden == false)

  test "active chat stays visible in a closed category":
    model.setActiveItem("0xc")
    model.changeCategoryOpened("0xcatA", false)
    check(model.getItemById("0xc").hidden == false)

    # deactivating it while the category is closed hides it again
    model.setActiveItem("0xa")
    check(model.getItemById("0xc").hidden == true)

  test "unread and notifications keep a closed-category chat visible, muted unread does not":
    model.changeCategoryOpened("0xcatA", false)

    model.updateNotificationsForItemById("0xc", hasUnreadMessages = true, notificationsCount = 0)
    check(model.getItemById("0xc").hidden == false)

    model.changeMutedOnItemById("0xc", muted = true)
    check(model.getItemById("0xc").hidden == true)

    model.updateNotificationsForItemById("0xc", hasUnreadMessages = true, notificationsCount = 1)
    check(model.getItemById("0xc").hidden == false)

    model.updateNotificationsForItemById("0xc", hasUnreadMessages = false, notificationsCount = 0)
    check(model.getItemById("0xc").hidden == true)

  test "collapsed threads react to selection and unread activity independently per parent":
    let selected = createTestChatItem("selected", catId = "0xcatA", isThread = true, parentChatId = "0xc")
    let sibling = createTestChatItem("sibling", catId = "0xcatA", isThread = true, parentChatId = "0xc")
    let other = createTestChatItem("other", isThread = true, parentChatId = "0xa")
    model.appendItemsAfterParent(@[selected, sibling], "0xc")
    model.appendItemAfterParent(other, model.getItemIdxById("0xa"))
    for thread in [selected, sibling, other]:
      model.updateFollowedById(thread.id, true)

    model.setActiveItem(selected.id)
    model.setThreadsCollapsed("0xc", true)
    check not selected.hiddenByCollapsedThreads
    check sibling.hiddenByCollapsedThreads
    check not other.hiddenByCollapsedThreads
    check not model.getItemById("0xc").hidden

    model.setActiveItem("0xa")
    check selected.hiddenByCollapsedThreads
    model.updateNotificationsForItemById(sibling.id, hasUnreadMessages = true, notificationsCount = 0)
    check not sibling.hiddenByCollapsedThreads
    model.changeMutedOnItemById(sibling.id, true)
    check sibling.hiddenByCollapsedThreads
    model.changeMutedOnItemByCategoryId("0xcatA", false)
    check not sibling.hiddenByCollapsedThreads
    model.changeMutedOnItemByCategoryId("0xcatA", true)
    model.changeCategoryOpened("0xcatA", false)
    check sibling.hidden
    model.updateNotificationsForItemById(sibling.id, hasUnreadMessages = false, notificationsCount = 1)
    check not sibling.hidden
    check not sibling.hiddenByCollapsedThreads
    model.updateNotificationsForItemById(sibling.id, hasUnreadMessages = false, notificationsCount = 0)
    check sibling.hiddenByCollapsedThreads
    model.changeCategoryOpened("0xcatA", true)
    check not sibling.hidden
    check sibling.hiddenByCollapsedThreads
    model.setThreadsCollapsed("0xc", false)
    check not sibling.hiddenByCollapsedThreads

  test "restored collapse state applies to threads arriving after section load":
    var parent = createTestChatItem("restored-parent")
    let expandedParent = createTestChatItem("expanded-parent")
    parent.threadsCollapsed = true
    model.setData(@[parent, expandedParent])

    var followed = createTestChatItem("restored-thread", isThread = true, parentChatId = parent.id)
    var other = createTestChatItem("expanded-thread", isThread = true, parentChatId = expandedParent.id)
    followed.followed = true
    other.followed = true
    model.appendItemsAfterParent(@[followed], parent.id)
    model.appendItemsAfterParent(@[other], expandedParent.id)

    check model.getItemById(parent.id).threadsCollapsed
    check followed.hiddenByCollapsedThreads
    check not other.hiddenByCollapsedThreads

  test "followed thread availability updates for late arrivals, archive and removal":
    let parent = model.getItemById("0xc")
    var first = createTestChatItem("first", isThread = true, parentChatId = parent.id)
    var second = createTestChatItem("second", isThread = true, parentChatId = parent.id)
    first.followed = true
    second.followed = true
    model.setThreadsCollapsed(parent.id, true)
    model.appendItemsAfterParent(@[first, second], parent.id)
    check first.hiddenByCollapsedThreads
    check second.hiddenByCollapsedThreads
    check parent.hasFollowedThreads
    model.updateArchivedById(first.id, true)
    check parent.hasFollowedThreads
    model.updateFollowedById(second.id, false)
    check not parent.hasFollowedThreads
    model.updateArchivedById(first.id, false)
    check parent.hasFollowedThreads
    model.removeItemById(first.id)
    check not parent.hasFollowedThreads
    check parent.threadsCollapsed
