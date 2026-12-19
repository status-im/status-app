import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ.Core.Utils as SQUtils

import shared.status

Item {
    id: root

    width: 700
    height: 800

    Component {
        id: inputComponent

        StatusChatInput {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            usersModel: ListModel {}
            expandable: true
            maximumInputHeight: 400
        }
    }

    Component {
        id: plainInputComponent

        StatusChatInput {
            width: 700
            usersModel: ListModel {}
        }
    }

    // What an expanded input covers, e.g. the messages
    Component {
        id: contentBelowComponent

        Flickable {
            anchors.fill: parent
            z: -1
            contentHeight: 3000
            contentY: 1000
        }
    }

    SignalSpy {
        id: sendSpy
        signalName: "sendMessageRequested"
    }

    TestCase {
        name: "StatusChatInputExpand"
        when: windowShown

        property StatusChatInput input: null
        property Item handle: null
        property Item scrollView: null

        function init() {
            input = createTemporaryObject(inputComponent, root)
            handle = findChild(input, "statusChatInputHandle")
            verify(handle)
            scrollView = input.textInput
            while (scrollView && scrollView.ensureVisible === undefined)
                scrollView = scrollView.parent
            verify(scrollView)
            settle()
        }

        function cleanup() {
            sendSpy.target = null
            sendSpy.clear()
        }

        // Heights are final: layouts polished, no animation running
        function settle() {
            let last = -1
            tryVerify(() => {
                const same = last === input.height
                last = input.height
                return same && !isPolishScheduled(input.contentItem)
            })
            // the height animation, ThemeUtils.AnimationDuration.Default
            wait(300)
        }

        function lines(count) {
            return Array(count).fill("line").join("\n")
        }

        function setLines(count) {
            input.textInput.text = lines(count)
            settle()
        }

        function tapHandle() {
            mouseClick(handle)
            settle()
        }

        // Positive `up` drags upwards. The handle moves along with the mouse,
        // which stops before the release: not a swipe.
        function dragHandle(up, release = true) {
            const start = handle.mapToItem(root, handle.width / 2, handle.height / 2)
            const steps = 10
            mousePress(root, start.x, start.y)
            for (let i = 1; i <= steps; i++)
                mouseMove(root, start.x, start.y - up * i / steps, 10)
            if (release)
                releaseAfterAStop(start.x, start.y - up)
        }

        function releaseAfterAStop(x, y) {
            wait(200)
            mouseRelease(root, x, y)
            settle()
        }

        // A short and fast move, released in motion
        function swipeHandle(up) {
            const start = handle.mapToItem(root, handle.width / 2, handle.height / 2)
            const steps = 4
            mousePress(root, start.x, start.y)
            for (let i = 1; i <= steps; i++)
                mouseMove(root, start.x, start.y - up * i / steps, 10)
            mouseRelease(root, start.x, start.y - up)
            settle()
        }

        function test_notExpandableKeepsTheOldLimits() {
            const plain = createTemporaryObject(plainInputComponent, root)
            compare(findChild(plain, "statusChatInputHandle").visible, false)

            plain.textInput.text = lines(50)
            const toolBar = findChild(plain, "statusChatInputToolBar")
            tryVerify(() => plain.height > 200 && plain.height < 200 + toolBar.height + 20)
            compare(plain.restingHeight, plain.height)
            compare(plain.expansionProgress, 0)
            compare(findChild(plain, "statusChatInputScrim").visible, false)
        }

        function test_handleDoesNotMakeTheInputTaller() {
            const plain = createTemporaryObject(plainInputComponent, root)
            tryVerify(() => plain.height > 0)
            tryCompare(input, "height", plain.height)
        }

        function test_growsWithTheTextUpToTheMaximum() {
            const oneLine = input.height
            setLines(4)
            verify(input.height > oneLine)
            verify(input.height < 400)

            setLines(60)
            compare(input.height, 400)
            compare(input.expanded, false)
            verify(scrollView.flickable.contentHeight > scrollView.height)
        }

        function test_tapTogglesExpanded() {
            const collapsed = input.height

            tapHandle()
            compare(input.expanded, true)
            compare(input.height, 400)

            tapHandle()
            compare(input.expanded, false)
            compare(input.height, collapsed)
        }

        function test_handleDoesNotTakeFocus_data() {
            return [{tag: "tap", drag: false}, {tag: "drag", drag: true}]
        }

        function test_handleDoesNotTakeFocus(data) {
            input.textInput.forceActiveFocus()
            if (data.drag)
                dragHandle(300)
            else
                tapHandle()
            compare(input.expanded, true)
            verify(input.textInput.activeFocus)
        }

        function test_dragFollowsThePointerAndSnaps_data() {
            return [
                {tag: "past half", part: 0.8, expanded: true},
                {tag: "before half", part: 0.3, expanded: false}
            ]
        }

        function test_dragFollowsThePointerAndSnaps(data) {
            const collapsed = input.height
            const range = 400 - collapsed

            dragHandle(range * data.part, false)
            verify(input.height > collapsed)
            verify(input.height < 400)
            // the distance before the drag is recognized is not followed
            fuzzyCompare(input.height, collapsed + range * data.part, 30)

            releaseAfterAStop(root.width / 2, root.height - input.height)
            compare(input.expanded, data.expanded)
            compare(input.height, data.expanded ? 400 : collapsed)
        }

        function test_dragDownCollapses() {
            const collapsed = input.height
            tapHandle()
            dragHandle(-(400 - collapsed))
            compare(input.expanded, false)
            compare(input.height, collapsed)
        }

        function test_dragIsLimited() {
            const collapsed = input.height
            dragHandle(700, false)
            compare(input.height, 400)
            releaseAfterAStop(root.width / 2, 10)
            compare(input.height, 400)

            dragHandle(-390)
            compare(input.height, collapsed)
        }

        function test_interruptedDragKeepsTheLastState() {
            const collapsed = input.height
            dragHandle(300, false)
            verify(input.height > collapsed)
            input.enabled = false
            settle()
            compare(input.expanded, false)
            compare(input.height, collapsed)
            mouseRelease(root, root.width / 2, root.height / 2)
            input.enabled = true
            settle()
            compare(input.height, collapsed)
        }

        function caretVisible() {
            const caret = input.textInput.cursorRectangle
            const top = scrollView.flickable.contentY
            return caret.y >= top && caret.y + caret.height <= top + scrollView.height
        }

        function test_anyTextCanBeMinimized_data() {
            return [
                {tag: "tall text, tap", lines: 60, drag: false},
                {tag: "tall text, drag", lines: 60, drag: true},
                {tag: "few lines, drag", lines: 6, drag: true},
                {tag: "two lines, drag", lines: 2, drag: true}
            ]
        }

        function test_anyTextCanBeMinimized(data) {
            const oneLine = input.height
            input.textInput.forceActiveFocus()
            setLines(data.lines)
            input.textInput.cursorPosition = input.textInput.length
            const fitText = input.height
            verify(fitText > oneLine)

            if (data.drag)
                dragHandle(-(fitText - oneLine) - 20)
            else
                tapHandle()
            compare(input.minimized, true)
            compare(input.height, oneLine)
            verify(caretVisible())
            verify(input.textInput.activeFocus)

            tapHandle()
            compare(input.minimized, false)
            compare(input.height, 400)
        }

        function test_tapMinimizesExpandedInput() {
            const oneLine = input.height
            setLines(6)
            tapHandle()
            compare(input.height, 400)
            tapHandle()
            compare(input.minimized, true)
            compare(input.height, oneLine)
        }

        function test_dragSnapsToTheClosestHeight_data() {
            // the text is 6 lines tall, parts of the way to the next height
            return [
                {tag: "a bit down", down: 0.2, height: "text"},
                {tag: "down", down: 0.9, height: "line"},
                {tag: "a bit up", up: 0.2, height: "text"},
                {tag: "up", up: 0.9, height: "maximum"}
            ]
        }

        function test_dragSnapsToTheClosestHeight(data) {
            const oneLine = input.height
            setLines(6)
            const fitText = input.height

            if (data.down)
                dragHandle(-(fitText - oneLine) * data.down - 5)
            else
                dragHandle((400 - fitText) * data.up + 5)
            compare(input.height, {text: fitText, line: oneLine, maximum: 400}[data.height])
            compare(input.minimized, data.height === "line")
            compare(input.expanded, data.height === "maximum")
        }

        function test_swipeGoesToTheNextHeight_data() {
            // the text is 6 lines tall; each swipe is shorter than half of
            // the way to the next height
            return [
                {tag: "up from the text", from: "text", up: 30, height: "maximum"},
                {tag: "down from the text", from: "text", up: -30, height: "line"},
                {tag: "down from the maximum", from: "maximum", up: -30, height: "text"},
                {tag: "up from a line", from: "line", up: 30, height: "text"}
            ]
        }

        function test_swipeGoesToTheNextHeight(data) {
            const oneLine = input.height
            input.maximumExpandedHeight = 700
            setLines(6)
            const heights = {text: input.height, line: oneLine, maximum: 700}
            if (data.from === "maximum")
                tapHandle()
            else if (data.from === "line")
                dragHandle(-(heights.text - oneLine))
            compare(input.height, heights[data.from])

            swipeHandle(data.up)
            compare(input.height, heights[data.height])
            compare(input.minimized, data.height === "line")
            compare(input.expanded, data.height === "maximum")
        }

        function test_handleExpandsBeyondTheTypingLimit() {
            input.maximumExpandedHeight = 700
            setLines(60)
            compare(input.height, 400)
            compare(input.expanded, false)

            tapHandle()
            compare(input.expanded, true)
            compare(input.height, 700)
            tapHandle()
            compare(input.minimized, true)
        }

        function test_expandedCoversWhatIsAbove() {
            input.maximumExpandedHeight = 700
            setLines(6)
            const fitText = input.height
            const scrim = findChild(input, "statusChatInputScrim")
            compare(input.restingHeight, fitText)
            compare(input.expansionProgress, 0)
            compare(scrim.visible, false)

            dragHandle((700 - fitText) * 0.8, false)
            compare(input.restingHeight, fitText)
            fuzzyCompare(input.expansionProgress, 0.8, 0.1)
            verify(scrim.visible)
            fuzzyCompare(scrim.opacity, input.expansionProgress, 0.01)
            // from the input's top up to where it may reach
            compare(scrim.mapToItem(input, 0, 0).y, input.height - 700)
            compare(scrim.height, 700 - input.height)

            releaseAfterAStop(root.width / 2, root.height - input.height)
            compare(input.height, 700)
            compare(input.restingHeight, fitText)
            compare(input.expansionProgress, 1)
            compare(scrim.visible, false)
        }

        // A finger, as on a phone: touch is delivered on its own way
        function touchDragHandle(up, stopFirst) {
            const start = handle.mapToItem(root, handle.width / 2, handle.height / 2)
            const steps = 6
            const touch = touchEvent(root)
            touch.press(0, root, start.x, start.y).commit()
            for (let i = 1; i <= steps; i++) {
                wait(10)
                touch.move(0, root, start.x, start.y - up * i / steps).commit()
            }
            if (stopFirst)
                wait(200)
            touch.release(0, root, start.x, start.y - up).commit()
            settle()
        }

        function test_gesturesDoNotReachWhatTheInputCovers_data() {
            return [
                {tag: "swipe down", up: -60, stopFirst: false},
                {tag: "slow drag down", up: -500, stopFirst: true},
                {tag: "tap", tap: true}
            ]
        }

        function test_gesturesDoNotReachWhatTheInputCovers(data) {
            const below = createTemporaryObject(contentBelowComponent, root)
            input.maximumExpandedHeight = 700
            tapHandle()
            compare(input.height, 700)

            if (data.tap) {
                const centre = handle.mapToItem(root, handle.width / 2, handle.height / 2)
                touchEvent(root).press(0, root, centre.x, centre.y).commit()
                    .release(0, root, centre.x, centre.y).commit()
                settle()
            } else {
                touchDragHandle(data.up, data.stopFirst)
            }
            compare(input.expanded, false)
            compare(below.contentY, 1000)
            compare(below.moving, false)
        }

        function test_minimizedRestsAtItsHeight() {
            const oneLine = input.height
            setLines(6)
            tapHandle()
            tapHandle()
            compare(input.minimized, true)
            compare(input.restingHeight, oneLine)
            compare(input.expansionProgress, 0)
        }

        function test_minimizedStaysMinimizedWhileTyping() {
            const oneLine = input.height
            input.textInput.forceActiveFocus()
            setLines(60)
            tapHandle()

            input.textInput.cursorPosition = input.textInput.length
            input.textInput.insert(input.textInput.length, "\nmore\nlines")
            settle()
            compare(input.height, oneLine)
            input.textInput.cursorPosition = input.textInput.length
            verify(caretVisible())
        }

        function test_growsAgainOnceTheTextFitsInALine() {
            setLines(60)
            tapHandle()
            compare(input.minimized, true)

            input.clear()
            settle()
            compare(input.minimized, false)
            const oneLine = input.height
            setLines(4)
            verify(input.height > oneLine)
        }

        function test_minimizedKeepsTheOtherRows() {
            input.showReplyArea("Alice", "", "red", "Hello", {}, 1, "", "", 0, null, null)
            settle()
            const oneLine = input.height
            setLines(60)
            tapHandle()
            compare(input.height, oneLine)
        }

        function test_minimizedIgnoresTheMaximum() {
            const oneLine = input.height
            setLines(60)
            tapHandle()
            for (const maximum of [20, 250, 400]) {
                input.maximumInputHeight = maximum
                settle()
                compare(input.minimized, true)
                compare(input.height, oneLine)
            }
        }

        function test_collapseRestoresTheHeightOfTheText() {
            setLines(60)
            tapHandle()
            input.collapse()
            compare(input.minimized, false)
            compare(input.implicitHeight, 400)
        }

        function test_expandedStaysExpandedWhileTyping() {
            tapHandle()
            for (const count of [1, 10, 60, 2]) {
                setLines(count)
                compare(input.height, 400)
            }
            tapHandle()
            verify(input.height < 400)
        }

        function test_maximumChangesWhileExpanded() {
            tapHandle()
            input.maximumInputHeight = 250 // the keyboard opens
            settle()
            compare(input.height, 250)
            compare(input.expanded, true)
            input.maximumInputHeight = 400
            settle()
            compare(input.height, 400)
        }

        function test_defaultMaximumIsHalfOfTheWindow() {
            const plain = createTemporaryObject(plainInputComponent, root)
            compare(plain.maximumInputHeight, root.Window.height / 2)
            compare(plain.maximumExpandedHeight, plain.maximumInputHeight)
        }

        function test_twoLinesFitInALowViewport() {
            input.maximumInputHeight = 20
            setLines(30)
            const lineHeight = input.textInput.cursorRectangle.height
            verify(scrollView.height >= 2 * lineHeight)
            verify(scrollView.height < 5 * lineHeight)

            tapHandle()
            compare(input.expanded, false)
        }

        function test_otherRowsTakeSpaceFromTheText() {
            setLines(60)
            const textHeight = scrollView.height
            input.showReplyArea("Alice", "", "red", "Hello", {}, 1, "", "", 0, null, null)
            settle()
            compare(input.height, 400)
            verify(scrollView.height < textHeight)

            const reply = scrollView.height
            input.fileUrlsAndSources = [Qt.resolvedUrl("a.png")]
            settle()
            compare(input.height, 400)
            verify(scrollView.height < reply)

            const toolBar = findChild(input, "statusChatInputToolBar")
            const bottom = toolBar.mapToItem(input, 0, toolBar.height).y
            verify(bottom <= input.height)
        }

        function test_caretStaysVisibleWhenCollapsing() {
            input.maximumInputHeight = 700
            settle()
            setLines(25)
            input.textInput.forceActiveFocus()
            input.textInput.cursorPosition = input.textInput.length
            settle()
            verify(caretVisible())
            input.maximumInputHeight = 250
            settle()
            verify(caretVisible())
        }

        function test_editCollapsesAndHasTheSameLimit() {
            tapHandle()
            input.isEdit = true
            settle()
            compare(input.expanded, false)
            setLines(60)
            compare(input.height, 400)
            compare(handle.visible, true)

            input.clear()
            settle()
            tapHandle()
            compare(input.height, 400)
            input.isEdit = false
            settle()
            compare(input.expanded, false)
        }

        function test_collapseIsImmediate() {
            const collapsed = input.height
            tapHandle()
            input.collapse()
            compare(input.implicitHeight, collapsed)
        }

        function test_sendAloneDoesNotCollapse() {
            sendSpy.target = input
            input.textInput.text = "hello"
            tapHandle()
            input.tryFinalizeMessage()
            compare(sendSpy.count, 1)
            settle()
            // the host decides: it knows whether the message was sent
            compare(input.expanded, true)
        }

        function test_readOnlyKeepsTheHeight() {
            tapHandle()
            input.textInput.readOnly = true
            settle()
            compare(input.height, 400)
            tapHandle()
            compare(input.expanded, true)
        }

        function test_clickBelowTheTextFocusesIt() {
            tapHandle()
            root.forceActiveFocus()
            verify(!input.textInput.activeFocus)
            mouseClick(scrollView, scrollView.width / 2, scrollView.height - 5)
            verify(input.textInput.activeFocus)
        }

        function test_suggestionsHeightIsLimited() {
            input.maximumSuggestionsHeight = 50
            const box = findChild(input, "suggestionsBox")
            verify(box.height <= 50)
        }
    }
}
