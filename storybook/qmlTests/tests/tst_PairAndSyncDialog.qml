import QtQuick
import QtTest

import mainui

Item {
    id: root
    width: 900
    height: 600

    QtObject {
        id: activityCenterModule
        signal pairingFallbackSyncFinished(string installationId, bool success)
    }

    QtObject {
        id: store
        readonly property var activityCenterModuleInst: activityCenterModule
        signal syncRequested(string installationId)

        function enableInstallationAndSync(installationId) {
            syncRequested(installationId)
        }
    }

    SignalSpy {
        id: syncSpy
        target: store
        signalName: "syncRequested"
    }

    Component {
        id: dialogComponent
        PairAndSyncDialog {
            installationId: "other-device"
            activityCenterStore: store
            destroyOnClose: false
        }
    }

    TestCase {
        name: "PairAndSyncDialog"
        when: windowShown

        function test_waitsForMatchingResultAndAllowsRetry() {
            const dialog = createTemporaryObject(dialogComponent, root)
            verify(dialog)
            dialog.open()
            tryCompare(dialog, "opened", true)

            const confirm = findChild(dialog, "pairAndSyncConfirmButton")
            verify(confirm)
            mouseClick(confirm)
            compare(syncSpy.count, 1)
            compare(syncSpy.signalArguments[0][0], dialog.installationId)
            verify(dialog.opened)
            verify(dialog.confirmButtonLoading)
            verify(!confirm.enabled)
            dialog.confirmButtonClicked()
            compare(syncSpy.count, 1)

            activityCenterModule.pairingFallbackSyncFinished("different-device", true)
            verify(dialog.confirmButtonLoading)
            activityCenterModule.pairingFallbackSyncFinished(dialog.installationId, false)
            verify(dialog.opened)
            verify(dialog.syncFailed)
            verify(confirm.enabled)

            mouseClick(confirm)
            compare(syncSpy.count, 2)
            verify(!dialog.syncFailed)
            activityCenterModule.pairingFallbackSyncFinished(dialog.installationId, true)
            tryCompare(dialog, "visible", false)
        }
    }
}
