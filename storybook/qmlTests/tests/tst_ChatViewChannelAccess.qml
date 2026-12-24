import QtQuick
import QtTest

import StatusQ.Layout

import "helpers"
import "../../../ui/app/AppLayouts/stores/Messaging/Community" as CommunityStores

Item {
    id: root

    width: 1000
    height: 700

    CommunityChatSectionHarness {
        id: harness
        anchors.fill: parent
    }

    Component {
        id: otherInputComponent

        TextInput { width: 100; height: 20 }
    }

    Component {
        id: readOnlyTextComponent

        TextEdit { width: 100; height: 20; readOnly: true; text: "read-only" }
    }

    Component {
        id: communityRootStoreComponent

        CommunityStores.CommunityRootStore {
            communityId: harness.mock.communityId

            property QtObject mainModule: QtObject {
                readonly property var sectionsModel: null
                readonly property var activeSection: ({ id: harness.mock.communityId })
                function prepareCommunitySectionModuleForCommunityId(id) {}
                function getCommunitySectionModule() { return harness.mock.sectionModule }
            }

            property QtObject communitiesModule: QtObject {
                readonly property bool requirementsCheckPending: false
                readonly property var spectatedCommunityPermissionModel: null
                signal communityAccessFailed(string communityId, string error)
                signal allSharedAddressesSigned()
                function isMyCommunityRequestPending(communityId) { return false }
            }
        }
    }

    TestCase {
        name: "ChatViewChannelAccess"
        when: windowShown

        function test_listClickFocusesWritableChannelAndRestoresDraft() {
            const mock = harness.mock
            mock.categoriesCount = 1
            mock.channelsPerCategory = 1
            mock.uncategorizedChannelsCount = 2
            mock.messagesPerChannel = 0
            mock.canPostInPrivateChannels = false
            mock.install()

            harness.loader.active = true
            const loader = harness.loader.item
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(loader, "status", Loader.Ready, 60000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            tryCompare(view.leftPanel, "status", Loader.Ready)
            tryCompare(view.centerPanel, "status", Loader.Ready)
            const editor = findChild(view.centerPanel, "messageInputField")
            const first = findChild(view.leftPanel, "channel-0")
            const second = findChild(view.leftPanel, "channel-1")
            const readOnly = findChild(view.leftPanel, "private-channel-0-0")
            verify(!!first && !!second && !!readOnly)
            tryVerify(() => view.activeChatContentVisible && readOnly.width > 0)
            verify(waitForPolish(layout))

            layout.forceActiveFocus()
            verify(!editor.activeFocus)
            mouseClick(second)
            tryCompare(view, "activeItemId", "channel-u-1")
            tryCompare(editor, "activeFocus", true)
            keyClick(Qt.Key_X)
            compare(editor.text, "x")

            mouseClick(readOnly)
            tryCompare(view, "activeItemId", "channel-0-0")
            tryCompare(editor, "enabled", false)
            verify(!editor.activeFocus)

            // Switch twice without waiting for either composer to receive focus.
            mouseClick(first)
            mouseClick(second)
            tryCompare(view, "activeItemId", "channel-u-1")
            tryCompare(editor, "activeFocus", true)
            compare(editor.text, "x")
            keyClick(Qt.Key_End)
            keyClick(Qt.Key_Y)
            compare(editor.text, "xy")

            mouseClick(first)
            tryCompare(view, "activeItemId", "channel-u-0")
            tryCompare(editor, "activeFocus", true)
            compare(editor.text, "")
        }

        function test_listClickWaitsForChannelPermissions_data() {
            return [
                { tag: "writable", outcome: "writable" },
                { tag: "read-only", outcome: "read-only" },
                { tag: "switched-away", outcome: "switched-away" },
                { tag: "typed-elsewhere", outcome: "typed-elsewhere" },
                { tag: "followed-thread-writable", followedThread: true, outcome: "writable" },
                { tag: "followed-thread-read-only", followedThread: true, outcome: "read-only" },
                { tag: "followed-thread-switched-away", followedThread: true, outcome: "switched-away" }
            ]
        }

        function test_listClickWaitsForChannelPermissions(data) {
            const mock = harness.mock
            mock.categoriesCount = 0
            mock.uncategorizedChannelsCount = data.followedThread ? 3 : 2
            mock.messagesPerChannel = 0
            mock.install()
            const channelRow = 1
            const channelId = mock.chatsModel.get(channelRow).itemId
            const targetRow = data.followedThread ? 2 : channelRow
            const targetId = mock.chatsModel.get(targetRow).itemId
            const targetName = mock.chatsModel.get(targetRow).name
            mock.sectionModule.prepareChatContentModuleForChatId(channelId)
            const channel = mock.sectionModule.getChatContentModule()
            channel.info = Object.assign({}, channel.info, { canPost: false })
            mock.sectionModule.prepareChatContentModuleForChatId(targetId)
            const target = mock.sectionModule.getChatContentModule()
            if (data.followedThread) {
                mock.chatsModel.setProperty(targetRow, "isThread", true)
                mock.chatsModel.setProperty(targetRow, "followed", true)
                mock.chatsModel.setProperty(targetRow, "parentChatId", channelId)
                target.messagesModule.threadId = targetId
                target.messagesModule.parentChatId = channelId
                target.info = Object.assign({}, target.info, { canPost: false })
            }
            const communityStore = createTemporaryObject(communityRootStoreComponent, this)
            verify(!!communityStore)
            mock.accessStore.chatPermissionsCheckOngoing = Qt.binding(() => communityStore.communityAccessStore.chatPermissionsCheckOngoing)

            harness.loader.active = true
            const loader = harness.loader.item
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(loader, "status", Loader.Ready, 60000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            const state = findChild(view, "chatViewInternal")
            tryVerify(() => view.activeChatContentVisible && layout.centerPanel === view.centerPanel)
            const editor = findChild(view.centerPanel, "messageInputField")
            let row
            tryVerify(() => {
                row = findChild(view.leftPanel, targetName)
                return row?.visible && row.width > 0 && row.height > 0
            })
            mock.chatsModel.setProperty(channelRow, "permissionsCheckOngoing", true)
            layout.forceActiveFocus()
            mouseClick(row)
            tryCompare(view, "activeItemId", targetId)
            tryCompare(view, "chatPermissionsCheckOngoing", true, 1000)
            tryCompare(editor, "enabled", false)
            layout.Window.window.update()
            verify(waitForRendering(layout))
            compare(state.composerFocusChatId, targetId)
            verify(!editor.activeFocus)

            const readOnlyText = createTemporaryObject(readOnlyTextComponent, root)
            readOnlyText.forceActiveFocus()
            verify(readOnlyText.activeFocus)
            compare(state.composerFocusChatId, targetId)

            const switchedAway = data.outcome === "switched-away"
            if (switchedAway) {
                mock.setActiveChat(mock.firstChannelId())
                tryCompare(state, "composerFocusChatId", "")
            }

            const otherInput = data.outcome === "typed-elsewhere"
                ? createTemporaryObject(otherInputComponent, root) : null
            if (otherInput) {
                otherInput.forceActiveFocus()
                tryCompare(state, "composerFocusChatId", "")
            }

            if (data.outcome === "read-only") {
                mock.chatsModel.setProperty(channelRow, "permissionsCheckOngoing", false)
                tryCompare(state, "composerFocusChatId", "")
                verify(!editor.activeFocus)
            }

            channel.info = Object.assign({}, channel.info, { canPost: true })
            if (data.followedThread)
                target.info = Object.assign({}, target.info, { canPost: true })
            mock.chatsModel.setProperty(channelRow, "permissionsCheckOngoing", false)
            if (switchedAway)
                mock.setActiveChat(targetId)
            tryCompare(editor, "enabled", true)

            if (data.outcome === "writable") {
                tryCompare(editor, "activeFocus", true)
                keyClick(Qt.Key_X)
                compare(editor.text, "x")
            } else {
                layout.Window.window.update()
                verify(waitForRendering(layout))
                verify(!editor.activeFocus)
                if (otherInput)
                    verify(otherInput.activeFocus)
            }
        }

        function test_returningToCommunityFocusesSelectedChannel() {
            const mock = harness.mock
            mock.uncategorizedChannelsCount = 1
            mock.messagesPerChannel = 0
            mock.install()

            harness.loader.active = true
            const loader = harness.loader.item
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(loader, "status", Loader.Ready, 60000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            tryVerify(() => view.activeChatContentVisible && layout.centerPanel === view.centerPanel)
            const editor = findChild(view.centerPanel, "messageInputField")

            harness.visible = false
            root.forceActiveFocus()
            verify(!editor.activeFocus)
            harness.visible = true
            tryCompare(editor, "activeFocus", true)
            keyClick(Qt.Key_X)
            compare(editor.text, "x")
            compare(view.activeItemId, mock.firstChannelId())
        }

        function test_cachedMessagesStayHiddenWhenPermissionBecomesPrivate() {
            const mock = harness.mock
            mock.categoriesCount = 1
            mock.channelsPerCategory = 2
            mock.uncategorizedChannelsCount = 0
            mock.messagesPerChannel = 5
            mock.becomeMemberPermissionsCount = 0
            mock.viewAndPostPermissionsCount = 0
            mock.tokenCriteriaMet = true
            mock.install()
            const channelId = mock.firstPrivateChannelId()
            mock.setActiveChat(channelId)
            harness.loader.active = true
            const loader = harness.loader.item
            tryCompare(loader, "status", Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            view.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(view, "activeItemId", channelId)
            verify(view.amIMember)
            tryVerify(() => findChild(view.centerPanel, "chatMessageViewDelegate")?.visible)
            const header = harness.findChildByTypePrefix(view.headerContent, "ChatHeaderContentView")
            header.showPinsRequested()
            tryCompare(view.rightPanel, "status", Loader.Ready)

            const content = view.chatContentModule
            const messages = content.messagesModule.model
            compare(messages.count, 5)
            // Revoke read access while the rule and cached history are still present.
            content.info = Object.assign({}, content.info, {canView: false, canPost: false})
            mock.permissionsModel.setProperty(0, "tokenCriteriaMet", false)
            tryVerify(() => findChild(view.centerPanel, "channelRequirementsNotMetText")?.visible)
            verify(!findChild(view.centerPanel, "chatMessageViewDelegate"))
            tryCompare(view.rightPanel, "status", Loader.Null)

            // Editing the rule only changes whether the member can see its criteria.
            mock.permissionsModel.setProperty(0, "isPrivate", true)
            tryCompare(view.viewOnlyPermissionsModel, "count", 0)
            compare(view.contentLocked, true)
            tryVerify(() => findChild(view.centerPanel, "channelAccessDeniedText")?.visible)
            const pane = view.centerPanel.item
            const denial = findChild(pane, "channelAccessDeniedText")
            tryVerify(() => {
                const center = denial.mapToItem(pane, denial.width / 2, denial.height / 2)
                return Math.abs(center.x - pane.width / 2) <= 1
                        && Math.abs(center.y - pane.height / 2) <= 1
            })
            verify(!findChild(view.centerPanel, "chatLogView"))
            compare(messages.count, 5)

            mock.setActiveChat(mock.firstChannelId())
            tryVerify(() => findChild(view.centerPanel, "chatMessageViewDelegate")?.visible)
            mock.setActiveChat(channelId)
            tryVerify(() => findChild(view.centerPanel, "channelAccessDeniedText")?.visible)
            verify(!findChild(view.centerPanel, "chatLogView"))

            // Restored read-only access can display the same history.
            mock.permissionsModel.setProperty(0, "tokenCriteriaMet", true)
            content.info = Object.assign({}, content.info, {canView: true})
            tryVerify(() => findChild(view.centerPanel, "chatMessageViewDelegate")?.visible)
            compare(view.canPost, false)
            compare(messages.count, 5)
        }

        function cleanup() {
            harness.loader.active = false
            harness.visible = true
            harness.mock.accessStore.chatPermissionsCheckOngoing = Qt.binding(() => harness.mock.permissionsCheckOngoing)
            harness.mock.uninstall()
            harness.mock.canPostInPrivateChannels = true
        }
    }
}
