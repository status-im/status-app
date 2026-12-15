import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Theme

import SortFilterProxyModel


Control {
    id: root

    property alias model: addressesInputList.model
    readonly property alias hasPendingInput: addressesInputList.hasPendingInput

    property bool loading: false

    signal addAddressesRequested(var addresses)
    signal removeAddressRequested(int index)

    readonly property alias count: addressesInputList.count
    readonly property alias validAddressesCount: validAddressesModel.count
    readonly property int invalidAddressesCount: addressesInputList.count
                                                 - validAddressesCount

    function forceInputFocus() {
        addressesInputList.forceInputFocus()
    }

    contentItem: Column {
        spacing: 8

        RowLayout {
            width: root.availableWidth
            spacing: 0

            StatusBaseText {
                color: Theme.palette.baseColor1
                text: qsTr("ETH addresses")
                font.pixelSize: Theme.tertiaryTextFontSize
                elide: Text.ElideRight
            }

            Item { Layout.fillWidth: true }

            StatusBaseText {
                visible: !root.loading && root.validAddressesCount > 0
                color: Theme.palette.baseColor1
                text: qsTr("%n valid address(s)", "", root.validAddressesCount)
                      + (root.invalidAddressesCount > 0 ? " / " : "")
                font.pixelSize: Theme.tertiaryTextFontSize
            }

            StatusBaseText {
                visible: !root.loading && root.invalidAddressesCount > 0
                color: Theme.palette.dangerColor1
                text: root.validAddressesCount > 0
                      ? qsTr("%n invalid",
                             "invalid addresses, where \"addresses\" is implicit",
                             root.invalidAddressesCount)
                      : qsTr("%n invalid address(s)", "", root.invalidAddressesCount)
                font.pixelSize: Theme.tertiaryTextFontSize
            }

            StatusLoadingIndicator {
                visible: root.loading

                Layout.preferredWidth: 10
                Layout.preferredHeight: 10
                Layout.rightMargin: 2
            }
        }

        SortFilterProxyModel {
            id: validAddressesModel

            sourceModel: root.model ?? null

            filters: ValueFilter {
                roleName: "valid"
                value: true
            }
        }

        AddressesInputList {
            id: addressesInputList

            enabled: !root.loading
            width: root.availableWidth

            Component.onCompleted: {
                addAddressesRequested.connect(root.addAddressesRequested)
                removeAddressRequested.connect(root.removeAddressRequested)
            }
        }
    }
}
