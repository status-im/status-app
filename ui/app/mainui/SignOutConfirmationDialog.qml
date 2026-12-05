import QtQuick

import shared.popups
import utils

import StatusQ

ConfirmationDialog {
    id: root

    objectName: "SignOutConfirmationDialog"

    required property SecureStorage secureStorage
    required property string keyUid

    // Store exposing setAutoLoginSuppressed(keyUid, value) -> bool and
    // getBootLoginRecord(keyUid) -> string (PrivacyStore in the app) — an explicit
    // dependency instead of a hidden context-property global.
    required property var privacyStore

    signal signOutRequested()

    QtObject {
        id: d

        function abort() : void {
            Global.displayToastMessage(
                        qsTr("Failed to turn off automatic login — sign out aborted, please try again"),
                        "", "warning", false, Constants.ephemeralNotificationType.danger, "")
            root.close()
        }
    }

    confirmButtonObjectName: "signOutConfirmation"
    headerSettings.title: qsTr("Sign out")
    confirmationText: qsTr("Make sure you have your account password and recovery phrase stored. Without them you can lock yourself out of your account and lose funds.")
    confirmButtonLabel: qsTr("Sign out")

    onConfirmButtonClicked: {
        // A record that may survive would log the profile in again after a phone
        // restart (Android boot login): sign out only once it is verifiably gone. It
        // goes first, so an abort leaves the credential untouched.
        // NotSupported: no boot login on this platform, no record can exist.
        const recordStatus = root.secureStorage.deleteBootLoginRecord()
        if (recordStatus !== SecureStorage.StatusSuccess
                && recordStatus !== SecureStorage.StatusNotFound
                && recordStatus !== SecureStorage.StatusNotSupported) {
            d.abort()
            return
        }
        // Then the auto-login credential (startup trusts credential presence). The
        // per-account preference deliberately survives (the next explicit login
        // re-stores a fresh credential), and the biometric item is intentionally
        // untouched. NotSupported counts as verified: it only ever comes from the stub
        // backend (no implementation on this platform), where no build could ever have
        // stored a credential; a store THIS process merely cannot reach (e.g. an
        // unsigned dev build) reports Unavailable and is handled below.
        const status = root.secureStorage.deleteCredential(root.keyUid)
        const deletionVerified = status === SecureStorage.StatusSuccess
                              || status === SecureStorage.StatusNotFound
                              || status === SecureStorage.StatusNotSupported
        if (!deletionVerified) {
            // The credential may still exist (transient failure, timeout, locked
            // keyring, inaccessible keychain). Durably suppress startup auto-login for
            // this profile instead of trapping the user in the session — an explicit
            // sign-out can then never be undone by a backend that becomes reachable
            // before the next launch; the next explicit login lifts the suppression and
            // reconciles the stored credential. The setter flushes to disk and reports
            // whether the marker verifiably persisted (the app may be killed on the
            // login screen that follows): when NEITHER the deletion NOR the suppression can be
            // confirmed, keep the session so the user can retry.
            const suppressed = root.privacyStore.setAutoLoginSuppressed(root.keyUid, true)
            if (!suppressed) {
                // The session stays: the record deleted above is written back
                if (recordStatus === SecureStorage.StatusSuccess) {
                    const record = root.privacyStore.getBootLoginRecord(root.keyUid)
                    if (record !== "")
                        root.secureStorage.setBootLoginRecord(record)
                }
                d.abort()
                return
            }
        }
        root.signOutRequested()
    }
}
