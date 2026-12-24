import QtQuick
import QtTest

import "helpers"

/*
 A message edit in progress belongs to its chat: leaving the chat keeps it,
 with what was typed so far, apart from the chat's draft, and coming back
 resumes it. The chat input is shared by the section's chats, so it shows
 each chat's own state as it becomes active.
*/
Item {
    width: 1000
    height: 700

    CommunityChatSectionHarness {
        id: harness
        anchors.fill: parent
    }

    TestCase {
        name: "ChatEditAcrossChats"
        when: windowShown

        property string chatA
        property string chatB
        property var column: null
        property var input: null
        property var messagesView: null

        function init() {
            // Code queued with Qt.callLater must not run on a view torn down
            // in the meantime (a chat or section switch).
            failOnWarning(/QQmlVMEMetaObject: Internal error|exception occurred during delayed function evaluation/)
            harness.mock.joined = true
            harness.mock.membersCount = 10
            harness.mock.categoriesCount = 1
            harness.mock.channelsPerCategory = 2
            harness.mock.messagesPerChannel = 10
            harness.mock.install()

            chatA = harness.mock.activeChatId
            chatB = otherChat(chatA)

            // a draft to recognise chat a's state by once the input shows it
            preservedOf(chatA).text = "loaded"

            harness.loader.active = true
            const loader = harness.loader.item
            verify(!!loader)
            tryVerify(() => loader.status === Loader.Ready, 120000)

            const view = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!view)
            column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            verify(!!column)
            input = harness.findChildByTypePrefix(column, "StatusChatInput")
            verify(!!input)
            messagesView = harness.findChildByTypePrefix(column, "ChatMessagesView")
            verify(!!messagesView)

            // The input takes chat a's state a turn after the column gets the
            // chat, which may come after the section is ready. Until then
            // what is typed belongs to no chat.
            tryVerify(() => inputText() === "loaded", 5000, "the input shows chat a")
        }

        function cleanup() {
            harness.loader.active = false
            harness.mock.uninstall()
            column = input = messagesView = null
        }

        function otherChat(chatId) {
            const chats = harness.mock.chatsModel
            for (let i = 0; i < chats.count; ++i) {
                const row = chats.get(i)
                if (!row.isCategory && row.itemId !== chatId)
                    return row.itemId
            }
            return ""
        }

        function moduleOf(chatId) {
            return harness.mock.d.contentModuleFor(chatId)
        }

        function preservedOf(chatId) {
            return moduleOf(chatId).inputAreaModule.preservedProperties
        }

        function messageId(chatId, i) {
            return "msg-" + chatId + "-" + i
        }

        function inputText() {
            return input.getTextWithPublicKeys()
        }

        function switchTo(chatId) {
            harness.mock.setActiveChat(chatId)
        }

        // A draft in chat a, then an edit of one of its messages, typed into.
        function editInChatA() {
            input.setText("draft a")
            tryCompare(preservedOf(chatA), "text", "draft a")

            const id = messageId(chatA, 3)
            messagesView.editModeChanged(true, id)
            verify(input.isEdit, "editing")
            compare(preservedOf(chatA).editMessageId, id)
            compare(preservedOf(chatA).text, "draft a", "the draft is kept as it was")

            input.setText("edited so far")
            compare(preservedOf(chatA).editText, "edited so far")
            return id
        }

        // Switching, the input still holds the chat left while it adapts to
        // the next one: none of that may land in the next chat's draft.
        function test_eachChatKeepsItsOwnDraft() {
            input.setText("draft a")
            tryCompare(preservedOf(chatA), "text", "draft a")

            switchTo(chatB)
            tryVerify(() => inputText() === "", 5000, "chat b's input is empty")
            input.setText("draft b")

            switchTo(chatA)
            tryVerify(() => inputText() === "draft a", 5000, "chat a shows its draft")
            compare(preservedOf(chatA).text, "draft a")
            compare(preservedOf(chatB).text, "draft b")
        }

        function test_anEditIsKeptAcrossAChatSwitch() {
            const id = editInChatA()

            switchTo(chatB)
            tryVerify(() => !input.isEdit && inputText() === "", 5000,
                      "chat b shows its own, empty, input")
            input.setText("draft b")

            switchTo(chatA)
            tryVerify(() => input.isEdit && inputText() === "edited so far", 5000,
                      "back in chat a, the edit resumes as it was left")
            compare(moduleOf(chatA).messagesModule.editModeOffCalls, [],
                    "the edit was never ended")

            // and ends as any edit does, back to the draft
            input.editCancelRequested()
            verify(!input.isEdit)
            compare(inputText(), "draft a")
            compare(moduleOf(chatA).messagesModule.editModeOffCalls, [id])
            compare(preservedOf(chatA).editMessageId, "")
            compare(preservedOf(chatA).editText, "")
            compare(preservedOf(chatB).text, "draft b", "chat b's draft is its own")
        }

        // Away and straight back, before the next chat's state was shown: the
        // input never stopped showing the edit, which must stay an edit.
        function test_switchingBackAtOnceKeepsTheEdit() {
            editInChatA()

            switchTo(chatB)
            switchTo(chatA)

            tryVerify(() => input.isEdit && inputText() === "edited so far", 5000,
                      "still editing")
            compare(preservedOf(chatA).text, "draft a", "the draft is untouched")
            compare(preservedOf(chatA).editText, "edited so far")
        }

        function test_aResumedEditIsSentAndTheDraftComesBack() {
            const id = editInChatA()

            switchTo(chatB)
            tryVerify(() => !input.isEdit, 5000)
            switchTo(chatA)
            tryVerify(() => input.isEdit && inputText() === "edited so far", 5000)

            input.setText("edited at last")
            input.sendMessageRequested(false, "", false)

            compare(moduleOf(chatA).messagesModule.editedMessages,
                    [{ messageId: id, text: "edited at last" }])
            verify(!input.isEdit)
            compare(inputText(), "draft a")
            compare(preservedOf(chatA).editMessageId, "")
        }

        // Gone while the chat was not shown - deleted, say: there is nothing
        // left to edit, and the chat's draft is shown instead.
        function test_anEditWhoseMessageIsGoneIsDropped() {
            const id = editInChatA()

            switchTo(chatB)
            tryVerify(() => !input.isEdit, 5000)

            const messages = moduleOf(chatA).messagesModel
            for (let i = 0; i < messages.count; ++i) {
                if (messages.get(i).id === id) {
                    messages.remove(i)
                    break
                }
            }

            switchTo(chatA)
            tryVerify(() => inputText() === "draft a", 5000, "chat a shows its draft")
            verify(!input.isEdit)
            compare(preservedOf(chatA).editMessageId, "")
        }

        // The input may have its chat before it is laid out
        function waitForLayout() {
            const handle = findChild(input, "statusChatInputHandle")
            tryVerify(() => handle.width > 0 && messagesView.height > 0
                            && !isPolishScheduled(input.contentItem) && !isPolishScheduled(column))
        }

        // An expanded input belongs to the message written in it, not to the chat
        function expandInput() {
            waitForLayout()
            const handle = findChild(input, "statusChatInputHandle")

            const collapsed = input.height
            mouseClick(handle)
            verify(input.expanded)
            tryVerify(() => input.height > collapsed)
            return collapsed
        }

        function test_expandedInputCoversTheMessagesUpToTheHeader() {
            waitForLayout()
            const messagesHeight = messagesView.height
            const inputBottom = input.mapToItem(column, 0, input.height).y
            expandInput()
            tryCompare(input, "height", column.height)
            // the messages keep their place, under the input
            compare(messagesView.height, messagesHeight)
            compare(input.mapToItem(column, 0, input.height).y, inputBottom)
            compare(input.mapToItem(column, 0, 0).y, 0)
        }

        // Rows of text that fit in the expanded input don't move its top edge,
        // so the messages above it stay where they are.
        function test_typingInAnExpandedInputKeepsTheMessagesInPlace_data() {
            return [
                {tag: "in the history", expand: true, up: 150, moves: false},
                {tag: "in the history, as tall as the text", expand: false, up: 150, moves: true},
                {tag: "at the newest message", expand: true, up: 0, moves: false},
                {tag: "at the newest message, as tall as the text", expand: false, up: 0, moves: true}
            ]
        }

        function test_typingInAnExpandedInputKeepsTheMessagesInPlace(data) {
            const log = messagesView.chatLogView
            input.setText("line")
            tryVerify(() => messagesView.messagesReady && !log.busy && log.atBottom, 5000)
            verify(log.contentHeight - log.height > 200, "there is history to scroll to")

            if (data.expand) {
                mouseClick(findChild(input, "statusChatInputHandle"))
                tryCompare(input, "expansionProgress", 1)
            }
            log.contentY -= data.up
            waitForRendering(log)

            const settled = () => !isPolishScheduled(input.contentItem) && !isPolishScheduled(log)
            // Where the newest message ends, from the top of the list. Not
            // contentY: above the messages there is a placeholder for the
            // older ones, as tall as the list.
            const messagesEnd = () => log.contentHeight - log.contentY
            const before = messagesEnd()
            const height = log.height

            for (const text of ["line\nline", "line\nline\nline\nline", "line\nline", "line"]) {
                input.setText(text)
                if (data.expand || text === "line")
                    tryCompare(log, "height", height)
                else
                    tryVerify(() => log.height < height - 10)
                tryVerify(settled)

                fuzzyCompare(messagesEnd(), data.moves ? before + log.height - height : before, 1)
            }
        }

        // Drags with a finger over the messages visible above the input
        function scrollMessages(log, distance) {
            const x = log.width / 2
            // the handle can be touched a bit above the input too
            const from = distance < 0 ? inputTop(log) - 40 : 10
            const touch = touchEvent(log)
            touch.press(0, log, x, from).commit()
            for (let i = 1; i <= 8; i++) {
                wait(16)
                touch.move(0, log, x, from + distance * i / 8).commit()
            }
            wait(150)
            touch.release(0, log, x, from + distance).commit()
            tryVerify(() => !log.moving)
        }

        function inputTop(log) {
            return input.mapToItem(log, 0, 0).y
        }

        function test_theLastMessageCanBeScrolledAboveTheInput_data() {
            return [{tag: "a finger"}, {tag: "the wheel", wheel: true}]
        }

        // Whatever the height of the input, short of covering all of them
        function test_theLastMessageCanBeScrolledAboveTheInput(data) {
            const log = messagesView.chatLogView
            tryVerify(() => messagesView.messagesReady && !log.busy && log.atBottom, 5000)
            const messagesEnd = () => log.contentHeight - log.contentY
            waitForLayout()
            const handle = findChild(input, "statusChatInputHandle")
            const start = handle.mapToItem(column, handle.width / 2, handle.height / 2)
            compare(messagesEnd(), log.height)

            // expanding alone covers the messages
            const up = Math.round(log.height / 2)
            mousePress(column, start.x, start.y)
            for (let i = 1; i <= 10; i++)
                mouseMove(column, start.x, start.y - up * i / 10, 10)
            wait(200)
            mouseRelease(column, start.x, start.y - up)
            tryVerify(() => inputTop(log) < log.height - up / 2 && !isPolishScheduled(input.contentItem))
            wait(300)
            const top = inputTop(log)
            verify(top > 60, "some messages are visible: " + top)
            compare(messagesEnd(), log.height)

            for (let i = 0; i < 12; i++) {
                if (data.wheel) {
                    mouseWheel(log, log.width / 2, top / 2, 0, -120)
                    wait(250)
                } else {
                    scrollMessages(log, -Math.min(80, top - 50))
                }
            }
            tryVerify(() => Math.abs(messagesEnd() - top) <= 1, 2000,
                      "the last message ends at the input: " + messagesEnd() + ", " + top)
            verify(log.atBottom)

            // and goes back down with the input
            input.collapse()
            tryVerify(() => Math.abs(messagesEnd() - log.height) <= 1)
            compare(inputTop(log), log.height)
        }

        // The input covers a part of the messages, with the last one under it or
        // scrolled above it
        function test_newLinesInAPartlyExpandedInputDoNotMoveTheMessages_data() {
            return [{tag: "last message covered"}, {tag: "last message above the input", above: true}]
        }

        function test_newLinesInAPartlyExpandedInputDoNotMoveTheMessages(data) {
            const log = messagesView.chatLogView
            input.setText("line")
            tryVerify(() => messagesView.messagesReady && !log.busy && log.atBottom, 5000)
            waitForLayout()
            const messagesEnd = () => log.contentHeight - log.contentY
            const handle = findChild(input, "statusChatInputHandle")
            const start = handle.mapToItem(column, handle.width / 2, handle.height / 2)
            const up = Math.round(log.height * 0.6)
            mousePress(column, start.x, start.y)
            for (let i = 1; i <= 10; i++)
                mouseMove(column, start.x, start.y - up * i / 10, 10)
            wait(200)
            mouseRelease(column, start.x, start.y - up)
            wait(300)
            if (data.above) {
                log.positionViewAtBeginning()
                compare(messagesEnd(), inputTop(log))
            }

            const top = inputTop(log)
            const before = messagesEnd()
            input.textInput.forceActiveFocus()
            input.textInput.cursorPosition = input.textInput.length
            for (let i = 0; i < 4; i++) {
                input.textInput.insert(input.textInput.length, "\nline")
                wait(50)
                compare(inputTop(log), top)
                compare(messagesEnd(), before)
                verify(log.atBottom)
            }

            // Collapsed to its longer text it is right below the last message
            // again, which got there without a jump
            let last = before
            let biggestStep = 0
            const track = () => {
                biggestStep = Math.max(biggestStep, Math.abs(messagesEnd() - last))
                last = messagesEnd()
            }
            for (let i = 1; i <= 40; i++) {
                const y = handle.mapToItem(column, 0, handle.height / 2).y
                if (i === 1)
                    mousePress(column, start.x, y)
                mouseMove(column, start.x, start.y - up + up * i / 40, 10)
                if (!data.above)
                    track()
            }
            wait(200)
            mouseRelease(column, start.x, start.y)
            wait(300)
            fuzzyCompare(input.height, input.restingHeight, 0.5)
            fuzzyCompare(messagesEnd(), log.height, 1)
            verify(log.atBottom)
            verify(biggestStep < 20, "moved by at most " + biggestStep)
        }

        // A text that outgrows the height set by hand moves the messages by no
        // more than it moves the input's top edge
        function test_textOutgrowingTheInputDoesNotMakeTheMessagesJump_data() {
            return [{tag: "at the newest message", up: 0}, {tag: "in the history", up: 150}]
        }

        function test_textOutgrowingTheInputDoesNotMakeTheMessagesJump(data) {
            const log = messagesView.chatLogView
            input.setText("line")
            tryVerify(() => messagesView.messagesReady && !log.busy && log.atBottom, 5000)
            waitForLayout()
            const handle = findChild(input, "statusChatInputHandle")
            const start = handle.mapToItem(column, handle.width / 2, handle.height / 2)
            mousePress(column, start.x, start.y)
            for (let i = 1; i <= 10; i++)
                mouseMove(column, start.x, start.y - 8 * i, 10)
            wait(200)
            mouseRelease(column, start.x, start.y - 80)
            wait(300)
            log.contentY -= data.up
            waitForRendering(log)

            const messagesEnd = () => log.contentHeight - log.contentY
            const top = inputTop(log)
            for (let i = 0; i < 8; i++) {
                const end = messagesEnd()
                const edge = inputTop(log)
                input.textInput.insert(input.textInput.length, "\nline")
                wait(50)
                verify(Math.abs(messagesEnd() - end) <= edge - inputTop(log) + 1,
                       "line " + i + " moved the messages by " + (messagesEnd() - end)
                       + " and the input by " + (inputTop(log) - edge))
            }
            verify(inputTop(log) < top - 30, "the text has pushed the input up")
        }

        // A text that has filled the input and pushed it up, with the last
        // message under it
        function test_shrinkingAFilledInputDoesNotJump_data() {
            return [{tag: "back to the text", down: 20, release: -2}, {tag: "below the text", down: 60},
                    {tag: "to a single line", down: 400}]
        }

        function test_shrinkingAFilledInputDoesNotJump(data) {
            const log = messagesView.chatLogView
            input.setText("line")
            tryVerify(() => messagesView.messagesReady && !log.busy && log.atBottom, 5000)
            waitForLayout()
            const messagesEnd = () => log.contentHeight - log.contentY
            const handle = findChild(input, "statusChatInputHandle")
            const x = handle.mapToItem(column, handle.width / 2, 0).x
            const handleY = () => handle.mapToItem(column, 0, handle.height / 2).y
            const from = handleY()
            mousePress(column, x, from)
            for (let i = 1; i <= 10; i++)
                mouseMove(column, x, from - 8 * i, 10)
            wait(200)
            mouseRelease(column, x, from - 80)
            wait(300)

            const top = inputTop(log)
            while (inputTop(log) > top - 30) {
                input.textInput.insert(input.textInput.length, "\nline")
                wait(50)
            }
            const covered = messagesEnd() - inputTop(log)
            verify(covered > 20, "the last message is under the input: " + covered)

            let last = messagesEnd()
            let biggestStep = 0
            const track = () => {
                biggestStep = Math.max(biggestStep, Math.abs(messagesEnd() - last))
                last = messagesEnd()
            }

            const start = handleY()
            mousePress(column, x, start)
            const steps = Math.ceil((data.down + 20) / 5)
            for (let i = 1; i <= steps; i++) {
                mouseMove(column, x, start + (data.down + 20) * i / steps, 10)
                track()
            }
            const release = start + 20 + (data.release ?? data.down)
            mouseMove(column, x, release, 10)
            wait(200)
            track()
            mouseRelease(column, x, release)
            // the rest is animated
            track()
            verify(biggestStep < 20, "moved by at most " + biggestStep + " at once")
            wait(400)
            if (data.down !== 60)
                fuzzyCompare(messagesEnd(), inputTop(log), 1)
        }

        function visibleRecentMessagesButtons() {
            const found = []
            const collect = item => {
                if (item.objectName === "recentMessagesButton" && item.visible)
                    found.push(item)
                for (let i = 0; i < item.children.length; ++i)
                    collect(item.children[i])
            }
            collect(column)
            return found
        }

        // The input leaves no room above it for the button: it shows over the
        // input, and gives way to the messages.
        function test_newMessagesUnderAFullyExpandedInputAreReachable() {
            waitForLayout()
            const collapsed = expandInput()
            tryCompare(input, "height", column.height)
            compare(visibleRecentMessagesButtons().length, 0, "nothing new")

            moduleOf(chatA).chatDetails.hasUnreadMessages = true
            tryVerify(() => visibleRecentMessagesButtons().length === 1)
            const button = visibleRecentMessagesButtons()[0]
            const toolBar = findChild(input, "statusChatInputToolBar")
            waitForRendering(column)
            verify(button.mapToItem(input, 0, 0).y > 0, "over the input")
            verify(button.mapToItem(input, 0, button.height).y <= toolBar.mapToItem(input, 0, 0).y,
                   "above the toolbar")

            mouseClick(button)
            tryCompare(input, "height", collapsed)
            verify(!input.expanded)
            compare(inputText(), "loaded", "the draft is kept")
            const log = findChild(messagesView, "chatLogView")
            tryVerify(() => log.atBottom)
            tryVerify(() => visibleRecentMessagesButtons().length === 0)
        }

        // With room above the input the button is there, not over the text
        function test_newMessagesUnderAPartlyExpandedInput() {
            waitForLayout()
            const handle = findChild(input, "statusChatInputHandle")
            const start = handle.mapToItem(column, handle.width / 2, handle.height / 2)
            mousePress(column, start.x, start.y)
            for (let i = 1; i <= 10; i++)
                mouseMove(column, start.x, start.y - 25 * i, 10)
            wait(200)
            mouseRelease(column, start.x, start.y - 250)
            wait(300)
            verify(input.height < column.height - 150)

            moduleOf(chatA).chatDetails.hasUnreadMessages = true
            tryVerify(() => visibleRecentMessagesButtons().length === 1)
            const button = visibleRecentMessagesButtons()[0]
            waitForRendering(column)
            verify(button.mapToItem(input, 0, button.height).y <= 0, "above the input")
        }

        function test_expandedInputCollapsesOnAChatSwitch() {
            expandInput()
            switchTo(chatB)
            tryCompare(input, "expanded", false)
        }

        function test_expandedInputCollapsesOnlyWhenTheMessageIsSent() {
            const collapsed = expandInput()

            column.rootStore.sendMessageHandler = () => false
            input.tryFinalizeMessage()
            compare(inputText(), "loaded")
            verify(input.expanded, "kept with the text that was not sent")

            column.rootStore.sendMessageHandler = () => true
            input.tryFinalizeMessage()
            compare(inputText(), "")
            verify(!input.expanded)
            tryCompare(input, "height", collapsed)
        }
    }
}
