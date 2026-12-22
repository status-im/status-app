import QtQuick
import QtTest

import StatusQ
import AppLayouts.Communities.views
import utils

Item {
    id: root
    width: 800
    height: 900

    readonly property string firstAddress: "0x7f47c2e98a4bbf5487e6fb082ec2d9ab0e6d8888"
    readonly property string secondAddress: "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2"
    readonly property string thirdAddress: "0x7f47c2e18a4bbf5487e6fb082ec2d9ab0e6d7240"

    ListModel {
        id: collectibles
        ListElement {
            key: "socks"
            name: "Socks"
            symbol: "SOCK"
            iconSource: ""
            chainId: 560048
            chainName: "Hoodi"
            chainIcon: "network/ethereum"
            remainingSupply: "10"
            multiplierIndex: 0
            infiniteSupply: false
            contractUniqueKey: "560048_0xcollectible"
            accountName: "Status account"
        }
    }

    ListModel {
        id: accountsModel
        ListElement {
            name: "Status account"
            address: "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            color: "red"
            emoji: "🔑"
            walletType: "generated"
            keyUid: "uid"
            migratedToColdWallet: false
        }
    }

    Component {
        id: componentUnderTest
        EditAirdropView {
            width: root.width
            height: root.height
            communityDetails: QtObject {
                readonly property string id: "community"
                readonly property string name: "Test Community"
                readonly property string image: ""
                readonly property string color: "red"
                readonly property bool owner: true
            }
            assetsModel: ListModel {}
            collectiblesModel: collectibles
            membersModel: ListModel {}
            accountsModel: accountsModel
            totalFeeText: "0.01 ETH"
            feeErrorText: ""
            feesPerSelectedContract: [
                { contractUniqueKey: "560048_0xcollectible", feeText: "0.01 ETH" }
            ]
            feesAvailable: true
            enabledChainIds: "560048"
        }
    }

    SignalSpy {
        id: airdropSpy
        signalName: "airdropClicked"
    }

    TestCase {
        name: "EditAirdropView"
        when: windowShown

        function init() {
            airdropSpy.clear()
        }

        function openAddressInput(view) {
            const addButton = findChild(view, "addItemButton_To")
            verify(!!addButton)
            mouseClick(addButton)
            const option = findChild(view, "airdropEthAddressesOption")
            verify(!!option)
            tryCompare(option, "visible", true)
            mouseClick(option)

            const input = findChild(view, "airdropAddressesInput")
            verify(!!input)
            tryCompare(input.edit, "activeFocus", true)
            return input
        }

        function paste(text) {
            ClipboardUtils.setText(text)
            keySequence(StandardKey.Paste)
        }

        function test_select_token_and_address_enables_airdrop() {
            const view = createTemporaryObject(componentUnderTest, root)
            verify(!!view)
            waitForRendering(view)
            airdropSpy.target = view

            view.selectToken("socks", "1", Constants.TokenType.ERC721)
            view.addAddresses(["0x7F47C2e98a4BBf5487E6fb082eC2D9Ab0E6d8888"])
            waitForRendering(view)

            compare(view.selectedAddressesToAirdrop.length, 1)
            const createButton = findChild(view, "createAirdropButton")
            verify(!!createButton)
            compare(createButton.enabled, true)
        }

        function test_removingLastPrefilledAddressKeepsInvalidDraftVisible() {
            const view = createTemporaryObject(componentUnderTest, root)
            verify(!!view)
            view.selectToken("socks", "1", Constants.TokenType.ERC721)
            view.addAddresses([root.firstAddress])
            waitForRendering(view)

            const input = findChild(view, "airdropAddressesInput")
            const error = findChild(view, "airdropAddressesError")
            const removeButton = findChild(view, "airdropRemoveAddressButton")
            const createButton = findChild(view, "createAirdropButton")
            verify(!!input && !!error && !!removeButton && !!createButton)
            verify(input.visible)

            const incompleteAddress = root.secondAddress.slice(0, -1)
            mouseClick(input)
            paste(incompleteAddress)
            verify(error.visible)

            mouseClick(removeButton)
            waitForRendering(view)
            compare(view.selectedAddressesToAirdrop, [])
            verify(input.visible)
            verify(error.visible)
            compare(input.text, incompleteAddress)
            verify(!createButton.enabled)

            mouseClick(input)
            input.cursorPosition = input.text.length
            keyClick(root.secondAddress.slice(-1))
            tryCompare(input, "text", "")
            compare(view.selectedAddressesToAirdrop, [root.secondAddress])
            verify(createButton.enabled)
        }

        function test_pastedBatchValidatesImmediatelyAndKeepsInvalidAddressEditable() {
            const view = createTemporaryObject(componentUnderTest, root)
            verify(!!view)
            waitForRendering(view)
            view.selectToken("socks", "1", Constants.TokenType.ERC721)

            const input = openAddressInput(view)
            const error = findChild(view, "airdropAddressesError")
            verify(!!error)
            const createButton = findChild(view, "createAirdropButton")
            verify(!!createButton)
            const incompleteAddress = root.secondAddress.slice(0, -1)
            paste(root.firstAddress + ", " + root.thirdAddress + "\n"
                  + root.firstAddress + " " + incompleteAddress)
            compare(error.visible, true)
            compare(view.selectedAddressesToAirdrop, [root.firstAddress, root.thirdAddress])
            compare(input.text, incompleteAddress)
            compare(createButton.enabled, false)
            compare(input.edit.activeFocus, true)

            keyClick(root.secondAddress.slice(-1))
            compare(input.text, root.secondAddress)
            compare(createButton.enabled, false)
            tryCompare(input, "text", "")
            compare(view.selectedAddressesToAirdrop, [root.firstAddress, root.thirdAddress, root.secondAddress])
            compare(input.placeholderText, qsTr("Enter another ETH address"))
            compare(error.visible, false)
            compare(createButton.enabled, true)
        }

        function test_typingRestartsDebounceAndValidationSurvivesFocusLoss() {
            const view = createTemporaryObject(componentUnderTest, root)
            verify(!!view)
            waitForRendering(view)
            const input = openAddressInput(view)

            const incompleteAddress = root.firstAddress.slice(0, -1)
            for (const character of incompleteAddress)
                keyClick(character)

            compare(input.text, incompleteAddress)
            wait(600)
            keyClick(root.firstAddress.slice(-1))
            compare(input.text, root.firstAddress)
            root.forceActiveFocus()
            compare(input.edit.activeFocus, false)

            wait(550)
            compare(view.selectedAddressesToAirdrop, [])
            tryCompare(input, "text", "")
            compare(view.selectedAddressesToAirdrop, [root.firstAddress])
            compare(input.edit.activeFocus, false)
        }

        function test_enterAcceptsTypedAddressAndNextPasteIsImmediate() {
            const view = createTemporaryObject(componentUnderTest, root)
            verify(!!view)
            waitForRendering(view)
            const input = openAddressInput(view)

            for (const character of root.firstAddress)
                keyClick(character)

            compare(input.text, root.firstAddress)
            compare(view.selectedAddressesToAirdrop, [])
            keyClick(Qt.Key_Return)
            compare(input.text, "")
            compare(view.selectedAddressesToAirdrop, [root.firstAddress])
            compare(input.edit.activeFocus, true)

            paste(root.secondAddress)
            compare(input.text, "")
            compare(view.selectedAddressesToAirdrop, [root.firstAddress, root.secondAddress])
        }
    }
}
