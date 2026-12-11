import QtQuick
import QtTest

import AppLayouts.Chat.views
import AppLayouts.Chat.stores as ChatStores
import StatusQ.Core.Utils as SQUtils

// Bisect: does the real ContactsColumnView keep the chat list virtualized
// when bounded, or does its internal structure expand the list?
Item {
    id: root

    width: 400
    height: 600

    ListModel { id: chatsModel }

    QtObject {
        id: sectionModuleMock

        property var model: chatsModel
        property var activeItem: ({ id: "chat-0" })

        property bool chatsLoaded: true

        function isCommunity() { return false }
        function setActiveItem(id) {}
        function getItemAsJson(id) { return "{}" }
        function muteChat(chatId, interval) {}
        function unmuteChat(chatId) {}
        function markAllMessagesRead(chatId) {}
        function clearChatHistory(chatId) {}
        function leaveChat(chatId) {}
        function updateGroupChatDetails() {}
    }

    ChatStores.RootStore { id: storeMock }

    ContactsColumnView {
        id: view
        anchors.fill: parent
        chatSectionModule: sectionModuleMock
        store: storeMock
    }

    TestCase {
        name: "ContactsColumnVirtualization"
        when: windowShown

        function cleanup() {
            chatsModel.clear()
        }

        function test_boundedHeightVirtualizes() {
            for (let i = 0; i < 500; ++i) {
                chatsModel.append({
                    itemId: "chat-" + i,
                    categoryId: "",
                    name: "Contact " + i,
                    type: 1,
                    muted: false,
                    active: i === 0,
                    blocked: false,
                    hasUnreadMessages: false,
                    notificationsCount: 0,
                    highlight: false,
                    icon: "",
                    emoji: "",
                    color: "",
                    colorId: i % 10,
                    sortTimestamp: 1000000 - i,
                    categoryOpened: true,
                    hidden: false,
                    hiddenByCollapsedThreads: false,
                    usesDefaultName: false,
                    onlineStatus: 1,
                    requiresPermissions: false,
                    locked: false,
                    isCategory: false,
                    isThread: false,
                    parentChatId: "",
                    archived: false,
                    followed: false,
                    position: i,
                    categoryPosition: -1,
                    lastMessageTimestamp: 1000000 - i
                })
            }
            const chatList = findChild(view, "ContactsColumnView_chatList")
            verify(!!chatList)
            const lv = chatList.statusChatListItems
            tryCompare(lv, "count", 500)
            waitForRendering(lv)
            const created = lv.contentItem.children.length
            verify(created > 0, "some rows must be built")
            verify(created < 60, "expected virtualization, got " + created + " delegates")
        }

        function test_revealed_threads_stay_with_their_parent_when_timestamps_tie() {
            const rows = [
                { id: "dm", type: 1, parentId: "" },
                { id: "dm-reply", type: 1, parentId: "dm" },
                { id: "group", type: 3, parentId: "" },
                { id: "group-reply", type: 3, parentId: "group" }
            ]
            for (const row of rows) {
                const isThread = !!row.parentId
                chatsModel.append({
                    itemId: row.id,
                    name: row.id,
                    type: row.type,
                    categoryId: "",
                    isCategory: false,
                    position: 0,
                    categoryPosition: -1,
                    sortTimestamp: 123,
                    isThread: isThread,
                    parentChatId: row.parentId,
                    followed: isThread,
                    active: false,
                    archived: false,
                    hasUnreadMessages: false,
                    notificationsCount: 0,
                    muted: false,
                    hidden: false,
                    hiddenByCollapsedThreads: isThread
                })
            }

            const list = findChild(view, "ContactsColumnView_chatList").statusChatListItems
            tryCompare(list, "count", 2)
            for (const index of [1, 3]) {
                chatsModel.setProperty(index, "hasUnreadMessages", true)
                chatsModel.setProperty(index, "hiddenByCollapsedThreads", false)
            }
            tryCompare(list, "count", 4)
            compare([0, 1, 2, 3].map(i => SQUtils.ModelUtils.get(list.model, i, "itemId")),
                    ["dm", "dm-reply", "group", "group-reply"])
        }
    }
}
