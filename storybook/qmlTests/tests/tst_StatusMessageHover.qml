import QtQuick
import QtTest

import StatusQ
import StatusQ.Core.Theme
import StatusQ.Components

// Hover reporting must be exclusive to real pointing devices. A touch tap makes Qt synthesize
// a mouse move ("core pointer"), which used to set `hovered` and pop up the hover-driven
// quick-actions context menu on top of the long-press one.
Item {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance {
        theme: root.Theme
    }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance {
        theme: root.Theme
    }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    width: 600
    height: 400

    Component {
        id: componentUnderTest

        StatusMessage {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            headerServices: root.messageHeaderServices
            width: 500
            messageId: "m1"
            messageDetails: StatusMessageDetails {
                unparsedText: "hello"
            }
        }
    }

    SignalSpy {
        id: hoverSpy
        signalName: "hoverChanged"
    }

    // Beside the message (500 wide): a mouse hover here is not a hover of the message.
    Item {
        x: 520
        width: 80
        height: 40

        HoverHandler {
            id: elsewhereHover
        }
    }

    TestCase {
        id: testCase
        name: "StatusMessageHover"
        when: windowShown

        // Touch taps are expected NOT to produce a hover. Waiting for a fixed amount of time
        // would only make the test slow and flaky, so instead a subsequent real mouse hover is
        // used as a synchronisation point: once it has been reported, any (synthesized) hover
        // from the preceding touch tap would certainly have been delivered as well. The hover
        // lands beside the message, since a real mouse hover of the message must be reported.
        function syncOnMouseHover() {
            mouseMove(root, 560, 20)
            tryVerify(() => elsewhereHover.hovered, 5000, "the mouse hover was never delivered")
        }

        function createControl() {
            const control = createTemporaryObject(componentUnderTest, root)
            verify(control)
            hoverSpy.target = control
            hoverSpy.clear()
            return control
        }

        Component {
            id: linkDetails

            StatusMessageDetails {
                contentType: StatusMessage.ContentType.Text
                unparsedText: "see https://status.app"
            }
        }

        // Hover on the message text itself, not the frame. ChatTextItem accepts hover
        // only when the text contains a link.
        function test_hoverOnTheMessageTextEmitsHoverChanged() {
            const control = createControl()
            const details = linkDetails.createObject(control)
            verify(!!details)
            control.messageDetails = details
            waitForRendering(control)

            tryVerify(() => {
                const item = findChild(control, "StatusTextMessage_chatText")
                return !!item && item.width > 0
            })
            const textItem = findChild(control, "StatusTextMessage_chatText")
            mouseMove(textItem, textItem.width / 2, textItem.height / 2)
            tryVerify(() => hoverSpy.count > 0, 2000, "hover on the message text must emit hoverChanged")
            compare(hoverSpy.signalArguments[hoverSpy.count - 1][0], "m1")
            compare(hoverSpy.signalArguments[hoverSpy.count - 1][1], true)

            mouseMove(root, 560, 20)
            tryCompare(control, "effectiveHovered", false)
        }

        // A mouse move over the message reports hovered=true.
        function test_mouseHoverEmitsHoverChanged() {
            const control = createControl()

            mouseMove(control, 50, 10)
            tryVerify(() => hoverSpy.count > 0, 2000, "mouse hover must emit hoverChanged")
            compare(hoverSpy.signalArguments[hoverSpy.count - 1][0], "m1")
            compare(hoverSpy.signalArguments[hoverSpy.count - 1][1], true)

            // Move away again: hover ends.
            mouseMove(control, 50, root.height - 1)
            tryCompare(control, "effectiveHovered", false)
        }

        // `highlighted` keeps the hovered look - background and outgoing status - while the
        // pointer is elsewhere, without reporting a hover.
        function test_highlightedLooksHovered() {
            const control = createControl()
            control.outgoingStatus = StatusMessage.OutgoingStatus.Sent
            const header = findChild(control, "StatusMessage_header")
            verify(!!header)
            const background = control.background.color.toString()
            verify(!header.showOutgoingStatusLabel)

            control.highlighted = true
            verify(header.showOutgoingStatusLabel, "the outgoing status shows")
            verify(control.background.color.toString() !== background, "the background is highlighted")
            compare(hoverSpy.count, 0, "and no hover is reported")
        }

        // A touch tap must not report hover at all (the synthesized mouse move is suppressed).
        // Note the synthesized hover latches on and does not clear by itself, so this checks that
        // hover never pulses true at any point, not merely that it settled back to false.
        function test_touchTapDoesNotEmitHoverChanged() {
            const control = createControl()

            const touch = touchEvent(control)
            touch.press(0, control, 50, 10).commit()
            touch.release(0, control, 50, 10).commit()
            syncOnMouseHover()

            compare(hoverSpy.count, 0, "touch tap must not emit hoverChanged")
            compare(control.effectiveHovered, false)
        }

        // The suppression must not be sticky: a real mouse hover after a touch tap still works.
        function test_mouseHoverAfterTouchTapStillWorks() {
            const control = createControl()

            const touch = touchEvent(control)
            touch.press(0, control, 50, 10).commit()
            touch.release(0, control, 50, 10).commit()

            // Leave the message, then come back with the mouse. (That the tap itself reports no
            // hover is covered by `test_touchTapDoesNotEmitHoverChanged`.)
            mouseMove(control, 50, root.height - 1)
            tryVerify(() => !control.hovered, 5000, "the mouse never left the message")
            mouseMove(control, 50, 10)
            tryVerify(() => hoverSpy.count > 0, 2000, "mouse hover after a touch tap must work")
            compare(hoverSpy.signalArguments[hoverSpy.count - 1][1], true)
        }
    }
}
