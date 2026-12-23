import QtQuick
import QtTest

import SortFilterProxyModel

import "../../../ui/imports/shared/popups/addaccount/panels"
import "../../../ui/imports/shared/popups/addaccount/stores"

Item {
    id: root
    width: 600
    height: 800

    function addresses(prefix) {
        const result = []
        for (let i = 0; i < 30; ++i)
            result.push({ addressDetails: { order: i, address: prefix + i, alreadyCreated: false,
                                            detailsLoaded: false, hasActivity: false,
                                            errorInScanningActivity: false } })
        return result
    }

    ListModel { id: firstKeypair }
    ListModel { id: secondKeypair }

    // Like the Nim model, a new address list arrives as a model reset.
    SortFilterProxyModel {
        id: derivedAddresses
        property int loadedCount: 0
        sourceModel: firstKeypair
    }

    Component {
        id: componentUnderTest
        AccountAddressSelection {
            width: 400
            store: AddAccountStore {
                addAccountModule: QtObject {
                    readonly property var selectedOrigin: ({ migratedToColdWallet: false })
                    readonly property var derivedAddressModel: derivedAddresses
                    readonly property bool scanningForActivityIsOngoing: false
                }
            }
        }
    }

    TestCase {
        name: "AccountAddressSelection"
        when: windowShown

        function initTestCase() {
            firstKeypair.append(root.addresses("0xa"))
            secondKeypair.append(root.addresses("0xb"))
        }

        function test_newAddressListStartsOnTheFirstPage() {
            derivedAddresses.sourceModel = firstKeypair
            const menu = createTemporaryObject(componentUnderTest, root)
            verify(!!menu)
            menu.popup(0, 0)
            tryVerify(() => menu.opened)

            const pages = findChild(menu, "AddAccountPopup-GeneratedAddressesListPageIndicatior")
            verify(!!pages)
            compare(pages.totalPages, 6)
            pages.currentIndex = 3
            compare(pages.currentIndex, 3)

            menu.close()
            tryVerify(() => !menu.opened)
            derivedAddresses.sourceModel = secondKeypair

            menu.popup(0, 0)
            tryVerify(() => menu.opened)
            compare(pages.currentIndex, 0)
        }
    }
}
