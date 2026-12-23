import QtQuick
import QtTest

import StatusQ
import StatusQ.Components
import StatusQ.Core.Theme

import utils

import AppLayouts.Chat.views
import AppLayouts.Chat.stores as ChatStores

/*
 The per-chat shell and the section's shared messages view, wired the way
 ChatColumnView wires them: the view is reparented into the active chat's
 slot and bound to its message store. The shell covers loading until the
 view shows its own full-height skeleton and stages incoming rows.
*/
Item {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance { theme: root.Theme }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance { theme: root.Theme }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    width: 800
    height: 600

    ChatStores.RootStore { id: rootStoreMock }

    ListModel { id: messagesModel }

    QtObject {
        id: contentModuleMock

        property int markAllMessagesReadCalls: 0
        function markAllMessagesRead() { markAllMessagesReadCalls++ }

        readonly property var chatDetails: QtObject {
            readonly property string id: "chat-1"
            readonly property int type: Constants.chatType.oneToOne
            readonly property bool active: true
            readonly property bool highlight: false
            property bool hasUnreadMessages: false
            readonly property bool canPost: true
            readonly property bool canView: true
            readonly property bool canPostReactions: true
            readonly property string emoji: ""
        }

        readonly property var messagesModule: QtObject {
            readonly property var model: messagesModel
            property bool loading: false
            property bool keepUnread: false

            signal messageSuccessfullySent()
            signal sendingMessageFailed(string error)
            signal reactionActionFailed()
            signal scrollToMessage(string messageId)
            signal moreMessagesLoaded()
            signal chatThreadsLoadingFailed()
            signal threadCreationFailed()

            function getChatId() { return "chat-1" }
            function loadMoreMessages() { moreMessagesLoaded() }
            function updateKeepUnread(flag) {}
        }

        function getMyChatId() { return "chat-1" }
        function amIChatAdmin() { return false }
    }

    // A shell, and the shared view - placed into the shell's slot only when
    // `placed` says so, the way ChatColumnView places it for the active chat.
    Component {
        id: harnessComp

        Item {
            id: harness

            property bool placed: true
            property bool revisiting: false
            property bool placeInSecondChat: false
            property bool useSecondChatStore: false
            readonly property ChatContentView activeShell: placeInSecondChat ? secondShell : shell

            readonly property alias shell: shell
            readonly property alias secondShell: secondShell
            readonly property alias messagesView: messagesView

            width: 800
            height: 600

            ChatContentView {
                id: shell

                anchors.fill: parent

                rootStore: rootStoreMock
                chatContentModule: contentModuleMock
                messagesView: messagesView
                revisiting: harness.revisiting
                chatId: "chat-1"
                chatType: Constants.chatType.oneToOne
            }

            ChatContentView {
                id: secondShell

                width: parent.width
                height: parent.height
                x: parent.width
                visible: harness.placeInSecondChat

                rootStore: rootStoreMock
                chatContentModule: contentModuleMock
                messagesView: messagesView
                chatId: "chat-2"
                chatType: Constants.chatType.oneToOne
            }

            Item {
                id: holder

                visible: false
            }

            ChatMessagesView {
                id: messagesView
                textAppearance: root.textAppearance
                previewAppearance: root.previewAppearance
                messageHeaderServices: root.messageHeaderServices

                parent: harness.placed && messageStore === harness.activeShell.messageStore
                        ? harness.activeShell.messagesSlot : holder
                anchors.fill: parent

                rootStore: rootStoreMock
                messageStore: harness.useSecondChatStore ? secondShell.messageStore : shell.messageStore
                chatContentModule: contentModuleMock
                chatId: "chat-1"
                isOneToOne: true
                usersModel: ListModel {}
                joined: true
            }
        }
    }

    TestCase {
        name: "ChatContentView"
        when: windowShown

        function cleanup() {
            contentModuleMock.messagesModule.loading = false
            contentModuleMock.markAllMessagesReadCalls = 0
            contentModuleMock.chatDetails.hasUnreadMessages = false
            rootStoreMock.ownPublicKey = ""
            rootStoreMock.oneToOneChatContact = null
            messagesModel.clear()
        }

        function test_selfChatDoesNotShowContactRequestAction() {
            rootStoreMock.ownPublicKey = "chat-1"
            rootStoreMock.oneToOneChatContact = {
                contactRequestState: Constants.ContactRequestState.None
            }

            const harness = createTemporaryObject(harnessComp, root)
            verify(!!harness)
            verify(harness.messagesView.chatLogView.header === null)

            rootStoreMock.ownPublicKey = "another-chat"
            tryVerify(() => harness.messagesView.chatLogView.header !== null)
        }

        function fillMessages(count) {
            const now = Date.now()
            const rows = []

            // newest first, as the backend model keeps them
            for (let i = 0; i < count; ++i) {
                const ts = now - i * 60000
                rows.push({
                    id: "msg-" + i,
                    timestamp: ts,
                    contentType: Constants.messageContentType.messageType,
                    senderId: "0xpeer",
                    senderDisplayName: "Peer",
                    unparsedText: "Message " + i,
                    deleted: false,
                    prevMsgIndex: i + 1,
                    nextMsgIndex: i - 1,
                    prevMsgTimestamp: ts - 60000,
                    nextMsgTimestamp: ts + 60000,
                    prevMsgSenderId: "0xpeer",
                    prevMsgContentType: Constants.messageContentType.messageType,
                    prevMsgDeleted: false,
                    outgoingStatus: "",
                    pinned: false,
                    pinnedBy: "",
                    reactions: "",
                    editMode: false,
                    mentioned: false,
                    senderEnsVerified: false,
                    transactionParameters: "",
                    albumImagesCount: 0,
                    quotedMessageText: "",
                    quotedMessageAuthorName: "",
                    quotedMessageAuthorDisplayName: "",
                    quotedMessageAuthorThumbnailImage: "",
                    quotedMessageAuthorEnsVerified: false,
                    quotedMessageAuthorIsContact: false
                })
            }

            messagesModel.append(rows)
        }

        // chatDetails.active is set by the backend before the view shows the
        // chat, so the view never receives activeChanged on a cold open.
        // Marking the chat read must not depend on that signal.
        function test_unreadChatOpenedColdIsMarkedRead() {
            fillMessages(10)
            contentModuleMock.chatDetails.hasUnreadMessages = true

            const harness = createTemporaryObject(harnessComp, root)
            verify(!!harness)
            verify(contentModuleMock.chatDetails.active, "the chat is active from the start")

            tryVerify(() => contentModuleMock.markAllMessagesReadCalls > 0, 10000,
                      "a cold-opened unread chat must still get marked read")
        }

        function test_revisitedChatShowsSkeleton_data() {
            return [{ tag: "slow-view", loading: false },
                    { tag: "loading-history", loading: true }]
        }

        function test_revisitedChatShowsSkeleton(data) {
            contentModuleMock.messagesModule.loading = data.loading
            const harness = createTemporaryObject(harnessComp, root, { placed: false, revisiting: true })
            verify(!!harness)

            compare(!!findChild(harness.shell, "chatMessagesSkeleton"), data.loading)
            tryVerify(() => !!findChild(harness.shell, "chatMessagesSkeleton"))
        }

        // The skeleton covers the slot until the shared view is placed in it.
        function test_skeletonCoversTheSlotUntilTheViewArrives() {
            fillMessages(10)

            const harness = createTemporaryObject(harnessComp, root, { placed: false })
            verify(!!harness)

            const skeleton = findChild(harness.shell, "chatMessagesSkeleton")
            verify(!!skeleton, "nothing in the slot yet: the skeleton is up")
            verify(skeleton.visible)

            harness.placed = true

            tryVerify(() => !findChild(harness.shell, "chatMessagesSkeleton"), 5000,
                      "the skeleton goes once the view is in the slot")
        }

        function test_rowsStayHiddenWhileTheFetchRuns() {
            contentModuleMock.messagesModule.loading = true

            const harness = createTemporaryObject(harnessComp, root, { placed: false })
            verify(!!harness)
            compareSkeletons(harness.shell, true, false)

            harness.placed = true
            compareSkeletons(harness.shell, false, true)

            // Leave the first fetch pending across several rendered frames.
            for (let frame = 0; frame < 3; ++frame) {
                verify(waitForRendering(harness.messagesView))
                compareSkeletons(harness.shell, false, true)
            }

            fillMessages(10)
            const view = harness.messagesView.chatLogView

            tryVerify(() => view.rowCount === 10, 5000, "the rows are in")
            compareSkeletons(harness.shell, false, true)
            verify(view.busy, "and held while the fetch runs")
            compare(revealedRows(view), 0, "none of them shows")

            contentModuleMock.messagesModule.loading = false

            tryVerify(() => !view.busy && revealedRows(view) === 10, 5000,
                      "revealed together once the fetch is done")
            compareSkeletons(harness.shell, false, false)
        }

        function test_emptyChatReleasesBothSkeletons() {
            contentModuleMock.messagesModule.loading = true
            const harness = createTemporaryObject(harnessComp, root)
            verify(!!harness)
            compareSkeletons(harness.shell, false, true)

            contentModuleMock.messagesModule.loading = false
            const view = harness.messagesView.chatLogView
            tryCompare(view, "busy", false)
            compare(view.rowCount, 0)
            compareSkeletons(harness.shell, false, false)
        }

        function test_switchingChatsWaitsForTheActiveStore() {
            contentModuleMock.messagesModule.loading = true
            const harness = createTemporaryObject(harnessComp, root)
            verify(!!harness)
            compareSkeletons(harness.shell, false, true)

            harness.placeInSecondChat = true
            compareSkeletons(harness.secondShell, true, false)
            verify(!harness.messagesView.visible, "the old store's view is parked")

            harness.useSecondChatStore = true
            compareSkeletons(harness.secondShell, false, true)
            compareSkeletons(harness.shell, true, false)
        }

        function compareSkeletons(shell, outerVisible, fillVisible) {
            const outer = findChild(shell, "chatMessagesSkeleton")
            const fill = findChild(shell, "fillPlaceholder")
            const fillRows = fill ? findChild(fill, "skeletonRows") : null
            compare(outer?.visible ?? false, outerVisible, "shell skeleton visibility")
            compare(fillRows?.visible ?? false, fillVisible, "full-height view skeleton visibility")
        }

        function revealedRows(view) {
            let n = 0
            for (let row = 0; row < view.rowCount; ++row) {
                const shell = view.itemAtRow(row)
                if (shell && shell.visible)
                    ++n
            }
            return n
        }
    }
}
