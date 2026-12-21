import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core.Theme

import Storybook

import shared.popups.addaccount.panels
import shared.popups.addaccount.stores

import SortFilterProxyModel

SplitView {
    id: root

    Logs { id: logs }

    function addresses(prefix, count) {
        const result = []
        for (let i = 0; i < count; ++i)
            result.push({ addressDetails: { order: i, address: prefix + i.toString(16).padStart(37, "0"),
                                            alreadyCreated: i === 1, detailsLoaded: i < 10,
                                            hasActivity: i % 3 === 0, errorInScanningActivity: i === 4 } })
        return result
    }

    Component.onCompleted: {
        firstOrigin.append(addresses("0xaaa", 100))
        secondOrigin.append(addresses("0xbbb", 100))
        menu.popup(menuHost, 0, 0)
    }

    ListModel { id: firstOrigin }
    ListModel { id: secondOrigin }

    // Switching the origin resets the model, like a new address list from the backend.
    SortFilterProxyModel {
        id: derivedAddresses
        property int loadedCount: 10
        sourceModel: secondOriginRadio.checked ? secondOrigin : firstOrigin
    }

    AddAccountStore {
        id: addAccountStore

        userProfilePublicKey: ""
        userProfileKeyUid: ""
        addressRevealNeedsPassword: hideAddressesCheckBox.checked
        addAccountModule: QtObject {
            signal authenticationRequested(string keyUid)

            readonly property bool editMode: false
            readonly property bool disablePopup: false
            readonly property string derivationPath: "m/44'/60'/0'/0/0"
            readonly property var selectedOrigin: ({ migratedToColdWallet: false })
            readonly property var derivedAddressModel: derivedAddresses
            readonly property bool scanningForActivityIsOngoing: scanningCheckBox.checked

            function startScanningForActivity() {
                logs.logEvent("AddAccountStore::startScanningForActivity")
                scanningCheckBox.checked = true
            }
        }
    }

    SplitView {
        orientation: Qt.Vertical
        SplitView.fillWidth: true

        Pane {
            SplitView.fillWidth: true
            SplitView.fillHeight: true

            Item {
                id: menuHost
                anchors.fill: parent
            }

            AccountAddressSelection {
                id: menu

                width: 420
                itemsPerPage: itemsPerPageSpinBox.value
                closePolicy: Popup.NoAutoClose
                store: addAccountStore

                onSelected: address => logs.logEvent("AccountAddressSelection::selected", ["address"], [address])
            }
        }

        LogsAndControlsPanel {
            SplitView.minimumHeight: 100
            SplitView.preferredHeight: 200

            logsView.logText: logs.logText
        }
    }

    Pane {
        SplitView.preferredWidth: 300

        ColumnLayout {
            Button {
                text: menu.opened ? "Close" : "Open"
                onClicked: menu.opened ? menu.close() : menu.popup(menuHost, 0, 0)
            }

            Label { text: "Origin (a new one starts on page 1)" }
            RadioButton {
                text: "First"
                checked: true
            }
            RadioButton {
                id: secondOriginRadio
                text: "Second"
            }

            Label { text: "Items per page" }
            SpinBox {
                id: itemsPerPageSpinBox
                from: 1
                to: 8
                value: 5
            }

            CheckBox {
                id: scanningCheckBox
                text: "Scanning for activity"
            }

            CheckBox {
                id: hideAddressesCheckBox
                text: "Profile has no password yet"
            }
        }
    }
}

// category: Popups
// status: good
