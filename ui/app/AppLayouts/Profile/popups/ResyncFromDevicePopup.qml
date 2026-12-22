import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Popups.Dialog

import utils
import shared.popups
import shared.views

StatusDialog {
    id: root

    objectName: "resyncFromDevicePopup"

    property bool resyncInProgress: false
    property int localPairingState: Constants.LocalPairingState.Idle
    property int localPairingErrorCode: Constants.LocalPairingErrorCode.None
    property string localPairingError

    property var devicesModel
    property string installationId
    property string installationName
    property string installationDeviceType

    property string userDisplayName
    property bool usesDefaultName
    property int userColorId
    property string userPublicKey
    property string userImage

    property var validateConnectionString: (connectionString) => false

    signal resyncRequested(string connectionString)

    function startResync(connectionString) {
        d.proceed(connectionString)
    }

    width: 480
    padding: Theme.padding

    title: qsTr("Sync with another device")

    onAboutToShow: {
        if (root.resyncInProgress)
            d.pairing = true
    }

    QtObject {
        id: d

        property bool pairing: false
        readonly property bool pairingInProgress: d.pairing
                                                  && root.localPairingState !== Constants.LocalPairingState.Finished

        function proceed(connectionString) {
            if (d.pairing || root.resyncInProgress)
                return
            errorTimer.stop()
            d.pairing = true
            root.resyncRequested(connectionString)
        }
    }

    Connections {
        target: root
        enabled: d.pairing

        function onLocalPairingStateChanged() {
            if (root.localPairingState !== Constants.LocalPairingState.Error)
                return
            d.pairing = false
            errorTimer.restart()
        }
    }

    Timer {
        id: errorTimer
        interval: 4000
    }

    contentItem: StackLayout {
        currentIndex: d.pairing ? 1 : 0

        ColumnLayout {
            spacing: Theme.padding

            StatusBaseText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: Theme.palette.baseColor1
                text: qsTr("Scan or enter the sync code of another device with this profile to sync all its data to this device")
            }

            SyncingEnterCode {
                objectName: "resyncEnterCode"
                Layout.fillWidth: true
                validateConnectionString: root.validateConnectionString
                qrScanningEnabled: !errorTimer.running

                onDisplayInstructions: Global.openPopup(instructionsPopup)
                onProceed: (connectionString) => root.startResync(connectionString)
            }

            StatusBaseText {
                objectName: "resyncErrorText"
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: Theme.palette.dangerColor1
                visible: errorTimer.running
                text: root.localPairingErrorCode === Constants.LocalPairingErrorCode.DifferentProfile
                      ? qsTr("Can't pair different Status profiles")
                      : qsTr("Couldn't pair. Please try again.")
            }
        }

        SyncingDeviceView {
            devicesModel: root.devicesModel
            userDisplayName: root.userDisplayName
            usesDefaultName: root.usesDefaultName
            userPublicKey: root.userPublicKey
            userImage: root.userImage
            userColorId: root.userColorId

            localPairingState: root.localPairingState
            localPairingError: root.localPairingError

            installationId: root.installationId
            installationName: root.installationName
            installationDeviceType: root.installationDeviceType
        }
    }

    footer: StatusDialogFooter {
        visible: d.pairing
        rightButtons: ObjectModel {
            StatusButton {
                objectName: "resyncDoneButton"
                enabled: !d.pairingInProgress
                text: qsTr("Done")
                onClicked: root.close()
            }
        }
    }

    Component {
        id: instructionsPopup
        GetSyncCodeInstructionsPopup {
            destroyOnClose: true
        }
    }
}
