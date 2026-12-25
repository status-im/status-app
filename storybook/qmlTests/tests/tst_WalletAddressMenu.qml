import QtQuick
import QtTest

import StatusQ

import AppLayouts.Profile.popups

import utils

Item {
    id: root
    width: 600
    height: 600

    readonly property string address: "0xcDC2Ea3b6bA8FEd3a3402F8dB8b2fAb53E7B7421"

    ListModel {
        id: networks
        ListElement { chainId: 1; shortName: "eth"; chainName: "Mainnet"; isTest: false; iconUrl: ""; layer: 1; blockExplorerURL: "https://etherscan.io/" }
        ListElement { chainId: 2; shortName: "cst"; chainName: "Custom"; isTest: false; iconUrl: ""; layer: 2; blockExplorerURL: "" }
    }

    Component {
        id: menuComponent
        WalletAddressMenu {
            flatNetworks: networks
            selectedAccount: ({ address: root.address.toLowerCase(), mixedcaseAddress: root.address,
                                name: "Main", emoji: "", colorId: "" })
        }
    }

    SignalSpy {
        id: copySpy
        target: Global
        signalName: "copyOwnAddressRequested"
    }

    SignalSpy {
        id: qrSpy
        target: Global
        signalName: "openShowQRPopup"
    }

    SignalSpy {
        id: passwordSpy
        target: Global
        signalName: "passwordRequiredFor"
    }

    SignalSpy {
        id: openLinkSpy
        target: Global
        signalName: "requestOpenLink"
    }

    TestCase {
        name: "WalletAddressMenu"
        when: windowShown

        function init() {
            copySpy.clear()
            qrSpy.clear()
            passwordSpy.clear()
            openLinkSpy.clear()
        }

        function openMenu(props) {
            const menu = createTemporaryObject(menuComponent, root, props ?? {})
            verify(!!menu)
            menu.popup(root, 0, 0)
            tryCompare(menu, "opened", true)
            return menu
        }

        // Only an address that needs a password goes through the gate
        function test_copy_data() {
            return [
                { tag: "regular", reveal: false },
                { tag: "needs password", reveal: true },
            ]
        }
        function test_copy(data) {
            ClipboardUtils.setText("before")
            const menu = openMenu({ revealNeedsPassword: data.reveal })
            mouseClick(findChild(menu, "walletAddressMenuCopyAction"))
            compare(copySpy.count, data.reveal ? 1 : 0)
            compare(ClipboardUtils.text, data.reveal ? "before" : root.address)
            if (data.reveal)
                tryCompare(menu, "opened", false)
        }

        // A hidden address offers the explorers only behind the password
        function test_explorers_data() {
            return [ { tag: "regular", reveal: false }, { tag: "needs password", reveal: true } ]
        }
        function test_explorers(data) {
            const menu = openMenu({ revealNeedsPassword: data.reveal })
            compare(findChild(menu, "walletAddressMenuExplorers").enabled, !data.reveal)
            compare(findChild(menu, "walletAddressMenuExplorerGateAction").enabled, data.reveal)
        }

        function test_explorerOpensAddressOnTheNetworksExplorer() {
            const explorers = findChild(openMenu(), "walletAddressMenuExplorers")
            verify(!explorers.itemAt(1).action.enabled)
            explorers.itemAt(0).action.trigger()
            compare(openLinkSpy.count, 1)
            compare(openLinkSpy.signalArguments[0][0], "https://etherscan.io/address/" + root.address.toLowerCase())
        }

        function test_explorerGateAsksForPasswordThenReopens() {
            const menu = createTemporaryObject(menuComponent, root, { revealNeedsPassword: true })
            menu.openMenu(root)
            tryCompare(menu, "opened", true)
            findChild(menu, "walletAddressMenuExplorerGateAction").trigger()
            compare(passwordSpy.count, 1)
            menu.close()
            tryCompare(menu, "opened", false)

            menu.revealNeedsPassword = false
            passwordSpy.signalArguments[0][0]()
            tryCompare(menu, "opened", true)
            verify(findChild(menu, "walletAddressMenuExplorers").enabled)
        }

        // The view-address modal gets the same restriction
        function test_qrPassesTheRestriction_data() {
            return [ { tag: "regular", reveal: false }, { tag: "needs password", reveal: true } ]
        }
        function test_qrPassesTheRestriction(data) {
            const menu = openMenu({ revealNeedsPassword: data.reveal })
            findChild(menu, "walletAddressMenuQrAction").trigger()
            compare(qrSpy.count, 1)
            compare(qrSpy.signalArguments[0][0].revealNeedsPassword, data.reveal)
        }
    }
}
