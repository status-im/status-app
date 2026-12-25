import QtQuick
import QtTest

import StatusQ.Components
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups

Item {
    id: root

    width: 400
    height: 600

    readonly property string testCategoryId: "cat1"
    readonly property string testCategoryName: "Category in general"
    readonly property string testChannelName: "general"
    readonly property string testAddedChannelName: "New Channel"
    readonly property string testEditedCategoryName: "Renamed Category"

    readonly property var initialChatsModelData: [
        {
            itemId: "cat1",
            categoryId: "cat1",
            name: "Category in general",
            active: false,
            notificationsCount: 0,
            hasUnreadMessages: false,
            icon: "",
            isCategory: true,
            categoryOpened: true,
            muted: false,
            hidden: false,
            shouldBeHiddenBecausePermissionsAreNotMet: false
        },
        {
            itemId: "ch_general",
            categoryId: "cat1",
            name: "general",
            active: false,
            notificationsCount: 0,
            hasUnreadMessages: false,
            color: "",
            colorId: 1,
            icon: "",
            muted: false,
            isCategory: false,
            hasFollowedThreads: false,
            threadsCollapsed: false,
            categoryOpened: true,
            hidden: false,
            shouldBeHiddenBecausePermissionsAreNotMet: false
        }
    ]

    ListModel {
        id: chatsModel

        Component.onCompleted: root.resetModel()
    }

    function resetModel() {
        chatsModel.clear()
        chatsModel.append(initialChatsModelData)
    }

    function addChannelToCategory(categoryId, channelName, itemId) {
        chatsModel.append({
            itemId: itemId,
            categoryId: categoryId,
            name: channelName,
            active: false,
            notificationsCount: 0,
            hasUnreadMessages: false,
            color: "",
            colorId: 2,
            icon: "",
            muted: false,
            isCategory: false,
            categoryOpened: true,
            hidden: false,
            shouldBeHiddenBecausePermissionsAreNotMet: false
        })
    }

    // mirrors the backend: categoryOpened + the recomputed "hidden" role
    function applyCategoryCollapsed(categoryId, collapsed) {
        const opened = !collapsed
        for (let i = 0; i < chatsModel.count; ++i) {
            const item = chatsModel.get(i)
            if (item.categoryId !== categoryId)
                continue
            chatsModel.setProperty(i, "categoryOpened", opened)
            const hidden = !item.isCategory && !opened && !item.active &&
                         (item.muted || !item.hasUnreadMessages) &&
                         item.notificationsCount === 0
            chatsModel.setProperty(i, "hidden", hidden)
        }
    }

    function findCategoryModelEntry(categoryId) {
        return SQUtils.ModelUtils.getFirstModelEntryIf(chatsModel, (item) =>
            item.isCategory && (item.categoryId === categoryId || item.itemId === categoryId))
    }

    function findCategoryModelIndex(categoryId) {
        const entry = findCategoryModelEntry(categoryId)
        return entry ? SQUtils.ModelUtils.indexOf(chatsModel, "itemId", entry.itemId) : -1
    }

    function setCategoryMuted(categoryId, muted) {
        const index = findCategoryModelIndex(categoryId)
        if (index >= 0)
            chatsModel.setProperty(index, "muted", muted)
    }

    function renameCategory(categoryId, categoryName) {
        const index = findCategoryModelIndex(categoryId)
        if (index >= 0)
            chatsModel.setProperty(index, "name", categoryName)
    }

    function deleteCategory(categoryId) {
        for (let i = chatsModel.count - 1; i >= 0; --i) {
            const item = chatsModel.get(i)
            if (item.isCategory && (item.categoryId === categoryId || item.itemId === categoryId)) {
                chatsModel.remove(i)
            } else if (!item.isCategory && item.categoryId === categoryId) {
                chatsModel.setProperty(i, "categoryId", "")
                chatsModel.setProperty(i, "categoryOpened", true)
                chatsModel.setProperty(i, "hidden", false)
            }
        }
    }

    Component {
        id: categoryMenuComponent
        StatusMenu {
            id: contextMenuCategory
            property var categoryItem

            StatusAction {
                objectName: "muteCategoryMenuItem"
                enabled: !!contextMenuCategory.categoryItem && !contextMenuCategory.categoryItem.muted
                text: qsTr("Mute category")
                icon.name: "notification-muted"
                onTriggered: {
                    const categoryId = contextMenuCategory.categoryItem.itemId
                    root.setCategoryMuted(categoryId, true)
                    contextMenuCategory.close()
                }
            }

            StatusAction {
                objectName: "unmuteCategoryMenuItem"
                enabled: !!contextMenuCategory.categoryItem && contextMenuCategory.categoryItem.muted
                text: qsTr("Unmute category")
                icon.name: "notification"
                onTriggered: {
                    const categoryId = contextMenuCategory.categoryItem.itemId
                    root.setCategoryMuted(categoryId, false)
                    contextMenuCategory.close()
                }
            }

            StatusAction {
                objectName: "editCategoryMenuItem"
                text: qsTr("Edit Category")
                icon.name: "edit"
                onTriggered: {
                    const categoryId = contextMenuCategory.categoryItem.itemId
                    root.renameCategory(categoryId, root.testEditedCategoryName)
                    contextMenuCategory.close()
                }
            }

            StatusAction {
                objectName: "deleteCategoryMenuItem"
                text: qsTr("Delete Category")
                icon.name: "delete"
                type: StatusAction.Type.Danger
                onTriggered: {
                    const categoryId = contextMenuCategory.categoryItem.itemId
                    root.deleteCategory(categoryId)
                    contextMenuCategory.close()
                }
            }
        }
    }

    Component {
        id: chatListPopupMenuComponent
        Item {
            function popup(x, y) {}
        }
    }

    Component {
        id: componentUnderTest
        StatusChatListAndCategories {
            width: 288
            height: parent.height
            showCategoryActionButtons: true
            showPopupMenu: true
            model: chatsModel
            categoryPopupMenu: categoryMenuComponent
            chatListPopupMenu: chatListPopupMenuComponent

            onToggleCollapsedCommunityCategory: (categoryId, collapsed) =>
                root.applyCategoryCollapsed(categoryId, collapsed)

            onCategoryAddButtonClicked: (categoryId) =>
                root.addChannelToCategory(categoryId, root.testAddedChannelName, "ch_new")
        }
    }

    Component {
        id: selfChatListComponent
        StatusChatList {
            width: 288
            height: 100
            selfChatId: "self"
            model: ListModel {
                ListElement {
                    itemId: "self"
                    categoryId: ""
                    name: "Alice"
                    type: StatusChatListItem.Type.OneToOneChat
                    usesDefaultName: false
                    active: false
                    notificationsCount: 0
                    hasUnreadMessages: false
                    color: ""
                    colorId: 1
                    icon: ""
                    muted: false
                    isCategory: false
                    categoryOpened: true
                    hidden: false
                    shouldBeHiddenBecausePermissionsAreNotMet: false
                }
            }
        }
    }

    SignalSpy {
        id: toggleCollapsedSpy
        signalName: "toggleCollapsedCommunityCategory"
    }

    SignalSpy {
        id: toggleThreadsSpy
        target: root.controlUnderTest
        signalName: "toggleCollapsedThreads"
    }

    SignalSpy {
        id: categoryAddButtonSpy
        signalName: "categoryAddButtonClicked"
    }

    SignalSpy {
        id: chatItemSelectedSpy
        signalName: "chatItemSelected"
    }

    SignalSpy {
        id: chatItemClickedSpy
        signalName: "chatItemClicked"
    }

    property StatusChatListAndCategories controlUnderTest: null

    TestCase {
        name: "StatusChatListAndCategories"
        when: windowShown

        function init() {
            resetModel()
            controlUnderTest = createTemporaryObject(componentUnderTest, root)
            verify(!!controlUnderTest)
            toggleCollapsedSpy.target = controlUnderTest
            categoryAddButtonSpy.target = controlUnderTest
            chatItemSelectedSpy.target = controlUnderTest
            chatItemClickedSpy.target = controlUnderTest
            toggleCollapsedSpy.clear()
            categoryAddButtonSpy.clear()
            waitForRendering(controlUnderTest)
        }

        function cleanup() {
            toggleCollapsedSpy.clear()
            categoryAddButtonSpy.clear()
            chatItemSelectedSpy.clear()
            chatItemClickedSpy.clear()
            resetModel()
        }

        function getCategoryItem() {
            const categoryItem = findChild(controlUnderTest, "categoryItem")
            verify(!!categoryItem)
            return categoryItem
        }

        function getCategoryDropArea(categoryName) {
            categoryName = categoryName ?? root.testCategoryName
            const dropArea = findChild(controlUnderTest, categoryName)
            verify(!!dropArea)
            return dropArea
        }

        function getChannelDropArea(channelName) {
            const dropArea = findChild(controlUnderTest, channelName)
            verify(!!dropArea)
            return dropArea
        }

        function verifyChannelVisible(channelName, expectedVisible) {
            channelName = channelName ?? root.testChannelName
            waitForRendering(controlUnderTest)
            // hidden rows are filtered out of the view model, so the delegate
            // must not exist at all
            const dropArea = findChild(controlUnderTest, channelName)
            if (expectedVisible) {
                verify(!!dropArea, `Channel ${channelName} should be visible`)
                verify(dropArea.height > 0, `Channel ${channelName} should be visible`)
            } else {
                verify(!dropArea, `Channel ${channelName} should be filtered out`)
            }
        }

        function getToggleButton(categoryItem) {
            const toggle = findChild(categoryItem, "categoryItemButtonToggle")
            verify(!!toggle)
            return toggle
        }

        function getToggleRotation(categoryItem) {
            return getToggleButton(categoryItem).icon.rotation
        }

        function assertToggleRotation(categoryItem, value) {
            const toggleButtonIcon = getToggleButton(categoryItem).icon
            tryCompare(toggleButtonIcon, "rotation", value)
        }

        function openCategoryMoreMenu(categoryItem) {
            categoryItem.highlighted = true
            categoryItem.menuButtonClicked({button: Qt.LeftButton})
            waitForRendering(controlUnderTest)
        }

        function triggerCategoryMenuAction(objectName) {
            const action = findChild(controlUnderTest, objectName)
            verify(!!action, `Menu action ${objectName} not found`)
            action.trigger()
            waitForRendering(controlUnderTest)
        }

        function test_self_chat_avatar_ignores_you_suffix() {
            const list = createTemporaryObject(selfChatListComponent, root)
            verify(!!list)
            tryVerify(() => !!findChild(list, "chatItemName"))
            compare(findChild(list, "chatItemName").text, "Alice (You)")
            compare(findChild(list, "statusSmartIdenticonLetter").identiconText.text, "A")
        }

        function test_category_expanded_by_default() {
            const categoryItem = getCategoryItem()
            compare(getToggleRotation(categoryItem), 0)
            verifyChannelVisible(root.testChannelName, true)
        }

        function test_thread_toggle_does_not_select_channel() {
            const channel = getChannelDropArea(root.testChannelName).item
            const nameLabel = findChild(channel, "chatItemName")
            const toggleName = "chatItemThreadToggle"
            verify(!findChild(channel, toggleName))
            chatsModel.setProperty(1, "notificationsCount", 2)
            tryCompare(channel.badge, "visible", true)
            const badgeX = channel.badge.mapToItem(controlUnderTest, 0, 0).x
            chatsModel.setProperty(1, "hasFollowedThreads", true)
            tryVerify(() => !!findChild(channel, toggleName))
            const toggle = findChild(channel, toggleName)
            compare(toggle.mapToItem(nameLabel, 0, 0).x, nameLabel.contentWidth + Theme.smallPadding / 2)
            compare(toggle.icon.color, nameLabel.color)
            compare(toggle.width, 28)
            compare(toggle.icon.width, 24)
            compare(channel.badge.mapToItem(controlUnderTest, 0, 0).x, badgeX)
            compare(toggle.icon.rotation, 0)
            toggleThreadsSpy.clear()

            mouseClick(toggle)
            tryCompare(toggleThreadsSpy, "count", 1)
            compare(toggleThreadsSpy.signalArguments[0][0], "ch_general")
            compare(toggleThreadsSpy.signalArguments[0][1], true)
            compare(chatItemSelectedSpy.count, 0)
            compare(chatItemClickedSpy.count, 0)

            chatsModel.setProperty(1, "threadsCollapsed", true)
            tryCompare(toggle.icon, "rotation", 270)
            const touch = touchEvent(toggle)
            touch.press(0).commit()
            touch.release(0).commit()
            tryCompare(toggleThreadsSpy, "count", 2)
            compare(toggleThreadsSpy.signalArguments[1][1], false)
            compare(chatItemSelectedSpy.count, 0)
            compare(chatItemClickedSpy.count, 0)

            chatsModel.setProperty(1, "hasFollowedThreads", false)
            tryVerify(() => !findChild(channel, toggleName))
        }

        function test_click_category_collapses() {
            const categoryItem = getCategoryItem()
            mouseClick(getCategoryDropArea())
            tryCompare(toggleCollapsedSpy, "count", 1)
            compare(toggleCollapsedSpy.signalArguments[0][0], root.testCategoryId)
            compare(toggleCollapsedSpy.signalArguments[0][1], true)
            verifyChannelVisible(root.testChannelName, false)
            assertToggleRotation(categoryItem, 270)
        }

        function test_click_category_expands() {
            const categoryItem = getCategoryItem()
            mouseClick(getCategoryDropArea())
            verifyChannelVisible(root.testChannelName, false)
            mouseClick(getCategoryDropArea())
            tryCompare(toggleCollapsedSpy, "count", 2)
            compare(toggleCollapsedSpy.signalArguments[1][1], false)
            verifyChannelVisible(root.testChannelName, true)
            assertToggleRotation(categoryItem, 0)
        }

        function test_toggle_button_collapses() {
            const categoryItem = getCategoryItem()
            const nameLabel = findChild(categoryItem, "categoryItemName")
            const toggle = getToggleButton(categoryItem)
            compare(toggle.mapToItem(nameLabel, 0, 0).x, nameLabel.contentWidth + Theme.smallPadding / 2)
            compare(toggle.icon.color, nameLabel.color)
            compare(toggle.width, 28)
            compare(toggle.icon.width, 24)
            assertToggleRotation(categoryItem, 0)
            mouseClick(toggle)
            tryCompare(toggleCollapsedSpy, "count", 1)
            compare(toggleCollapsedSpy.signalArguments[0][1], true)
            verifyChannelVisible(root.testChannelName, false)
            assertToggleRotation(categoryItem, 270)
        }

        function test_toggle_after_collapse_expands() {
            const categoryItem = getCategoryItem()
            mouseClick(getCategoryDropArea())
            verifyChannelVisible(root.testChannelName, false)
            assertToggleRotation(categoryItem, 270)
            mouseClick(getToggleButton(categoryItem))
            verifyChannelVisible(root.testChannelName, true)
            assertToggleRotation(categoryItem, 0)
        }

        function test_more_button_after_collapse_expands() {
            const categoryItem = getCategoryItem()
            mouseClick(getCategoryDropArea())
            assertToggleRotation(categoryItem, 270)
            mouseClick(getToggleButton(categoryItem))
            assertToggleRotation(categoryItem, 0)
            categoryItem.highlighted = true
            const moreButton = findChild(categoryItem, "categoryItemButtonMore")
            verify(!!moreButton)
            tryCompare(moreButton, "visible", true)
            categoryItem.menuButtonClicked({button: Qt.LeftButton})
            assertToggleRotation(categoryItem, 0)
        }

        function test_add_button_keeps_category_expanded() {
            const categoryItem = getCategoryItem()
            mouseClick(getCategoryDropArea())
            assertToggleRotation(categoryItem, 270)
            mouseClick(getToggleButton(categoryItem))
            assertToggleRotation(categoryItem, 0)
            categoryItem.highlighted = true
            const addButton = findChild(categoryItem, "categoryItemButtonAdd")
            verify(!!addButton)
            tryCompare(addButton, "visible", true)
            categoryItem.addButtonClicked({button: Qt.LeftButton})
            compare(getToggleRotation(categoryItem), 0)
            verifyChannelVisible(root.testChannelName, true)
        }

        function test_add_channel_via_add_button_persists_after_collapse_expand() {
            const categoryItem = getCategoryItem()
            categoryItem.highlighted = true
            const addButton = findChild(categoryItem, "categoryItemButtonAdd")
            verify(!!addButton)
            tryCompare(addButton, "visible", true)

            categoryItem.addButtonClicked({button: Qt.LeftButton})
            tryCompare(categoryAddButtonSpy, "count", 1)
            compare(categoryAddButtonSpy.signalArguments[0][0], root.testCategoryId)
            waitForRendering(controlUnderTest)

            verifyChannelVisible(root.testChannelName, true)
            verifyChannelVisible(root.testAddedChannelName, true)

            mouseClick(getCategoryDropArea())
            verifyChannelVisible(root.testAddedChannelName, false)
            assertToggleRotation(categoryItem, 270)

            mouseClick(getToggleButton(categoryItem))
            verifyChannelVisible(root.testAddedChannelName, true)
            verifyChannelVisible(root.testChannelName, true)
            assertToggleRotation(categoryItem, 0)
        }

        function test_mute_category_via_more_menu() {
            const categoryItem = getCategoryItem()
            compare(categoryItem.muted, false)
            openCategoryMoreMenu(categoryItem)
            triggerCategoryMenuAction("muteCategoryMenuItem")
            compare(root.findCategoryModelEntry(root.testCategoryId).muted, true)
            tryCompare(getCategoryItem(), "muted", true)
        }

        function test_unmute_category_via_more_menu() {
            root.setCategoryMuted(root.testCategoryId, true)
            waitForRendering(controlUnderTest)
            const categoryItem = getCategoryItem()
            compare(categoryItem.muted, true)
            openCategoryMoreMenu(categoryItem)
            triggerCategoryMenuAction("unmuteCategoryMenuItem")
            compare(root.findCategoryModelEntry(root.testCategoryId).muted, false)
            tryCompare(getCategoryItem(), "muted", false)
        }

        function test_edit_category_via_more_menu() {
            const categoryItem = getCategoryItem()
            openCategoryMoreMenu(categoryItem)
            triggerCategoryMenuAction("editCategoryMenuItem")
            compare(root.findCategoryModelEntry(root.testCategoryId).name, root.testEditedCategoryName)
            tryCompare(getCategoryItem(), "text", root.testEditedCategoryName)
            verify(!findChild(controlUnderTest, root.testCategoryName))
            verify(!!getCategoryDropArea(root.testEditedCategoryName))
        }

        function test_delete_category_via_more_menu() {
            const categoryItem = getCategoryItem()
            openCategoryMoreMenu(categoryItem)
            triggerCategoryMenuAction("deleteCategoryMenuItem")
            compare(root.findCategoryModelIndex(root.testCategoryId), -1)
            verify(!findChild(controlUnderTest, root.testCategoryName))
            verifyChannelVisible(root.testChannelName, true)
        }

        function test_chatListItem_emitsClicked_data() {
            return [
                { tag: "mouse", withMouse: true },
                { tag: "touch", withMouse: false },
            ]
        }

        function test_chatListItem_emitsClicked(data) {
            const withMouse = data.withMouse

            const chatList = findChild(controlUnderTest, "chatListItems")
            verify(!!chatList)

            const firstChatItem = findChild(chatList, "general") // "General" channel list item
            verify(!!firstChatItem)
            tryCompare(firstChatItem, "visible", true)

            if (withMouse) {
                mouseClick(firstChatItem)
            } else {
                let touch = touchEvent(firstChatItem);
                touch.press(0)
                touch.commit()
                wait(100)
                touch.release(0)
                touch.commit()
            }

            tryCompare(chatItemClickedSpy, "count", 1)
            compare(chatItemClickedSpy.signalArguments[0][0], firstChatItem.chatId)

            tryCompare(chatItemSelectedSpy, "count", 1)
            compare(chatItemSelectedSpy.signalArguments[0][0], firstChatItem.categoryId)
            compare(chatItemSelectedSpy.signalArguments[0][1], firstChatItem.chatId)
        }

        // A collapsed category must not cost delegates: its rows carry the
        // model-computed "hidden" role and are filtered out of the view —
        // zero-height rows would still all be instantiated by the ListView.
        function test_large_collapsed_category_stays_virtualized() {
            for (let i = 0; i < 300; ++i)
                root.addChannelToCategory(root.testCategoryId, "bulk-ch-" + i, "ch_bulk" + i)

            const chatList = findChild(controlUnderTest, "chatListItems")
            verify(!!chatList)
            tryCompare(chatList, "count", 302)

            mouseClick(getCategoryDropArea())
            tryCompare(toggleCollapsedSpy, "count", 1)
            waitForRendering(controlUnderTest)

            // only the category row survives the filter
            tryCompare(chatList, "count", 1)
            const created = chatList.contentItem.children.length
            verify(created < 20,
                   "collapsed category rows must not be instantiated, got " + created)

            mouseClick(getCategoryDropArea())
            tryCompare(chatList, "count", 302)
        }
    }
}
