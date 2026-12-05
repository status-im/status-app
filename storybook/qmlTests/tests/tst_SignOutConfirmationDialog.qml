import QtQuick
import QtTest

import StatusQ

import mainui

Item {
    id: root

    width: 600
    height: 500

    // Interleaved call log proving the record-then-credential delete ordering
    property var callLog: []

    Component {
        id: dialogComponent

        SignOutConfirmationDialog {
            parent: root

            secureStorage: SecureStorage {
                property int deleteStatus: SecureStorage.StatusSuccess
                property var deleteCalls: []

                function deleteCredential(account) {
                    deleteCalls.push(account)
                    root.callLog.push("delete:" + account)
                    return deleteStatus
                }

                property int recordDeleteCalls: 0
                property int recordDeleteStatus: SecureStorage.StatusSuccess
                function deleteBootLoginRecord() {
                    recordDeleteCalls++
                    root.callLog.push("deleteRecord")
                    return recordDeleteStatus
                }

                function setBootLoginRecord(record) {
                    root.callLog.push("setRecord:" + record)
                    return SecureStorage.StatusSuccess
                }
            }
            keyUid: "key-uid-1"

            // Store wrapping the auto-login suppression (PrivacyStore in the app);
            // the real setter flushes to disk and reports whether the marker persisted.
            privacyStore: QtObject {
                property bool suppressionResult: true
                function setAutoLoginSuppressed(keyUid, value) {
                    root.callLog.push("suppress:" + keyUid + ":" + value)
                    return suppressionResult
                }
                property string bootLoginRecord: "record-1"
                function getBootLoginRecord(keyUid) {
                    return keyUid === "key-uid-1" ? bootLoginRecord : ""
                }
            }

            onSignOutRequested: root.callLog.push("signout")
        }
    }

    TestCase {
        name: "SignOutConfirmationDialog"
        when: windowShown

        property var dialog: null

        function init() {
            root.callLog = []
        }

        function cleanup() {
            dialog = null
        }

        function test_confirm_data() {
            return [
                { tag: "verified deletion", status: SecureStorage.StatusSuccess, suppresses: false, signsOut: true },
                { tag: "nothing stored", status: SecureStorage.StatusNotFound, suppresses: false, signsOut: true },
                { tag: "no backend on this platform", status: SecureStorage.StatusNotSupported, suppresses: false, signsOut: true },
                { tag: "generic error", status: SecureStorage.StatusGenericError, suppresses: true, signsOut: true },
                { tag: "unavailable (incl. inaccessible keychain)", status: SecureStorage.StatusUnavailable, suppresses: true, signsOut: true },
                { tag: "indeterminate", status: SecureStorage.StatusIndeterminate, suppresses: true, signsOut: true },
                { tag: "suppression also unverified -> abort", status: SecureStorage.StatusUnavailable, suppresses: true, suppressionFails: true, restoresRecord: true, signsOut: false },
            ]
        }

        // Sign-out proceeds only after the credential is either verifiably gone
        // (deleted, never present, or NotSupported — the stub backend, where no build
        // could ever have stored one) or startup auto-login has been VERIFIABLY
        // suppressed on disk for the profile (the process may hard-exit right after).
        // When neither can be confirmed, the session is kept so the user can retry.
        // The record goes first, then the credential, with the correct key.
        function test_confirm(data) {
            dialog = createTemporaryObject(dialogComponent, root)
            verify(!!dialog)
            dialog.secureStorage.deleteStatus = data.status
            dialog.privacyStore.suppressionResult = !data.suppressionFails
            dialog.open()
            tryVerify(() => dialog.opened)

            dialog.confirmButtonClicked()

            compare(dialog.secureStorage.deleteCalls.length, 1)
            compare(dialog.secureStorage.deleteCalls[0], "key-uid-1")

            let expected = "deleteRecord,delete:key-uid-1"
            if (data.suppresses)
                expected += ",suppress:key-uid-1:true"
            if (data.restoresRecord)
                expected += ",setRecord:record-1"
            if (data.signsOut)
                expected += ",signout"
            compare(root.callLog.join(","), expected)

            if (!data.signsOut)
                tryVerify(() => !dialog.opened) // session kept; dialog dismissed for retry
        }

        // A signed-out profile must not resume after a phone restart
        function test_confirmRemovesTheBootLoginRecord() {
            dialog = createTemporaryObject(dialogComponent, root)
            verify(!!dialog)
            dialog.open()
            tryVerify(() => dialog.opened)

            dialog.confirmButtonClicked()

            compare(dialog.secureStorage.recordDeleteCalls, 1)
        }
    
        function test_recordDelete_data() {
            return [
                { tag: "deleted", status: SecureStorage.StatusSuccess, signsOut: true },
                { tag: "none stored", status: SecureStorage.StatusNotFound, signsOut: true },
                { tag: "no boot login on this platform", status: SecureStorage.StatusNotSupported, signsOut: true },
                { tag: "generic error -> abort", status: SecureStorage.StatusGenericError, signsOut: false },
                { tag: "unavailable -> abort", status: SecureStorage.StatusUnavailable, signsOut: false },
            ]
        }

        // A boot-login record that may survive would log the signed-out profile in again
        // after the next phone restart: sign-out aborts unless it is verifiably gone
        function test_recordDelete(data) {
            dialog = createTemporaryObject(dialogComponent, root)
            verify(!!dialog)
            dialog.secureStorage.recordDeleteStatus = data.status
            dialog.open()
            tryVerify(() => dialog.opened)

            dialog.confirmButtonClicked()

            compare(root.callLog.includes("signout"), data.signsOut)
            compare(root.callLog.some(e => e.startsWith("suppress:")), false)
            // An abort leaves the credential untouched
            compare(dialog.secureStorage.deleteCalls.length, data.signsOut ? 1 : 0)
            if (!data.signsOut)
                tryVerify(() => !dialog.opened)
        }

        function test_abortRestoresTheDeletedRecord_data() {
            return [
                { tag: "record deleted -> written back", recordStatus: SecureStorage.StatusSuccess,
                  expected: "deleteRecord,delete:key-uid-1,suppress:key-uid-1:true,setRecord:record-1" },
                { tag: "none stored -> nothing written", recordStatus: SecureStorage.StatusNotFound,
                  expected: "deleteRecord,delete:key-uid-1,suppress:key-uid-1:true" },
                { tag: "no record for the session -> nothing written", recordStatus: SecureStorage.StatusSuccess,
                  record: "", expected: "deleteRecord,delete:key-uid-1,suppress:key-uid-1:true" },
            ]
        }

        // An abort after the record was deleted keeps the session: its record is written
        // back, or the session would not resume after a phone restart
        function test_abortRestoresTheDeletedRecord(data) {
            dialog = createTemporaryObject(dialogComponent, root)
            verify(!!dialog)
            dialog.secureStorage.recordDeleteStatus = data.recordStatus
            dialog.secureStorage.deleteStatus = SecureStorage.StatusUnavailable
            dialog.privacyStore.suppressionResult = false
            if (data.record !== undefined)
                dialog.privacyStore.bootLoginRecord = data.record
            dialog.open()
            tryVerify(() => dialog.opened)

            dialog.confirmButtonClicked()

            compare(root.callLog.join(","), data.expected)
            tryVerify(() => !dialog.opened)
        }
    }
}
