import QtQuick
import QtTest

import StatusQ.Components

Item {
    id: root

    width: 200
    height: 200

    Component {
        id: cursorComponent

        StatusCursorDelegate {
            cursorVisible: false
        }
    }

    TestCase {
        name: "StatusCursorDelegate"
        when: windowShown

        function test_blinksAndResetsOnVisibilityChange() {
            const c = createTemporaryObject(cursorComponent, root, { cursorVisible: false })
            verify(!!c)
            compare(c.visible, false)

            c.cursorVisible = true
            compare(c.visible, true)

            if (Qt.styleHints.cursorFlashTime > 0) {
                const timeout = Qt.styleHints.cursorFlashTime * 2 + 200
                tryCompare(c, "visible", false, timeout)
                tryCompare(c, "visible", true, timeout)
            }

            c.cursorVisible = false
            compare(c.visible, false)

            c.cursorVisible = true
            compare(c.visible, true)
        }
    }
}
