import QtQuick

import StatusQ

// After an app update the boot login replays the previous version's record, and status-go
// applies the login request (wallet, API, nameserver and log settings) only at login. On
// adopt the record is rewritten for this version; when it was from another version, one
// silent relogin (AutoLoginPolicy.AllowOnce) restarts the session with this version's
// request. Android only: elsewhere no record is from another version.
QtObject {
    id: root

    required property bool enabled
    required property SecureStorage secureStorage
    required property BootLoginRecordGuard bootLoginRecordGuard

    // From startRelogin() on: the session ends and must not load the app
    readonly property bool reloginStarted: d.reloginStarted

    // Links, shares and notification taps wait for the next session's appReady
    signal intakeHoldNeeded()
    // End the session for the relogin
    signal reloginNeeded()

    // On every adopt, before its appReady. Returns the profile to relogin when the stored
    // record was from another version (read before the rewrite) and the rewrite succeeded
    // (else the relogin's write fails too and every start relogs in), "" otherwise.
    function keepCurrent(record: string) : string {
        const fromOtherVersion = root.enabled && root.secureStorage.isBootLoginRecordFromOtherVersion()
        const written = root.bootLoginRecordGuard.keepCurrent(record)
        if (!fromOtherVersion)
            return ""
        if (!written) {
            console.warn("boot-login record from another app version, no relogin: this version's record wasn't kept")
            return ""
        }
        return d.keyUidOf(record)
    }

    // Within the adopt, once the caller checked that the next session's silent login can
    // log in the profile keepCurrent() returned
    function startRelogin() : void {
        d.reloginStarted = true
        d.reloginPending = true
        root.intakeHoldNeeded()
    }

    // Once the adopt has finished, never from within it
    function adoptFinished() : void {
        if (!d.reloginPending)
            return
        d.reloginPending = false
        console.info("boot-login record from another app version: relogin to refresh it")
        root.reloginNeeded()
    }

    readonly property QtObject _d: QtObject {
        id: d

        property bool reloginStarted: false
        property bool reloginPending: false

        function keyUidOf(record: string) : string {
            try {
                return JSON.parse(record).keyUid ?? ""
            } catch (e) {
                return ""
            }
        }
    }
}
