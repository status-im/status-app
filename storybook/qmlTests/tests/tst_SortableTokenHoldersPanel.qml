import QtQuick
import QtTest

import AppLayouts.Communities.panels

import utils

Item {
    id: root
    width: 600
    height: 500

    readonly property string holderKey: "0x04" + "ab".repeat(64)

    ListModel {
        id: holders

        Component.onCompleted: {
            append({
                pubKey: "",
                name: "",
                walletAddress: "0xb794f5ea0ba394782634hhh3fffba74279579264",
                amount: "1",
                numberOfMessages: 0,
                remotelyDestructState: Constants.ContractTransactionStatus.None,
                localNickname: "",
                ensName: "",
                displayName: "",
                alias: "",
                compressedPubKey: "",
                isContact: false,
                trustStatus: 0,
                memberRole: 0,
                onlineStatus: 0,
                icon: ""
            })
            append({
                pubKey: root.holderKey,
                name: "",
                walletAddress: "0xb794f5ea0ba39494ce839613fffba74279579262",
                amount: "5",
                numberOfMessages: 3,
                remotelyDestructState: Constants.ContractTransactionStatus.None,
                localNickname: "",
                ensName: "",
                displayName: "",
                alias: "",
                compressedPubKey: "",
                isContact: false,
                trustStatus: 0,
                memberRole: 0,
                onlineStatus: 0,
                icon: ""
            })
            append({
                pubKey: "0x04" + "cd".repeat(64),
                name: "chris.eth",
                walletAddress: "0xb794f5450ba39494ce839613fffba74279579261",
                amount: "2",
                numberOfMessages: 1,
                remotelyDestructState: Constants.ContractTransactionStatus.None,
                localNickname: "",
                ensName: "",
                displayName: "chris.eth",
                alias: "",
                compressedPubKey: "",
                isContact: true,
                trustStatus: 0,
                memberRole: 0,
                onlineStatus: 0,
                icon: ""
            })
        }
    }

    SortableTokenHoldersPanel {
        id: panel
        anchors.fill: parent
        tokenName: "SNT"
        model: holders
    }

    SignalSpy {
        id: messagesSpy
        target: panel
        signalName: "viewMessagesRequested"
    }

    TestCase {
        name: "SortableTokenHoldersPanel"
        when: windowShown

        function initTestCase() {
            // Qt warns the first time this handler reads its undeclared `mouse`
            // parameter. The parameter is still injected, and the warning is once.
            const list = holdersList()
            verify(!!list, "holders list is missing")
            ignoreWarning(/Parameter "mouse" is not declared/)
            list.clicked(0, list.itemAtIndex(0), { button: Qt.RightButton, x: 8, y: 8 })
        }

        function init() {
            messagesSpy.clear()
            const menu = holdersMenu()
            if (menu && menu.opened)
                menu.close()
        }

        function holdersList() {
            return findListView(panel.contentItem)
        }

        function findListView(node) {
            if (!node)
                return null
            if (typeof node.itemAtIndex === "function" && node.model)
                return node
            const children = node.children || []
            for (let i = 0; i < children.length; ++i) {
                const found = findListView(children[i])
                if (found)
                    return found
            }
            return node.contentItem ? findListView(node.contentItem) : null
        }

        function holdersMenu() {
            const data = panel.data || []
            for (let i = 0; i < data.length; ++i) {
                const item = data[i]
                if (item && typeof item.actionAt === "function" && item.contactId !== undefined)
                    return item
            }
            return null
        }

        function viewMessagesAction() {
            const menu = holdersMenu()
            if (!menu)
                return null
            for (let i = 0; i < menu.count; ++i) {
                const action = menu.actionAt(i)
                if (action && action.text === "View Messages")
                    return action
            }
            return null
        }

        function openHolderMenu(index) {
            const list = holdersList()
            verify(!!list, "holders list is missing")
            const row = list.itemAtIndex(index)
            verify(!!row, "holder row %1 is missing".arg(index))
            list.clicked(index, row, { button: Qt.RightButton, x: 8, y: 8 })
            verify(!!holdersMenu(), "holders menu is missing")
            verify(!!viewMessagesAction(), "View Messages action is missing")
        }

        function test_viewMessagesDisabledWithoutContactId() {
            openHolderMenu(0)
            compare(viewMessagesAction().enabled, false)
        }

        function test_viewMessagesEnabledWhenNameIsEmpty() {
            openHolderMenu(1)
            compare(viewMessagesAction().enabled, true)
        }

        function test_viewMessagesEmitsContactIdAndName_data() {
            return [
                { tag: "address with a contact id", index: 1, contactId: root.holderKey, name: "" },
                { tag: "named holder", index: 2, contactId: "0x04" + "cd".repeat(64), name: "chris.eth" }
            ]
        }

        function test_viewMessagesEmitsContactIdAndName(data) {
            openHolderMenu(data.index)
            viewMessagesAction().trigger()
            compare(messagesSpy.count, 1)
            compare(messagesSpy.signalArguments[0][0], data.contactId)
            compare(messagesSpy.signalArguments[0][1], data.name)
        }
    }
}
