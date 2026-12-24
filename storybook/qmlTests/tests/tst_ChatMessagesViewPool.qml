import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Storybook.Testing

import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ

import SortFilterProxyModel

import utils

import shared.views.chat

import AppLayouts.Chat.views
import AppLayouts.Chat.stores as ChatStores

/*
 ChatMessagesView over the app-wide row pool: rows are pooled MessageViews
 pointed at their message by RowBinder, a hidden view hands them all back, a
 chat switch restores where the reader was, and the pool running dry delays
 rows instead of losing them.

 No `pragma ComponentBehavior: Bound` here: the pool builds its delegate with
 no creation context.
*/
Item {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance {
        theme: root.Theme
    }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance {
        theme: root.Theme
    }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    width: 800
    height: 600

    // Past the log's last deferral: ten 16 ms settle or clamp ticks, a frame and a callLater, doubled.
    readonly property int quietMs: 400
    // Longest a single frame may take before the test moves on without it.
    readonly property int frameMs: 100

    ChatStores.RootStore { id: rootStoreMock; name: "Alice" }
    AppStateDriver { id: appState }

    ListModel { id: messagesA }
    ListModel { id: messagesB }

    // A chat whose model the backend resets in place, the way entering or
    // leaving a thread refills the same messages model.
    ListModel { id: mainRows }
    ListModel { id: threadRows }
    ListModel { id: refilledRows }

    SortFilterProxyModel {
        id: resettingModel

        sourceModel: mainRows
    }

    component ModuleMock: QtObject {
        id: moduleMock

        property string mockChatId
        property var mockModel

        // rows a history fetch adds at the model's end, oldest last
        property int historyLeft: 0
        property int fetchCalls: 0

        // a fetch answered only on answer(), the way the backend's is
        property bool answerLater: false
        property bool answerOwed: false

        function answer() {
            answerOwed = false
            messagesModule.deliverPage()
        }

        property int markAllMessagesReadCalls: 0
        property var markedMessages: []
        function markAllMessagesRead() { markAllMessagesReadCalls++ }
        function markMessageRead(id) {
            markedMessages.push(id)
            for (let i = 0; i < mockModel.count; ++i) {
                if (mockModel.get(i).id === id) {
                    mockModel.setProperty(i, "seen", true)
                    chatDetails.notificationCount--
                    return
                }
            }
        }

        readonly property var chatDetails: QtObject {
            readonly property string id: moduleMock.mockChatId
            readonly property int type: Constants.chatType.communityChat
            property bool active: true
            readonly property bool highlight: false
            property bool hasUnreadMessages: false
            readonly property bool canPost: true
            readonly property bool canView: true
            readonly property bool canPostReactions: true
            readonly property string emoji: ""
            property int notificationCount: 0
        }

        readonly property var messagesModule: QtObject {
            readonly property var model: moduleMock.mockModel
            property bool loading: false
            property bool keepUnread: false
            property string threadId: ""

            signal messageSuccessfullySent()
            signal sendingMessageFailed(string error)
            signal reactionActionFailed()
            signal scrollToMessage(int messageIndex)
            signal moreMessagesLoaded()
            signal chatThreadsLoadingFailed()
            signal threadCreationFailed()

            function getChatId() { return moduleMock.mockChatId }

            // the messages the backend was asked to load and scroll to
            property var jumpCalls: []
            function jumpToMessage(messageId) { jumpCalls.push(messageId) }
            function updateKeepUnread(flag) {}

            // the backend's per-chat record of where the reader was
            readonly property var readingPositions: QtObject {
                property var records: ({})
                property string jump

                function takeJump() {
                    const id = jump
                    jump = ""
                    return id
                }
                function getRecord(threadId) { return records[threadId] ?? "" }
                function setRecord(threadId, record) {
                    if (record)
                        records[threadId] = record
                    else
                        delete records[threadId]
                }
            }

            function firstUnseenMentionMessageId() {
                for (let i = model.count - 1; i >= 0; --i) {
                    const message = model.get(i)
                    if (message.mentioned && !message.seen)
                        return message.id
                }
                return ""
            }

            // the messages this chat was asked to stop editing
            property var editModeOffCalls: []
            function setEditModeOff(messageId) { editModeOffCalls.push(messageId) }

            // Like the backend: a page lands at the model's end, then the
            // answer; nothing left answers at once. The chat identifier (the
            // welcome banner) comes last, with the page that reaches the
            // oldest message.
            function loadMoreMessages() {
                moduleMock.fetchCalls++

                if (moduleMock.answerLater)
                    moduleMock.answerOwed = true
                else
                    deliverPage()
            }

            function deliverPage() {
                const model = moduleMock.mockModel
                const count = Math.min(10, moduleMock.historyLeft)
                moduleMock.historyLeft -= count

                const exhausted = moduleMock.historyLeft === 0
                const hasBanner = model.count > 0 && model.get(model.count - 1).contentType
                                === Constants.messageContentType.chatIdentifier

                // the chat reset in place shows a proxy, never paged
                const pageable = typeof model.append === "function"

                if (pageable && (count > 0 || (exhausted && !hasBanner))) {
                    if (hasBanner)
                        model.remove(model.count - 1)

                    const first = model.count
                    for (let i = 0; i < count; ++i)
                        model.append(makeMessage(moduleMock.mockChatId, first + i))

                    if (exhausted)
                        model.append(makeMessage(moduleMock.mockChatId, 9999,
                                                 Constants.messageContentType.chatIdentifier))
                }

                moreMessagesLoaded()
            }
        }

        function getMyChatId() { return mockChatId }
        function amIChatAdmin() { return false }
    }

    ModuleMock { id: moduleA; mockChatId: "a"; mockModel: messagesA }
    ModuleMock { id: moduleB; mockChatId: "b"; mockModel: messagesB }
    ModuleMock { id: moduleT; mockChatId: "t"; mockModel: resettingModel }

    ChatStores.MessageStore { id: storeA; messageModule: moduleA.messagesModule }
    ChatStores.MessageStore { id: storeB; messageModule: moduleB.messagesModule }
    ChatStores.MessageStore { id: storeT; messageModule: moduleT.messagesModule }

    // Row i of a chat, newest first as the backend keeps them. Varied text, so
    // rows differ in height.
    function makeMessage(chat, i, contentType) {
        const ts = 1760000000000 - i * 60000
        const words = []

        for (let w = 0; w < 3 + (i * 7) % 30; ++w)
            words.push("word" + w)

        return {
            id: chat + "-" + i,
            timestamp: ts,
            contentType: contentType ?? Constants.messageContentType.messageType,
            senderId: "0xpeer" + (i % 3),
            senderDisplayName: "Peer " + (i % 3),
            unparsedText: words.join(" "),
            deleted: false,
            prevMsgIndex: i + 1,
            nextMsgIndex: i - 1,
            prevMsgTimestamp: ts - 60000,
            nextMsgTimestamp: ts + 60000,
            prevMsgSenderId: "0xpeer" + ((i + 1) % 3),
            prevMsgContentType: Constants.messageContentType.messageType,
            prevMsgDeleted: false,
            outgoingStatus: "",
            pinned: false,
            pinnedBy: "",
            reactions: "",
            editMode: false,
            mentioned: false,
            seen: true,
            senderEnsVerified: false,
            transactionParameters: "",
            albumImagesCount: 0,
            quotedMessageText: "",
            quotedMessageAuthorName: "",
            quotedMessageAuthorDisplayName: "",
            quotedMessageAuthorThumbnailImage: "",
            quotedMessageAuthorEnsVerified: false,
            quotedMessageAuthorIsContact: false
        }
    }

    function fill(model, chat, count) {
        model.clear()
        const rows = []
        for (let i = 0; i < count; ++i)
            rows.push(makeMessage(chat, i))
        model.append(rows)
    }

    Component {
        id: poolComp

        DelegatePool {
            DelegatePoolKind {
                objectName: "messageKind"
                kind: "message"
                target: 0

                delegate: Component {
                    MessageView {}
                }
            }
        }
    }

    Component {
        id: signalSpyComp

        SignalSpy {}
    }

    Component {
        id: otherWindowComp

        Window {
            width: 200
            height: 160
        }
    }

    Component {
        id: viewComp

        ChatMessagesView {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            width: root.width
            height: root.height

            rootStore: rootStoreMock
            messageStore: storeA
            chatContentModule: moduleA
            chatId: "a"
            usersModel: ListModel {}
            joined: true
        }
    }

    Component {
        id: viewLoaderComp

        Loader {
            sourceComponent: viewComp
        }
    }

    TestCase {
        name: "ChatMessagesViewPool"
        when: windowShown

        property var pool: null

        function init() {
            appState.setActive(true)
            fill(messagesA, "a", 200)
            fill(messagesB, "b", 200)
            moduleA.historyLeft = 0
            moduleA.fetchCalls = 0
            moduleA.answerLater = false
            moduleA.answerOwed = false
            moduleA.messagesModule.loading = false
            moduleB.messagesModule.loading = false
            moduleA.chatDetails.hasUnreadMessages = false
            moduleB.chatDetails.hasUnreadMessages = false
            moduleA.chatDetails.notificationCount = 0
            moduleB.chatDetails.notificationCount = 0
            moduleA.markedMessages = []
            moduleB.markedMessages = []
            moduleA.chatDetails.active = true
            moduleA.messagesModule.threadId = ""
            moduleA.messagesModule.keepUnread = false
            moduleA.messagesModule.editModeOffCalls = []
            moduleB.messagesModule.editModeOffCalls = []
            moduleA.messagesModule.readingPositions.records = {}
            moduleB.messagesModule.readingPositions.records = {}
            moduleT.messagesModule.readingPositions.records = {}
            moduleA.messagesModule.readingPositions.jump = ""
            moduleA.messagesModule.jumpCalls = []
        }

        function cleanup() {
            appState.setActive(true)
        }

        function readyCount() {
            return pool.readyCount("message")
        }

        // A pool built up front, the way the app's is built from login on -
        // past any target the view raises it to, so nothing is still being
        // built while a test counts what is ready.
        function prewarmedPool() {
            pool = createTemporaryObject(poolComp, root)
            pool.setTarget("message", 100)
            pool.boost("message", 100)
            tryVerify(() => readyCount() >= 100, 60000, "the pool is built")
            return pool
        }

        function openView(props) {
            const view = createTemporaryObject(viewComp, root,
                                               Object.assign({ rowPool: pool }, props || {}))
            verify(!!view)
            settle(view)
            return view
        }

        function settle(view) {
            tryVerify(() => view.chatLogView.rowCount > 0 && !view.chatLogView.busy, 20000,
                      "the window revealed")
        }

        function rowItems(view) {
            const out = []
            for (let row = 0; row < view.chatLogView.rowCount; ++row) {
                const shell = view.chatLogView.itemAtRow(row)
                if (shell && shell.content)
                    out.push({ shell: shell, content: shell.content })
            }
            return out
        }

        function messageIdAtViewportTop(view) {
            const lv = view.chatLogView
            let best = -1
            let bestOffset = Number.MAX_VALUE

            for (let row = 0; row < lv.rowCount; ++row) {
                const offset = lv.viewportOffsetToRow(row)
                if (!isNaN(offset) && offset >= 0 && offset < bestOffset) {
                    bestOffset = offset
                    best = row
                }
            }

            return best < 0 ? null : { key: lv.keyAtRow(best), offset: bestOffset }
        }

        // Once history has run out, the model keeps changing - new messages,
        // the new-messages marker moved, the chat identifier re-inserted -
        // none of which means older history exists again. The band must stay
        // gone, rather than come back above the chat's very first message.
        function test_aNewMessageDoesNotBringTheHistoryBandBack() {
            prewarmedPool()
            fill(messagesA, "a", 8)
            moduleA.historyLeft = 0

            const view = openView()
            const lv = view.chatLogView

            tryVerify(() => !lv.moreAvailableTop && !lv.busy, 5000, "history ran out")
            const fetches = moduleA.fetchCalls

            messagesA.insert(0, makeMessage("a", -1))
            tryVerify(() => lv.rowForKey("a--1") >= 0 && !lv.busy, 5000, "the new message is shown")

            verify(!lv.moreAvailableTop, "and the band did not come back")
            compare(moduleA.fetchCalls, fetches, "nor was history asked for again")
        }

        // A mailserver history fetch finishing may have put older messages in
        // the database, but only asking tells. The view must ask without
        // raising the band: up front of an answer it would show above the
        // chat's first message - and stay there while the top edge is held.
        function test_aFinishedHistorySyncAsksWithoutRaisingTheBand() {
            prewarmedPool()
            fill(messagesA, "a", 8)
            moduleA.historyLeft = 0

            const view = openView()
            const lv = view.chatLogView

            tryVerify(() => !lv.moreAvailableTop && !lv.busy, 5000, "history ran out")
            const fetches = moduleA.fetchCalls

            // a sync with nothing older behind it
            rootStoreMock.loadingHistoryMessagesInProgress = true
            rootStoreMock.loadingHistoryMessagesInProgress = false

            compare(moduleA.fetchCalls, fetches + 1, "the backend was asked")
            verify(!lv.moreAvailableTop, "and, with nothing more, the band never showed")

            // a sync that did bring older messages
            moduleA.historyLeft = 10
            rootStoreMock.loadingHistoryMessagesInProgress = true
            rootStoreMock.loadingHistoryMessagesInProgress = false

            compare(messagesA.count, 19, "the older page arrived, under the banner")
            tryVerify(() => !lv.busy && lv.rowForKey("a-17") >= 0, 5000,
                      "and is shown, under what was the oldest message")
            verify(!lv.moreAvailableTop, "with no band above the chat's first message")
        }

        // ---- rows from the pool ----------------------------------------------

        function test_threadCardResolvesMentionFromLatestReply() {
            const key = "0x04" + "a".repeat(128)
            messagesA.set(0, {
                hasThread: true,
                threadTitle: "Thread",
                threadLastMessageText: "Hello @" + key + "!"
            })

            prewarmedPool()
            const view = openView({ threadsFeatureEnabled: true, myPublicKey: key })
            let preview
            tryVerify(() => {
                const row = rowItems(view).find(r => r.content.messageId === "a-0")
                preview = row && findChild(row.content, "threadCardMessagePreview")
                return !!preview
            })
            compare(preview.text, "Hello @Alice!")
        }

        function test_rowsComeFromThePool() {
            prewarmedPool()
            const ready = readyCount()

            const view = openView()
            const rows = rowItems(view)

            verify(rows.length > 0)
            compare(readyCount(), ready - rows.length, "every row took a pooled item")

            for (const r of rows) {
                compare(r.content.parent, r.shell, "the item is on screen, in its row")
                compare(r.content.objectName, "chatMessageViewDelegate")
                compare(r.content.textAppearance, root.textAppearance)
                compare(r.content.previewAppearance, root.previewAppearance)
            }

            // the item shows the message of its row
            const first = rows[0]
            compare(first.content.messageId, view.chatLogView.keyAtRow(0))

            // and each row is as tall as its message, so none overlap
            for (const r of rows) {
                verify(r.content.height > 50, "a message row is not the placeholder height")
                compare(r.content.height, r.content.item.implicitHeight)
            }
        }

        function test_aHiddenViewHandsEveryRowBack() {
            prewarmedPool()
            const ready = readyCount()

            const view = openView()
            verify(readyCount() < ready)

            view.visible = false
            tryCompare(view.chatLogView, "rowCount", 0, 5000)
            compare(readyCount(), ready, "every item is back in the pool")

            view.visible = true
            settle(view)
            verify(readyCount() < ready, "shown again, it takes them again")
        }

        function test_rareKindsAreBuiltOnDemand() {
            prewarmedPool()
            messagesA.set(0, { contentType: Constants.messageContentType.chatIdentifier })
            const ready = readyCount()

            const view = openView()
            const rows = rowItems(view)

            compare(readyCount(), ready - (rows.length - 1),
                    "the identifier row took no pooled item")
        }

        function chatTextItems(item, out) {
            out = out || []
            for (const child of item.children) {
                if (typeof child.selectAll === "function" && child.segments !== undefined)
                    out.push(child)
                chatTextItems(child, out)
            }
            return out
        }

        // A row parked and reused for identical text (setSegments returns
        // early then) comes back without the old selection.
        function test_reusedRowWithIdenticalTextKeepsNoSelection() {
            for (let i = 0; i < messagesA.count; ++i)
                messagesA.setProperty(i, "unparsedText", "ok")
            prewarmedPool()
            const view = openView()
            const original = rowItems(view).map(row => row.content)
            for (const content of original)
                for (const text of chatTextItems(content))
                    text.selectAll()
            verify(original.some(content => chatTextItems(content).some(t => t.selectedText === "ok")))

            view.visible = false
            tryCompare(view.chatLogView, "rowCount", 0, 5000)
            view.visible = true
            settle(view)

            const rows = rowItems(view)
            verify(rows.some(row => original.indexOf(row.content) >= 0), "a pooled row was reused")
            for (const row of rows)
                for (const text of chatTextItems(row.content))
                    compare(text.selectedText, "")
        }

        function test_reusedRowsReceiveTheCurrentAppearances() {
            prewarmedPool()
            const view = openView()
            const original = rowItems(view).map(row => row.content)
            view.visible = false
            tryCompare(view.chatLogView, "rowCount", 0, 5000)
            // The app-owned instances remain valid after the view releases its rows.
            for (const item of original) {
                compare(item.textAppearance, root.textAppearance)
                compare(item.previewAppearance, root.previewAppearance)
            }
            view.textAppearance = root.previewAppearance
            view.previewAppearance = root.textAppearance
            view.visible = true
            settle(view)
            const rows = rowItems(view)
            verify(rows.some(row => original.indexOf(row.content) >= 0), "a pooled row was reused")
            for (const row of rows) {
                compare(row.content.textAppearance, root.previewAppearance)
                compare(row.content.previewAppearance, root.textAppearance)
            }
        }

        // Each row's header shows that row's message, with the shared services,
        // including rows reused for another chat.
        function test_reusedRowsHeadersShowTheirOwnMessage() {
            prewarmedPool()
            const view = openView()
            function verifyHeaders() {
                let headers = 0
                for (const row of rowItems(view)) {
                    const header = findChild(row.content, "StatusMessage_header")
                    if (!header)
                        continue
                    ++headers
                    header.applyPendingChanges()
                    compare(header.services, root.messageHeaderServices)
                    compare(header.displayName, row.content.senderDisplayName)
                    compare(header.headerData.timestamp, row.content.messageTimestamp)
                }
                verify(headers > 0, "some rows show a header")
            }
            verifyHeaders()
            const original = rowItems(view).map(row => row.content)
            view.messageStore = storeB
            view.chatContentModule = moduleB
            settle(view)
            verify(rowItems(view).some(row => original.indexOf(row.content) >= 0), "a pooled row was reused")
            verifyHeaders()
        }

        // Fewer items ready than the window wants: the rows wait for the pool
        // to build more, and are all shown once it has.
        function test_aDryPoolDelaysRowsRatherThanLosingThem() {
            pool = createTemporaryObject(poolComp, root)
            verify(readyCount() === 0, "nothing built yet")

            const view = openView()

            for (const r of rowItems(view))
                compare(r.content.parent, r.shell)

            compare(rowItems(view).length, view.chatLogView.rowCount, "every row has its item")
        }

        // ---- position ---------------------------------------------------------

        function test_aChatSwitchRestoresTheReadingPosition() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView

            // read somewhere above the newest message
            lv.contentY = Math.max(0, lv.contentHeight - lv.height * 2.5)
            waitForRendering(lv, root.frameMs)
            const before = messageIdAtViewportTop(view)
            verify(!!before)

            view.messageStore = storeB
            view.chatContentModule = moduleB
            settle(view)
            verify(lv.keyAtRow(0).startsWith("b-"), "chat b is shown")

            view.messageStore = storeA
            view.chatContentModule = moduleA
            settle(view)

            tryVerify(() => {
                const after = messageIdAtViewportTop(view)
                return !!after && after.key === before.key
                        && Math.abs(after.offset - before.offset) < 1
            }, 5000, "back where the reader was in chat a")
        }

        function windowKeys(view) {
            const lv = view.chatLogView
            return { first: lv.keyAtRow(0), last: lv.keyAtRow(lv.rowCount - 1) }
        }

        function recordOf(module) {
            const json = module.messagesModule.readingPositions.getRecord("")
            return json ? JSON.parse(json) : null
        }

        // The section's UI is dropped and built again: the backend keeps the
        // record, and the new view rebuilds the same window around it.
        function test_theReadingPositionOutlivesTheView() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView

            lv.contentY = Math.max(0, lv.contentHeight - lv.height * 2.5)
            waitForRendering(lv)
            const before = messageIdAtViewportTop(view)
            const windowBefore = windowKeys(view)
            verify(!!before)

            view.visible = false
            view.destroy()

            tryVerify(() => !!recordOf(moduleA), 1000, "recorded in the backend")
            const record = recordOf(moduleA)
            compare(record.key, before.key)
            compare(record.firstKey, windowBefore.first)
            compare(record.lastKey, windowBefore.last)

            const rebuilt = openView()
            const rlv = rebuilt.chatLogView

            tryVerify(() => {
                const after = messageIdAtViewportTop(rebuilt)
                return !rlv.busy && !!after && after.key === before.key
                        && Math.abs(after.offset - before.offset) < 1
            }, 5000, "back where the reader was")
            compare(windowKeys(rebuilt).first, windowBefore.first, "the same window")
        }

        function test_leavingTheForegroundRecordsThePosition() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView

            lv.contentY = Math.max(0, lv.contentHeight - lv.height * 2.5)
            waitForRendering(lv)
            const before = messageIdAtViewportTop(view)
            verify(!recordOf(moduleA))

            appState.setSuspended()

            const record = recordOf(moduleA)
            verify(!!record)
            compare(record.key, before.key)
        }

        // focus lost on desktop: no drop can follow, nothing to record
        function test_anInactiveAppRecordsNothing() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView

            lv.contentY = Math.max(0, lv.contentHeight - lv.height * 2.5)
            waitForRendering(lv)

            appState.setActive(false)

            verify(!recordOf(moduleA))
        }

        function test_aRecordWhoseWindowEdgeIsGoneCentresOnItsMessage() {
            prewarmedPool()
            moduleA.messagesModule.readingPositions.setRecord("", JSON.stringify(
                { key: "a-100", offset: 0, firstKey: "a-gone", lastKey: "a-150" }))

            const view = openView()
            const lv = view.chatLogView

            tryVerify(() => {
                const after = messageIdAtViewportTop(view)
                return !lv.busy && !!after && after.key === "a-100"
            }, 5000, "at the recorded message")
            const row = lv.rowForKey("a-100")
            verify(row > lv.rowCount / 4 && row < lv.rowCount * 3 / 4, "centred in the window")
        }

        // recorded in a taller view: the window from the recorded first row
        // no longer reaches the message
        function test_aRecordedWindowThatMissesItsMessageCentresOnIt() {
            prewarmedPool()
            moduleA.messagesModule.readingPositions.setRecord("", JSON.stringify(
                { key: "a-130", offset: 0, firstKey: "a-50", lastKey: "a-149" }))

            const view = openView({ height: 300 })
            const lv = view.chatLogView

            tryVerify(() => {
                const after = messageIdAtViewportTop(view)
                return !lv.busy && !!after && after.key === "a-130"
            }, 5000, "at the recorded message")
        }

        // A jump asked for while the view did not exist (a dropped section
        // built again for a search result, a notification...) beats the record.
        function test_aPendingJumpBeatsTheRecordedPosition() {
            prewarmedPool()
            moduleA.messagesModule.readingPositions.setRecord("", JSON.stringify({ atBottom: true }))
            moduleA.messagesModule.readingPositions.jump = "a-120"

            const view = openView()
            const lv = view.chatLogView

            tryVerify(() => {
                if (lv.busy)
                    return false
                const row = lv.rowForKey("a-120")
                const offset = row >= 0 ? lv.viewportOffsetToRow(row) : NaN
                return !isNaN(offset) && Math.abs(offset) < lv.height
            }, 5000, "the jump target is on screen")
            compare(moduleA.messagesModule.readingPositions.jump, "", "the jump is taken")
        }

        // the store still loads the target's page: the jump lands with it
        function test_aJumpToAMessageStillLoadingLandsWhenItArrives() {
            prewarmedPool()
            const module = moduleA.messagesModule
            module.loading = true
            module.readingPositions.jump = "a-200"

            const view = createTemporaryObject(viewComp, root, { rowPool: pool })
            verify(!!view)
            const lv = view.chatLogView
            compare(module.readingPositions.jump, "", "the jump is taken")

            messagesA.append(makeMessage("a", 200))
            module.loading = false

            tryVerify(() => {
                if (lv.busy)
                    return false
                const row = lv.rowForKey("a-200")
                const offset = row >= 0 ? lv.viewportOffsetToRow(row) : NaN
                return !isNaN(offset) && Math.abs(offset) < lv.height
            }, 5000, "the jump target is on screen")
            compare(module.jumpCalls.length, 0)
        }

        // a live jump while the deferred one waits for its page: the latest wins
        function test_aLiveJumpBeatsADeferredOne() {
            prewarmedPool()
            const module = moduleA.messagesModule
            module.loading = true
            module.readingPositions.jump = "a-200"

            const view = createTemporaryObject(viewComp, root, { rowPool: pool })
            verify(!!view)
            const lv = view.chatLogView

            module.scrollToMessage(150)
            messagesA.append(makeMessage("a", 200))
            module.loading = false

            tryVerify(() => {
                if (lv.busy)
                    return false
                const row = lv.rowForKey("a-150")
                const offset = row >= 0 ? lv.viewportOffsetToRow(row) : NaN
                return !isNaN(offset) && Math.abs(offset) < lv.height
            }, 5000, "the live jump target is on screen")
            const row = lv.rowForKey("a-200")
            verify(row < 0 || Math.abs(lv.viewportOffsetToRow(row)) >= lv.height,
                   "the deferred jump did not win")
        }

        // the target left the model before the view was built: the backend
        // is asked to bring it back
        function test_aJumpToAMessageNoLongerLoadedAsksTheBackend() {
            prewarmedPool()
            const module = moduleA.messagesModule
            module.readingPositions.jump = "a-gone"

            openView()

            compare(module.jumpCalls, ["a-gone"])
        }

        // the section loaded but not on screen: the jump waits for the view
        // to be shown
        function test_aJumpToAHiddenViewLandsWhenShown() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView
            view.visible = false
            tryVerify(() => lv.rowCount === 0)

            moduleA.messagesModule.readingPositions.jump = "a-120"
            moduleA.messagesModule.scrollToMessage(120)
            view.visible = true

            tryVerify(() => {
                if (lv.busy)
                    return false
                const row = lv.rowForKey("a-120")
                const offset = row >= 0 ? lv.viewportOffsetToRow(row) : NaN
                return !isNaN(offset) && Math.abs(offset) < lv.height
            }, 5000, "the jump target is on screen")
        }

        // handled by a live view, the jump is not taken again on the next open
        function test_aJumpHandledByTheViewIsNotRepeated() {
            prewarmedPool()
            const view = openView()
            moduleA.messagesModule.readingPositions.jump = "a-120"

            moduleA.messagesModule.scrollToMessage(120)

            compare(moduleA.messagesModule.readingPositions.jump, "")
        }

        function test_aRecordWhoseMessageIsGoneOpensAtTheNewest() {
            prewarmedPool()
            moduleA.messagesModule.readingPositions.setRecord("", JSON.stringify(
                { key: "a-gone", offset: 0, firstKey: "a-90", lastKey: "a-150" }))

            const view = openView()
            const lv = view.chatLogView

            compare(lv.keyAtRow(0), "a-0", "the newest message")
            verify(lv.atBottom)
            verify(!recordOf(moduleA), "the stale record is forgotten")
        }

        // The model resets in place: the window must not keep bounds that lie
        // past the end of what is there now, and coming back finds the reader
        // where they were.
        function test_aResetInPlaceReopensTheWindow() {
            prewarmedPool()
            fill(mainRows, "t", 200)
            fill(threadRows, "th", 5)
            resettingModel.sourceModel = mainRows
            moduleT.messagesModule.threadId = ""

            const view = openView({ messageStore: storeT, chatContentModule: moduleT, chatId: "t" })
            const lv = view.chatLogView

            moduleT.messagesModule.scrollToMessage(150)
            tryVerify(() => !lv.busy && lv.rowForKey("t-150") >= 0, 10000, "deep in history")
            waitForRendering(lv, root.frameMs)
            const before = messageIdAtViewportTop(view)
            verify(!!before)

            // into a thread: five rows, far fewer than the window's start
            moduleT.messagesModule.threadId = "thread-1"
            resettingModel.sourceModel = threadRows

            tryVerify(() => lv.rowCount === 5 && !lv.busy, 10000, "the thread's rows show")
            verify(lv.rowForKey("th-0") >= 0)

            // and back out
            moduleT.messagesModule.threadId = ""
            resettingModel.sourceModel = mainRows

            tryVerify(() => {
                if (lv.busy)
                    return false
                const after = messageIdAtViewportTop(view)
                return !!after && after.key === before.key
                        && Math.abs(after.offset - before.offset) < 1
            }, 10000, "back where the reader was in the chat")
        }

        // Leaving a thread the way the backend does it: the store loads, the
        // model resets empty, the chat's messages arrive, the store is done.
        // The record cannot be found at the reset - it must wait for the rows.
        function test_aResetThatRefillsWhileLoadingStillRestores() {
            prewarmedPool()
            fill(mainRows, "t", 200)
            fill(threadRows, "th", 5)

            // Empty, but with its roles known - like the backend's model. A
            // ListModel that never held a row has none, and its first rows
            // would reset the renaming proxy above it, which the backend's
            // model never does.
            fill(refilledRows, "t", 1)
            refilledRows.clear()

            resettingModel.sourceModel = mainRows
            moduleT.messagesModule.threadId = ""

            const view = openView({ messageStore: storeT, chatContentModule: moduleT, chatId: "t" })
            const lv = view.chatLogView

            moduleT.messagesModule.scrollToMessage(150)
            tryVerify(() => !lv.busy && lv.rowForKey("t-150") >= 0, 10000, "deep in history")
            waitForRendering(lv, root.frameMs)
            const before = messageIdAtViewportTop(view)
            verify(!!before)

            moduleT.messagesModule.threadId = "thread-1"
            resettingModel.sourceModel = threadRows
            tryVerify(() => lv.rowCount === 5 && !lv.busy, 10000, "in the thread")

            // out: loading, an empty model, then the rows, then done
            moduleT.messagesModule.loading = true
            moduleT.messagesModule.threadId = ""
            resettingModel.sourceModel = refilledRows
            waitForRendering(lv, root.frameMs)       // the re-placement after the reset has run
            fill(refilledRows, "t", 200)
            moduleT.messagesModule.loading = false

            tryVerify(() => {
                if (lv.busy)
                    return false
                const after = messageIdAtViewportTop(view)
                return !!after && after.key === before.key
                        && Math.abs(after.offset - before.offset) < 1
            }, 10000, "back where the reader was in the chat")
        }

        function test_aJumpLandsOnItsTarget() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView

            moduleA.messagesModule.scrollToMessage(150)

            tryVerify(() => {
                if (lv.busy)
                    return false
                const row = lv.rowForKey("a-150")
                if (row < 0)
                    return false
                const offset = lv.viewportOffsetToRow(row)
                const shell = lv.itemAtRow(row)
                return shell?.content && !isNaN(offset)
                        && Math.abs(offset - (shell.content.navigationCenter() - lv.height / 2)) < 1
            }, 10000, "message 150 is centered")

            verify(!view.chatLogView.atBottom || lv.rowForKey("a-0") < 0,
                   "away from the newest messages")
        }

        function test_jumpHighlightRestartsAndStopsWhenTheRowIsRetargeted() {
            messagesA.setProperty(150, "prevMsgTimestamp",
                                  messagesA.get(150).timestamp - 2 * 86400000)
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView
            const positionedSpy = createTemporaryObject(signalSpyComp, root, {
                target: lv, signalName: "rowPositioned"
            })
            verify(!!positionedSpy)

            moduleA.messagesModule.scrollToMessage(150)
            tryCompare(positionedSpy, "count", 1, 10000)
            tryVerify(() => {
                const row = lv.rowForKey("a-150")
                return !lv.busy && row >= 0 && !!lv.itemAtRow(row)?.content
            }, 10000)

            const message = lv.itemAtRow(lv.rowForKey("a-150")).content
            const animation = findChild(message, "messageFoundAnimation")
            verify(!!animation)
            const highlight = findChild(message, "highlightRect")
            verify(!!highlight)
            const restartSpy = createTemporaryObject(signalSpyComp, root, {
                target: animation, signalName: "runningChanged"
            })
            verify(!!restartSpy)
            const point = message.mapToItem(lv, 0, message.navigationCenter())
            verify(message.navigationCenter() > message.height / 2 + 5)
            fuzzyCompare(point.y, lv.height / 2, 1)
            compare(animation.running, true)

            moduleA.messagesModule.scrollToMessage(150)
            tryCompare(positionedSpy, "count", 2, 10000)
            compare(animation.running, true)
            compare(restartSpy.count, 2)

            highlight.opacity = 0.8
            message.messageId = "retargeted"
            compare(animation.running, false)
            compare(highlight.opacity, 0)
        }

        function receiveMention(i) {
            const message = makeMessage("a", i)
            message.mentioned = true
            message.seen = false
            messagesA.insert(0, message)
            moduleA.chatDetails.notificationCount++
            return message.id
        }

        function mentionBadge(view) {
            const badge = findChild(view, "unreadMentionsButton")
            verify(!!badge)
            verify(badge.visible)
            waitForRendering(badge, root.frameMs)
            return badge
        }

        function messageIsOnScreen(log, key) {
            const row = log.rowForKey(key)
            if (row < 0)
                return false
            const offset = log.viewportOffsetToRow(row)
            return offset <= 0 && offset > -log.height
        }

        function test_mentionBadgeJumpsToOldestUnreadMention() {
            prewarmedPool()
            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false
            moduleA.messagesModule.scrollToMessage(150)
            tryVerify(() => messageIsOnScreen(log, "a-150"))

            const oldest = receiveMention(-1)
            const newest = receiveMention(-2)
            compare(storeA.firstUnseenMentionMessageId(), oldest)
            compare(log.rowForKey(oldest), -1)
            compare(log.rowForKey(newest), -1)

            mouseClick(mentionBadge(view))
            compare(moduleA.markedMessages, [])
            tryVerify(() => messageIsOnScreen(log, oldest))
            tryCompare(moduleA.chatDetails, "notificationCount", 1)
            compare(moduleA.markedMessages, [oldest])

            mouseClick(mentionBadge(view))
            tryVerify(() => messageIsOnScreen(log, newest))
            compare(moduleA.markedMessages, [oldest, newest])
        }

        function test_mentionBadgeStopsOngoingWheelMotion() {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 20
            moduleA.answerLater = true
            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false

            const mention = receiveMention(-1)
            readAboveTheNewestMessage(view)
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)

            mouseWheel(log, log.width / 2, log.height / 2, 0, 120)
            verify(log.wheelScrolling)

            mouseClick(mentionBadge(view))
            verify(!log.wheelScrolling)
            compare(moduleA.markedMessages, [])

            moduleA.answerOwed = false
            moduleA.messagesModule.moreMessagesLoaded()
            settle(view)

            tryVerify(() => messageIsOnScreen(log, mention))
            compare(moduleA.markedMessages, [mention])
        }

        function test_mentionBadgeDuringHistoryFetch_data() {
            return [{ tag: "finish-fetch", action: "finish" },
                    { tag: "empty-page", action: "empty" },
                    { tag: "page-awaiting-reveal", action: "staged" },
                    { tag: "switch-chat", action: "switch" },
                    { tag: "remove-target", action: "remove" },
                    { tag: "jump-elsewhere", action: "jump" }]
        }

        function test_mentionBadgeDuringHistoryFetch(data) {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 20
            moduleA.answerLater = true
            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false
            // Keep the target in the window when the fetch adds no rows or
            // when its rows are staged and the old end is about to be trimmed.
            const mentionAlreadyInWindow = data.action === "empty" || data.action === "staged"
            let mention = mentionAlreadyInWindow ? receiveMention(-1) : ""
            readAboveTheNewestMessage(view)
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)

            if (!mention)
                mention = receiveMention(-1)
            const badge = mentionBadge(view)
            if (data.action === "staged") {
                moduleA.answer()
                verify(log.busy)
            }
            mouseClick(badge)
            compare(moduleA.markedMessages, [])

            if (data.action === "switch") {
                view.chatContentModule = moduleB
                view.messageStore = storeB
            } else if (data.action === "remove") {
                messagesA.remove(0)
            } else if (data.action === "jump") {
                moduleA.messagesModule.scrollToMessage(25)
            }

            if (data.action === "empty") {
                moduleA.answerOwed = false
                moduleA.messagesModule.moreMessagesLoaded()
            } else if (moduleA.answerOwed) {
                moduleA.answer()
            }
            settle(view)
            if (data.action === "finish" || mentionAlreadyInWindow) {
                tryVerify(() => messageIsOnScreen(log, mention))
                compare(moduleA.markedMessages, [mention])
            } else {
                if (data.action === "jump")
                    tryVerify(() => messageIsOnScreen(log, "a-24"))
                compare(moduleA.markedMessages, [])
                compare(moduleB.markedMessages, [])
            }
        }

        function test_destroyViewWithPendingJump() {
            failOnWarning(/is not a function|invalid context/)
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 20
            moduleA.answerLater = true
            const loader = createTemporaryObject(viewLoaderComp, root)
            verify(!!loader && !!loader.item)
            const view = loader.item
            view.rowPool = pool
            settle(view)
            const log = view.chatLogView
            log.autoRequest = false
            receiveMention(-1)
            readAboveTheNewestMessage(view)
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)
            mouseClick(mentionBadge(view))
            compare(moduleA.markedMessages, [])

            moduleA.answerOwed = false
            moduleA.messagesModule.moreMessagesLoaded()
            verify(!log.busy)
            loader.active = false
            wait(root.quietMs)
            compare(moduleA.markedMessages, [])
        }

        function test_mentionBadgeUserScrollCancelsPendingJump_data() {
            return [{ tag: "wheel", action: "wheel" },
                    { tag: "scrollbar", action: "scrollbar" }]
        }

        function test_mentionBadgeUserScrollCancelsPendingJump(data) {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 20
            moduleA.answerLater = true
            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false
            const mention = receiveMention(-1)
            readAboveTheNewestMessage(view)
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)

            mouseClick(mentionBadge(view))
            compare(moduleA.markedMessages, [])

            const previousContentY = log.contentY
            if (data.action === "wheel") {
                mouseWheel(log, log.width / 2, log.height / 2, 0, 120)
                tryVerify(() => !log.wheelScrolling && log.contentY !== previousContentY,
                          5000, "the wheel moved the viewport")
            } else {
                const bar = log.ScrollBar.vertical
                verify(!!bar && bar.visible)
                const x = bar.width / 2
                const startY = (bar.position + bar.size / 2) * bar.height
                const endY = startY < bar.height / 2
                              ? Math.min(bar.height - 2, startY + bar.height / 4)
                              : Math.max(1, startY - bar.height / 4)
                mousePress(bar, x, startY)
                verify(bar.pressed)
                mouseMove(bar, x, endY)
                mouseRelease(bar, x, endY)
                tryVerify(() => log.contentY !== previousContentY,
                          5000, "the scrollbar moved the viewport")
            }

            const userPosition = messageIdAtViewportTop(view)
            verify(!!userPosition)
            moduleA.answerOwed = false
            moduleA.messagesModule.moreMessagesLoaded()
            settle(view)
            wait(root.quietMs)

            const afterResponse = messageIdAtViewportTop(view)
            compare(afterResponse.key, userPosition.key, "the user's position is retained")
            verify(Math.abs(afterResponse.offset - userPosition.offset) < 1,
                   "the user's viewport offset is retained")
            compare(moduleA.markedMessages, [])
        }

        function test_recentMessagesButtonStopsFlickWhileHistoryLoads() {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 20
            moduleA.answerLater = true
            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false
            tryVerify(() => !log.busy && log.atBottom)
            log.contentY -= 500
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)

            const button = findChild(view, "recentMessagesButton")
            verify(button && button.visible)
            log.flick(0, 1200)
            verify(log.flickingVertically)
            mouseClick(button)
            verify(!log.flickingVertically)

            moduleA.answer()
            tryVerify(() => !log.busy && log.atBottom && !log.moreAvailableBottom
                            && messageIsOnScreen(log, "a-0"), 10000)
        }

        function test_sendingDuringHistoryFetchReturnsToTheNewestMessage() {
            prewarmedPool()
            fill(messagesA, "a", 39)
            moduleA.historyLeft = 20
            moduleA.answerLater = true
            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false
            tryVerify(() => !log.busy && log.atBottom)

            // The sent row is in the window when the success signal fires.
            // The older page then grows the window and trims its newest rows.
            messagesA.insert(0, makeMessage("a", -1))
            tryVerify(() => !log.busy && messageIsOnScreen(log, "a--1"))
            readAboveTheNewestMessage(view)
            verify(!log.moreAvailableBottom)
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)
            moduleA.messagesModule.messageSuccessfullySent()
            moduleA.answer()

            tryVerify(() => !log.busy && log.atBottom && !log.moreAvailableBottom
                            && messageIsOnScreen(log, "a--1"), 10000)
        }

        function test_sendingReturnsToTheNewestMessage() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView

            moduleA.messagesModule.scrollToMessage(150)
            tryVerify(() => !lv.busy && lv.rowForKey("a-150") >= 0, 10000)

            moduleA.messagesModule.messageSuccessfullySent()

            tryVerify(() => !lv.busy && lv.rowForKey("a-0") >= 0 && lv.atBottom, 10000,
                      "the newest message is on screen")
        }

        // ---- reading ----------------------------------------------------------

        // Reads chat a a little above its newest message - closer than half a
        // window, so the window reopens reaching the newest message - and
        // returns the view where it was read.
        function readAboveTheNewestMessage(view) {
            const lv = view.chatLogView

            lv.contentY = Math.max(lv.originY, lv.contentHeight - lv.height * 1.5)
            waitForRendering(lv, root.frameMs)
            verify(!lv.atBottom, "reading above the newest message")

            const at = messageIdAtViewportTop(view)
            verify(!!at)
            return at
        }

        function verifyBackAbove(view, at) {
            const lv = view.chatLogView

            tryVerify(() => {
                const now = messageIdAtViewportTop(view)
                return !lv.busy && !!now && now.key === at.key
                        && Math.abs(now.offset - at.offset) < 1
            }, 5000, "back where the reader was")

            verify(!lv.moreAvailableBottom, "with the window reaching the newest message")
            verify(!lv.atBottom, "which is below the reader")
        }

        // Away from a chat read above its newest message, unread messages
        // arrive in it. Back, the reader is where they were, above them: the
        // chat stays unread until they get to the bottom. On the way the view
        // is empty, then revealed at the bottom just before the position is
        // restored - neither is the reader at the newest message.
        function test_comingBackAboveUnreadMessagesLeavesThemUnread() {
            prewarmedPool()
            const view = openView()
            const at = readAboveTheNewestMessage(view)

            view.chatContentModule = moduleB
            view.messageStore = storeB
            settle(view)

            moduleA.chatDetails.hasUnreadMessages = true
            const marked = moduleA.markAllMessagesReadCalls

            // ChatColumnView's order: the module is bound before the store
            view.chatContentModule = moduleA
            view.messageStore = storeA
            settle(view)
            verifyBackAbove(view, at)

            wait(root.quietMs)
            compare(moduleA.markAllMessagesReadCalls, marked, "chat a is still unread")
        }

        // The same, the view hidden meanwhile - another section shown - rather
        // than handed another chat.
        function test_showingTheViewAgainAboveUnreadMessagesLeavesThemUnread() {
            prewarmedPool()
            const view = openView()
            const at = readAboveTheNewestMessage(view)

            view.visible = false
            tryCompare(view.chatLogView, "rowCount", 0, 5000)

            moduleA.chatDetails.hasUnreadMessages = true
            const marked = moduleA.markAllMessagesReadCalls

            view.visible = true
            settle(view)
            verifyBackAbove(view, at)

            wait(root.quietMs)
            compare(moduleA.markAllMessagesReadCalls, marked, "chat a is still unread")
        }

        // Left at the newest message, the reader comes back to it: what
        // arrived meanwhile is read.
        function test_comingBackToTheNewestMessageReadsWhatArrived() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView
            verify(lv.atBottom, "at the newest message")

            view.chatContentModule = moduleB
            view.messageStore = storeB
            settle(view)

            moduleA.chatDetails.hasUnreadMessages = true
            const marked = moduleA.markAllMessagesReadCalls

            view.chatContentModule = moduleA
            view.messageStore = storeA
            settle(view)

            verify(lv.atBottom, "back at the newest message")
            tryVerify(() => moduleA.markAllMessagesReadCalls > marked, 5000,
                      "chat a is read")
        }

        function test_arrivingUnreadMessages_data() {
            return [
                { tag: "selected-chat", thread: false, active: true, hidden: false, keepUnread: false, read: true },
                { tag: "selected-thread", thread: true, active: true, hidden: false, keepUnread: false, read: true },
                { tag: "thread-panel", thread: true, active: false, hidden: false, keepUnread: false, read: true },
                { tag: "inactive-chat", thread: false, active: false, hidden: false, keepUnread: false, read: false },
                { tag: "hidden-thread", thread: true, active: true, hidden: true, keepUnread: false, read: false },
                { tag: "thread-outside-panel", thread: true, active: true, outsidePanel: true, read: false },
                { tag: "chat-outside-panel", thread: false, active: true, outsidePanel: true, read: false },
                { tag: "keep-thread-unread", thread: true, active: false, hidden: false, keepUnread: true, read: false },
                { tag: "thread-reading-history", thread: true, active: false, above: true, read: false },
                { tag: "thread-in-background", thread: true, active: true, background: true, read: false }
            ]
        }

        function test_arrivingUnreadMessages(data) {
            prewarmedPool()
            moduleA.chatDetails.active = data.active
            moduleA.messagesModule.threadId = data.thread ? "thread-a" : ""
            moduleA.messagesModule.keepUnread = !!data.keepUnread
            const view = openView({ isThreadView: data.thread })
            verify(view.chatLogView.atBottom)
            compare(view.messageStore.keepUnread, !!data.keepUnread)

            // The reply is already rendered when its unread summary arrives.
            messagesA.insert(0, makeMessage("a", -1))
            settle(view)
            waitForRendering(view.chatLogView, root.frameMs)
            if (data.above)
                readAboveTheNewestMessage(view)
            if (data.background)
                appState.setActive(false)
            view.visible = !data.hidden
            view.panelInView = !data.outsidePanel
            const marked = moduleA.markAllMessagesReadCalls
            moduleA.chatDetails.hasUnreadMessages = true

            if (data.read) {
                tryVerify(() => moduleA.markAllMessagesReadCalls > marked, 3000,
                          "the visible reply must be marked read without scrolling")
            } else {
                // Process the queued read check before asserting no read was requested.
                let readCheckProcessed = false
                Qt.callLater(() => readCheckProcessed = true)
                tryVerify(() => readCheckProcessed)
                compare(moduleA.markAllMessagesReadCalls, marked)

                if (data.outsidePanel) {
                    verify(view.chatLogView.visible)
                    view.panelInView = true
                }
                if (data.background)
                    appState.setActive(true)
                if (data.outsidePanel || data.background)
                    tryVerify(() => moduleA.markAllMessagesReadCalls > marked, 3000,
                              "the conversation is read after coming into view")
            }
        }

        // The expanded input covers the newest messages without moving them:
        // what arrives there is not seen until it is above the input.
        function test_messagesArrivingUnderTheExpandedInputStayUnread_data() {
            return [
                {tag: "scrolled above the input", scroll: true},
                {tag: "recent messages button", button: true},
                {tag: "input collapsed", collapse: true},
                {tag: "whole chat covered", covered: root.height, collapse: true}
            ]
        }

        function test_messagesArrivingUnderTheExpandedInputStayUnread(data) {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView
            const button = findChild(view, "recentMessagesButton")
            verify(!!button)
            verify(lv.atBottom)

            view.coveredHeight = data.covered ?? 300
            waitForRendering(lv, root.frameMs)
            verify(!button.visible, "nothing new under the input")

            const marked = moduleA.markAllMessagesReadCalls
            messagesA.insert(0, makeMessage("a", -1))
            settle(view)
            moduleA.chatDetails.hasUnreadMessages = true
            wait(root.quietMs)
            compare(moduleA.markAllMessagesReadCalls, marked, "covered, not read")
            // without room for the button here the owner shows one
            compare(button.visible, !data.covered)
            compare(view.newMessagesOutOfReach, !!data.covered)

            if (data.scroll)
                lv.contentY += view.coveredHeight
            else if (data.button)
                button.clicked()
            else
                view.coveredHeight = 0
            tryVerify(() => moduleA.markAllMessagesReadCalls > marked, 3000, "read once visible")
            moduleA.chatDetails.hasUnreadMessages = false
            tryVerify(() => !button.visible)
            verify(!view.newMessagesOutOfReach)
        }

        // With the end of the chat scrolled above the input, what arrives is seen
        function test_messagesArrivingAboveTheExpandedInputAreRead() {
            prewarmedPool()
            const view = openView()
            const lv = view.chatLogView
            view.coveredHeight = 300
            lv.positionViewAtBeginning()
            waitForRendering(lv, root.frameMs)

            const marked = moduleA.markAllMessagesReadCalls
            messagesA.insert(0, makeMessage("a", -1))
            settle(view)
            moduleA.chatDetails.hasUnreadMessages = true
            tryVerify(() => moduleA.markAllMessagesReadCalls > marked, 3000)

            // the same position with the whole view covered shows nothing
            moduleA.chatDetails.hasUnreadMessages = false
            view.coveredHeight = view.height
            wait(root.quietMs)
            const markedBefore = moduleA.markAllMessagesReadCalls
            moduleA.chatDetails.hasUnreadMessages = true
            wait(root.quietMs)
            compare(moduleA.markAllMessagesReadCalls, markedBefore)
        }

        // Covered or not, the reader is at the newest message and comes back to it
        function test_aCoveredNewestMessageIsStillTheReadingPosition() {
            prewarmedPool()
            const view = openView()
            view.coveredHeight = 300
            waitForRendering(view.chatLogView, root.frameMs)

            view.chatContentModule = moduleB
            view.messageStore = storeB
            settle(view)
            compare(JSON.parse(moduleA.messagesModule.readingPositions.records[""]).atBottom, true)
        }

        function test_arrivingUnreadMessagesWithUnavailableWindow_data() {
            return [
                { tag: "inactive-window", minimized: false },
                { tag: "minimized-window", minimized: true }
            ]
        }

        function test_arrivingUnreadMessagesWithUnavailableWindow(data) {
            prewarmedPool()
            moduleA.messagesModule.threadId = "thread-a"
            const view = openView({ isThreadView: true })
            const chatWindow = view.Window.window
            chatWindow.requestActivate()
            tryCompare(chatWindow, "active", true)
            const marked = moduleA.markAllMessagesReadCalls

            try {
                if (data.minimized) {
                    chatWindow.showMinimized()
                    tryCompare(chatWindow, "visibility", Window.Minimized)
                } else {
                    const otherWindow = createTemporaryObject(otherWindowComp, null, { visible: true })
                    verify(!!otherWindow)
                    otherWindow.requestActivate()
                    tryCompare(otherWindow, "active", true)
                    tryCompare(chatWindow, "active", false)
                    compare(Qt.application.state, Qt.ApplicationActive)
                }

                moduleA.chatDetails.hasUnreadMessages = true
                wait(root.quietMs)
                compare(moduleA.markAllMessagesReadCalls, marked)
            } finally {
                if (chatWindow.visibility === Window.Minimized)
                    chatWindow.showNormal()
                chatWindow.requestActivate()
            }

            tryCompare(chatWindow, "active", true)
            tryVerify(() => moduleA.markAllMessagesReadCalls > marked, 3000,
                      "the thread is read when its window is back in view")
        }

        // ---- editing ----------------------------------------------------------------

        // A message being edited in the chat left stays edited: the edit is
        // the chat input's, which keeps it to come back to. Its row going back
        // to the pool ends nothing, in either chat.
        function test_leavingAChatWhileEditingKeepsTheEdit() {
            prewarmedPool()
            const view = openView()

            const key = view.chatLogView.keyAtRow(0)
            messagesA.setProperty(0, "editMode", true)
            tryVerify(() => rowItems(view).some(r => r.content.messageId === key
                                                      && r.content.editModeOn),
                      5000, "the newest message is being edited")

            view.chatContentModule = moduleB
            view.messageStore = storeB
            settle(view)

            compare(moduleA.messagesModule.editModeOffCalls, [], "chat a ended no edit")
            compare(moduleB.messagesModule.editModeOffCalls, [], "nor did chat b")
            verify(messagesA.get(0).editMode, "the message is still being edited")
        }

        // Back in the chat, the edited message's row shows it marked - but
        // the edit is already the input's: the row must not start it again,
        // which would load the message's text over what was typed.
        function test_aRowComingBackEditedDoesNotStartTheEditAgain() {
            prewarmedPool()
            const view = openView()

            const key = view.chatLogView.keyAtRow(0)
            messagesA.setProperty(0, "editMode", true)
            tryVerify(() => rowItems(view).some(r => r.content.messageId === key
                                                      && r.content.editModeOn), 5000)

            view.chatContentModule = moduleB
            view.messageStore = storeB
            settle(view)

            const spy = createTemporaryObject(signalSpyComp, root,
                                              { target: view, signalName: "editModeChanged" })

            view.chatContentModule = moduleA
            view.messageStore = storeA
            settle(view)

            verify(rowItems(view).some(r => r.content.messageId === key && r.content.editModeOn),
                   "the message shows marked")
            compare(spy.count, 0, "and the edit was not started again")
        }

        // ---- history --------------------------------------------------------------

        // Reading up to the top of what is loaded fetches older history, page
        // by page, until the backend has no more. The band at the top stands
        // for that history while there is some, and goes with the banner: it
        // never stands above the chat's first message.
        function test_pagingFetchesHistoryUntilThereIsNoMore() {
            prewarmedPool()
            fill(messagesA, "a", 20)
            moduleA.historyLeft = 25

            const view = openView()
            const lv = view.chatLogView

            for (let i = 0; i < 40 && moduleA.historyLeft > 0; ++i) {
                verify(lv.moreAvailableTop, "the band stands for the history still to come")
                lv.contentY = lv.originY
                tryVerify(() => !lv.busy, 5000)
                waitForRendering(lv, root.frameMs)
            }

            compare(messagesA.count, 46, "every page of history was fetched, then the banner")
            tryVerify(() => !lv.busy, 5000)
            verify(!lv.moreAvailableTop)
            verify(lv.rowForKey("a-44") >= 0, "the oldest message is reachable")
            compare(lv.keyAtRow(lv.rowCount - 1), "a-9999", "with the banner above it")
        }

        // The band's placeholder shows while a page is being fetched, and the
        // page takes its place, above the reader.
        function test_theTopBandLoadsWhileAPageIsFetched() {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 200
            moduleA.answerLater = true

            const view = openView()
            const lv = view.chatLogView
            tryVerify(() => !lv.busy, 5000)
            verify(lv.moreAvailableTop)

            // just past the band - one viewport tall - and within its reach
            lv.contentY = lv.originY + lv.height + 100
            const top = messageIdAtViewportTop(view)
            verify(!!top)

            tryVerify(() => moduleA.answerOwed, 5000, "a page was asked for")
            verify(lv.loadingTop, "and the band shows it loading")

            moduleA.answer()
            tryVerify(() => !lv.busy && lv.rowForKey("a-49") >= 0, 5000, "the page arrived")
            const after = messageIdAtViewportTop(view)
            compare(after.key, top.key, "above the reader, who stayed where they were")
            verify(Math.abs(after.offset - top.offset) < 1)
        }

        function test_messageStaysVisibleWhenReturningToAResizedChatDuringHistoryFetch_data() {
            return [{tag: "message-before-history", historyFirst: false},
                    {tag: "message-during-history-reveal", historyFirst: true},
                    {tag: "message-before-reader-returns-to-bottom", startsAboveBottom: true, returnToBottom: true},
                    {tag: "message-while-reader-stays-above-bottom", startsAboveBottom: true}]
        }

        function test_messageStaysVisibleWhenReturningToAResizedChatDuringHistoryFetch(data) {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 100
            moduleA.answerLater = true

            const view = openView()
            const log = view.chatLogView
            log.autoRequest = false
            tryCompare(log, "atBottom", true)
            if (data.startsAboveBottom) {
                log.contentY -= data.returnToBottom ? 200 : 850
                tryCompare(log, "atBottom", false)
            }
            verify(log.requestMore(WindowedView.Edge.Top))
            verify(moduleA.answerOwed)

            // The parent stays alive while the thread is on screen in portrait.
            view.panelInView = false
            view.height -= 200
            tryCompare(log, "atBottom", !data.startsAboveBottom)
            view.panelInView = true
            if (data.historyFirst) {
                moduleA.answer()
                verify(log.busy)
            }
            messagesA.insert(0, makeMessage("a", -1))
            if (data.returnToBottom) {
                log.contentY = log.contentHeight - log.height
                tryCompare(log, "atBottom", true)
            }

            const staysAboveBottom = data.startsAboveBottom && !data.returnToBottom
            const readingPosition = staysAboveBottom ? messageIdAtViewportTop(view) : null
            if (staysAboveBottom)
                verify(!!readingPosition)
            if (!data.historyFirst)
                moduleA.answer()

            if (staysAboveBottom) {
                tryCompare(log, "busy", false)
                verify(!log.atBottom)
                const after = messageIdAtViewportTop(view)
                verify(!!after)
                compare(after.key, readingPosition.key)
                fuzzyCompare(after.offset, readingPosition.offset, 1)
                return
            }
            tryVerify(() => !log.busy && log.atBottom && log.keyAtRow(0) === "a--1")
            compare(log.moreAvailableBottom, false)
        }

        // The input grows line by line while the reader is in the history: the
        // messages above it move up with it instead of getting covered, and
        // back once it is sent.
        function test_messagesMoveUpWithAGrowingInput_data() {
            return [{tag: "in the history", up: 500}, {tag: "at the newest message", up: 0}]
        }

        function test_messagesMoveUpWithAGrowingInput(data) {
            prewarmedPool()
            fill(messagesA, "a", 40)

            const view = openView()
            const log = view.chatLogView
            tryVerify(() => !log.busy && log.atBottom, 5000)
            log.contentY -= data.up
            waitForRendering(log, root.frameMs)

            const bottomEdge = () => log.contentHeight - log.contentY - log.height
            const before = bottomEdge()
            const height = view.height

            // The placeholder for older messages is as tall as the view: the
            // rows are laid out again before the next frame.
            for (let i = 0; i < 5; ++i) {
                view.height -= 20
                waitForRendering(log, root.frameMs)
                fuzzyCompare(bottomEdge(), before, 1)
            }
            view.height = height
            waitForRendering(log, root.frameMs)
            fuzzyCompare(bottomEdge(), before, 1)
        }

        // A short chat: the first page of older history is requested while the
        // reader is still close to the newest message, closer than the page is
        // tall. It must land above them, not throw them to the newest message.
        function test_theFirstPageOfAShortChatLandsAboveTheReader() {
            prewarmedPool()
            fill(messagesA, "a", 20)
            moduleA.historyLeft = 100
            moduleA.answerLater = true

            const view = openView()
            const lv = view.chatLogView
            tryVerify(() => !lv.busy && lv.atBottom, 5000, "opened at the newest message")
            waitForRendering(lv, root.frameMs)

            // scrolled up, the way a wheel does, until the page is asked for
            for (let i = 0; i < 40 && !moduleA.answerOwed; ++i) {
                lv.contentY = Math.max(lv.originY, lv.contentY - 60)
                waitForRendering(lv, root.frameMs)
            }
            verify(moduleA.answerOwed, "the first page was asked for")

            const top = messageIdAtViewportTop(view)
            verify(!!top)

            moduleA.answer()
            tryVerify(() => !lv.busy && lv.rowForKey("a-29") >= 0, 5000, "the page arrived")
            waitForRendering(lv, root.frameMs)

            verify(!lv.atBottom, "not thrown to the newest message")
            const after = messageIdAtViewportTop(view)
            compare(after.key, top.key, "the reader is still on their message")
            verify(Math.abs(after.offset - top.offset) < 1)
        }

        // Reaching the top fetches pages only until they have filled the reach
        // above the reader, who stays where they were - not a chain of fetches
        // running to the chat's first message.
        function test_reachingTheTopFetchesOnlyWhatIsInReach() {
            prewarmedPool()
            fill(messagesA, "a", 40)
            moduleA.historyLeft = 200

            const view = openView()
            const lv = view.chatLogView
            tryVerify(() => !lv.busy, 5000)
            waitForRendering(lv, root.frameMs)

            const fetches = moduleA.fetchCalls
            lv.contentY = lv.originY + lv.height + 100
            const top = messageIdAtViewportTop(view)
            verify(!!top)

            tryVerify(() => moduleA.fetchCalls > fetches && !lv.busy, 5000, "history fetched")
            // The next page is asked for on a 0 ms timer as the last one lands.
            wait(root.quietMs)
            tryVerify(() => !lv.busy, 5000, "what that asked for has landed")
            const settled = moduleA.fetchCalls
            wait(root.quietMs)

            compare(moduleA.fetchCalls, settled, "the fetching stopped")
            verify(moduleA.fetchCalls - fetches <= 2, "after a page or two")
            verify(lv.moreAvailableTop, "with history still to come")
            const after = messageIdAtViewportTop(view)
            compare(after.key, top.key, "above the reader, who stayed where they were")
            verify(Math.abs(after.offset - top.offset) < 1)
        }

        // Dragging the scroll bar handle to the top must not fetch on the
        // way: each page would move the content under the handle, and the
        // drag, still at the top, would keep fetching to the chat's start.
        // The release asks, once.
        function test_aHeldScrollBarFetchesOnlyOnRelease() {
            prewarmedPool()
            fill(messagesA, "a", 20)
            moduleA.historyLeft = 100

            const view = openView()
            const lv = view.chatLogView
            tryVerify(() => !lv.busy, 5000)
            waitForRendering(lv, root.frameMs)

            const bar = lv.ScrollBar.vertical
            verify(!!bar && bar.visible)
            const x = bar.width / 2
            const fetches = moduleA.fetchCalls

            mousePress(bar, x, bar.height - 4)
            verify(bar.pressed, "the handle is held")

            for (let i = 9; i >= 0; --i) {
                mouseMove(bar, x, bar.height * i / 10)
                waitForRendering(lv, root.frameMs)
            }

            compare(moduleA.fetchCalls, fetches, "nothing fetched while the handle is held")

            mouseRelease(bar, x, 0)
            tryVerify(() => moduleA.fetchCalls === fetches + 1, 5000, "the release fetches")
            tryVerify(() => !lv.busy, 5000)
        }
    }
}
