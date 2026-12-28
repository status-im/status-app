import QtQuick
import QtTest

import utils

import shared.popups.addaccount
import "../../../ui/imports/shared/popups/addaccount/stores"

Item {
    id: root

    width: 400
    height: 280

    ListModel { id: origins }
    ListModel { id: derivedAddresses }

    AddAccountStore {
        id: addAccountStore

        addAccountModule: QtObject {
            signal xpubMissingForSelectedOrigin(string keypairName)
            signal authenticationRequested(string keyUid)

            property var currentState: QtObject {
                readonly property string stateType: Constants.addAccountPopup.state.main
                readonly property bool displayBackButton: false
                function doCancelAction() {}
                function doBackAction() {}
                function doPrimaryAction() {}
            }
            property var originModel: origins
            property var selectedOrigin: ({
                pairType: Constants.addAccountPopup.keyPairType.profile,
                keyUid: "profile-key",
                name: "Status account",
                icon: "",
                image: "",
                migratedToColdWallet: false,
                derivesFromXpub: true
            })
            property var derivedAddressModel: derivedAddresses
            property var selectedDerivedAddress: ({
                alreadyCreatedChecked: true,
                alreadyCreated: false,
                address: "0xabc"
            })
            property var watchOnlyAccAddress: null
            property var privateKeyAccAddress: null
            property bool editMode: false
            property bool disablePopup: false
            property bool actionAuthenticated: false
            property bool scanningForActivityIsOngoing: false
            property string accountName: "Savings"
            property string newKeyPairName: ""
            property string selectedEmoji: "🙂"
            property string selectedColorId: "primary"
            property string derivationPath: "m/44'/60'/0'/0/0"
            property string suggestedDerivationPath: "m/44'/60'/0'/0/0"

            function getStoredAccountName() { return accountName }
            function getStoredSelectedEmoji() { return selectedEmoji }
            function getStoredSelectedColorId() { return selectedColorId }
            function getSeedPhrase() { return "" }
            function changeSelectedOrigin(keyUid) {}
            function changeDerivationPath(path) { derivationPath = path }
            function resetDerivationPath() {}
            function authenticateForEditingDerivationPath() { actionAuthenticated = true }
            function authenticationCompleted(password, pin, keyUid) { actionAuthenticated = true }
            function startScanningForActivity() {}
            function isChecksumValidForAddress(address) { return true }
            function remainingAccountCapacity() { return 5 }
            function remainingKeypairCapacity() { return 5 }
            function remainingWatchOnlyAccountCapacity() { return 5 }
            function validSeedPhrase(seedPhrase) { return false }
            function changeSeedPhrase(seedPhrase) {}
            function changePrivateKey(privateKey) {}
            function changeWatchOnlyAccountAddress(address) {}
            function changeSelectedDerivedAddress(address) {}
        }
    }

    Component {
        id: popupComponent

        AddAccountPopup {
            parent: root
            width: 360
            height: 240
            store: addAccountStore
        }
    }

    TestCase {
        name: "AddAccountPopupDerivationScroll"
        when: windowShown

        function init() {
            addAccountStore.addAccountModule.actionAuthenticated = false
            derivedAddresses.clear()
            derivedAddresses.append({
                addressDetails: {
                    order: 0,
                    address: "0xabc",
                    alreadyCreated: false,
                    detailsLoaded: true,
                    hasActivity: false,
                    errorInScanningActivity: false
                }
            })
        }

        function findScrollView(popup) {
            const content = findChild(popup, "AddAccountPopup-Content")
            verify(!!content)
            let node = content.parent
            while (node) {
                if (node.flickable && typeof node.scrollEnd === "function")
                    return node
                node = node.parent
            }
            verify(false, "AddAccountPopup scroll view was not found")
            return null
        }

        function flickableOf(scrollView) {
            return scrollView.flickable
        }

        function fieldVisibleInScrollView(field, scrollView) {
            const flickable = flickableOf(scrollView)
            const topLeft = field.mapToItem(flickable, 0, 0)
            return topLeft.y >= 0 && (topLeft.y + field.height) <= flickable.height
        }

        function test_expandingDerivationPathScrollsTheFieldIntoView() {
            const popup = createTemporaryObject(popupComponent, root)
            verify(!!popup)
            popup.open()
            tryCompare(popup, "opened", true)

            const pathField = findChild(popup, "AddAccountPopup-DerivationPathInput")
            const scrollView = findScrollView(popup)
            verify(!!scrollView)
            verify(!pathField || !pathField.visible)

            addAccountStore.authenticateForEditingDerivationPath()
            tryVerify(() => {
                const field = findChild(popup, "AddAccountPopup-DerivationPathInput")
                return !!field && field.visible
            }, 2000)

            const field = findChild(popup, "AddAccountPopup-DerivationPathInput")
            verify(!!field)
            const flickable = flickableOf(scrollView)
            verify(flickable.contentHeight > flickable.height,
                   "the short popup needs overflow so the auto-scroll is observable")
            tryVerify(() => fieldVisibleInScrollView(field, scrollView), 2000)

            popup.close()
            tryCompare(popup, "opened", false)
        }
    }
}
