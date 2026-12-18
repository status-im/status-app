import QtQuick
import QtTest

import StatusQ.Controls

Item {
    id: root
    width: 320
    height: 120

    Item {
        id: focusSink
        width: 1
        height: 1
    }

    Component {
        id: padComponent
        Rectangle { width: 40; height: 40; color: "transparent" }
    }

    Component {
        id: inputComponent

        StatusBaseInput {
            width: 240
            height: 40
            leftPadding: 16
            rightPadding: 16
        }
    }

    SignalSpy {
        id: editSpy
        signalName: "editClicked"
    }

    TestCase {
        name: "StatusBaseInputActivation"
        when: windowShown

        function stealFocus(input) {
            focusSink.forceActiveFocus()
            tryCompare(editor(input), "activeFocus", false)
        }

        function makeInput(multiline) {
            const input = createTemporaryObject(inputComponent, root, { multiline: multiline })
            verify(!!input)
            editSpy.target = input
            stealFocus(input)
            editSpy.clear()
            return input
        }

        function editor(input) {
            const area = findChild(input, "editActivationArea")
            let found = null
            function walk(item) {
                if (!item || found)
                    return
                if (item.cursorPosition !== undefined && item.text !== undefined && item.forceActiveFocus)
                    found = item
                const kids = item.children || []
                for (let i = 0; i < kids.length; ++i)
                    walk(kids[i])
            }
            walk(area)
            return found
        }

        function test_clickFocusesAndEmitsEditClickedOnce() {
            const input = makeInput(false)
            mouseClick(input, 4, input.height / 2)
            const edit = editor(input)
            compare(editSpy.count, 1)
            tryCompare(edit, "activeFocus", true)
        }

        // editClicked marks the focus change. A later click keeps the keyboard
        // path in activateEdit and does not emit again.
        function test_clickWhileFocusedDoesNotEmitAgain() {
            const input = makeInput(false)
            mouseClick(input, 4, input.height / 2)
            compare(editSpy.count, 1)
            mouseClick(input, 4, input.height / 2)
            compare(editSpy.count, 1)
            tryCompare(editor(input), "activeFocus", true)
        }

        function test_tapHandlerUsesTheSameActivation() {
            const input = makeInput(true)
            const tap = findChild(input, "editActivationTap")
            verify(!!tap)
            compare(tap.enabled, false)
            const pad = createTemporaryObject(padComponent, root, {
                x: input.width + 8,
                y: 0
            })
            verify(!!pad)
            // The handler hears taps on its parent. PointerHandler.target does not
            // move that area, and a pad over the field is eaten by the mouse area.
            tap.parent = pad
            compare(tap.parent, pad)

            mouseClick(pad, pad.width / 2, pad.height / 2)
            compare(editSpy.count, 0)

            tap.enabled = true
            mouseClick(pad, pad.width / 2, pad.height / 2)
            compare(editSpy.count, 1)
            tryCompare(editor(input), "activeFocus", true)

            mouseClick(pad, pad.width / 2, pad.height / 2)
            compare(editSpy.count, 1)
        }
    }
}
