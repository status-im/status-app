import QtQuick
import QtQuick.Controls
import QtTest

import AppLayouts.Profile.popups

import Storybook.Testing
import utils

Item {
    id: root

    width: 800
    height: 800

    Component {
        id: componentUnderTest

        ResyncFromDevicePopup {
            modal: false
            closePolicy: Popup.NoAutoClose
            devicesModel: ListModel {}
            validateConnectionString: (connectionString) => true
        }
    }

    property ResyncFromDevicePopup controlUnderTest: null

    FakeVideoSource { id: fake }

    QtObject {
        id: grantedAccess
        readonly property string status: "granted"
        readonly property bool granted: true
        readonly property bool canRequest: false
        readonly property bool canOpenSettings: false
        function request() {}
        function openSettings() { return false }
    }

    SignalSpy {
        id: resyncRequestedSpy
        signalName: "resyncRequested"
    }

    TestCase {
        name: "ResyncFromDevicePopup"
        when: windowShown

        function init() {
            controlUnderTest = createTemporaryObject(componentUnderTest, root)
            resyncRequestedSpy.target = controlUnderTest
            resyncRequestedSpy.clear()
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)
        }

        function errorText() {
            return findChild(controlUnderTest.contentItem, "resyncErrorText")
        }

        function doneButton() {
            return findChild(controlUnderTest.footer, "resyncDoneButton")
        }

        function proceed(connectionString) {
            findChild(controlUnderTest.contentItem, "resyncEnterCode").proceed(connectionString)
        }

        function test_proceedRequestsResyncAndShowsProgress() {
            proceed("cs-code")

            compare(resyncRequestedSpy.count, 1)
            compare(resyncRequestedSpy.signalArguments[0][0], "cs-code")
            verify(controlUnderTest.footer.visible)
            verify(!doneButton().enabled)
        }

        function test_secondaryListShowsOnlyCurrentAndPairedDevices() {
            const devices = controlUnderTest.devicesModel
            devices.append({ installationId: "current", name: "This device", deviceType: "desktop",
                             timestamp: 0, isCurrentDevice: true, enabled: false })
            devices.append({ installationId: "paired", name: "Paired device", deviceType: "desktop",
                             timestamp: 0, isCurrentDevice: false, enabled: true })
            devices.append({ installationId: "unpaired", name: "Suggested device", deviceType: "desktop",
                             timestamp: 0, isCurrentDevice: false, enabled: false })
            devices.append({ installationId: "target", name: "Active target", deviceType: "desktop",
                             timestamp: 0, isCurrentDevice: false, enabled: false })
            controlUnderTest.installationId = "target"
            controlUnderTest.installationName = "Active target"
            proceed("cs-code")
            controlUnderTest.localPairingState = Constants.LocalPairingState.Transferring

            const progress = findChild(controlUnderTest.contentItem, "activeSyncDevice")
            const list = findChild(controlUnderTest.contentItem, "otherSyncDevices")
            tryCompare(progress, "visible", true)
            compare(progress.deviceName, "Active target")
            tryCompare(list, "count", 2)
            tryVerify(() => list.itemAtIndex(0) && list.itemAtIndex(1))
            compare(list.itemAtIndex(0).deviceName, "This device")
            compare(list.itemAtIndex(1).deviceName, "Paired device")

            devices.setProperty(3, "enabled", true)
            controlUnderTest.localPairingState = Constants.LocalPairingState.Finished
            compare(list.count, 2)
            verify(progress.visible)
        }

        function test_scannedCodeStartsOnceAndUsesExistingErrorHandling() {
            controlUnderTest.startResync("cs-code")
            controlUnderTest.startResync("another-code")
            compare(resyncRequestedSpy.count, 1)
            compare(resyncRequestedSpy.signalArguments[0][0], "cs-code")

            controlUnderTest.localPairingErrorCode = Constants.LocalPairingErrorCode.DifferentProfile
            controlUnderTest.localPairingState = Constants.LocalPairingState.Error
            tryCompare(errorText(), "visible", true)
            compare(errorText().text, qsTr("Can't pair different Status profiles"))
            const loader = findChild(controlUnderTest.contentItem, "syncQrLoader")
            verify(loader.active && loader.item && loader.item.visible)
            verify(!loader.item.scanningEnabled)
        }

        function test_differentProfileErrorIsShownOnScannerForFourSeconds() {
            const loader = findChild(controlUnderTest.contentItem, "syncQrLoader")
            verify(loader.active)
            loader.item.validTagFound("cs-code")
            compare(resyncRequestedSpy.count, 1)
            controlUnderTest.localPairingErrorCode = Constants.LocalPairingErrorCode.DifferentProfile
            controlUnderTest.localPairingState = Constants.LocalPairingState.Error

            verify(!controlUnderTest.footer.visible)
            tryCompare(errorText(), "visible", true)
            compare(errorText().text, qsTr("Can't pair different Status profiles"))

            tryVerify(() => loader.active && loader.item && loader.item.visible)
            const scanner = loader.item
            scanner.cameraAccess = grantedAccess
            verify(!scanner.scanningEnabled)
            const uploadButton = findChild(scanner, "qrUploadImageButton")
            verify(!!uploadButton)
            verify(!uploadButton.enabled)
            let output
            tryVerify(() => {
                output = findChild(scanner, "qrCaptureVideoOutput")
                return !!output && !!output.videoSink
            })
            verify(fake.pushQr(output.videoSink, "cs-code", 640, 640))
            scanner.validTagFound("cs-code")
            wait(3000)
            verify(errorText().visible)
            verify(loader.active && loader.item === scanner && scanner.visible)
            verify(!scanner.scanningEnabled)
            compare(resyncRequestedSpy.count, 1)
            tryCompare(errorText(), "visible", false, 2000)
            verify(loader.active && loader.item === scanner && scanner.scanningEnabled)
            verify(uploadButton.enabled)
            verify(fake.pushQr(output.videoSink, "cs-code", 640, 640))
            tryCompare(resyncRequestedSpy, "count", 2, 5000)
        }

        function test_errorMessageFollowsErrorCodeReceivedAfterErrorState() {
            proceed("cs-code")
            controlUnderTest.localPairingState = Constants.LocalPairingState.Error

            tryCompare(errorText(), "visible", true)
            compare(errorText().text, qsTr("Couldn't pair. Please try again."))

            controlUnderTest.localPairingErrorCode = Constants.LocalPairingErrorCode.DifferentProfile
            compare(errorText().text, qsTr("Can't pair different Status profiles"))
        }

        function test_retryAfterErrorHidesError() {
            proceed("cs-code")
            controlUnderTest.localPairingState = Constants.LocalPairingState.Error
            tryCompare(errorText(), "visible", true)

            controlUnderTest.localPairingState = Constants.LocalPairingState.Idle
            proceed("cs-code-2")

            compare(resyncRequestedSpy.count, 2)
            verify(!errorText().visible)
            verify(controlUnderTest.footer.visible)
        }

        function test_reopeningDuringResyncShowsProgress() {
            proceed("cs-code")
            controlUnderTest.resyncInProgress = true
            controlUnderTest.localPairingState = Constants.LocalPairingState.Transferring
            controlUnderTest.close()
            tryCompare(controlUnderTest, "opened", false)

            controlUnderTest = createTemporaryObject(componentUnderTest, root, {
                resyncInProgress: true,
                localPairingState: Constants.LocalPairingState.Transferring
            })
            resyncRequestedSpy.target = controlUnderTest
            resyncRequestedSpy.clear()
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)
            verify(controlUnderTest.footer.visible)
            verify(!doneButton().enabled)
            proceed("another-code")
            controlUnderTest.startResync("another-scanned-code")
            compare(resyncRequestedSpy.count, 0)

            controlUnderTest.resyncInProgress = false
            controlUnderTest.localPairingState = Constants.LocalPairingState.Finished
            verify(doneButton().enabled)
        }

        function test_finishedEnablesDone() {
            proceed("cs-code")
            controlUnderTest.localPairingState = Constants.LocalPairingState.Transferring
            verify(!doneButton().enabled)

            controlUnderTest.localPairingState = Constants.LocalPairingState.Finished
            verify(doneButton().enabled)

            mouseClick(doneButton())
            tryCompare(controlUnderTest, "opened", false)
        }
    }
}
