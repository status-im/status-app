import QtQuick
import QtTest

import StatusQ.Core
import StatusQ.Popups

// The menu is hovered while the pointer is anywhere over it: on its content, items
// tracking hover of their own included, and on the padding around it - also when a
// menu replaces the default contentItem and background.
Item {
    id: root
    width: 400
    height: 400

    Component {
        id: menuComponent

        StatusMenu {
            topPadding: 10
            bottomPadding: 10

            StatusAction { text: "First" }
            StatusAction { text: "Second" }
        }
    }

    Component {
        id: customMenuComponent

        StatusMenu {
            topPadding: 10
            bottomPadding: 10

            width: 120
            background: Rectangle {}
            contentItem: Rectangle { implicitHeight: 60 }
        }
    }

    TestCase {
        name: "StatusMenuPointerHovered"
        when: windowShown

        function test_hoveredOverItemsAndPadding_data() {
            return [
                { tag: "default", component: menuComponent },
                { tag: "replaced background and content", component: customMenuComponent }
            ]
        }

        function test_hoveredOverItemsAndPadding(data) {
            mouseMove(root, root.width - 1, root.height - 1)
            const menu = createTemporaryObject(data.component, root)
            menu.popup(root, 10, 10)
            tryVerify(() => menu.opened, 5000)
            verify(!menu.pointerHovered)

            const item = menu.contentItem
            mouseMove(item, 5, 5)
            tryVerify(() => menu.pointerHovered, 1000, "over the content")

            mouseMove(menu.background, menu.background.width / 2, 2)
            tryVerify(() => menu.pointerHovered, 1000, "over the top padding")
            wait(50)
            verify(menu.pointerHovered, "and it stays hovered there")

            mouseMove(root, root.width - 1, root.height - 1)
            tryVerify(() => !menu.pointerHovered, 1000, "outside the menu")

            menu.close()
        }
    }
}
