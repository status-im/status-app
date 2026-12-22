import QtQuick
import QtTest

import AppLayouts.Profile.views

Item {
    id: root

    width: 800
    height: 700

    Component {
        id: modelComponent

        ListModel {}
    }

    Component {
        id: componentUnderTest

        EnsListView {
            anchors.fill: parent
            profileContentWidth: 600
        }
    }

    SignalSpy {
        id: reconnectSpy
        signalName: "reconnectRequested"
    }

    TestCase {
        name: "EnsListView"
        when: windowShown

        property EnsListView controlUnderTest: null

        function createWithRow(row) {
            const model = createTemporaryObject(modelComponent, root)
            model.append(Object.assign({ chainId: 1, isPending: false, notConnected: false, reconnectAddress: "" }, row))
            controlUnderTest = createTemporaryObject(componentUnderTest, root, { model })
            verify(!!controlUnderTest)
            reconnectSpy.target = controlUnderTest
            reconnectSpy.clear()
            const listView = findChild(controlUnderTest, "ensListView")
            verify(!!listView)
            listView.forceLayout()
            const item = findChild(controlUnderTest, "ensListItem_" + row.ensUsername)
            verify(!!item)
            return item
        }

        function test_rowState_data() {
            return [
                { tag: "connected", row: { ensUsername: "alice.stateofus.eth" }, aside: "", reconnect: false },
                { tag: "pending", row: { ensUsername: "bob.eth", isPending: true, notConnected: true, reconnectAddress: "0x1" }, aside: "(pending)", reconnect: false },
                { tag: "not connected, owned", row: { ensUsername: "carol.eth", notConnected: true, reconnectAddress: "0x1" }, aside: "(not connected)", reconnect: true },
                { tag: "not connected, not owned", row: { ensUsername: "dave.eth", notConnected: true }, aside: "(not connected)", reconnect: false }
            ]
        }

        function test_rowState(data) {
            const item = createWithRow(data.row)

            compare(item.titleAsideText, data.aside)
            const button = findChild(item, "ensReconnectButton")
            verify(!!button)
            compare(button.visible, data.reconnect)
        }

        function test_reconnectEmitsUsername() {
            const item = createWithRow({ ensUsername: "carol.eth", notConnected: true, reconnectAddress: "0x1" })

            mouseClick(findChild(item, "ensReconnectButton"))

            compare(reconnectSpy.count, 1)
            compare(reconnectSpy.signalArguments[0].length, 1)
            compare(reconnectSpy.signalArguments[0][0], "carol.eth")
        }
    }
}
