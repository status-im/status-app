import QtQuick
import QtQuick.Controls
import QtTest

import AppLayouts.Profile.popups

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

        function test_scannedCodeStartsOnceAndUsesExistingErrorHandling() {
            controlUnderTest.startResync("cs-code")
            controlUnderTest.startResync("another-code")
            compare(resyncRequestedSpy.count, 1)
            compare(resyncRequestedSpy.signalArguments[0][0], "cs-code")

            controlUnderTest.localPairingErrorCode = Constants.LocalPairingErrorCode.DifferentProfile
            controlUnderTest.localPairingState = Constants.LocalPairingState.Error
            tryCompare(errorText(), "visible", true)
            compare(errorText().text, qsTr("Can't pair different Status profiles"))
            verify(!findChild(controlUnderTest.contentItem, "syncQrLoader").active)
        }

        function test_differentProfileErrorIsShownOnScannerForFourSeconds() {
            const scanner = findChild(controlUnderTest.contentItem, "syncQrLoader")
            verify(scanner.active)
            scanner.item.validTagFound("cs-code")
            compare(resyncRequestedSpy.count, 1)
            controlUnderTest.localPairingErrorCode = Constants.LocalPairingErrorCode.DifferentProfile
            controlUnderTest.localPairingState = Constants.LocalPairingState.Error

            verify(!controlUnderTest.footer.visible)
            tryCompare(errorText(), "visible", true)
            compare(errorText().text, qsTr("Can't pair different Status profiles"))

            verify(!scanner.active)
            wait(3000)
            verify(errorText().visible)
            verify(!scanner.active)
            compare(resyncRequestedSpy.count, 1)
            tryCompare(errorText(), "visible", false, 2000)
            tryVerify(() => scanner.active && scanner.item)
            scanner.item.validTagFound("cs-code")
            compare(resyncRequestedSpy.count, 2)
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
