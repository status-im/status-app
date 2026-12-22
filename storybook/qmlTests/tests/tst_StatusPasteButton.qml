import QtQuick
import QtTest

import StatusQ.Controls

Item {
    id: root

    width: 300
    height: 200

    Component {
        id: buttonComponent

        StatusPasteButton {}
    }

    TestCase {
        name: "StatusPasteButton"
        when: windowShown

        function test_display_data() {
            return [
                { tag: "label", iconOnly: false },
                { tag: "icon", iconOnly: true },
            ]
        }

        function test_display(data) {
            const button = createTemporaryObject(buttonComponent, root, { iconOnly: data.iconOnly })
            verify(!!button)
            waitForRendering(button)

            const inner = button.contentItem.item
            verify(!!inner)
            compare(inner.enabled, button.canPaste)
            if (data.iconOnly) {
                compare(inner.icon.name, "clipboard")
                compare(inner.Accessible.name, "Paste")
                compare(inner.width, 32)
            } else {
                compare(inner.text, "Paste")
            }
        }
    }
}
