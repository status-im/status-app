import QtQuick
import QtTest

import StatusQ

import AppLayouts.Wallet.popups

Item {
    id: root

    width: 600
    height: 800

    readonly property string checksummedAddress: "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"
    readonly property string lowercaseAddress: checksummedAddress.toLowerCase()
    readonly property string ownAddress: "0x2222222222222222222222222222222222222222"

    QtObject {
        id: mainModule

        signal resolvedENS(string resolvedPubKey, string resolvedAddress, string uuid)

        property bool holdReplies: false
        property var heldLookups: []
        property bool holdContactReplies: false

        function resolveENS(name, uuid) {
            if (holdReplies) {
                heldLookups.push(uuid)
                return
            }
            resolvedENS("", name === "vitalik.eth" ? root.lowercaseAddress : "", uuid)
        }
    }

    ListModel {
        id: contacts

        function hasUser(publicKey) {
            return true
        }
    }

    Component {
        id: popupComponent

        AddEditSavedAddressPopup {
            destroyOnClose: false
            modal: false
            contactsModel: contacts

            isChecksumValidForAddress: (address) => address === root.checksummedAddress
            getWalletAccount: (address) => address === root.ownAddress ? { name: "Own" } : ({})
            getSavedAddress: () => ({})
            remainingCapacityForSavedAddresses: () => 10
            savedAddressNameExists: () => false

            onFetchProfileShowcaseAccountsByAddressRequested: {
                if (!mainModule.holdContactReplies)
                    profileShowcaseAccountsByAddressFetched("[]")
            }
        }
    }

    SignalSpy {
        id: saveSpy
        signalName: "createOrUpdateSavedAddressRequested"
    }

    SignalSpy {
        id: scanSpy
        signalName: "scanQrRequested"
    }

    TestCase {
        name: "AddEditSavedAddressPopupAddressInput"
        when: windowShown

        property var popup
        property var input

        function init() {
            root.width = 600
            saveSpy.clear()
            scanSpy.clear()
            mainModule.holdReplies = false
            mainModule.heldLookups = []
            mainModule.holdContactReplies = false
            contacts.clear()
        }

        function openPopup(params = {}) {
            popup = createTemporaryObject(popupComponent, root)
            verify(!!popup)
            saveSpy.target = popup
            scanSpy.target = popup
            popup.initWithParams(params)
            popup.open()
            tryCompare(popup, "opened", true)
            input = findChild(popup, "savedAddressAddressInput")
            verify(!!input)
            waitForPolish(input.Window.window)
        }

        function enteredText() {
            return input.input.edit.getText(0, input.input.edit.length)
        }

        function button(name) {
            const b = findChild(popup, name)
            verify(!!b)
            return b
        }

        function verifyAddressFullyVisible() {
            const edit = input.input.edit
            const first = edit.mapToItem(input.input, edit.positionToRectangle(0))
            const last = edit.mapToItem(input.input, edit.positionToRectangle(edit.length))
            verify(first.y >= 0, `first row starts at ${first.y}`)
            verify(last.y + last.height <= input.input.height, `last row ends at ${last.y + last.height}`)
        }

        function test_ensNameHasNoChecksumWarning() {
            openPopup({ name: "vitalik" })
            input.setPlainText("vitalik.eth")
            const saveButton = findChild(popup, "addSavedAddress")
            tryCompare(saveButton, "enabled", true)
            compare(input.warningMode, false)

            mouseClick(saveButton)
            compare(saveSpy.count, 1)
            compare(saveSpy.signalArguments[0][1], root.lowercaseAddress)
            compare(saveSpy.signalArguments[0][2], "vitalik.eth")
        }

        function test_enteredAddressChecksum_data() {
            return [
                { tag: "correct", address: root.checksummedAddress, warning: false },
                { tag: "incorrect", address: root.checksummedAddress.replace("dA6B", "Da6B"), warning: true }
            ]
        }

        function test_enteredAddressChecksum(data) {
            openPopup()
            input.setPlainText(data.address)
            compare(input.warningMode, data.warning)
        }

        function test_checksumWarningAfterReplacingEnsName() {
            openPopup()
            input.setPlainText("vitalik.eth")
            tryCompare(findChild(popup, "addSavedAddress"), "enabled", false)
            input.setPlainText(root.lowercaseAddress)
            compare(input.warningMode, true)
        }

        function test_placeholder() {
            openPopup()
            compare(input.placeholderText, "Enter ENS name or address")
        }

        function test_addressIsFullyVisible_data() {
            return [
                { tag: "add, wide", width: 600, params: {} },
                { tag: "add, narrow", width: 360, params: {} },
                { tag: "address given, narrow", width: 360,
                  params: { addAddress: true, address: root.checksummedAddress } },
                { tag: "edit, narrow", width: 360,
                  params: { edit: true, name: "a", address: root.checksummedAddress } }
            ]
        }

        function test_addressIsFullyVisible(data) {
            root.width = data.width
            openPopup(data.params)
            popup.width = Math.min(477, data.width)
            if (!data.params.address)
                input.setPlainText(root.checksummedAddress)
            waitForRendering(input)
            verifyAddressFullyVisible()

            const scan = button("scanButton")
            compare(scan.visible, !data.params.address)
            compare(button("pasteButton").visible, false)
            compare(button("clearButton").visible, !data.params.address)
            if (scan.visible) {
                const icon = button("addressValidIcon")
                verify(icon.visible)
                verify(input.input.edit.mapToItem(icon, input.input.edit.width, 0).x <= 0,
                       "the address runs under the icons")
                fuzzyCompare(scan.mapToItem(input.input, 0, scan.height / 2).y, input.input.height / 2, 1)
            }
        }

        function test_pasteButtonTurnsIntoClearButton() {
            ClipboardUtils.setText(`  ${root.checksummedAddress}\n`)
            openPopup({ name: "vitalik" })
            const paste = button("pasteButton")
            const clear = button("clearButton")
            const saveButton = button("addSavedAddress")
            compare(paste.visible, true)
            compare(clear.visible, false)

            mouseClick(paste)
            compare(enteredText(), root.checksummedAddress)
            tryCompare(saveButton, "enabled", true)
            compare(paste.visible, false)
            compare(clear.visible, true)
            waitForPolish(input.Window.window)

            mouseClick(clear)
            compare(enteredText(), "")
            compare(input.input.edit.activeFocus, true)
            compare(input.errorMessageCmp.visible, false)
            compare(saveButton.enabled, false)
            compare(paste.visible, true)
            compare(clear.visible, false)
        }

        function test_lateEnsReplyIsIgnored_data() {
            return [
                { tag: "cleared", next: "" },
                { tag: "another address", next: root.checksummedAddress },
                { tag: "another name", next: "other.eth" }
            ]
        }

        function test_lateEnsReplyIsIgnored(data) {
            const lateAddress = "0x1111111111111111111111111111111111111111"
            mainModule.holdReplies = true
            openPopup({ name: "vitalik" })
            input.setPlainText("vitalik.eth")
            tryVerify(() => mainModule.heldLookups.length === 1)

            popup.enterAddress(data.next)
            mainModule.resolvedENS("", lateAddress, mainModule.heldLookups[0])

            const saveButton = button("addSavedAddress")
            compare(saveButton.enabled, data.next === root.checksummedAddress)
            if (saveButton.enabled) {
                mouseClick(saveButton)
                compare(saveSpy.signalArguments[0][1], root.checksummedAddress)
            }
        }

        function test_foreignEnsReplyIsIgnored() {
            mainModule.holdContactReplies = true
            openPopup({ name: "vitalik" })
            mainModule.resolvedENS("", root.checksummedAddress, "")
            compare(input.loading, false)
        }

        function test_lateContactReplyKeepsTheError() {
            mainModule.holdContactReplies = true
            openPopup({ name: "vitalik" })
            input.setPlainText(root.checksummedAddress)
            compare(input.loading, true)

            popup.enterAddress(root.ownAddress)
            compare(input.errorMessageCmp.visible, true)
            popup.profileShowcaseAccountsByAddressFetched("[]")
            compare(input.errorMessageCmp.visible, true)
            compare(input.errorMessageCmp.text, "You cannot add your own account as a saved address")
        }

        function test_lastContactReplyWins() {
            mainModule.holdContactReplies = true
            openPopup({ name: "vitalik" })
            input.setPlainText(root.checksummedAddress)
            popup.enterAddress("0x3333333333333333333333333333333333333333")
            popup.profileShowcaseAccountsByAddressFetched("[]")
            popup.profileShowcaseAccountsByAddressFetched('[{ "contactId": "0x04" }]')
            compare(input.errorMessageCmp.visible, true)
            compare(input.errorMessageCmp.text, "This address belongs to a contact")
        }

        function test_contactReplyIsIgnoredInEditMode() {
            openPopup({ edit: true, name: "vitalik", address: root.checksummedAddress })
            popup.profileShowcaseAccountsByAddressFetched('[{ "contactId": "0x04" }]')
            compare(input.errorMessageCmp.visible, false)
        }

        function test_lateContactDetails_data() {
            return [
                { tag: "same address", next: root.checksummedAddress, card: true },
                { tag: "cleared", next: "", card: false },
                { tag: "another address", next: "0x3333333333333333333333333333333333333333", card: false }
            ]
        }

        function test_lateContactDetails(data) {
            mainModule.holdContactReplies = true
            openPopup({ name: "vitalik" })
            input.setPlainText(root.checksummedAddress)
            popup.profileShowcaseAccountsByAddressFetched('[{ "contactId": "0x04" }]')
            popup.enterAddress(data.next)

            contacts.append({ pubKey: "0x04", displayName: "Alice" })
            compare(button("addressCards").visible, data.card)
        }

        function test_markupIsNotInterpreted() {
            const markup = `<b>${root.checksummedAddress}</b>`
            openPopup({ name: "vitalik" })
            popup.enterAddress(markup)
            compare(enteredText(), markup)
            compare(input.errorMessageCmp.text, "Ethereum address invalid")
            compare(button("addSavedAddress").enabled, false)
        }

        function test_givenAddressCanBeSaved_data() {
            return [
                { tag: "address", ens: "", address: root.checksummedAddress, saved: root.checksummedAddress },
                { tag: "ENS name", ens: "vitalik.eth", address: root.checksummedAddress, saved: root.lowercaseAddress }
            ]
        }

        function test_givenAddressCanBeSaved(data) {
            openPopup({ addAddress: true, address: data.address, ens: data.ens })
            findChild(popup, "savedAddressNameInput").text = "vitalik"
            const saveButton = button("addSavedAddress")
            tryCompare(saveButton, "enabled", true)
            mouseClick(saveButton)
            compare(saveSpy.signalArguments[0][1], data.saved)
            compare(saveSpy.signalArguments[0][2], data.ens)
        }

        function test_typing() {
            openPopup({ name: "vitalik" })
            const edit = input.input.edit
            edit.forceActiveFocus()
            for (const c of root.checksummedAddress.replace("0x", "x"))
                keyClick(c)
            edit.cursorPosition = 0
            keyClick("0")
            compare(enteredText(), root.checksummedAddress)
            compare(edit.cursorPosition, 1)
            tryCompare(button("addSavedAddress"), "enabled", true)
        }

        function test_editKeepsTheAddress_data() {
            return [
                { tag: "ENS name", ens: "vitalik.eth" },
                { tag: "no ENS name", ens: "" }
            ]
        }

        function test_editKeepsTheAddress(data) {
            openPopup({ edit: true, name: "vitalik", address: root.checksummedAddress, ens: data.ens })
            findChild(popup, "savedAddressNameInput").text = "renamed"
            const saveButton = button("addSavedAddress")
            tryCompare(saveButton, "enabled", true)
            mouseClick(saveButton)
            compare(saveSpy.count, 1)
            compare(saveSpy.signalArguments[0][0], "renamed")
            compare(saveSpy.signalArguments[0][1], root.checksummedAddress)
            compare(saveSpy.signalArguments[0][2], data.ens)
        }

        function test_noLookupAfterClearing() {
            mainModule.holdReplies = true
            openPopup()
            input.setPlainText("vitalik.eth")
            popup.enterAddress("")
            wait(700)
            compare(mainModule.heldLookups.length, 0)
        }

        function test_pasteDisabledWithNothingToPaste() {
            ClipboardUtils.clear()
            openPopup()
            compare(button("pasteButton").canPaste, false)
        }

        function test_scan() {
            openPopup({ name: "vitalik" })
            mouseClick(button("scanButton"))
            compare(scanSpy.count, 1)
            popup.enterAddress(root.checksummedAddress)
            compare(enteredText(), root.checksummedAddress)
            tryCompare(findChild(popup, "addSavedAddress"), "enabled", true)
        }

        function test_returnDoesNotAddARow() {
            openPopup()
            input.setPlainText("0x12")
            input.input.edit.forceActiveFocus()
            keyClick(Qt.Key_Return)
            keyClick(Qt.Key_Enter)
            compare(enteredText(), "0x12")
        }
    }
}
