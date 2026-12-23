import QtQuick
import QtQuick.Window
import QtTest
import StatusQ.Core.Backpressure
import StatusQ.Core.Theme

import StatusQ.Core.Utils as SQUtils
import AppLayouts.Chat.panels
import StatusQ.Layout
import utils

import "helpers"

Item {
    id: root
    width: 1000
    height: 700

    QtObject {
        id: sharedUrlsModule
        function createThreadUrl(chatId, threadId) {
            return "https://status.app/g/?a2=" + encodeURIComponent(chatId) + "&thread-id=" + encodeURIComponent(threadId)
        }
    }

    CommunityChatSectionHarness {
        id: harness
        anchors.fill: parent
    }

    SignalSpy {
        id: jumpSpy
        signalName: "scrollToMessage"
    }

    TestCase {
        name: "ChatViewThreadPanel"
        when: windowShown
        property int testRun: 0

        function init() {
            // Each case starts with default split-view widths.
            harness.sectionName = "ChatViewThreadPanel_%1".arg(++testRun)
            jumpSpy.target = null
            jumpSpy.clear()
            harness.mock.joined = true
            harness.mock.memberRole = Constants.memberRole.none
            harness.mock.membersCount = 50
            harness.mock.categoriesCount = 1
            harness.mock.channelsPerCategory = 3
            harness.mock.messagesPerChannel = 20
            // a section starts on the channel list, whatever an earlier test left
            harness.mock.sectionModule.viewState.shownPanel = StatusSectionLayout.LeftPanel
            harness.mock.install()
        }

        function cleanup() {
            jumpSpy.target = null
            unloadSection()
            harness.mock.uninstall()
        }

        function unloadSection() {
            let destroyed = !harness.loader.item
            if (harness.loader.item)
                harness.loader.item.Component.onDestruction.connect(() => destroyed = true)
            harness.loader.active = false
            tryVerify(() => destroyed, 5000, "the section is destroyed before replacing its stores")
        }

        Component { id: searchSpyComponent; SignalSpy { signalName: "openAppSearch" } }
        Component { id: paymentSpyComponent; SignalSpy { signalName: "tokenPaymentRequested" } }
        Component { id: previewPayloadModelComponent; ListModel {} }

        Component {
            id: threadMessagesComponent
            QtObject {
                property string threadId: "rename-thread"
                property string threadName: "Thread name"
                property string threadParentChatName: "Parent chat"
                property bool canEditThread: true
                property bool threadEditPending: false
                property bool threadDeletePending: false
                property bool threadFollowed: true
                property var requestedFollowed: null
                property bool threadMuted: false
                property real threadMuteTill: 0
                property int requestedMuteInterval: -1
                property int deleteRequests: 0
                property var model: null
                property string requestedName
                property string parentChatId: "parent-chat"
                signal threadEditFinished(string error)
                function getChatId() { return parentChatId }
                function editThread(name) { requestedName = name }
                function setThreadMuted(interval) { requestedMuteInterval = interval }
                function setThreadFollowedById(id, followed) {
                    if (id === threadId)
                        requestedFollowed = followed
                }
                function deleteThreadById(id) {
                    if (id === threadId)
                        deleteRequests++
                }
            }
        }

        function communityThreadRowExcluding(chatModel, parentId) {
            for (let i = 0; i < chatModel.count; ++i) {
                const row = chatModel.get(i)
                if (row.type === Constants.chatType.communityChat && row.itemId !== parentId)
                    return { index: i, threadId: row.itemId }
            }
            return null
        }

        function openCommunityThreadMessagesView(view) {
            view.sectionLayout.criteria = [false, true]
            view.threadsFeatureEnabled = true
            const parentId = view.activeItemId
            const chatModel = harness.mock.chatsModel
            const threadRow = communityThreadRowExcluding(chatModel, parentId)
            verify(!!threadRow)
            chatModel.setProperty(threadRow.index, "isThread", true)
            chatModel.setProperty(threadRow.index, "parentChatId", parentId)
            const threadId = threadRow.threadId
            harness.mock.setActiveChat(threadId)
            harness.mock.setActiveChat(parentId)
            view.rootStore.openThreadPanel(threadId, "Thread", parentId)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            let column
            tryVerify(() => {
                column = harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView")
                return !!column && column.threadId === threadId
            })
            const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            verify(!!messagesView, "the open thread has its own messages view")
            return messagesView
        }

        function verifyThreadMuteMenu(menu, messages) {
            const canEdit = messages.canEditThread
            messages.canEditThread = false
            messages.threadMuted = false
            messages.requestedMuteInterval = -1
            compare(menu.muteEnabled, true)
            compare(menu.editEnabled, false)
            tryCompare(menu, "muted", false)
            const muteAction = findChild(menu, "threadContextMenu_muteThread")
            const unmuteAction = findChild(menu, "threadContextMenu_unmuteThread")
            verify(!!muteAction)
            verify(!!unmuteAction)
            compare(muteAction.enabled, true)
            compare(unmuteAction.enabled, false)
            muteAction.muteTriggered(Constants.MutingVariations.For24hr)
            compare(messages.requestedMuteInterval, Constants.MutingVariations.For24hr)
            compare(menu.muted, false)

            messages.threadMuted = true
            tryCompare(menu, "muted", true)
            compare(muteAction.enabled, false)
            compare(unmuteAction.enabled, true)
            unmuteAction.trigger()
            compare(messages.requestedMuteInterval, Constants.MutingVariations.Unmuted)
            compare(menu.muted, true)

            messages.threadMuted = false
            tryCompare(menu, "muted", false)
            messages.canEditThread = canEdit
        }

        function test_centralThreadBackReturnsToOrigin_data() {
            return [
                {tag: "landscape", portrait: false, fromList: true},
                {tag: "portrait from parent chat", portrait: true, fromList: false},
                {tag: "portrait from channel list", portrait: true, fromList: true},
                {tag: "landscape parent link", portrait: false, fromList: true, parentLink: true},
                {tag: "portrait parent link from channel list", portrait: true, fromList: true, parentLink: true},
                {tag: "portrait parent link from parent chat", portrait: true, fromList: false, parentLink: true}
            ]
        }

        function test_centralThreadBackReturnsToOrigin(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const layout = view.sectionLayout
            layout.criteria = [data.portrait, true]
            tryCompare(layout, "isPortrait", data.portrait)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            const section = view.rootStore.chatCommunitySectionModule
            const parentId = view.activeItemId
            const parentName = view.chatContentModule.chatDetails.name
            const parentMessages = view.chatContentModule.messagesModule
            const threadId = SQUtils.ModelUtils.get(parentMessages.model, 0, "id")
            parentMessages.prepareThreadCreation(threadId)

            let toolbar
            tryVerify(() => {
                toolbar = view.headerContent.parent
                while (toolbar && toolbar.objectName !== "statusToolBar")
                    toolbar = toolbar.parent
                return !!toolbar
            })
            const backButton = findChild(toolbar, "toolBarBackButton")
            verify(!!backButton)
            compare(backButton.visible, data.portrait)
            section.setActiveItem("channel-0-1")
            tryCompare(view, "activeItemId", "channel-0-1")
            if (data.fromList) {
                if (data.portrait)
                    layout.setCurrentIndex(StatusSectionLayout.LeftPanel)
                tryCompare(view.leftPanel, "status", Loader.Ready)
                const list = findChild(view.leftPanel.item, "statusChatListAndCategoriesChatList")
                verify(!!list)
                list.chatItemSelected("category-0", threadId)
                list.chatItemClicked(threadId)
            } else {
                section.setActiveItem(threadId)
            }
            tryCompare(view, "activeItemId", threadId)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
            tryCompare(backButton, "visible", true)
            compare(backButton.icon.name, "arrow-left")
            compare(backButton.text, "")
            const header = harness.findChildByTypePrefix(view.headerContent, "ThreadHeader")
            verify(!!header)
            compare(header.parentChatName, "# " + parentName)
            tryCompare(layout, "geometryTransitionOngoing", false)
            verify(waitForPolish(backButton.parent))
            if (data.parentLink) {
                const link = findChild(header, "threadParentLink")
                verify(link.enabled)
                mouseClick(link)
                tryCompare(view, "activeItemId", parentId)
                compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
                return
            }
            mouseClick(backButton)
            if (data.portrait && data.fromList) {
                tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
                compare(view.activeItemId, threadId)
                return
            }
            tryCompare(view, "activeItemId", parentId)
            tryCompare(backButton, "visible", data.portrait)
            if (data.portrait) {
                compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
                mouseClick(backButton)
                tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
            } else {
                verify(layout.tryGoBack())
                tryCompare(view, "activeItemId", "channel-0-1")
            }
        }

        function messageDelegates(container) {
            const found = []
            const walk = item => {
                for (const child of item.children) {
                    if (child.objectName === "chatMessageViewDelegate" && child.visible)
                        found.push(child)
                    else
                        walk(child)
                }
            }
            walk(container)
            return found
        }

        function delegateFor(container, messageId) {
            return messageDelegates(container).find(item => item.messageId === messageId) ?? null
        }

        function inViewport(item, viewport) {
            const top = item.mapToItem(viewport, 0, 0).y
            return top + item.height > 0 && top < viewport.height
        }

        function loadPortraitChat(forceLayout = true) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            const layout = view.sectionLayout
            if (forceLayout)
                layout.criteria = [true, true]
            tryCompare(layout, "isPortrait", true)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
            const parentMessages = view.chatContentModule.messagesModule
            const threadId = SQUtils.ModelUtils.get(parentMessages.model, 0, "id")
            parentMessages.prepareThreadCreation(threadId)
            return { view, layout, messages: parentMessages.model, threadId }
        }

        // Taps the thread card under the first message, as a finger would. The
        // card shows cardTitle; the opened thread's module holds threadName.
        function tapThreadCard(view, layout, messages, cardTitle, threadName) {
            const section = view.rootStore.chatCommunitySectionModule
            section.prepareChatContentModuleForChatId(SQUtils.ModelUtils.get(messages, 0, "id"))
            section.getChatContentModule().messagesModule.threadName = threadName
            // the summary roles the backend sets on a message that has a thread
            messages.setProperty(0, "hasThread", true)
            messages.setProperty(0, "threadTitle", cardTitle)
            messages.setProperty(0, "threadMessagesCount", 2)
            messages.setProperty(0, "threadLastMessageText", "Latest reply")
            const chat = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            let card
            tryVerify(() => {
                card = findChild(chat, "messageThreadSummary")
                return !!card && card.visible && card.height > 0
            }, 10000, "the parent message shows its thread card")
            tryCompare(layout, "panelSwitchOngoing", false)
            tryVerify(() => screenShare(chat, layout) === "full", 5000, "the parent chat fills the screen's width")
            waitForRendering(card)
            const touch = touchEvent(card)
            touch.press(0, card, card.width / 2, card.height / 2).commit()
            touch.release(0, card, card.width / 2, card.height / 2).commit()
            return chat
        }

        function test_portraitTapOnThreadCardOpensThreadFullScreen() { // SC-THRD-08 (component slice: ChatView on mock models)
            const {view, layout, messages, threadId} = loadPortraitChat()
            const chat = tapThreadCard(view, layout, messages, "Title on the card", "Name in the thread module")

            tryCompare(view.rootStore, "openThreadId", threadId)
            tryCompare(layout, "currentIndex", StatusSectionLayout.RightPanel)
            tryCompare(layout, "panelSwitchOngoing", false)
            let thread
            tryVerify(() => {
                thread = harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView")
                return !!thread
            })
            tryVerify(() => screenShare(thread, layout) === "full", 5000, "the thread fills the screen's width")
            tryVerify(() => screenShare(chat, layout) === "none", 5000, "the parent chat is off the screen")
            compare(thread.threadId, threadId)

            const header = harness.findChildByTypePrefix(view.threadToolbarHeader, "ThreadHeader")
            tryVerify(() => wholeOnScreen(header, layout), 5000, "the thread header is on the screen")
            const title = findChild(header, "threadHeaderTitle")
            tryVerify(() => wholeOnScreen(title, layout), 5000, "the thread title is on the screen")
            // The header reads the opened thread's module, not the card it was opened from
            tryCompare(title, "text", "Name in the thread module")
            const composer = findChild(thread, "statusChatInput")
            tryVerify(() => wholeOnScreen(composer, layout), 5000, "the composer is on the screen")
        }

        function test_portraitChatWorksAfterLeavingThread_data() {
            return [
                { tag: "threadCard", fromCard: true },
                { tag: "mainPane", fromCard: false }
            ]
        }

        function test_portraitChatWorksAfterLeavingThread(data) { // SC-THRD-32 (component slice: ChatView on mock models; a new message is a model insert)
            const {view, layout, messages, threadId} = loadPortraitChat()
            const parentId = view.activeItemId
            if (data.fromCard) {
                tapThreadCard(view, layout, messages, "Title on the card", "Name in the thread module")
                tryCompare(view.rootStore, "openThreadId", threadId)
                tryCompare(layout, "currentIndex", StatusSectionLayout.RightPanel)
            } else {
                view.rootStore.chatCommunitySectionModule.setActiveItem(threadId)
                tryCompare(view, "activeItemId", threadId)
            }
            // The back button of the toolbar that shows the thread's header
            let toolbar = data.fromCard ? view.threadToolbarHeader : view.headerContent
            while (toolbar && toolbar.objectName !== "statusToolBar")
                toolbar = toolbar.parent
            const backButton = findChild(toolbar, "toolBarBackButton")
            tryCompare(backButton, "visible", true)
            tryCompare(layout, "panelSwitchOngoing", false)
            tryCompare(layout, "geometryTransitionOngoing", false)
            waitForPolish(view.headerContent)
            mouseClick(backButton)
            tryCompare(view, "activeItemId", parentId)
            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
            if (data.fromCard)
                tryCompare(view.rootStore, "openThreadId", "")

            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            const chatLog = findChild(column, "chatLogView")
            const input = findChild(column, "statusChatInput")
            tryCompare(input, "visible", true)
            tryVerify(() => messageDelegates(chatLog).length > 0, 10000)

            const newId = "msg-after-thread-" + Date.now()
            const newest = Object.assign({}, messages.get(0))
            newest.id = newId
            newest.unparsedText = "New parent message after the thread"
            newest.timestamp = Date.now()
            newest.hasThread = false
            messages.insert(0, newest)

            let newRow
            tryVerify(() => { newRow = delegateFor(chatLog, newId); return !!newRow && inViewport(newRow, chatLog) }, 10000,
                      "the new message is shown in the parent chat")
            const newBottom = newRow.mapToItem(input, 0, newRow.height).y
            verify(newBottom <= 0, "the new message is above the input, not under it")

            const olderId = SQUtils.ModelUtils.get(messages, messages.count - 1, "id")
            const olderShown = () => {
                const item = delegateFor(chatLog, olderId)
                return !!item && inViewport(item, chatLog)
            }
            const startedOutOfView = !olderShown()
            // A finger dragged down scrolls this bottom-to-top list towards older messages
            for (let i = 0; i < 8 && !olderShown(); ++i) {
                const touch = touchEvent(chatLog); touch.press(0, chatLog, chatLog.width / 2, chatLog.height * 0.2).commit()
                for (let s = 1; s <= 6; ++s) { wait(16); touch.move(0, chatLog, chatLog.width / 2, chatLog.height * (0.2 + 0.1 * s)).commit() }
                touch.release(0, chatLog, chatLog.width / 2, chatLog.height * 0.8).commit()
            }
            tryVerify(() => startedOutOfView && olderShown(), 5000,
                      "scrolling the list brings an older message that was out of view into view")
        }

        function test_centralHeaderMuteUsesCurrentThreadModule() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const messages = view.chatContentModule.messagesModule
            messages.threadId = "mute-thread"
            let header
            tryVerify(() => {
                header = harness.findChildByTypePrefix(view.headerContent, "ThreadHeader")
                return !!header
            })
            findChild(header, "threadHeaderMenuButton").clicked(null)
            const menu = findChild(header, "threadHeaderContextMenu")
            tryCompare(menu, "opened", true)
            verifyThreadMuteMenu(menu, messages)
            menu.close()
        }

        function test_threadMenusWireRenameAndMute_data() {
            return [
                {tag: "central desktop", portrait: false, fromList: false},
                {tag: "central portrait", portrait: true, fromList: false},
                {tag: "list desktop", portrait: false, fromList: true},
                {tag: "list portrait", portrait: true, fromList: true},
                {tag: "active thread from list desktop", portrait: false, fromList: true, activeThread: true},
                {tag: "active thread from list portrait", portrait: true, fromList: true, activeThread: true}
            ]
        }

        function test_threadMenusWireRenameAndMute(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.sectionLayout.criteria = [data.portrait, true]
            tryCompare(view.sectionLayout, "isPortrait", data.portrait)
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            const messages = createTemporaryObject(threadMessagesComponent, this)
            verify(!!messages)
            messages.parentChatId = view.activeItemId
            let menu
            if (data.fromList) {
                const model = view.rootStore.chatCommunitySectionModule.model
                let threadName
                for (let i = 0; i < model.count; ++i) {
                    const row = model.get(i)
                    if (row.type === Constants.chatType.communityChat && row.itemId !== view.activeItemId) {
                        messages.threadId = row.itemId
                        threadName = row.name
                        model.setProperty(i, "followed", true)
                        model.setProperty(i, "isThread", true)
                        break
                    }
                }
                verify(!!threadName)
                if (data.activeThread) {
                    harness.mock.setActiveChat(messages.threadId)
                    view.chatContentModule.messagesModule.threadId = messages.threadId
                    findChild(view.headerContent, "chatHeaderMessageStore").messageModule = messages
                }
                tryCompare(view.leftPanel, "status", Loader.Ready)
                view.sectionLayout.setCurrentIndex(StatusSectionLayout.LeftPanel)
                let row
                tryVerify(() => {
                    row = findChild(view.leftPanel.item, threadName)
                    return !!row && row.width > 0 && row.height > 0 && row.Window.window !== null
                })
                verify(waitForPolish(view.leftPanel.item))
                mouseClick(row, row.width / 2, row.height / 2, Qt.RightButton)
                tryVerify(() => {
                    menu = findChild(view.leftPanel.item, "threadListContextMenu")
                    return !!menu
                }, 5000, "Thread rows must use ThreadContextMenu")
                const listStore = findChild(menu, "threadListMessageStore")
                verify(!!listStore)
                listStore.messageModule = messages
            } else {
                view.chatContentModule.messagesModule.threadId = messages.threadId
                const centralStore = findChild(view.headerContent, "chatHeaderMessageStore")
                verify(!!centralStore)
                centralStore.messageModule = messages
                const centralHeader = harness.findChildByTypePrefix(view.headerContent, "ThreadHeader")
                verify(!!centralHeader)
                findChild(centralHeader, "threadHeaderMenuButton").clicked(null)
                menu = findChild(centralHeader, "threadHeaderContextMenu")
            }
            tryCompare(menu, "opened", true)
            if (data.fromList) {
                verifyThreadMuteMenu(menu, messages)
                const parentStore = findChild(menu, "threadListParentMessageStore")
                verify(!!parentStore)
                parentStore.messageModule = messages
                compare(menu.threadId, messages.threadId)
                compare(menu.followEnabled, true)
                compare(menu.followed, true)
                findChild(menu, "threadContextMenu_follow").trigger()
                compare(messages.requestedFollowed, false)
                messages.threadFollowed = false
                compare(menu.followed, false)
                findChild(menu, "threadContextMenu_follow").trigger()
                compare(messages.requestedFollowed, true)
                compare(menu.deleteEnabled, true)
                messages.threadDeletePending = true
                compare(menu.deleteEnabled, false)
                compare(menu.editEnabled, false)
                messages.threadDeletePending = false
                menu.deleteRequested()
                compare(messages.deleteRequests, 1)
            }
            const expectedLink = sharedUrlsModule.createThreadUrl(messages.parentChatId, messages.threadId)
            compare(menu.threadLinkToCopyShare, expectedLink)
            tryCompare(findChild(menu, "threadContextMenu_copyShare"), "enabled", true)
            compare(menu.actionAt(0).objectName, "threadContextMenu_editName")
            verify(menu.actionAt(0).enabled)
            menu.actionAt(0).trigger()
            menu.close()
            let panelHeader
            if (data.fromList && !data.activeThread) {
                compare(findChild(view.headerContent, "threadNameInput"), null)
                tryCompare(view.rootStore, "openThreadId", messages.threadId)
                tryCompare(view.rightPanel, "status", Loader.Ready)
                tryVerify(() => {
                    const panel = data.portrait ? view.threadToolbarHeader : view.rightPanel.item
                    panelHeader = findChild(panel, "threadPanelHeader")
                    return !!panelHeader
                })
                const panelStore = findChild(panelHeader, "threadPanelMessageStore")
                verify(!!panelStore)
                panelStore.messageModule = messages
                if (data.portrait)
                    tryCompare(view.sectionLayout, "currentIndex", StatusSectionLayout.RightPanel)
            } else {
                panelHeader = harness.findChildByTypePrefix(view.headerContent, "ThreadHeader")
                verify(!!panelHeader)
                compare(view.rootStore.openThreadId, "")
                compare(view.rightPanel.status, Loader.Null)
                if (data.activeThread) {
                    compare(view.activeItemId, messages.threadId)
                    if (data.portrait)
                        tryCompare(view.sectionLayout, "currentIndex", StatusSectionLayout.CentralPanel)
                }
            }
            tryCompare(panelHeader, "editing", true)
            const input = findChild(panelHeader, "threadNameInput")
            verify(!!input)
            tryCompare(input, "activeFocus", true)
            input.text = "Updated thread"
            keyClick(Qt.Key_Return)
            compare(messages.requestedName, "Updated thread")
            if (!data.portrait) {
                // The composer can become ready while the rename request is pending.
                const state = findChild(view, "chatViewInternal")
                state.composerFocusChatId = view.activeItemId
                tryCompare(state, "composerFocusChatId", "")
                verify(input.activeFocus)
            }
            messages.threadEditFinished("Request failed")
            compare(panelHeader.editing, true)
            compare(input.text, "Updated thread")
            keyClick(Qt.Key_Return)
            messages.threadEditFinished("")
            compare(panelHeader.editing, false)
            findChild(panelHeader, "threadHeaderMenuButton").clicked(null)
            const panelMenu = findChild(panelHeader, "threadHeaderContextMenu")
            tryCompare(panelMenu, "opened", true)
            if (data.fromList && !data.activeThread)
                verifyThreadMuteMenu(panelMenu, messages)
            compare(panelMenu.threadLinkToCopyShare, expectedLink)
            tryCompare(findChild(panelMenu, "threadContextMenu_copyShare"), "enabled", true)
            panelMenu.actionAt(0).trigger()
            panelMenu.close()
            tryCompare(panelHeader, "editing", true)
        }

        function test_threadSearchUsesItsOwnScope_data() {
            return [{tag: "desktop", portrait: false}, {tag: "portrait", portrait: true}]
        }

        function test_threadSearchUsesItsOwnScope(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            view.sectionLayout.criteria = data.portrait ? [true, true] : [false, true]
            const model = view.rootStore.chatCommunitySectionModule.model
            let threadId = ""
            for (let i = 0; i < model.count; ++i) {
                const row = model.get(i)
                if (row.type === Constants.chatType.communityChat && row.itemId !== view.activeItemId) {
                    threadId = row.itemId
                    break
                }
            }
            verify(!!threadId)
            const parentChatId = view.activeItemId
            harness.mock.setActiveChat(threadId)
            harness.mock.setActiveChat(parentChatId)
            view.rootStore.openThreadPanel(threadId, "Thread", parentChatId)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            tryCompare(view.sectionLayout, "isPortrait", data.portrait)
            tryCompare(view.threadToolbarHeader, "active", data.portrait)
            if (!data.portrait)
                compare(view.threadToolbarHeader.item, null)
            if (data.portrait)
                view.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
            const header = data.portrait ? view.threadToolbarHeader : view.rightPanel.item
            const button = findChild(header, data.portrait ? "searchThreadToolbarButton" : "searchThreadButton")
            verify(!!button)
            if (!data.portrait) {
                const menu = findChild(header, "threadHeaderMenuButton")
                verify(!!menu)
                tryVerify(() => menu.width > 0 && button.width > 0
                          && menu.mapToItem(button, menu.width, 0).x === 0)
                const close = findChild(header, "closeThreadPanelButton")
                verify(!!close)
                compare(close.tooltip.y, close.height + Theme.padding)
            }
            const spy = createTemporaryObject(searchSpyComponent, this, {target: view})
            button.clicked(null)
            compare(spy.count, 1)
            compare(Array.from(spy.signalArguments[0]), [parentChatId, threadId])
        }

        function test_landscapeSideThreadParentLink() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const parentId = view.activeItemId
            openCommunityThreadMessagesView(view)
            const link = findChild(view.rightPanel.item, "threadParentLink")
            tryVerify(() => link && link.visible && link.width > 0)
            mouseClick(link)
            tryCompare(view.rootStore, "openThreadId", "")
            compare(view.activeItemId, parentId)
            compare(view.showUsersList, false)
        }

        function test_reviewPortraitToolbarBackReturnsToInfo_data() {
            return [{tag: "Back", parentLink: false}, {tag: "parent link", parentLink: true}]
        }

        function test_reviewPortraitToolbarBackReturnsToInfo(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.sectionLayout.criteria = [true, true]
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(view, "showUsersList", false)
            view.showUsersListRequested(true)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
            const header = view.rightPanel.item.headerContent
            tryVerify(() => header.Window.window !== null)
            let toolbar = header.parent
            while (toolbar && toolbar.objectName !== "statusToolBar") toolbar = toolbar.parent
            verify(!!toolbar)
            const state = findChild(view, "chatViewInternal")
            const parentId = view.activeItemId
            if (data.parentLink) {
                const parentMessages = view.chatContentModule.messagesModule
                const threadId = SQUtils.ModelUtils.get(parentMessages.model, 0, "id")
                parentMessages.prepareThreadCreation(threadId)
                view.rootStore.openThreadPanel(threadId, "Review", parentId)
            } else {
                view.rightPanel.active = false
                view.rootStore.openThreadPanel("review-thread", "Review", parentId)
            }
            state.threadOpenedFromInfo = true
            compare(view.sectionLayout.currentIndex, StatusSectionLayout.RightPanel)
            if (data.parentLink) {
                const link = findChild(view.threadToolbarHeader, "threadParentLink")
                tryVerify(() => link && link.visible && link.enabled && link.width > 0)
                tryVerify(() => Math.abs(toolbar.mapToItem(view.sectionLayout, 0, 0).x) < 1)
                verify(waitForPolish(toolbar))
                mouseClick(link)
                tryCompare(state, "openThreadId", "")
                compare(view.activeItemId, parentId)
                compare(view.showUsersList, false)
                compare(view.sectionLayout.currentIndex, StatusSectionLayout.CentralPanel)
                return
            }
            findChild(toolbar, "toolBarBackButton").click()
            tryCompare(state, "openThreadId", "", 2000)
            compare(view.showUsersList, true, "Back must restore Info")
            compare(view.sectionLayout.currentIndex, StatusSectionLayout.RightPanel)
        }

        function test_portraitOnlyReadsTheCurrentPanel() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryCompare(loader, "status", Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.sectionLayout.criteria = [true, true]
            tryCompare(view.sectionLayout, "isPortrait", true)
            const parentId = view.activeItemId
            const chats = harness.mock.chatsModel
            let threadId = ""
            for (let i = 0; i < chats.count; ++i) {
                const row = chats.get(i)
                if (row.type === Constants.chatType.communityChat && row.itemId !== parentId) {
                    threadId = row.itemId
                    break
                }
            }
            verify(!!threadId)
            harness.mock.setActiveChat(threadId)
            harness.mock.setActiveChat(parentId)
            view.rootStore.openThreadPanel(threadId, "Thread", parentId)
            tryCompare(view.rightPanel, "status", Loader.Ready)

            const chat = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            let thread
            tryVerify(() => {
                thread = harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView")
                return !!thread
            })
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(view.sectionLayout, "currentIndex", StatusSectionLayout.CentralPanel)
            tryCompare(view.sectionLayout, "panelSwitchOngoing", false)
            tryCompare(chat, "panelInView", true)
            compare(thread.panelInView, false)

            view.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
            tryCompare(thread, "panelInView", true)
            compare(chat.panelInView, false)
        }

        function test_portraitReopensSelectedChat_data() {
            return [{ tag: "at-newest", atNewest: true },
                    { tag: "in-history", atNewest: false }]
        }

        function test_portraitReopensSelectedChat(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryCompare(loader, "status", Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const layout = view.sectionLayout
            layout.criteria = [true, true]
            tryCompare(layout, "isPortrait", true)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)

            const contentModule = view.chatContentModule
            const chatId = view.activeItemId
            let transcript
            tryVerify(() => {
                transcript = findChild(view.centerPanel, "chatLogView")
                return transcript && !transcript.busy && transcript.rowCount > 0
            })
            if (!data.atNewest)
                transcript.positionViewAtEnd()
            tryCompare(transcript, "atBottom", data.atNewest)

            contentModule.messagesModule.keepUnread = true
            contentModule.chatDetails.hasUnreadMessages = true
            verify(layout.tryGoBack())
            tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
            tryCompare(layout, "panelSwitchOngoing", false)
            compare(contentModule.chatDetails.hasUnreadMessages, true)

            const list = findChild(view.leftPanel.item, "statusChatListAndCategoriesChatList")
            verify(!!list)
            list.chatItemClicked(chatId)

            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
            tryCompare(layout, "panelSwitchOngoing", false)
            compare(view.activeItemId, chatId)
            compare(contentModule.messagesModule.keepUnread, false)
            if (!data.atNewest) {
                // Let the read check queued by the panel reveal run before scrolling.
                let checked = false
                Qt.callLater(() => checked = true)
                tryVerify(() => checked)
                compare(transcript.atBottom, false)
                compare(contentModule.chatDetails.hasUnreadMessages, true)
                transcript.positionViewAtBeginning()
            }
            tryCompare(contentModule.chatDetails, "hasUnreadMessages", false)
        }

        function test_portraitFollowsNewMessagesAfterLeavingThread_data() {
            return [
                { tag: "send-during-batch", batchDuringSend: true, readHistory: false },
                { tag: "receive-during-batch", batchDuringSend: false, readHistory: false },
                { tag: "receive-while-reading-history", batchDuringSend: false, readHistory: true }
            ]
        }

        function test_portraitFollowsNewMessagesAfterLeavingThread(data) {
            const window = root.Window.window
            const originalWidth = window.width
            const originalViewWidth = root.width
            window.width = 420
            root.width = 420
            try {
                const {view, layout, messages, threadId} = loadPortraitChat(false)
                const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
                const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
                const input = findChild(column, "statusChatInput")
                let transcript
                tryVerify(() => {
                    transcript = findChild(view.centerPanel, "chatLogView")
                    return transcript && !transcript.busy && transcript.rowCount > 0 && transcript.atBottom
                })

                messagesView.openThread(threadId, "Thread", threadId)
                tryCompare(view.rootStore, "openThreadId", threadId)
                tryCompare(layout, "currentIndex", StatusSectionLayout.RightPanel)
                tryCompare(layout, "panelSwitchOngoing", false)

                let toolbar = view.threadToolbarHeader
                while (toolbar && toolbar.objectName !== "statusToolBar")
                    toolbar = toolbar.parent
                const backButton = findChild(toolbar, "toolBarBackButton")
                verify(!!backButton)
                backButton.click()
                tryCompare(view.rootStore, "openThreadId", "")
                tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
                tryCompare(layout, "panelSwitchOngoing", false)

                function insertMessage(id, own) {
                    const row = Object.assign({}, messages.get(0))
                    delete row.linkPreviewModel
                    delete row.paymentRequestModel
                    delete row.reactions
                    delete row.transactionParameters
                    messages.insert(0, Object.assign(row, {
                        id, amISender: own, unparsedText: id, timestamp: Date.now(), hasThread: false
                    }))
                }

                function newestMessageIsVisible(id) {
                    const delegate = delegateFor(transcript, id)
                    return !transcript.busy && transcript.atBottom
                            && delegate && inViewport(delegate, transcript)
                            && delegate.mapToItem(input, 0, delegate.height).y <= 0
                }

                if (data.batchDuringSend) {
                    transcript.positionViewAtEnd()
                    verify(!transcript.atBottom)
                    transcript.beginBatch()
                }
                insertMessage("sent-after-thread", true)
                view.chatContentModule.messagesModule.messageSuccessfullySent()
                if (data.batchDuringSend)
                    transcript.endBatch()
                tryVerify(() => newestMessageIsVisible("sent-after-thread"), 5000,
                          "the outgoing message is visible above the composer")

                if (data.readHistory) {
                    transcript.positionViewAtEnd()
                    verify(!transcript.atBottom)
                }
                const historyPosition = transcript.contentY
                if (!data.batchDuringSend)
                    transcript.beginBatch()
                insertMessage("received-after-thread", false)
                if (!data.batchDuringSend)
                    transcript.endBatch()
                if (data.readHistory) {
                    tryCompare(transcript, "busy", false)
                    verify(!transcript.atBottom)
                    fuzzyCompare(transcript.contentY, historyPosition, 1)
                } else {
                    tryVerify(() => newestMessageIsVisible("received-after-thread"), 5000,
                              "the peer's message is visible above the composer without scrolling")
                }
            } finally {
                window.width = originalWidth
                root.width = originalViewWidth
            }
        }

        function test_closeThreadTeardown_data() {
            return [{ tag: "from-message", fromInfo: false }, { tag: "from-info", fromInfo: true }]
        }

        function test_closeThreadTeardown(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.sectionLayout.criteria = [false, true]
            view.threadsFeatureEnabled = true
            const state = findChild(view, "chatViewInternal")
            const parentId = view.activeItemId
            let threadId = ""
            for (let i = 0; i < harness.mock.chatsModel.count; ++i) {
                const row = harness.mock.chatsModel.get(i)
                if (row.type === Constants.chatType.communityChat && row.itemId !== parentId) {
                    threadId = row.itemId
                    break
                }
            }
            verify(!!threadId)
            // Render a populated mock conversation inside the side panel.
            harness.mock.setActiveChat(threadId)
            harness.mock.setActiveChat(parentId)
            const backButton = findChild(view.sectionLayout, "toolBarBackButton")
            verify(!!backButton)
            for (let i = 0; i < 8; ++i) {
                view.showUsersListRequested(data.fromInfo)
                state.threadOpenedFromInfo = data.fromInfo
                view.rootStore.openThreadPanel(threadId, "Thread", parentId)
                tryCompare(view.rightPanel, "status", Loader.Ready)
                verify(!backButton.visible)
                tryVerify(() => !!harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView"))
                const column = harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView")
                compare(column.threadId, threadId)
                verify(waitForPolish(view.rightPanel.item))
                const columnPosition = column.mapToItem(view.rightPanel.item, 0, 0)
                compare(columnPosition.x, 0)
                compare(column.width, view.rightPanel.item.width)
                let activatedParent = false
                column.threadIdChanged.connect(() => {
                    if (!column.threadId)
                        activatedParent = true
                })
                const close = findChild(view.rightPanel.item, "closeThreadPanelButton")
                verify(!!close)
                verify(waitForPolish(view.rightPanel))
                let startedIntermediateInfo = false
                const trackLoad = () => {
                    if (!view.rootStore.openThreadId && view.rightPanel.active)
                        startedIntermediateInfo = true
                }
                view.rightPanel.statusChanged.connect(trackLoad)
                mouseClick(close)
                view.rightPanel.statusChanged.disconnect(trackLoad)
                if (!data.fromInfo)
                    verify(!startedIntermediateInfo, "Closing must not start an intermediate Info load")
                compare(state.openThreadId, "")
                compare(view.showUsersList, data.fromInfo)
                verify(!activatedParent, "A closing thread must not switch to the parent chat")
                if (data.fromInfo)
                    tryCompare(view.rightPanel, "status", Loader.Ready)
                else
                    tryCompare(view.rightPanel, "status", Loader.Null)
            }
        }

        function test_switchThreadFromInfoToMainChatRecreatesTheSideView() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.sectionLayout.criteria = [false, true]
            view.threadsFeatureEnabled = true
            const parentId = view.activeItemId
            const threads = []
            for (let i = 0; i < harness.mock.chatsModel.count; ++i) {
                const row = harness.mock.chatsModel.get(i)
                if (row.type === Constants.chatType.communityChat && row.itemId !== parentId)
                    threads.push(row.itemId)
            }
            verify(threads.length >= 2)
            for (const id of threads)
                harness.mock.setActiveChat(id)
            harness.mock.setActiveChat(parentId)
            const mainColumn = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            verify(!!mainColumn)
            for (let i = 0; i < 8; ++i) {
                view.showUsersListRequested(true)
                tryCompare(view.rightPanel, "status", Loader.Ready)
                const info = view.rightPanel.item
                const summaries = view.chatContentModule.messagesModule.threadsModel
                summaries.clear()
                summaries.append({ key: threads[0], title: "First" })
                info.openThreadRequested(threads[0])
                tryCompare(view.rightPanel, "status", Loader.Ready)
                tryVerify(() => !!harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView"))
                const firstColumn = harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView")
                compare(firstColumn.threadId, threads[0])
                let retargeted = false
                firstColumn.threadIdChanged.connect(() => { retargeted = true })
                const contents = findChild(view.rightPanel.item, "threadContentsInstantiator")
                verify(contents.asynchronous)
                mainColumn.openThreadRequested(threads[1], "Second", threads[1])
                compare(contents.object, null)
                tryVerify(() => {
                    const column = harness.findChildByTypePrefix(view.rightPanel.item, "ChatColumnView")
                    return !!column && column.threadId === threads[1]
                })
                verify(!retargeted, "A thread view must keep its original conversation until destroyed")
                const close = findChild(view.rightPanel.item, "closeThreadPanelButton")
                verify(waitForPolish(view.rightPanel))
                mouseClick(close)
                compare(view.rootStore.openThreadId, "")
                compare(view.showUsersList, false)
                tryCompare(view.rightPanel, "status", Loader.Null)
            }
        }

        function test_mainViewThreadHidesInfo_data() {
            return [
                {tag: "desktop open", portrait: false, infoOpen: true},
                {tag: "desktop closed", portrait: false, infoOpen: false},
                {tag: "portrait open", portrait: true, infoOpen: true},
                {tag: "portrait closed", portrait: true, infoOpen: false}
            ]
        }

        function test_mainViewThreadHidesInfo(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryCompare(loader, "status", Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const layout = view.sectionLayout
            layout.criteria = [data.portrait, true]
            tryCompare(layout, "isPortrait", data.portrait)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)

            view.showUsersListRequested(false)
            tryCompare(loader.accountSettingsStore, "showUsersList", false)

            const chatId = view.activeItemId
            const model = harness.mock.chatsModel
            let threadId
            for (let i = 0; i < model.count; ++i) {
                const row = model.get(i)
                if (row.type === Constants.chatType.communityChat && row.itemId !== chatId) {
                    threadId = row.itemId
                    break
                }
            }
            verify(!!threadId)
            harness.mock.setActiveChat(threadId)
            view.chatContentModule.messagesModule.threadId = threadId
            harness.mock.setActiveChat(chatId)

            const header = harness.findChildByTypePrefix(view.headerContent, "ChatHeaderContentView")
            const infoButton = findChild(header, "membersButton")
            tryCompare(infoButton, "visible", true)
            if (data.infoOpen) {
                header.showPinsRequested()
                tryCompare(loader.accountSettingsStore, "showUsersList", true)
                tryCompare(view.rightPanel, "status", Loader.Ready)
                compare(view.rightPanel.item.currentTab, ChatInfoPanel.Pins)
                if (data.portrait)
                    tryCompare(layout, "currentIndex", StatusSectionLayout.RightPanel)
            }

            harness.mock.setActiveChat(threadId)
            tryCompare(view.rightPanel, "status", Loader.Null)
            if (data.portrait)
                tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
            tryCompare(infoButton, "visible", false)
            verify(view.rightPanelDecisionReady)

            compare(view.showUsersList, data.infoOpen)
            harness.mock.setActiveChat(chatId)
            tryCompare(view.rightPanel, "status", data.infoOpen ? Loader.Ready : Loader.Null)
            compare(view.showUsersList, data.infoOpen)
            if (data.infoOpen) {
                compare(view.rightPanel.item.currentTab, ChatInfoPanel.Pins)
                if (data.portrait)
                    tryCompare(layout, "currentIndex", StatusSectionLayout.RightPanel)
                else
                    tryCompare(infoButton, "visible", true)
            } else {
                tryCompare(infoButton, "visible", true)
            }
        }

        function test_infoTabsAndPinSearch() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!view)
            view.threadsFeatureEnabled = true
            view.showUsersListRequested(true)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            const panel = view.rightPanel.item
            verify(!!panel)
            compare(panel.currentTab, ChatInfoPanel.Members)
            compare(panel.threadsModel, null)
            const button = findChild(view, "membersButton")
            verify(!!button)
            compare(button.icon.name, "info")
            verify(button.highlighted)

            // Tab interaction and the header shortcut share one selection owner.
            verify(waitForPolish(findChild(panel, "chatInfoTabs").contentItem))
            mouseClick(findChild(panel, "chatInfoThreadsTab"))
            compare(panel.currentTab, ChatInfoPanel.Threads)
            verify(!!panel.threadsModel)
            const messages = view.chatContentModule.messagesModule
            panel.threadMuteRequested("thread", "another-chat", Constants.MutingVariations.For24hr)
            compare(messages.requestedMuteThreadId, "")
            panel.threadMuteRequested("thread", messages.getChatId(), Constants.MutingVariations.For24hr)
            compare(messages.requestedMuteThreadId, "thread")
            compare(messages.requestedMuteInterval, Constants.MutingVariations.For24hr)

            const header = harness.findChildByTypePrefix(view.headerContent, "ChatHeaderContentView")
            verify(!!header)
            header.showPinsRequested()
            compare(panel.currentTab, ChatInfoPanel.Pins)
            compare(panel.threadsModel, null)
            compare(findChild(panel, "chatInfoTabs").currentIndex, ChatInfoPanel.Pins)
            const pins = view.chatContentModule.pinnedMessagesModel
            const list = findChild(panel, "chatInfoPinsList")
            const statusText = findChild(panel, "chatInfoPinsState")
            verify(!!list)
            verify(!!statusText)
            tryCompare(statusText, "visible", true)
            compare(statusText.text, qsTr("Pinned messages will appear here."))
            pins.append({ id: "older", unparsedText: "Design tokens",
                          messageText: "Design tokens", timestamp: 10 })
            pins.append({ id: "newer", unparsedText: "Roadmap",
                          messageText: "Roadmap", timestamp: 20 })
            const url = "https://example.org/Status"
            pins.append({ id: "link", unparsedText: url,
                          messageText: url, timestamp: 15 })
            tryCompare(list, "count", 3)
            tryCompare(statusText, "visible", false)
            compare(SQUtils.ModelUtils.get(list.model, 0, "id"), "newer")
            compare(SQUtils.ModelUtils.get(list.model, 1, "id"), "link")
            mouseClick(findChild(panel, "membersSearchButton"))
            const search = findChild(panel, "chatInfoSearchBox")
            search.text = "EXAMPLE.ORG/status"
            tryCompare(list, "count", 1)
            compare(SQUtils.ModelUtils.get(list.model, 0, "id"), "link")
            search.text = "tokens"
            tryCompare(list, "count", 1)
            compare(SQUtils.ModelUtils.get(list.model, 0, "id"), "older")
            pins.setProperty(0, "unparsedText", "Updated content")
            tryCompare(list, "count", 0)
            tryCompare(statusText, "visible", true)
            compare(statusText.text, qsTr("No pinned messages found"))
            search.text = ""
            tryCompare(list, "count", 3)

            jumpSpy.target = messages
            tryVerify(() => !!list.itemAtIndex(0))
            const mouseArea = findChild(list.itemAtIndex(0), "pinnedMessagesPopup_delegateMouseArea")
            verify(!!mouseArea)
            mouseClick(mouseArea)
            tryCompare(jumpSpy, "count", 1)
            compare(jumpSpy.signalArguments[0][0], "newer")
            compare(panel.currentTab, ChatInfoPanel.Pins)
            verify(view.showUsersList)

            view.rootStore.openThreadPanel("thread-info", "Thread", view.activeItemId)
            const state = findChild(view, "chatViewInternal")
            state.threadOpenedFromInfo = true
            verify(view.tryGoBack())
            compare(state.openThreadId, "")
            verify(view.showUsersList)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            compare(view.rightPanel.item.currentTab, ChatInfoPanel.Pins)
            const infoButton = findChild(view, "membersButton")
            verify(infoButton.highlighted)
            mouseClick(infoButton)
            tryCompare(view, "showUsersList", false)
            tryCompare(view.rightPanel, "status", Loader.Null)
        }

        function test_infoHeaderSharesPortraitToolbar() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            view.sectionLayout.criteria = [true, true]
            tryCompare(view.sectionLayout, "isPortrait", true)
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(view, "showUsersList", false)
            view.showUsersListRequested(true)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
            verify(waitForPolish(view.sectionLayout))
            const panel = view.rightPanel.item
            const header = panel.headerContent
            tryVerify(() => panel.Window.window !== null)
            tryVerify(() => Math.abs(panel.mapToItem(view.sectionLayout, 0, 0).x) < 1)
            tryCompare(view.sectionLayout, "geometryTransitionOngoing", false)
            verify(waitForPolish(panel))
            compare(view.rightPanelHeaderContent, header)
            tryCompare(header, "visible", true)
            verify(waitForPolish(header))
            let toolbar = header.parent
            while (toolbar && toolbar.objectName !== "statusToolBar")
                toolbar = toolbar.parent
            verify(!!toolbar)
            const back = findChild(toolbar, "toolBarBackButton")
            verify(back.visible)
            const headerCenter = header.mapToItem(toolbar, 0, header.height / 2)
            const backCenter = back.mapToItem(toolbar, 0, back.height / 2)
            verify(Math.abs(headerCenter.y - backCenter.y) < 1)
            verify(headerCenter.x >= backCenter.x + back.width)

            const title = findChild(header, "membersPanelTitle")
            compare(title.text, "Members")
            mouseClick(findChild(panel, "chatInfoThreadsTab"))
            compare(title.text, "Threads")
            mouseClick(findChild(panel, "chatInfoPinsTab"))
            compare(title.text, "Pins")
            const pins = view.chatContentModule.pinnedMessagesModel
            pins.append({ id: "pinned", unparsedText: "Pinned",
                          messageText: "Pinned", timestamp: 10 })
            const pinsList = findChild(panel, "chatInfoPinsList")
            tryVerify(() => !!pinsList.itemAtIndex(0))
            jumpSpy.target = view.chatContentModule.messagesModule
            mouseClick(findChild(pinsList.itemAtIndex(0), "pinnedMessagesPopup_delegateMouseArea"))
            tryCompare(jumpSpy, "count", 1)
            compare(jumpSpy.signalArguments[0][0], "pinned")
            compare(view.sectionLayout.currentIndex, StatusSectionLayout.CentralPanel)
            verify(view.showUsersList)
            compare(panel.currentTab, ChatInfoPanel.Pins)

            view.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
            mouseClick(findChild(header, "membersSearchButton"))
            const search = findChild(panel, "chatInfoSearchBox")
            tryCompare(search, "visible", true)
            search.text = "tokens"

            view.sectionLayout.criteria = [false, true]
            tryCompare(view.sectionLayout, "isPortrait", false)
            compare(view.rightPanelHeaderContent, null)
            tryVerify(() => header.parent !== toolbar && header.visible)
            tryVerify(() => header.mapToItem(panel, 0, 0).x === Theme.padding
                      && header.mapToItem(panel, 0, 0).y === Theme.padding
                      && header.width === panel.width - 2 * Theme.padding)
            compare(panel.headerContent, header)
            verify(search.visible)
            compare(search.text, "tokens")
        }

        function test_threadsTabRestoredAfterLeavingCentralThread() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!view)
            view.threadsFeatureEnabled = true
            view.showUsersListRequested(true)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            const panel = view.rightPanel.item
            const tab = findChild(panel, "chatInfoThreadsTab")
            const messages = view.chatContentModule.messagesModule
            verify(tab.visible)
            tab.click()
            compare(panel.currentTab, ChatInfoPanel.Threads)
            tryCompare(messages, "loadThreadsRequests", 1)

            messages.threadId = "central-thread"
            view.activeItemName = "Release planning"
            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            verify(!!column)
            const input = findChild(column, "statusChatInput")
            verify(!!input)
            tryCompare(input, "isThread", true)
            compare(input.threadName, "Release planning")
            view.activeItemName = "Renamed thread"
            compare(input.threadName, "Renamed thread")
            tryCompare(view.rightPanel, "status", Loader.Null)
            compare(messages.loadThreadsRequests, 1)

            messages.threadId = ""
            tryCompare(view.rightPanel, "status", Loader.Ready)
            compare(view.rightPanel.item.currentTab, ChatInfoPanel.Threads)
            tryCompare(messages, "loadThreadsRequests", 2)
        }

        function test_backCancelsThreadDraftWaitingForTheRightPanel() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryCompare(loader, "status", Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            view.showUsersList = false
            const layout = view.sectionLayout
            layout.criteria = [true, true]
            tryCompare(layout, "isPortrait", true)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)

            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            const parent = SQUtils.ModelUtils.get(view.chatContentModule.messagesModule.model, 0)
            layout.rightPanel = null
            messagesView.openThread("", "", parent.id)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)

            verify(view.tryGoBack())
            tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
            layout.rightPanel = view.rightPanel
            tryCompare(view.rightPanel, "status", Loader.Null)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
        }

        function test_newThreadDraft_data() {
            return [{tag: "desktop", portrait: false}, {tag: "portrait", portrait: true}]
        }

        function test_newThreadDraft(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            view.showUsersList = false
            const layout = view.sectionLayout
            layout.criteria = [data.portrait, true]
            tryCompare(layout, "isPortrait", data.portrait)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(view.rightPanel, "status", Loader.Null)
            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            verify(!!column)
            const parentInput = findChild(column, "statusChatInput")
            tryCompare(parentInput, "enabled", true)
            const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            const messagesModule = view.chatContentModule.messagesModule
            const messages = messagesModule.model
            const parent = SQUtils.ModelUtils.get(messages, 0)
            verify(!!parent)
            verify(parent.senderId !== view.myPublicKey)
            let parentView
            tryVerify(() => {
                parentView = harness.findAllByTypePrefix(messagesView, "MessageView", [])
                                    .find(item => item.messageId === parent.id && item.status === Loader.Ready)
                return !!parentView
            })
            parentInput.setText("Parent draft")
            tryCompare(view.chatContentModule.inputAreaModule.preservedProperties, "text", "Parent draft")
            parentView.openMessageContextMenu(null, Qt.point(30, 60), "", {
                openExpanded: !data.portrait,
                deferCloseOnPressOutside: data.portrait
            })
            const menu = findChild(parentView, "MessageContextMenuView")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            let draftReadyOnNavigation = false
            const recordDraftReadiness = () => {
                if (layout.currentIndex === StatusSectionLayout.RightPanel)
                    draftReadyOnNavigation = view.rightPanel.status === Loader.Ready
            }
            if (data.portrait) {
                layout.currentIndexChanged.connect(recordDraftReadiness)
                // Simulate the section chrome still waiting to attach the loaded panel.
                layout.rightPanel = null
                const quickActions = findChild(menu, "messageContextMenu_singleRowActions")
                verify(!!quickActions)
                const replyButton = findChild(quickActions, "messageContextMenu_openThread")
                verify(replyButton?.visible && replyButton.enabled)
                replyButton.clicked(null)
            } else {
                const actions = Array.from({length: menu.count}, (_, index) => menu.actionAt(index))
                const replyAction = actions.find(action => action?.objectName === "messageContextMenu_openThread")
                verify(replyAction?.enabled)
                replyAction.trigger()
                menu.close()
            }
            const state = findChild(view, "chatViewInternal")
            compare(state.openThreadId, "")
            tryCompare(state, "newThreadParentMessageId", parent.id)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            const panel = view.rightPanel.item.newThreadPanel
            verify(!!panel)
            if (data.portrait) {
                compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
                verify(!panel.chatInput.textInput.activeFocus)
                layout.rightPanel = view.rightPanel
                tryCompare(layout, "currentIndex", StatusSectionLayout.RightPanel)
                layout.currentIndexChanged.disconnect(recordDraftReadiness)
                verify(draftReadyOnNavigation)
            }
            const preview = findChild(panel, "newThreadParentMessage")
            compare(preview.messageId, parent.id)
            verify(!!view.messageHeaderServices)
            compare(preview.textAppearance, view.textAppearance)
            compare(preview.previewAppearance, view.previewAppearance)
            compare(preview.messageHeaderServices, view.messageHeaderServices)
            compare(preview.unparsedText, parent.unparsedText)
            compare(preview.senderColorId, parent.senderColorId ?? 0)
            const updatedText = "<b>Updated initiating message</b> & value"
            messages.setProperty(0, "unparsedText", updatedText)
            tryCompare(preview, "unparsedText", updatedText)
            const threadNameInput = findChild(panel.chatInput, "threadNameInput")
            tryCompare(threadNameInput, "status", Loader.Ready)
            compare(threadNameInput.item.placeholderText, updatedText.slice(0, 50))
            verify(panel.chatInput.startNewThread)
            tryCompare(panel.chatInput.textInput, "activeFocus", true)
            const header = data.portrait ? view.threadToolbarHeader : view.rightPanel.item
            const search = findChild(header, data.portrait ? "searchThreadToolbarButton" : "searchThreadButton")
            verify(!!search)
            verify(!search.visible)
            panel.chatInput.setText("Thread draft")
            messagesView.openThread("", "", parent.id)
            compare(view.rightPanel.item.newThreadPanel, panel)
            compare(panel.chatInput.getTextWithPublicKeys(), "Thread draft")
            compare(parentInput.getTextWithPublicKeys(), "Parent draft")
            panel.chatInput.tryFinalizeMessage()
            tryCompare(view.rootStore, "openThreadId", parent.id)
            compare(messagesModule.threadCreationRequests, [parent.id])
            const section = view.rootStore.chatCommunitySectionModule
            section.prepareChatContentModuleForChatId(parent.id)
            const sent = section.getChatContentModule().inputAreaModule.sentMessages
            compare(sent.length, 1)
            compare(sent[0].text, "Thread draft")
            const close = findChild(view.rightPanel.item, "closeThreadPanelButton")
            close.clicked(null)
            tryCompare(state, "newThreadParentMessageId", "")
            compare(parentInput.getTextWithPublicKeys(), "Parent draft")
        }

        function test_lateReplyDoesNotReopenClosedOrSwitchedPanel_data() {
            return [{tag: "closed", switchChat: false}, {tag: "switched", switchChat: true},
                    {tag: "section-unloaded", unloadSection: true}]
        }

        function test_lateReplyDoesNotReopenClosedOrSwitchedPanel(data) {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            view.sectionLayout.criteria = [false, false]
            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            const messagesModule = view.chatContentModule.messagesModule
            const parent = SQUtils.ModelUtils.get(messagesModule.model, 0)
            messagesView.openThread("", "", parent.id)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            const panel = view.rightPanel.item.newThreadPanel
            verify(panel.canPost)
            messagesModule.deferThreadCreation = true
            panel.chatInput.setText("Reply survives closing")
            panel.chatInput.tryFinalizeMessage()
            verify(panel.pending)
            const replyStore = view.threadReplyStore
            const section = view.rootStore.chatCommunitySectionModule
            const originChatId = view.activeItemId
            const state = replyStore.getState(section, originChatId, parent.id)
            verify(!!state.requestId)
            tryCompare(messagesModule, "threadCreationRequests", [parent.id])
            if (data.unloadSection) {
                unloadSection()
                messagesModule.completeThreadCreation(parent.id)
                section.prepareChatContentModuleForChatId(parent.id)
                const sent = section.getChatContentModule().inputAreaModule.sentMessages
                compare(sent.length, 1)
                compare(sent[0].text, "Reply survives closing")
                compare(replyStore.getState(section, originChatId, parent.id).requestId, undefined)
                compare(section.openThreadId, "")
                return
            }
            if (data.switchChat) {
                const chats = harness.mock.chatsModel
                for (let i = 0; i < chats.count; ++i) {
                    const row = chats.get(i)
                    if (row.type === Constants.chatType.communityChat && row.itemId !== view.activeItemId) {
                        harness.mock.setActiveChat(row.itemId)
                        break
                    }
                }
            } else {
                findChild(view.rightPanel.item, "closeThreadPanelButton").clicked(null)
            }
            const selectedChat = view.activeItemId
            tryCompare(findChild(view, "chatViewInternal"), "newThreadParentMessageId", "")
            tryVerify(() => !view.rightPanel.item?.newThreadPanel)
            messagesModule.completeThreadCreation(parent.id)
            section.prepareChatContentModuleForChatId(parent.id)
            const sent = section.getChatContentModule().inputAreaModule.sentMessages
            compare(sent.length, 1)
            compare(sent[0].text, "Reply survives closing")
            compare(view.activeItemId, selectedChat)
            compare(view.rootStore.openThreadId, "")
            verify(!view.rightPanel.item?.newThreadPanel)
        }


        function test_failedHandoffReopensDraftAndReusesThread() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.threadsFeatureEnabled = true
            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            const messages = view.chatContentModule.messagesModule
            const parent = SQUtils.ModelUtils.get(messages.model, 0)
            messages.deferThreadCreation = true
            messagesView.openThread("", "", parent.id)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            let panel = view.rightPanel.item.newThreadPanel
            panel.chatInput.setText("Keep this reply")
            panel.chatInput.tryFinalizeMessage()
            tryCompare(messages, "threadCreationRequests", [parent.id])
            const input = messages.prepareThreadCreation(parent.id).inputAreaModule
            input.acceptMessages = false
            messages.completeThreadCreation(parent.id)
            verify(!panel.pending)
            findChild(view.rightPanel.item, "closeThreadPanelButton").clicked(null)
            tryCompare(view.rightPanel, "status", Loader.Null)
            // The parent now has a thread. Its unfinished first reply still
            // takes precedence over opening an empty conversation.
            messagesView.openThread(parent.id, "Thread", parent.id)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            panel = view.rightPanel.item.newThreadPanel
            verify(!!panel)
            compare(panel.chatInput.getTextWithPublicKeys(), "Keep this reply")
            input.acceptMessages = true
            panel.chatInput.tryFinalizeMessage()
            tryCompare(view.rootStore, "openThreadId", parent.id)
            compare(messages.threadCreationRequests, [parent.id])
            compare(input.sentMessages.length, 2)
        }

        function openDraft(view, index = 0) {
            view.threadsFeatureEnabled = true
            const messages = view.chatContentModule.messagesModule
            const parentId = SQUtils.ModelUtils.get(messages.model, index, "id")
            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            harness.findChildByTypePrefix(column, "ChatMessagesView").openThread("", "", parentId)
            tryCompare(view.rightPanel, "status", Loader.Ready)
            return parentId
        }

        function test_parentPreviewTracksMediaAndDeletionRoles() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            openDraft(view)
            const messages = view.chatContentModule.messagesModule.model
            const preview = findChild(view.rightPanel.item.newThreadPanel, "newThreadParentMessage")
            const payments = createTemporaryObject(previewPayloadModelComponent, this)
            const links = createTemporaryObject(previewPayloadModelComponent, this)
            messages.setProperty(0, "paymentRequestModel", payments)
            messages.setProperty(0, "linkPreviewModel", links)
            tryCompare(preview, "paymentRequestModel", messages.get(0).paymentRequestModel)
            compare(preview.linkPreviewModel, messages.get(0).linkPreviewModel)
            const roles = {
                messageAttachments: "attachment.pdf", albumMessageImages: "first.png second.png",
                albumImagesCount: 2, links: "https://example.org", isEdited: true,
                deletedBy: "moderator", deletedByContactDisplayName: "Moderator",
                deletedByContactIcon: "avatar", deletedByContactColorId: 3
            }
            for (const role in roles)
                messages.setProperty(0, role, roles[role])
            tryCompare(preview, "albumMessageImages", roles.albumMessageImages)
            compare(preview.albumCount, 2)
            compare(preview.messageAttachments, roles.messageAttachments)
            compare(preview.links, roles.links)
            compare(preview.isEdited, true)
            messages.setProperty(0, "unparsedText", "")
            messages.setProperty(0, "deleted", true)
            tryCompare(preview, "deleted", true)
            compare(preview.deletedBy, roles.deletedBy)
            compare(preview.deletedByContactDisplayName, roles.deletedByContactDisplayName)
            compare(preview.deletedByContactIcon, roles.deletedByContactIcon)
            compare(preview.deletedByContactColorId, roles.deletedByContactColorId)
        }

        function test_creationFailureRetriesAndIgnoresStaleCompletion() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            const parentId = openDraft(view)
            const messages = view.chatContentModule.messagesModule
            messages.deferThreadCreation = true
            const panel = view.rightPanel.item.newThreadPanel
            panel.chatInput.setText("Retry this reply")
            panel.chatInput.tryFinalizeMessage()
            tryCompare(messages, "threadCreationRequests", [parentId])
            const state = findChild(view, "chatViewInternal")
            const oldRequestId = state.threadDraft.requestId
            messages.threadCreationFailed()
            verify(!panel.pending)
            verify(!!panel.error)
            compare(panel.chatInput.getTextWithPublicKeys(), "Retry this reply")
            panel.chatInput.tryFinalizeMessage()
            verify(panel.pending)
            view.threadReplyStore.finished(oldRequestId, view.activeItemId, parentId, parentId, "Stale", "")
            verify(panel.pending)
            compare(view.rootStore.openThreadId, "")
            tryCompare(messages, "threadCreationRequests", [parentId, parentId])
            messages.completeThreadCreation(parentId)
            tryCompare(view.rootStore, "openThreadId", parentId)
        }

        function test_draftHeaderShowsThreadName() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            openDraft(view)
            const panel = view.rightPanel.item.newThreadPanel
            const title = findChild(findChild(view.rightPanel.item, "threadPanelHeader"), "threadHeaderTitle")
            verify(!!panel.threadName)
            compare(title.text, panel.threadName)
            findChild(panel.chatInput, "threadNameInput").item.text = "Draft title"
            compare(title.text, "Draft title")
        }

        function test_stickerStartsThread() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            const parentId = openDraft(view)
            const chatId = view.activeItemId
            const messages = view.chatContentModule.messagesModule
            const panel = view.rightPanel.item.newThreadPanel
            findChild(panel.chatInput, "threadNameInput").item.text = "Sticker thread"
            view.rootStore.sentStickers = []
            panel.chatInput.stickerSelected("hash", "7", "https://sticker")
            tryCompare(view.rootStore, "openThreadId", parentId)
            compare(messages.threadCreationRequests, [parentId])
            const sent = view.rootStore.sentStickers
            compare(sent.length, 1)
            compare(sent[0].chatId, chatId)
            compare(sent[0].hash, "hash")
            compare(sent[0].pack, "7")
            compare(sent[0].url, "https://sticker")
            compare(sent[0].threadId, parentId)
            compare(sent[0].replyTo, "")
            const section = view.rootStore.chatCommunitySectionModule
            section.prepareChatContentModuleForChatId(parentId)
            compare(section.getChatContentModule().inputAreaModule.sentMessages.length, 0)
        }

        function test_imagesAndPaymentRequestsStartThread() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            const parentId = openDraft(view)
            const panel = view.rightPanel.item.newThreadPanel
            view.rootStore.rejectedImages = ["file:///rejected.png"]
            panel.chatInput.setText("With attachments")
            panel.chatInput.fileUrlsAndSources = ["file:///a.png", "file:///rejected.png"]
            findChild(panel, "newThreadPaymentRequests").append(
                {receiver: "0xabc", amount: "100", tokenKey: "usdc", symbol: "USDC", logoUri: ""})
            panel.chatInput.tryFinalizeMessage()
            tryCompare(view.rootStore, "openThreadId", parentId)
            const section = view.rootStore.chatCommunitySectionModule
            section.prepareChatContentModuleForChatId(parentId)
            const sent = section.getChatContentModule().inputAreaModule.sentMessages
            compare(sent.length, 1)
            compare(sent[0].text, "With attachments")
            compare(sent[0].imagePaths, ["file:///a.png"])
            compare(sent[0].paymentRequests,
                    [{receiver: "0xabc", amount: "100", tokenKey: "usdc", symbol: "USDC", logoUri: ""}])
            view.rootStore.rejectedImages = []
        }

        // Image preparation is tracked per draft: closing a preparing draft or finishing another
        // one's preparation must not make it sendable again (it would be created twice).
        function test_draftPreparingImagesStaysPendingPerDraft() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            const store = view.rootStore
            const messages = view.chatContentModule.messagesModule
            store.deferImagePreparation = true
            store.pendingImagePreparations = []
            try {
                const parentA = openDraft(view, 0)
                let panel = view.rightPanel.item.newThreadPanel
                panel.chatInput.setText("Draft A")
                panel.chatInput.fileUrlsAndSources = ["file:///a.png"]
                panel.chatInput.tryFinalizeMessage()
                compare(store.pendingImagePreparations.length, 1)
                verify(panel.pending)

                // Reopening the closed draft A keeps it pending, so it can't be sent twice
                findChild(view.rightPanel.item, "closeThreadPanelButton").clicked(null)
                tryCompare(view.rightPanel, "status", Loader.Null)
                openDraft(view, 0)
                panel = view.rightPanel.item.newThreadPanel
                verify(panel.pending)
                panel.chatInput.stickerSelected("hash", "7", "https://sticker")
                compare(store.pendingImagePreparations.length, 1)

                // Draft B stays pending when A's preparation finishes first
                findChild(view.rightPanel.item, "closeThreadPanelButton").clicked(null)
                tryCompare(view.rightPanel, "status", Loader.Null)
                const parentB = openDraft(view, 1)
                verify(parentB !== parentA)
                panel = view.rightPanel.item.newThreadPanel
                panel.chatInput.setText("Draft B")
                panel.chatInput.fileUrlsAndSources = ["file:///b.png"]
                panel.chatInput.tryFinalizeMessage()
                compare(store.pendingImagePreparations.length, 2)
                messages.deferThreadCreation = true
                store.completeImagePreparation(0)
                tryCompare(messages, "threadCreationRequests", [parentA])
                verify(panel.pending)
                panel.chatInput.tryFinalizeMessage()
                compare(store.pendingImagePreparations.length, 1)

                // Creations run one at a time: B's starts once A's completes
                store.completeImagePreparation(0)
                messages.completeThreadCreation(parentA)
                tryCompare(messages, "threadCreationRequests", [parentA, parentB])
            } finally {
                store.deferImagePreparation = false
                store.pendingImagePreparations = []
                messages.deferThreadCreation = false
            }
        }

        function test_reopenPendingDraftRestoresItsInput() {
            harness.loader.active = true
            tryVerify(() => harness.loader.item.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(harness.loader.item, "ChatView")
            const parentId = openDraft(view)
            const messages = view.chatContentModule.messagesModule
            messages.deferThreadCreation = true
            let panel = view.rightPanel.item.newThreadPanel
            panel.chatInput.setText("Reply in progress")
            findChild(panel.chatInput, "threadNameInput").item.text = "Retained title"
            panel.chatInput.tryFinalizeMessage()
            tryCompare(messages, "threadCreationRequests", [parentId])
            findChild(view.rightPanel.item, "closeThreadPanelButton").clicked(null)
            tryCompare(view.rightPanel, "status", Loader.Null)
            openDraft(view)
            panel = view.rightPanel.item.newThreadPanel
            verify(panel.pending)
            compare(panel.chatInput.getTextWithPublicKeys(), "Reply in progress")
            compare(findChild(panel.chatInput, "threadNameInput").item.text, "Retained title")
            panel.chatInput.tryFinalizeMessage()
            compare(messages.threadCreationRequests, [parentId])
            messages.completeThreadCreation(parentId)
            tryCompare(view.rootStore, "openThreadId", parentId)
        }

        function test_openThreadForwardsAPaymentRequest() {
            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const messagesView = openCommunityThreadMessagesView(view)
            const spy = createTemporaryObject(paymentSpyComponent, this)
            spy.target = view
            spy.clear()
            messagesView.tokenPaymentRequested("0xabc", "usdc", "100")
            compare(spy.count, 1)
            compare(spy.signalArguments[0][0], "0xabc")
            compare(spy.signalArguments[0][1], "usdc")
            compare(spy.signalArguments[0][2], "100")
        }

        function test_creationAndDelayedSwipeCleanup() {
            harness.loader.active = true
            const loader = harness.loader.item
            verify(!!loader)
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!view)
            const state = findChild(view, "chatViewInternal")
            verify(!!state)
            // Isolate navigation state from asynchronous thread module loading.
            view.rightPanel.active = false
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)

            const parentChatId = view.activeItemId
            const column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            verify(!!column)
            // the section shares one messages view now, and that is what asks
            const messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            verify(!!messagesView)
            view.threadsFeatureEnabled = true
            messagesView.openThread("", "", "thread-a")
            compare(state.openThreadId, "")
            compare(state.newThreadParentMessageId, "thread-a")
            compare(view.activeItemId, parentChatId)

            for (let i = 0; i < 2; ++i) {
                view.sectionLayout.swiped(StatusSectionLayout.RightPanel, StatusSectionLayout.CentralPanel)
                const cleanupTimerId = Backpressure._nextId
                verify(!!Backpressure._timers[cleanupTimerId])
                state.openThreadPanel("thread-b", "Second thread")
                // Check after the queued cleanup has run, including reopening the same thread.
                tryVerify(() => !Backpressure._timers[cleanupTimerId])
                compare(state.openThreadId, "thread-b")
            }

            view.sectionLayout.swiped(StatusSectionLayout.RightPanel, StatusSectionLayout.CentralPanel)
            tryCompare(state, "openThreadId", "", 1000)
            view.rightPanel.active = Qt.binding(() => view.showRightPanel)
            view.showUsersListRequested(true)
        }

        // How much of the screen's width an item takes: "full", "part" or "none" (hidden or outside it)
        function screenShare(item, screen) {
            if (!item.visible || item.width <= 0)
                return "none"
            const x = item.mapToItem(screen, 0, 0).x
            if (x + item.width <= 0.5 || x >= screen.width - 0.5)
                return "none"
            return x <= 0.5 && x + item.width >= screen.width - 0.5 ? "full" : "part"
        }

        // True when the item is shown and lies wholly inside the screen
        function wholeOnScreen(item, screen) {
            if (!item.visible || item.width <= 0 || item.height <= 0)
                return false
            const p = item.mapToItem(screen, 0, 0)
            return p.x >= -0.5 && p.y >= -0.5 && p.x + item.width <= screen.width + 0.5 && p.y + item.height <= screen.height + 0.5
        }
    }
}
