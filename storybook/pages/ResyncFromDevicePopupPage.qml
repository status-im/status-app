import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Storybook
import Models

import utils
import AppLayouts.Profile.popups

SplitView {
    orientation: Qt.Vertical

    Logs { id: logs }

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        PopupBackground {
            anchors.fill: parent
        }

        Button {
            anchors.centerIn: parent
            text: "Reopen"
            onClicked: popup.open()
        }

        ResyncFromDevicePopup {
            id: popup

            visible: true
            modal: false
            closePolicy: Popup.NoAutoClose

            localPairingState: ctrlLocalPairingState.currentIndex
            localPairingErrorCode: ctrlErrorCode.currentIndex
            localPairingError: "The unexpected happened"

            installationId: "a"
            installationName: "Other device"
            installationDeviceType: "android"

            userDisplayName: "Foobar"
            userPublicKey: "0xdeadbeef"
            userImage: ModelsData.icons.status

            validateConnectionString: (connectionString) => connectionString.startsWith("cs")

            onResyncRequested: (connectionString) => logs.logEvent("ResyncFromDevicePopup::resyncRequested", ["connectionString"], arguments)
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 200
        SplitView.preferredHeight: 200
        SplitView.fillWidth: true

        logsView.logText: logs.logText

        ColumnLayout {
            RowLayout {
                Label {
                    text: "Pairing state:\t"
                }
                ComboBox {
                    id: ctrlLocalPairingState
                    Layout.preferredWidth: 270
                    model: ["Idle", "Transferring", "Error", "Finished"]
                }
            }
            RowLayout {
                Label {
                    text: "Error code:\t"
                }
                ComboBox {
                    id: ctrlErrorCode
                    Layout.preferredWidth: 270
                    model: ["None", "Generic", "DifferentProfile"]
                }
            }
        }
    }
}

// category: Popups
// status: good
