import QtQuick
import QtTest
import StatusQ.Core.Theme
import AppLayouts.Chat.panels

Item {
    id: root
    width: 500
    height: 700

    property int parentHeight: 80

    Component {
        id: panelComponent
        NewThreadPanel {
            width: root.width
            height: root.height
            parentMessageText: "An existing message with more than fifty characters for the thread title"
            parentMessageContent: Rectangle {
                objectName: "parentMessageContent"
                height: root.parentHeight
            }
        }
    }
    Component { id: spyComponent; SignalSpy { signalName: "sendRequested" } }
    Component { id: stickerSpyComponent; SignalSpy { signalName: "stickerSendRequested" } }
    Component { id: gifSpyComponent; SignalSpy { signalName: "openGifPopupRequest" } }
    Component { id: paymentModalSpyComponent; SignalSpy { signalName: "openPaymentRequestModal" } }

    TestCase {
        name: "NewThreadPanel"
        when: windowShown

        function init() {
            root.parentHeight = 80
        }

        // A send with no attachments: (text, threadName, {fileUrlsAndSources: [], paymentRequests: []}).
        function compareSend(spy, text, threadName, index = 0) {
            const args = spy.signalArguments[index]
            compare(args[0], text)
            compare(args[1], threadName)
            compare(args[2].fileUrlsAndSources, [])
            compare(args[2].paymentRequests, [])
        }

        function makePanel(properties = {}) {
            const panel = createTemporaryObject(panelComponent, root, properties)
            verify(!!panel)
            return panel
        }

        function test_draftAndFocus() {
            const panel = makePanel()
            verify(findChild(panel, "parentMessageContent"))
            tryCompare(panel.chatInput.textInput, "activeFocus", true)
            verify(panel.chatInput.startNewThread)
            compare(findChild(panel.chatInput, "threadNameInput").item.placeholderText,
                    panel.parentMessageText.slice(0, 50))
            const toolBar = findChild(panel.chatInput, "statusChatInputToolBar")
            verify(!toolBar.threadButton.visible)
            verify(toolBar.imageButton.visible)
            verify(toolBar.stickersButton.visible)
            verify(toolBar.gifButton.visible)
            verify(!panel.chatInput.paymentRequestButtonVisible)
            panel.paymentRequestFeatureEnabled = true
            verify(panel.chatInput.paymentRequestButtonVisible)
            panel.areTestNetworksEnabled = true
            verify(!panel.chatInput.paymentRequestButtonVisible)
            compare(panel.threadName, panel.parentMessageText.slice(0, 50))
        }

        function test_threadNameFollowsNameInput() {
            const panel = makePanel()
            const nameInput = findChild(panel.chatInput, "threadNameInput")
            nameInput.item.text = "  Custom title "
            compare(panel.threadName, "Custom title")
            nameInput.item.text = ""
            compare(panel.threadName, panel.parentMessageText.slice(0, 50))
        }

        function test_threadModeSurvivesReset() {
            const panel = makePanel({initialText: "Message"})
            panel.chatInput.hideExtendedArea()
            verify(panel.chatInput.startNewThread)
            tryCompare(findChild(panel.chatInput, "threadNameInput"), "visible", true)
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.chatInput.tryFinalizeMessage()
            compareSend(spy, "Message", panel.parentMessageText.slice(0, 50))
        }

        function test_stickerEmitsIntentWithThreadName() {
            const panel = makePanel({initialThreadName: "Sticker thread"})
            const spy = createTemporaryObject(stickerSpyComponent, root, {target: panel})
            panel.pending = true
            panel.chatInput.stickerSelected("hash", "1", "url")
            compare(spy.count, 0)
            panel.pending = false
            panel.canPost = false
            panel.chatInput.stickerSelected("hash", "1", "url")
            compare(spy.count, 0)
            panel.canPost = true
            panel.chatInput.stickerSelected("hash", "1", "url")
            compare(spy.count, 1)
            compare(Array.from(spy.signalArguments[0]), ["hash", "1", "url", "Sticker thread"])
        }

        function test_imagesAloneCanBeSent() {
            const panel = makePanel()
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.chatInput.fileUrlsAndSources = ["file:///a.png", "file:///b.png"]
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
            const attachments = spy.signalArguments[0][2]
            compare(spy.signalArguments[0][0], "")
            compare(attachments.fileUrlsAndSources.map(url => url.toString()), ["file:///a.png", "file:///b.png"])
            compare(attachments.paymentRequests, [])
            compare(panel.chatInput.fileUrlsAndSources.length, 2)
        }

        function test_imagesAloneCanBeSentOnUntitledParent() {
            const panel = makePanel({parentMessageText: ""})
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.chatInput.fileUrlsAndSources = ["file:///a.png"]
            tryVerify(() => findChild(panel.chatInput, "statusChatInputToolBar").sendButton.enabled)
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
            compare(spy.signalArguments[0][1], "")
        }

        function test_paymentRequestsAreKeptByTheDraft() {
            const panel = makePanel({paymentRequestFeatureEnabled: true})
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            const modalSpy = createTemporaryObject(paymentModalSpyComponent, root, {target: panel})
            findChild(panel.chatInput, "statusChatInputToolBar").tokenButton.clicked()
            compare(modalSpy.count, 1)
            const addPaymentRequest = modalSpy.signalArguments[0][0]
            addPaymentRequest("0xabc", "100", "usdc", "USDC", "logo")
            addPaymentRequest("0xdef", "2", "eth", "ETH", "")
            const requests = findChild(panel, "newThreadPaymentRequests")
            compare(requests.count, 2)
            panel.chatInput.removePaymentRequestPreview(1)
            compare(requests.count, 1)
            verify(findChild(panel.chatInput, "statusChatInputToolBar").sendButton.enabled)

            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
            compare(spy.signalArguments[0][0], "")
            compare(spy.signalArguments[0][2].paymentRequests,
                    [{receiver: "0xabc", amount: "100", tokenKey: "usdc", symbol: "USDC", logoUri: "logo"}])
            compare(requests.count, 1)
        }

        function test_gifPopupRequestIsForwarded() {
            const panel = makePanel()
            const spy = createTemporaryObject(gifSpyComponent, root, {target: panel})
            findChild(panel.chatInput, "statusChatInputToolBar").gifButton.clicked()
            compare(spy.count, 1)
        }

        function test_inputHasNoOuterMargins() {
            const panel = makePanel()
            compare(panel.chatInput.x, 0)
            compare(panel.chatInput.width, panel.width)
            compare(panel.chatInput.y + panel.chatInput.height, panel.height)
        }

        function test_sendEmitsIntentAndPreservesDraft() {
            const panel = makePanel()
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 0)
            panel.chatInput.setText("First reply")
            findChild(panel.chatInput, "threadNameInput").item.text = "Custom title"
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
            compareSend(spy, "First reply", "Custom title")
            compare(panel.chatInput.getTextWithPublicKeys(), "First reply")
        }

        function test_pendingPreventsDuplicateSendAndEditing() {
            const panel = makePanel({initialText: "First reply", initialThreadName: "Custom title"})
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.pending = true
            verify(panel.chatInput.textInput.readOnly)
            verify(findChild(panel.chatInput, "threadNameInput").item.readOnly)
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 0)
            panel.pending = false
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
            compareSend(spy, "First reply", "Custom title")
        }

        function test_expandedInputStaysExpandedWhilePending() {
            const panel = makePanel({initialText: "First reply"})
            const collapsed = panel.chatInput.height
            mouseClick(findChild(panel.chatInput, "statusChatInputHandle"))
            tryVerify(() => panel.chatInput.height > collapsed)
            panel.pending = true
            verify(panel.chatInput.expanded)
            panel.pending = false
            verify(panel.chatInput.expanded)
        }

        function test_expandedInputCoversTheParentMessage() {
            const panel = makePanel({initialText: "First reply"})
            tryVerify(() => isRightAbove(panel, panel.chatInput))
            const content = findChild(panel, "parentMessageContent")
            const parentTop = content.mapToItem(panel, 0, 0).y
            const collapsed = panel.chatInput.height

            mouseClick(findChild(panel.chatInput, "statusChatInputHandle"))
            tryCompare(panel.chatInput, "height", panel.height)
            // the parent message keeps its place, under the input
            compare(content.mapToItem(panel, 0, 0).y, parentTop)
            compare(panel.chatInput.mapToItem(panel, 0, 0).y, 0)

            mouseClick(findChild(panel.chatInput, "statusChatInputHandle"))
            tryCompare(panel.chatInput, "height", collapsed)
            verify(isRightAbove(panel, panel.chatInput))
        }

        function test_errorIsVisibleAboveTheExpandedInput() {
            const panel = makePanel({initialText: "Retained reply"})
            mouseClick(findChild(panel.chatInput, "statusChatInputHandle"))
            tryCompare(panel.chatInput, "expansionProgress", 1)

            panel.error = "Couldn't create thread. Try again."
            const error = findChild(panel, "newThreadError")
            const inputTop = () => panel.chatInput.mapToItem(panel, 0, 0).y
            tryVerify(() => inputTop() > 0)
            tryVerify(() => error.mapToItem(panel, 0, 0).y >= 0
                            && error.mapToItem(panel, 0, error.height).y <= inputTop())
            compare(panel.chatInput.expanded, true)

            panel.error = ""
            tryVerify(() => inputTop() === 0)
        }

        function test_errorKeepsDraftAndAllowsRetry() {
            const panel = makePanel({initialText: "Retained reply", initialThreadName: "Retained title"})
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.pending = true
            panel.error = "Couldn't create thread. Try again."
            panel.pending = false
            const error = findChild(panel, "newThreadError")
            verify(error.visible)
            compare(error.text, panel.error)
            compare(panel.chatInput.getTextWithPublicKeys(), "Retained reply")
            compare(findChild(panel.chatInput, "threadNameInput").item.text, "Retained title")
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
        }

        function test_noPermissionPreventsSend() {
            const panel = makePanel({canPost: false})
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.chatInput.setText("First reply")
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 0)
            panel.canPost = true
            panel.chatInput.tryFinalizeMessage()
            compare(spy.count, 1)
        }

        function test_parentTitlePreservesLiteralText_data() {
            return [
                {tag: "html-and-entity", text: "<b>literal</b> &amp; value"},
                {tag: "literal-code", text: "vector<string> & value"},
                {tag: "prefix-limit", text: "<b>012345678901234567890123456789012345678901234567890123456789</b>"}
            ]
        }

        function test_parentTitlePreservesLiteralText(data) {
            const panel = makePanel({parentMessageText: data.text})
            const expected = data.text.slice(0, 50)
            compare(findChild(panel.chatInput, "threadNameInput").item.placeholderText, expected)
            const spy = createTemporaryObject(spyComponent, root, {target: panel})
            panel.chatInput.setText("First reply")
            panel.chatInput.tryFinalizeMessage()
            compareSend(spy, "First reply", expected)
        }

        function parentBottom(panel) {
            const content = findChild(panel, "parentMessageContent")
            return content.mapToItem(panel, 0, content.height).y
        }

        // The chat column's gap below its last message: list padding plus a row's bottom margin.
        function chatColumnGap(panel) {
            return panel.Theme.halfPadding + 2
        }

        function isRightAbove(panel, item, gap = chatColumnGap(panel)) {
            return item.mapToItem(panel, 0, 0).y - parentBottom(panel) === gap
        }

        function test_parentMessageSitsAboveInput() {
            const panel = makePanel()
            tryVerify(() => isRightAbove(panel, panel.chatInput))
            verify(findChild(panel, "parentMessageContent").mapToItem(panel, 0, 0).y > root.height / 2)

            panel.error = "Couldn't create thread. Try again."
            const error = findChild(panel, "newThreadError")
            tryVerify(() => isRightAbove(panel, error, chatColumnGap(panel) + panel.Theme.padding))
        }

        function test_tallParentShowsItsEnd() {
            root.parentHeight = 2000
            const panel = makePanel()
            tryVerify(() => isRightAbove(panel, panel.chatInput))

            root.parentHeight = 2500
            tryVerify(() => isRightAbove(panel, panel.chatInput))
        }

        function test_parentCanBeScrolledAboveTheExpandedInput_data() {
            return [{tag: "short", parentHeight: 80}, {tag: "tall", parentHeight: 2000}]
        }

        function test_parentCanBeScrolledAboveTheExpandedInput(data) {
            root.parentHeight = data.parentHeight
            const panel = makePanel({initialText: "First reply"})
            const input = panel.chatInput
            tryVerify(() => isRightAbove(panel, input))
            const flickable = findChild(panel, "newThreadParentScrollView").flickable
            const content = findChild(panel, "parentMessageContent")
            const parentEnd = () => content.mapToItem(panel, 0, content.height).y
            const inputTop = () => input.mapToItem(panel, 0, 0).y
            const gap = inputTop() - parentEnd()
            const before = parentEnd()

            const handle = findChild(input, "statusChatInputHandle")
            const start = handle.mapToItem(panel, handle.width / 2, handle.height / 2)
            const drag = up => {
                const y = handle.mapToItem(panel, 0, handle.height / 2).y
                mousePress(panel, start.x, y)
                for (let i = 1; i <= 10; i++)
                    mouseMove(panel, start.x, y - up * i / 10, 10)
                wait(200)
                mouseRelease(panel, start.x, y - up)
                wait(300)
            }
            drag(250)
            compare(parentEnd(), before, "covered, not moved")

            const touch = touchEvent(panel)
            for (let n = 0; n < 6; n++) {
                const from = inputTop() - 40
                touch.press(0, panel, 100, from).commit()
                for (let i = 1; i <= 8; i++) {
                    wait(16)
                    touch.move(0, panel, 100, from - 10 * i).commit()
                }
                wait(150)
                touch.release(0, panel, 100, from - 80).commit()
                tryVerify(() => !flickable.moving)
            }
            fuzzyCompare(inputTop() - parentEnd(), gap, 1)

            // stays there with the input
            drag(-80)
            fuzzyCompare(inputTop() - parentEnd(), gap, 1)
            input.collapse()
            tryVerify(() => isRightAbove(panel, input))
        }

        function test_tallParentKeepsUserScrollPosition() {
            root.parentHeight = 2000
            const panel = makePanel()
            const flickable = findChild(panel, "newThreadParentScrollView").contentItem
            tryVerify(() => flickable.contentY > 0)
            flickable.contentY = 0
            root.parentHeight = 2500
            wait(50)
            compare(flickable.contentY, 0)
        }
    }
}
