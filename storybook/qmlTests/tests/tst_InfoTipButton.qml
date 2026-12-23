import QtQuick
import QtTest

import shared.controls

Item {
    id: root
    width: 400
    height: 300

    Component {
        id: buttonComponent
        InfoTipButton {
            anchors.centerIn: parent
            tooltip.text: "Explanation"
        }
    }

    TestCase {
        name: "InfoTipButton"
        when: windowShown

        // On touch a tap shows the tooltip at once; elsewhere only a hover does
        function test_tap_data() {
            return [ { tag: "touch", onTap: true }, { tag: "pointer", onTap: false } ]
        }
        function test_tap(data) {
            const button = createTemporaryObject(buttonComponent, root, { shownOnTap: data.onTap })
            compare(button.tooltip.delay, data.onTap ? 0 : -1)
            mouseClick(button)
            if (data.onTap) {
                tryCompare(button.tooltip, "opened", true)
                return
            }
            wait(300)
            compare(button.tooltip.shownOnRequest, false)
        }
    }
}
