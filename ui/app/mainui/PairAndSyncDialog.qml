pragma ComponentBehavior: Bound

import QtQuick

import shared.popups

ConfirmationDialog {
    id: root

    required property string installationId
    required property var activityCenterStore

    property bool syncFailed: false

    destroyOnClose: true
    escapeKeyCloses: !confirmButtonLoading
    closeOnOverlayClick: !confirmButtonLoading
    headerActions.closeButton.enabled: !confirmButtonLoading
    headerSettings.title: qsTr("Pair new device and sync profile")
    confirmationText: {
        const instruction = qsTr("Only confirm this request if the installation ID on your other device matches %1.")
                            .arg(installationId)
        return syncFailed ? qsTr("Couldn't pair and sync this device. Try again.") + "\n\n" + instruction
                          : instruction
    }
    confirmButtonLabel: qsTr("Pair and Sync")
    confirmButtonObjectName: "pairAndSyncConfirmButton"
    btnType: "normal"
    cancelBtnType: "normal"
    showCancelButton: true
    onCancelButtonClicked: close()
    onConfirmButtonClicked: {
        if (confirmButtonLoading)
            return
        syncFailed = false
        confirmButtonLoading = true
        activityCenterStore.enableInstallationAndSync(installationId)
    }

    Connections {
        target: root.activityCenterStore?.activityCenterModuleInst ?? null

        function onPairingFallbackSyncFinished(installationId, success) {
            if (!root.confirmButtonLoading || installationId !== root.installationId)
                return
            root.confirmButtonLoading = false
            if (success)
                root.close()
            else
                root.syncFailed = true
        }
    }
}
