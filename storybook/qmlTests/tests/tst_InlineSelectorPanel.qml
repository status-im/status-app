import QtQuick
import QtTest

import AppLayouts.Chat.panels

Item {
    id: root

    width: 800
    height: 400

    ListModel { id: members }

    Component {
        id: memberDelegate
        Item {
            width: 40
            height: 24
        }
    }

    Component {
        id: panelComponent

        InlineSelectorPanel {
            model: members
            delegate: memberDelegate
        }
    }

    TestCase {
        name: "InlineSelectorPanel"
        when: windowShown

        function findVisibleText(panel, text) {
            let found = null
            const walk = (item) => {
                if (!item)
                    return
                if (item.text === text && item.visible)
                    found = item
                for (let i = 0; i < item.children.length; ++i)
                    walk(item.children[i])
            }
            walk(panel)
            return found
        }

        function mappedY(item, panel) {
            return item.mapToItem(panel, 0, 0).y
        }

        function test_compactLayoutShowsGroupTitleAndBothButtons() {
            const panel = createTemporaryObject(panelComponent, root, { width: 500 })
            verify(!!panel)

            const confirm = findChild(panel, "inlineSelectorConfirmButton")
            const cancel = findChild(panel, "inlineSelectorCancelButton")
            verify(!!confirm)
            verify(!!cancel)
            verify(confirm.visible)
            verify(cancel.visible)

            const groupTitle = findVisibleText(panel, "Group")
            verify(!!groupTitle, "compact selector shows the Group title")
            verify(mappedY(confirm, panel) > mappedY(groupTitle, panel),
                   "compact selector places the buttons below the Group title")
            verify(Math.abs(mappedY(cancel, panel) - mappedY(confirm, panel)) <= 1,
                   "compact selector keeps Confirm and Cancel on the same row")
        }

        function test_wideLayoutKeepsConfirmAndCancel() {
            const panel = createTemporaryObject(panelComponent, root, { width: 800 })
            verify(!!panel)

            const confirm = findChild(panel, "inlineSelectorConfirmButton")
            const cancel = findChild(panel, "inlineSelectorCancelButton")
            verify(!!confirm)
            verify(!!cancel)
            verify(confirm.visible)
            verify(cancel.visible)
            verify(!findVisibleText(panel, "Group"),
                   "wide selector hides the Group title")
        }

        function test_confirmEmitsConfirmed() {
            const panel = createTemporaryObject(panelComponent, root, { width: 500 })
            verify(!!panel)
            panel.dirty = true

            const spy = createTemporaryObject(confirmedSpyComponent, root)
            spy.target = panel
            const confirm = findChild(panel, "inlineSelectorConfirmButton")
            verify(!!confirm)
            verify(confirm.enabled)
            mouseClick(confirm)
            compare(spy.count, 1)
        }

        function test_cancelEmitsRejected() {
            const panel = createTemporaryObject(panelComponent, root, { width: 500 })
            verify(!!panel)

            const spy = createTemporaryObject(rejectedSpyComponent, root)
            spy.target = panel
            const cancel = findChild(panel, "inlineSelectorCancelButton")
            verify(!!cancel)
            mouseClick(cancel)
            compare(spy.count, 1)
        }

        Component {
            id: confirmedSpyComponent
            SignalSpy { signalName: "confirmed" }
        }

        Component {
            id: rejectedSpyComponent
            SignalSpy { signalName: "rejected" }
        }
    }
}
