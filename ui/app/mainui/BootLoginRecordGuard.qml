import QtQuick

import StatusQ

// The boot-login record outside the login flow: removed at app start when the feature is
// off (no boot login may follow a phone restart) and on Quit, kept current when a session
// is resumed.
QtObject {
    id: root

    required property SecureStorage secureStorage
    required property bool resumeAfterRestartEnabled

    // Quit keeps the "Stay logged in" credential (the next open logs in silently and
    // writes a new boot-login record) but must not resume after a phone restart. False
    // when the record may survive (the delete failed twice): the caller warns.
    function quit() : bool {
        return d.deleteRecord() || d.deleteRecord()
    }

    // A resumed session (the app adopted a running login, e.g. a boot login) runs no
    // post-login tasks: `record` is the logged-in profile's current boot-login record from
    // Nim, "" when none may be kept. Written only next to the profile's credential. True
    // when it was written.
    function keepCurrent(record: string) : bool {
        if (record === "" || !root.resumeAfterRestartEnabled)
            return false
        let keyUid = ""
        try {
            keyUid = JSON.parse(record).keyUid ?? ""
        } catch (e) {
            return false
        }
        if (keyUid === "" || root.secureStorage.hasCredential(keyUid) !== SecureStorage.StatusSuccess)
            return false
        const status = root.secureStorage.setBootLoginRecord(record)
        if (status !== SecureStorage.StatusSuccess) {
            console.warn("keeping the boot-login record current failed, status:", status)
            return false
        }
        return true
    }

    readonly property QtObject _d: QtObject {
        id: d

        // NotSupported: no boot login on this platform, no record can exist
        function deleteRecord() : bool {
            const status = root.secureStorage.deleteBootLoginRecord()
            return status === SecureStorage.StatusSuccess
                    || status === SecureStorage.StatusNotFound
                    || status === SecureStorage.StatusNotSupported
        }
    }

    Component.onCompleted: {
        if (!root.resumeAfterRestartEnabled)
            root.secureStorage.deleteBootLoginRecord()
    }
}
