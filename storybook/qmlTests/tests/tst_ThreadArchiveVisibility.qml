import QtQuick
import QtTest
import QtModelsToolkit

import AppLayouts.Chat.views
import StatusQ.Core.Utils as SQUtils
import utils

import "helpers"

Item {
    id: root
    width: 1000
    height: 700

    CommunityChatSectionHarness {
        id: harness
        anchors.fill: parent
    }

    Component {
        id: contactsComponent
        ContactsColumnView {
            width: 320
            height: root.height
        }
    }

    TestCase {
        name: "ThreadArchiveVisibility"
        when: windowShown
        property var contactsView: null

        SignalSpy {
            id: collapseSpy
            target: harness.mock.sectionModule
            signalName: "threadsCollapseRequested"
        }

        function init() {
            harness.mock.categoriesCount = 1
            harness.mock.channelsPerCategory = 2
            harness.mock.uncategorizedChannelsCount = 2
            harness.mock.messagesPerChannel = 1
            harness.mock.install()
        }

        function cleanup() {
            if (contactsView) {
                contactsView.destroy()
                contactsView = null
                wait(0)
            }
            harness.loader.active = false
            wait(0)
            harness.mock.uninstall()
            wait(0)
        }

        function test_archiveTransitions_data() {
            return [{tag: "community", contacts: false}, {tag: "private-and-group", contacts: true}]
        }

        function test_archiveTransitions(data) {
            const model = harness.mock.chatsModel
            let threadIndex = -1
            let parentId = ""
            for (let i = 0; i < model.count; ++i) {
                if (!model.get(i).isCategory) {
                    if (!parentId)
                        parentId = model.get(i).itemId
                    else {
                        threadIndex = i
                        break
                    }
                }
            }
            verify(threadIndex >= 0)
            const threadId = model.get(threadIndex).itemId
            model.setProperty(threadIndex, "isThread", true)
            model.setProperty(threadIndex, "parentChatId", parentId)
            model.setProperty(threadIndex, "name", "Archived thread")
            model.setProperty(threadIndex, "archived", true)
            model.setProperty(threadIndex, "hasUnreadMessages", true)
            model.setProperty(threadIndex, "notificationsCount", 2)
            const sourceCount = model.count

            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const chatView = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!chatView)
            harness.mock.setActiveChat(threadId)
            harness.mock.sectionModule.openThreadPanel(threadId, "Archived thread", parentId)
            let list
            let column
            if (data.contacts) {
                contactsView = createTemporaryObject(contactsComponent, root, {
                    chatSectionModule: harness.mock.sectionModule,
                    store: chatView.rootStore
                })
                verify(!!contactsView)
                column = contactsView
                list = findChild(contactsView, "ContactsColumnView_chatList")
            } else {
                column = findChild(chatView, "communityColumnView")
                list = findChild(chatView, "statusChatListAndCategoriesChatList")
            }
            verify(!!list)
            verify(!!column)
            function visibleThreadCount() {
                let count = 0
                for (let i = 0; i < list.model.ModelCount.count; ++i)
                    if (SQUtils.ModelUtils.get(list.model, i, "itemId") === threadId)
                        ++count
                return count
            }
            tryCompare(list.model.ModelCount, "count", sourceCount - 1)
            compare(visibleThreadCount(), 0)
            for (const archived of [false, true, false, false, true]) {
                model.setProperty(threadIndex, "archived", archived)
                tryCompare(list.model.ModelCount, "count", sourceCount - Number(archived))
                compare(visibleThreadCount(), Number(!archived))
                compare(model.count, sourceCount)
                compare(harness.mock.sectionModule.openThreadId, threadId)
                compare(harness.mock.activeChatId, threadId)
            }
            compare(model.get(threadIndex).notificationsCount, 2)
            const search = harness.findChildByTypePrefix(column, "SearchBox")
            verify(!!search)
            search.visible = true
            search.text = "Archived thread"
            tryCompare(list.model.ModelCount, "count", 0)
            model.setProperty(threadIndex, "archived", false)
            tryCompare(list.model.ModelCount, "count", 1)
            compare(visibleThreadCount(), 1)
            model.setProperty(threadIndex, "archived", true)
            tryCompare(list.model.ModelCount, "count", 0)
            compare(model.get(threadIndex).archived, true)
        }

        function test_followVisibility_data() {
            return [{tag: "community", contacts: false}, {tag: "private-and-group", contacts: true}]
        }

        function test_followVisibility(data) {
            const model = harness.mock.chatsModel
            let threadIndex = -1
            let parentId = ""
            for (let i = 0; i < model.count; ++i) {
                if (!model.get(i).isCategory && (data.contacts || !!model.get(i).categoryId)) {
                    if (!parentId)
                        parentId = model.get(i).itemId
                    else {
                        threadIndex = i
                        break
                    }
                }
            }
            verify(threadIndex >= 0)
            const threadId = model.get(threadIndex).itemId
            model.setProperty(threadIndex, "isThread", true)
            model.setProperty(threadIndex, "parentChatId", parentId)
            model.setProperty(threadIndex, "followed", false)
            model.setProperty(threadIndex, "name", "Searchable followed thread")
            const sourceCount = model.count

            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const chatView = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!chatView)
            harness.mock.setActiveChat(parentId)
            let list
            if (data.contacts) {
                contactsView = createTemporaryObject(contactsComponent, root, {
                    chatSectionModule: harness.mock.sectionModule,
                    store: chatView.rootStore
                })
                verify(!!contactsView)
                list = findChild(contactsView, "ContactsColumnView_chatList")
            } else {
                list = findChild(chatView, "statusChatListAndCategoriesChatList")
            }
            verify(!!list)
            function rowVisible(id, rows) {
                for (let i = 0; i < rows.ModelCount.count; ++i)
                    if (SQUtils.ModelUtils.get(rows, i, "itemId") === id)
                        return true
                return false
            }

            function threadVisible(rows = list.model) {
                return rowVisible(threadId, rows)
            }

            // Not followed and not opened: hidden
            tryCompare(list.model.ModelCount, "count", sourceCount - 1)
            compare(threadVisible(), false)

            model.setProperty(threadIndex, "followed", true)
            tryCompare(list.model.ModelCount, "count", sourceCount)
            compare(threadVisible(), true)

            const column = data.contacts ? contactsView : findChild(chatView, "communityColumnView")
            const search = harness.findChildByTypePrefix(column, "SearchBox")
            verify(!!search)
            const visibleRows = list.statusChatListItems.model
            collapseSpy.clear()
            list.toggleCollapsedThreads(parentId, true)
            list.toggleCollapsedThreads(parentId, false)
            compare(collapseSpy.count, 2)
            compare(collapseSpy.signalArguments[0][0], parentId)
            compare(collapseSpy.signalArguments[0][1], true)
            compare(collapseSpy.signalArguments[1][0], parentId)
            compare(collapseSpy.signalArguments[1][1], false)

            model.setProperty(threadIndex, "hiddenByCollapsedThreads", true)
            tryVerify(() => !threadVisible(visibleRows))
            search.visible = true
            search.text = "Searchable followed thread"
            tryVerify(() => threadVisible(visibleRows))

            const categoryId = model.get(threadIndex).categoryId
            if (!data.contacts) {
                harness.mock.setActiveChat("channel-u-0")
                harness.mock.setCategoryOpened(categoryId, false)
                verify(model.get(threadIndex).hidden)
                tryVerify(() => threadVisible(visibleRows))

                model.setProperty(threadIndex, "shouldBeHiddenBecausePermissionsAreNotMet", true)
                tryVerify(() => !threadVisible(visibleRows))
                model.setProperty(threadIndex, "shouldBeHiddenBecausePermissionsAreNotMet", false)
                tryVerify(() => threadVisible(visibleRows))

                search.text = "channel-0-0"
                tryVerify(() => rowVisible(parentId, visibleRows))
                search.text = "Category 0"
                tryVerify(() => rowVisible(categoryId, visibleRows))
            }

            search.visible = false
            tryVerify(() => !threadVisible(visibleRows))
            if (!data.contacts) {
                tryVerify(() => !rowVisible(parentId, visibleRows))
                compare(model.get(threadIndex).categoryOpened, false)
                harness.mock.setCategoryOpened(categoryId, true)
            }
            compare(model.get(threadIndex).hiddenByCollapsedThreads, true)
            model.setProperty(threadIndex, "hiddenByCollapsedThreads", false)
            tryVerify(() => threadVisible(visibleRows))

            // Archived threads stay hidden even when followed
            model.setProperty(threadIndex, "archived", true)
            tryCompare(list.model.ModelCount, "count", sourceCount - 1)
            model.setProperty(threadIndex, "archived", false)
            tryCompare(list.model.ModelCount, "count", sourceCount)

            // Unfollowed while opened: kept visible until navigating away
            harness.mock.setActiveChat(threadId)
            model.setProperty(threadIndex, "followed", false)
            wait(0)
            compare(threadVisible(), true)
            harness.mock.setActiveChat(parentId)
            tryCompare(list.model.ModelCount, "count", sourceCount - 1)
            compare(threadVisible(), false)
        }
    }
}
