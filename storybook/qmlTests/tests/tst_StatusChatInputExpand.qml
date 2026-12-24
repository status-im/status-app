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

    // Takes a gesture over once it is long enough
    Component {
        id: takeOverComponent

        Item {
            readonly property alias active: takeOverHandler.active

            anchors.fill: parent
            z: 1

            DragHandler {
                id: takeOverHandler
                target: null
                dragThreshold: 200
                grabPermissions: PointerHandler.CanTakeOverFromAnything
            }
        }
    }

    Component {
        id: tapAreaComponent

        MouseArea {
            property int taps: 0

            anchors.fill: parent
            z: -1
            onClicked: taps++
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
                dragHandle(440)
            else
                tapHandle()
            compare(input.expanded, true)
            verify(input.textInput.activeFocus)
        }

        function test_dragStaysWhereReleased_data() {
            return [
                {tag: "up", part: 0.8},
                {tag: "a bit up", part: 0.3}
            ]
        }

        function test_dragStaysWhereReleased(data) {
            const collapsed = input.height
            const range = 400 - collapsed

            dragHandle(range * data.part, false)
            const height = input.height
            // the distance before the drag is recognized is not followed
            fuzzyCompare(height, collapsed + range * data.part, 30)

            releaseAfterAStop(root.width / 2, root.height - collapsed - range * data.part + 10)
            fuzzyCompare(input.height, height, 1)
            compare(input.expanded, false)
            compare(input.minimized, false)
        }

        function test_dragDownCollapses() {
            const collapsed = input.height
            tapHandle()
            dragHandle(-440)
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

        function test_dragTakenOverRestoresTheHeight() {
            const other = createTemporaryObject(takeOverComponent, root)
            input.maximumExpandedHeight = 700
            const before = input.height
            const start = handle.mapToItem(root, handle.width / 2, handle.height / 2)
            const touch = touchEvent(root)
            touch.press(0, root, start.x, start.y).commit()
            let highest = before
            let y = start.y
            while (!other.active && y > start.y - 400) {
                wait(10)
                y -= 25
                touch.move(0, root, start.x, y).commit()
                highest = Math.max(highest, input.height)
            }
            verify(highest > before + 50, "dragged first")
            verify(other.active, "then taken over")
            settle()
            compare(input.height, before)
            touch.release(0, root, start.x, y).commit()
            settle()
            compare(input.height, before)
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
                dragHandle(-(fitText - oneLine) - 60)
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

        // Released exactly at the given height, from wherever the input is
        function dragTo(height) {
            const start = handle.mapToItem(root, handle.width / 2, handle.height / 2)
            const threshold = Application.styleHints.startDragDistance + 1
            const direction = height > input.height ? -1 : 1
            const distance = input.height - height
            mousePress(root, start.x, start.y)
            mouseMove(root, start.x, start.y + direction * threshold, 10)
            for (let i = 1; i <= 10; i++)
                mouseMove(root, start.x, start.y + direction * threshold + distance * i / 10, 10)
            wait(200)
            mouseRelease(root, start.x, start.y + direction * threshold + distance)
            settle()
        }

        function test_dragSetsAnyHeight_data() {
            return [
                {tag: "taller than the text", height: 330},
                {tag: "above the typing limit", height: 550},
                {tag: "shorter than the text", less: 50}
            ]
        }

        function test_dragSetsAnyHeight(data) {
            input.maximumExpandedHeight = 700
            setLines(6)
            const fitText = input.height
            const height = data.height ?? fitText - data.less

            dragTo(height)
            fuzzyCompare(input.height, height, 1)
            compare(input.expanded, false)
            compare(input.minimized, false)
            compare(input.restingHeight, Math.min(fitText, input.height))
        }

        function test_dragCloseToTheTextFollowsItAgain() {
            setLines(6)
            const fitText = input.height
            tapHandle()
            dragTo(fitText + 5)
            compare(input.height, fitText)
            setLines(3)
            verify(input.height < fitText)
        }

        function test_dragToTheEnds() {
            const oneLine = input.height
            setLines(6)
            dragTo(400)
            compare(input.expanded, true)
            dragTo(oneLine - 40)
            compare(input.minimized, true)
            compare(input.height, oneLine)
        }

        function appendLines(count) {
            input.textInput.cursorPosition = input.textInput.length
            input.textInput.insert(input.textInput.length, "\nline".repeat(count))
            settle()
        }

        // It is the text that it was shrunk or stretched with that counts
        function test_setHeightGrowsWhileTyping_data() {
            return [
                {tag: "shorter than the text", less: 50, count: 2, grows: 2},
                {tag: "taller than the text, still fits", more: 100, count: 2, grows: 0},
                {tag: "up to the limit", less: 50, count: 40, limit: true},
                {tag: "above the limit", height: 550, count: 60, grows: 0}
            ]
        }

        function test_setHeightGrowsWhileTyping(data) {
            input.maximumExpandedHeight = 700
            input.textInput.forceActiveFocus()
            setLines(6)
            const lineHeight = input.textInput.cursorRectangle.height
            const fitText = input.height
            dragTo(data.height ?? fitText + (data.more ?? 0) - (data.less ?? 0))
            const height = input.height

            appendLines(data.count)
            if (data.limit)
                compare(input.height, 400)
            else
                fuzzyCompare(input.height, height + data.grows * lineHeight, 2)
            verify(caretVisible())

            // and back
            setLines(6)
            fuzzyCompare(input.height, height, 1)
        }

        function test_tallerHeightGrowsOnceTheTextDoesNotFit() {
            setLines(4)
            const fitText = input.height
            dragTo(fitText + 30)
            const height = input.height
            appendLines(5)
            verify(input.height > height)
            const grown = input.height

            input.collapse()
            settle()
            compare(input.height, grown)
        }

        function test_shrunkHeightFollowsAShorterTextAgain() {
            setLines(8)
            const fitText = input.height
            dragTo(fitText - 60)
            const height = input.height
            setLines(2)
            verify(input.height < height)
            setLines(8)
            compare(input.height, fitText)
        }

        function test_setHeightSurvivesTheKeyboard() {
            input.maximumExpandedHeight = 700
            setLines(6)
            dragTo(550)
            const height = input.height
            input.maximumInputHeight = 200
            input.maximumExpandedHeight = 350
            settle()
            compare(input.height, 350)
            input.maximumInputHeight = 400
            input.maximumExpandedHeight = 700
            settle()
            compare(input.height, height)
        }

        function test_setHeightMakesPlaceForOtherRows() {
            setLines(6)
            dragTo(input.height - 50)
            // without the margins: the handle takes a part of them when there
            // is nothing between it and the text
            const visibleText = () => scrollView.height - scrollView.flickable.topMargin
                                    - scrollView.flickable.bottomMargin
            const before = visibleText()
            input.showReplyArea("Alice", "", "red", "Hello", {}, 1, "", "", 0, null, null)
            settle()
            fuzzyCompare(visibleText(), before, 1)
        }

        function test_collapseAndTapFromASetHeight() {
            input.maximumExpandedHeight = 700
            setLines(6)
            const fitText = input.height
            dragTo(500)
            tapHandle()
            compare(input.height, 700)

            dragTo(500)
            input.collapse()
            compare(input.implicitHeight, fitText)
        }

        function test_swipe_data() {
            // the text is 6 lines tall; a swipe up goes all the way, a swipe
            // down stops at the text
            return [
                {tag: "up from the text", from: "text", up: 30, height: "maximum"},
                {tag: "down from the text", from: "text", up: -30, height: "line"},
                {tag: "down from the maximum", from: "maximum", up: -30, height: "text"},
                {tag: "far down from the maximum", from: "maximum", up: -560, height: "text"},
                {tag: "up from a line", from: "line", up: 30, height: "maximum"},
                {tag: "down from above the text", from: "above", up: -30, height: "text"},
                {tag: "up from above the text", from: "above", up: 30, height: "maximum"},
                {tag: "down from below the text", from: "below", up: -30, height: "line"}
            ]
        }

        function test_swipe(data) {
            const oneLine = input.height
            input.maximumExpandedHeight = 700
            setLines(6)
            const heights = {text: input.height, line: oneLine, maximum: 700,
                             above: 500, below: input.height - 50}
            if (data.from !== "text")
                dragTo(heights[data.from])
            fuzzyCompare(input.height, heights[data.from], 1)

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

            mouseMove(root, root.width / 2, 10)
            releaseAfterAStop(root.width / 2, 10)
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

        // From a point of the item, by touch
        function touchDrag(item, x, y, dx, dy, stopFirst) {
            const start = item.mapToItem(root, x, y)
            const steps = 6
            const touch = touchEvent(root)
            touch.press(0, root, start.x, start.y).commit()
            for (let i = 1; i <= steps; i++) {
                wait(10)
                touch.move(0, root, start.x + dx * i / steps, start.y + dy * i / steps).commit()
            }
            if (stopFirst)
                wait(200)
            touch.release(0, root, start.x + dx, start.y + dy).commit()
            settle()
        }

        function test_fingerResizesFromAnywhere_data() {
            return [
                {tag: "text", item: "text"},
                {tag: "focused text", item: "text", focus: true},
                {tag: "below the text", item: "text", expanded: true, dy: 60, height: "text"},
                {tag: "text, swipe down", item: "text", dy: 60, height: "line"},
                {tag: "text, slow", item: "text", dy: -120, slow: true},
                {tag: "text, slow, shrinking", item: "text", dy: 60, slow: true},
                {tag: "toolbar", item: "statusChatInputToolBar"},
                {tag: "reply", item: "statusChatInputReplyArea", reply: true},
                {tag: "handle", item: "statusChatInputHandle"}
            ]
        }

        function test_fingerResizesFromAnywhere(data) {
            const oneLine = input.height
            input.dragAnywhere = true
            input.maximumExpandedHeight = 700
            if (data.reply)
                input.showReplyArea("Alice", "", "red", "Hello", {}, 1, "", "", 0, null, null)
            setLines(6)
            const heights = {text: input.height, line: oneLine, maximum: 700}
            if (data.expanded)
                tapHandle()
            if (data.focus)
                input.textInput.forceActiveFocus()
            const before = input.height
            const focused = input.textInput.activeFocus

            const item = data.item === "text" ? scrollView : findChild(input, data.item)
            verify(item)
            const dy = data.dy ?? -60
            touchDrag(item, item.width / 2, data.expanded ? item.height - 10 : item.height / 2,
                      0, dy, !!data.slow)
            if (data.slow) {
                fuzzyCompare(input.height, before - dy, 45)
                compare(input.expanded, false)
            } else {
                compare(input.height, heights[data.height ?? "maximum"])
            }
            compare(input.textInput.selectedText, "")
            // the keyboard doesn't open for a drag
            compare(input.textInput.activeFocus, focused)
        }

        function test_fingerScrollsATextThatDoesNotFit_data() {
            return [{tag: "finger only"}, {tag: "a mouse left over the text", mouse: true}]
        }

        function test_fingerScrollsATextThatDoesNotFit(data) {
            input.dragAnywhere = true
            input.maximumExpandedHeight = 700
            setLines(60)
            scrollView.flickable.contentY = 300
            settle()
            compare(input.height, 400)
            const mouse = data.mouse ? scrollView.mapToItem(root, 200, 100) : Qt.point(1, 1)
            mouseMove(root, mouse.x, mouse.y)

            touchDrag(scrollView, 100, scrollView.height / 2, 0, -80, true)
            compare(input.height, 400)
            verify(scrollView.flickable.contentY > 300)

            // other parts still resize
            touchDrag(findChild(input, "statusChatInputToolBar"), 100, 10, 0, -60, false)
            compare(input.expanded, true)
        }

        function test_fingerGesturesThatDoNotResize_data() {
            return [
                {tag: "horizontal over the text", dx: 120, dy: 10},
                {tag: "horizontal over the toolbar", dx: -120, dy: 10, toolBar: true},
                {tag: "disabled", dx: 0, dy: -60, disabled: true}
            ]
        }

        function test_fingerGesturesThatDoNotResize(data) {
            input.dragAnywhere = !data.disabled
            setLines(6)
            const before = input.height
            const item = data.toolBar ? findChild(input, "statusChatInputToolBar") : scrollView
            touchDrag(item, item.width / 2, item.height / 2, data.dx, data.dy, false)
            compare(input.height, before)
            compare(input.minimized, false)
            compare(input.expanded, false)
        }

        function test_fingerFocuses_data() {
            return [
                {tag: "tap on the text", y: 15},
                {tag: "tap below the text", y: 200},
                {tag: "long press", y: 15, hold: 400}
            ]
        }

        function test_fingerFocuses(data) {
            input.dragAnywhere = true
            tapHandle()
            root.forceActiveFocus()
            verify(!input.textInput.activeFocus)
            const at = scrollView.mapToItem(root, 60, data.y)
            const touch = touchEvent(root)
            touch.press(0, root, at.x, at.y).commit()
            if (data.hold) {
                wait(data.hold)
                verify(input.textInput.activeFocus)
            }
            touch.release(0, root, at.x, at.y).commit()
            tryVerify(() => input.textInput.activeFocus)
        }

        function test_mouseSelectsText_data() {
            return [
                {tag: "desktop", dragAnywhere: false},
                {tag: "connected to a phone", dragAnywhere: true},
                {tag: "from below the text", dragAnywhere: false, expanded: true}
            ]
        }

        function test_mouseSelectsText(data) {
            input.dragAnywhere = data.dragAnywhere
            setLines(6)
            if (data.expanded)
                tapHandle()
            const before = input.height
            const start = scrollView.mapToItem(root, 30, data.expanded ? scrollView.height - 10 : 40)
            const dy = data.expanded ? 40 - scrollView.height : 60
            mouseMove(root, start.x, start.y)
            mousePress(root, start.x, start.y)
            for (let i = 1; i <= 5; i++)
                mouseMove(root, start.x + 4 * i, start.y + dy * i / 5, 10)
            mouseRelease(root, start.x + 20, start.y + dy)
            settle()
            verify(input.textInput.selectedText.length > 0)
            compare(input.height, before)
        }

        // Over a text the mouse selects instead, see test_mouseSelectsText
        function test_mouseResizesFromOutsideTheText_data() {
            return [
                {tag: "toolbar", item: "statusChatInputToolBar", text: true},
                {tag: "toolbar, down", item: "statusChatInputToolBar", text: true, up: -60},
                {tag: "toolbar, up over the text", item: "statusChatInputToolBar", text: true, top: true},
                {tag: "reply", item: "statusChatInputReplyArea", text: true, reply: true},
                {tag: "empty input"},
                {tag: "empty input, focused", focus: true},
                {tag: "empty input, connected to a phone", dragAnywhere: true}
            ]
        }

        function test_mouseResizesFromOutsideTheText(data) {
            input.dragAnywhere = !!data.dragAnywhere
            input.maximumExpandedHeight = 700
            if (data.reply)
                input.showReplyArea("Alice", "", "red", "Hello", {}, 1, "", "", 0, null, null)
            if (data.text)
                setLines(6)
            if (data.focus)
                input.textInput.forceActiveFocus()
            settle()
            const before = input.height

            const item = data.item ? findChild(input, data.item) : scrollView
            verify(item)
            const up = data.up ?? 120
            const start = item.mapToItem(root, item.width / 2, data.top ? 1 : item.height / 2)
            mouseMove(root, start.x, start.y)
            mousePress(root, start.x, start.y)
            for (let i = 1; i <= 20; i++)
                mouseMove(root, start.x, start.y - up * i / 20, 10)
            releaseAfterAStop(start.x, start.y - up)
            fuzzyCompare(input.height, before + up, 20)
            compare(input.textInput.selectedText, "")

            // still a place to type in
            mouseClick(scrollView)
            verify(input.textInput.activeFocus)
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

        function test_minimizedGrowsWhileTyping() {
            const oneLine = input.height
            input.textInput.forceActiveFocus()
            setLines(60)
            tapHandle()
            compare(input.height, oneLine)

            const lineHeight = input.textInput.cursorRectangle.height
            appendLines(2)
            fuzzyCompare(input.height, oneLine + 2 * lineHeight, 2)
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

        // What the host lays out changes only together with the top edge
        function test_restingHeightWhileExpanded() {
            const oneLine = input.height
            input.maximumInputHeight = 400
            input.maximumExpandedHeight = 300
            setLines(5)
            const fitText = input.height
            compare(input.restingHeight, fitText)

            // a single line and back up past the text
            tapHandle()
            tapHandle()
            compare(input.height, oneLine)
            compare(input.restingHeight, oneLine)
            tapHandle()
            compare(input.height, 400)
            compare(input.restingHeight, fitText)

            // a keyboard that comes and goes
            setLines(8)
            compare(input.restingHeight, fitText)
            input.maximumInputHeight = 250
            settle()
            verify(input.restingHeight <= input.height)
            input.maximumInputHeight = 400
            settle()
            compare(input.height, 400)
            compare(input.restingHeight, fitText)
        }

        // The top edge got lower by itself, e.g. as a keyboard opened, and the
        // text grows up to it
        function test_restingHeightWithATextGrowingUpToALoweredEdge() {
            input.maximumInputHeight = 400
            input.maximumExpandedHeight = 500
            const oneLine = input.height
            tapHandle()
            compare(input.height, 500)

            input.maximumInputHeight = 250
            input.maximumExpandedHeight = 250
            settle()
            compare(input.height, 250)
            for (let count = 2; count < 15; count++) {
                setLines(count)
                compare(input.height, 250)
                compare(input.restingHeight, oneLine)
            }

            // back to the text by hand, all of it is laid out for
            tapHandle()
            tapHandle()
            input.collapse()
            compare(input.restingHeight, input.height)
        }

        function test_restingHeightFollowsTheTopEdge() {
            input.maximumInputHeight = 400
            input.maximumExpandedHeight = 600
            const oneLine = input.height
            compare(input.restingHeight, oneLine)

            // set by hand, with room for more lines
            dragHandle(100)
            const height = input.height
            verify(height > oneLine + 40)
            compare(input.restingHeight, oneLine)

            setLines(3)
            compare(input.height, height)
            compare(input.restingHeight, oneLine)

            // the text doesn't fit any more and pushes the edge up
            let count = 3
            while (input.height === height && count < 20)
                setLines(++count)
            verify(input.height > height)
            compare(input.restingHeight, oneLine + input.height - height)

            // all of the text on the way down to it
            input.collapse()
            compare(input.restingHeight, input.height)

            setLines(1)
            compare(input.height, oneLine)
            compare(input.restingHeight, oneLine)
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

        function test_handleWorksWithTheKeyboard_data() {
            return [{tag: "space", key: Qt.Key_Space}, {tag: "return", key: Qt.Key_Return},
                    {tag: "enter", key: Qt.Key_Enter}]
        }

        function test_handleWorksWithTheKeyboard(data) {
            verify(handle.activeFocusOnTab)
            handle.forceActiveFocus(Qt.TabFocusReason)
            keyClick(data.key)
            settle()
            compare(input.expanded, true)
            keyClick(data.key)
            settle()
            compare(input.expanded, false)
        }

        // The keyboard opens while the input is on its way
        function test_limitsChangingDuringTheAnimation() {
            input.maximumExpandedHeight = 700
            tapHandle()
            compare(input.height, 700)

            const heights = []
            const minimum = input.textInput.cursorRectangle.height
            input.implicitHeightChanged.connect(() => heights.push(input.implicitHeight))
            mouseClick(handle)
            input.maximumInputHeight = 200
            input.maximumExpandedHeight = 250
            settle()
            verify(heights.length > 0)
            verify(Math.max(...heights) <= 250, "not taller than the limit: " + heights)
            verify(Math.min(...heights) > minimum)

            heights.length = 0
            input.maximumExpandedHeight = 700
            mouseClick(handle)
            input.maximumExpandedHeight = 250
            settle()
            verify(Math.min(...heights) > minimum, "not smaller than a line: " + heights)
            compare(input.height, 250)
        }

        function test_suggestionsInTheExpandedInput_data() {
            return [
                {tag: "mention", text: "@b"},
                {tag: "mention below a long text", text: "@b", lines: 60},
                {tag: "emoji", text: ":smi", emoji: true},
                {tag: "emoji below a long text", text: ":smi", emoji: true, lines: 60}
            ]
        }

        function test_suggestionsInTheExpandedInput(data) {
            for (const name of ["Alice", "Bob", "Bobby"])
                input.usersModel.append({pubKey: "0x0" + name, preferredDisplayName: name, colorId: 1, icon: "",
                                         usesDefaultName: false, displayName: name, alias: name, ensName: "",
                                         localNickname: "", isContact: true, onlineStatus: 1})
            input.maximumExpandedHeight = root.height
            input.maximumSuggestionsHeight = Qt.binding(() => root.height - input.height - 16)
            if (data.lines)
                setLines(data.lines)
            tapHandle()
            compare(input.height, root.height)
            input.textInput.forceActiveFocus()
            if (data.lines) {
                input.textInput.cursorPosition = input.textInput.length
                keyClick(Qt.Key_Space)
            }
            for (const character of data.text)
                keyClick(character)

            const list = () => data.emoji ? findChild(input, "emojiSuggestionsPopup").listView
                                          : findChild(input, "suggestionBoxList")
            tryVerify(() => !!list() && list().visible && list().count > 0 && list().height >= 42)
            settle()

            // inside the input, without covering the line that is written
            const box = data.emoji ? list().parent.parent : findChild(input, "suggestionsBox")
            const top = box.mapToItem(input, 0, 0).y
            const caret = input.textInput.mapToItem(input, 0, input.textInput.cursorRectangle.y).y
            verify(top >= handle.mapToItem(input, 0, handle.height).y, "the handle is visible")
            verify(top + box.height <= input.height)
            verify(top >= caret + input.textInput.cursorRectangle.height || top + box.height <= caret,
                   "the caret is visible")

            keyClick(Qt.Key_Return)
            if (data.emoji)
                verify(!input.textInput.text.includes(":smi"))
            else
                verify(input.getTextWithPublicKeys().includes("@0x0Bob"))
        }

        function test_suggestionsScrollWithAFinger_data() {
            const cases = []
            for (const [name, text] of [["mentions", "@b"], ["emoji", ":smi"]]) {
                cases.push({tag: name + " above the input", text})
                cases.push({tag: name + " in the expanded input", text, expanded: true})
                cases.push({tag: name + " over a long text", text, expanded: true, lines: 60})
            }
            return cases
        }

        // The list scrolls, not the text under it, and the input isn't dragged
        function test_suggestionsScrollWithAFinger(data) {
            for (let i = 0; i < 20; i++)
                input.usersModel.append({pubKey: "0xb" + i, preferredDisplayName: "Bob" + i, colorId: 1, icon: "",
                                         usesDefaultName: false, displayName: "Bob" + i, alias: "Bob" + i, ensName: "",
                                         localNickname: "", isContact: true, onlineStatus: 1})
            input.dragAnywhere = true
            input.maximumInputHeight = 200
            input.maximumExpandedHeight = 300
            input.maximumSuggestionsHeight = Qt.binding(() => 300 - input.height)
            if (data.lines)
                setLines(data.lines)
            if (data.expanded)
                tapHandle()
            input.textInput.forceActiveFocus()
            input.textInput.cursorPosition = input.textInput.length
            if (data.lines)
                keyClick(Qt.Key_Space)
            for (const character of data.text)
                keyClick(character)
            const list = () => data.text[0] === ":" ? findChild(input, "emojiSuggestionsPopup").listView
                                                    : findChild(input, "suggestionBoxList")
            tryVerify(() => list().visible && list().count > 5 && list().height >= 42)
            settle()
            compare(list().mapToItem(input, 0, 0).y >= 0, !!data.expanded)
            // A mouse left over the list by another test selects the row under
            // it, which the list then scrolls to
            list().positionViewAtBeginning()

            const height = input.height
            const textY = scrollView.flickable.contentY
            const start = list().contentY
            verify(list().contentHeight > list().height + 60)

            touchDrag(list(), list().width / 2, list().height - 5, 0, -60, true)
            verify(list().contentY > start + 20, "scrolled down")
            compare(input.height, height)

            // back, and on past the beginning
            for (let i = 0; i < 3; i++) {
                touchDrag(list(), list().width / 2, 5, 0, 80, true)
                compare(input.height, height)
            }
            tryVerify(() => Math.abs(list().contentY - start) < 1)
            compare(scrollView.flickable.contentY, textY)
            verify(list().visible)
        }

        function test_suggestionsWithoutRoomAreNotAccepted() {
            input.usersModel.append({pubKey: "0x0Bob", preferredDisplayName: "Bob", colorId: 1, icon: "",
                                     usesDefaultName: false, displayName: "Bob", alias: "Bob", ensName: "",
                                     localNickname: "", isContact: true, onlineStatus: 1})
            input.maximumSuggestionsHeight = -16
            input.textInput.forceActiveFocus()
            sendSpy.target = input
            for (const text of ["@b", ":smi"]) {
                input.clear()
                for (const character of text)
                    keyClick(character)
                wait(400)
                sendSpy.clear()
                input.tryFinalizeMessage()
                compare(sendSpy.count, 1)
                compare(input.textInput.text, text)
            }
        }

        // The list moves from above the input into it as the room above runs
        // out. The drag that causes it goes on.
        function test_dragGoesOnWhenTheSuggestionsMoveInside() {
            input.usersModel.append({pubKey: "0x0Bob", preferredDisplayName: "Bob", colorId: 1, icon: "",
                                     usesDefaultName: false, displayName: "Bob", alias: "Bob", ensName: "",
                                     localNickname: "", isContact: true, onlineStatus: 1})
            input.maximumExpandedHeight = root.height
            input.maximumSuggestionsHeight = Qt.binding(() => root.height - input.height - 16)
            input.textInput.forceActiveFocus()
            for (const character of "@b")
                keyClick(character)
            const box = findChild(input, "suggestionsBox")
            tryVerify(() => box.visible && box.geometry.y < 0)

            const toolBar = findChild(input, "statusChatInputToolBar")
            input.dragAnywhere = true
            // the first of the six moves only starts the drag
            const up = (740 - input.height) * 6 / 5
            touchDrag(toolBar, toolBar.width / 2, toolBar.height / 2, 0, -up, true)
            verify(box.visible && box.geometry.y >= 0, "the list is inside")
            fuzzyCompare(input.height, 740, 10, "the input stays where it was released")
        }

        // Emoji suggestions that don't fit are not shown: a tap there is for
        // what is under them
        function test_suggestionsWithoutRoomTakeNoTaps() {
            const below = createTemporaryObject(tapAreaComponent, root)
            input.maximumSuggestionsHeight = 50
            input.textInput.forceActiveFocus()
            for (const character of ":smi")
                keyClick(character)
            const popup = findChild(input, "emojiSuggestionsPopup")
            tryVerify(() => popup.listView.count > 1)
            settle()
            compare(popup.fits, false)
            verify(popup.geometry.y < 0)

            // still open, for when there is room
            input.maximumSuggestionsHeight = 300
            verify(popup.visible && popup.opacity === 1 && popup.width === input.width)
            input.maximumSuggestionsHeight = 50

            const top = input.mapToItem(root, 0, popup.geometry.y).y
            mouseClick(root, root.width / 2, top + 25)
            compare(input.textInput.text, ":smi")
            compare(below.taps, 1)
        }

        function test_suggestionsHeightIsLimited() {
            input.maximumSuggestionsHeight = 50
            const box = findChild(input, "suggestionsBox")
            verify(box.height <= 50)
        }
    }
}
