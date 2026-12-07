import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Components
import StatusQ.Controls
import StatusQ.Controls.Validators

import shared.controls

ColumnLayout {
    id: root

    property string  firstTabName: qsTr("Scan QR code")
    property string  secondTabName: qsTr("Enter code")
    property string  firstInstructionButtonName: qsTr("How to get a pairing code")
    property string  secondInstructionButtonName: qsTr("How to get a pairing code")
    property string  syncQrErrorMessage: qsTr("This does not look like a pairing QR code")
    property string  syncCodeErrorMessage: qsTr("This does not look like a pairing code")
    property string  syncCodeLabel: qsTr("Type or paste pairing code")

    property var validateConnectionString: function(stringValue) { return false }

    property bool proceedWithContineButton: true
    property bool qrScanningEnabled: true
    readonly property bool syncViaQr: !switchTabBar.currentIndex

    signal displayInstructions()
    signal proceed(string connectionString)

    spacing: Theme.halfPadding

    RowLayout {
        spacing: root.spacing
        Layout.fillWidth: true
        Layout.leftMargin: Theme.bigPadding
        Layout.rightMargin: Theme.bigPadding

        StatusSwitchTabBar {
            id: switchTabBar

            Layout.fillWidth: true
            Layout.leftMargin: Theme.padding
            Layout.rightMargin: Theme.padding
            Layout.alignment: Qt.AlignHCenter
            currentIndex: 0

            StatusSwitchTabButton {
                objectName: "firstTab_StatusSwitchTabButton"
                text: root.firstTabName
            }

            StatusSwitchTabButton {
                objectName: "secondTab_StatusSwitchTabButton"
                text: root.secondTabName
            }
        }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.topMargin: Theme.bigPadding
        currentIndex: switchTabBar.currentIndex

        Loader {
            id: syncQr
            objectName: "syncQrLoader"
            Layout.preferredHeight: 440
            Layout.preferredWidth: 440
            // Destroy the scanner (and release the camera) whenever this tab is not
            // shown — e.g. on the "Enter code" tab or with the sync-progress page
            // pushed over this one, where it would keep decoding at a full core.
            active: visible
            sourceComponent: QRCodeScanner {
                scanningEnabled: root.qrScanningEnabled
                validators: [
                    StatusValidator {
                        name: "isSyncQrCode"
                        errorMessage: root.syncQrErrorMessage
                        validate: root.validateConnectionString
                    }
                ]
                onValidTagFound: tag => {
                    if (root.qrScanningEnabled)
                        root.proceed(tag)
                }
            }
        }

        ColumnLayout {
            Layout.topMargin: Theme.padding
            spacing: Theme.padding
            StatusSyncCodeInput {
                objectName: "syncCodeInput"
                id: syncCode

                Layout.fillWidth: true
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: 440

                mode: StatusSyncCodeInput.Mode.WriteMode
                label: root.syncCodeLabel
                input.placeholderText: qsTr("eg. %1").arg("0x2Ef19")

                validators: [
                    StatusValidator {
                        name: "isSyncCode"
                        errorMessage: root.syncCodeErrorMessage
                        validate: root.validateConnectionString
                    }
                ]

                input.onValidChanged: {
                    if (root.proceedWithContineButton || !input.valid)
                        return
                    root.proceed(syncCode.text)
                }
            }
            StatusBaseText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                color: Theme.palette.baseColor1
                font.pixelSize: Theme.tertiaryTextFontSize
                text: qsTr("Ensure both devices are on the same local network")
            }
            StatusButton {
                objectName: "continue_StatusButton"
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.padding
                visible: root.proceedWithContineButton
                text: qsTr("Continue")
                enabled: syncCode.input.valid
                onClicked: root.proceed(syncCode.text)
            }
        }
    }

    StatusButton {
        Layout.topMargin: Theme.xlPadding
        Layout.alignment: Qt.AlignHCenter
        visible: switchTabBar.currentIndex == 0 && !!root.firstInstructionButtonName ||
                 switchTabBar.currentIndex == 1 && !!root.secondInstructionButtonName
        text: switchTabBar.currentIndex == 0 ? root.firstInstructionButtonName : root.secondInstructionButtonName
        font.pixelSize: Theme.additionalTextSize
        isOutline: true
        onClicked: {
            root.displayInstructions()
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
    }
}
