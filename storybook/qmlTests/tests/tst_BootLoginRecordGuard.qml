import QtQuick
import QtTest

import StatusQ

import mainui

Item {
    id: root

    Component {
        id: storageComponent

        SecureStorage {
            property var creds: ({ "uid_1": "dek:" + "a".repeat(64) })
            property string bootLoginRecord: "{\"version\":1}"
            property int credentialDeleteCalls: 0

            function deleteCredential(account) {
                credentialDeleteCalls++
                delete creds[account]
                return SecureStorage.StatusSuccess
            }
            property int recordWrites: 0
            property int recordWriteStatus: SecureStorage.StatusSuccess

            function hasCredential(account) {
                return creds[account] !== undefined ? SecureStorage.StatusSuccess
                                                    : SecureStorage.StatusNotFound
            }
            function setBootLoginRecord(record) {
                recordWrites++
                if (recordWriteStatus === SecureStorage.StatusSuccess)
                    bootLoginRecord = record
                return recordWriteStatus
            }
            // Statuses the next record deletes return, before the real behavior
            property var recordDeleteFailures: []
            property int recordDeleteCalls: 0
            function deleteBootLoginRecord() {
                recordDeleteCalls++
                if (recordDeleteFailures.length > 0)
                    return recordDeleteFailures.shift()
                if (bootLoginRecord === "")
                    return SecureStorage.StatusNotFound
                bootLoginRecord = ""
                return SecureStorage.StatusSuccess
            }
        }
    }

    Component {
        id: guardComponent

        BootLoginRecordGuard {}
    }

    TestCase {
        name: "BootLoginRecordGuard"

        function createGuard(flagOn) {
            const storage = createTemporaryObject(storageComponent, root)
            const guard = createTemporaryObject(guardComponent, root, {
                secureStorage: storage,
                resumeAfterRestartEnabled: flagOn
            })
            verify(!!guard)
            return guard
        }

        function test_flagOffRemovesTheRecordAtAppStart() {
            const guard = createGuard(false)
            compare(guard.secureStorage.bootLoginRecord, "")
        }

        function test_flagOnKeepsTheRecordAtAppStart() {
            const guard = createGuard(true)
            compare(guard.secureStorage.bootLoginRecord, "{\"version\":1}")
        }

        function test_quitRemovesTheRecordButKeepsTheCredential() {
            const guard = createGuard(true)

            guard.quit()

            compare(guard.secureStorage.bootLoginRecord, "")
            compare(guard.secureStorage.credentialDeleteCalls, 0)
            compare(guard.secureStorage.creds["uid_1"], "dek:" + "a".repeat(64))
        }

        function test_quitSucceedsWhenTheRecordIsGone_data() {
            return [
                { tag: "deleted", record: "{\"version\":1}", status: undefined },
                { tag: "none stored", record: "", status: undefined },
                { tag: "no boot login on this platform", record: "{\"version\":1}", status: SecureStorage.StatusNotSupported },
            ]
        }

        function test_quitSucceedsWhenTheRecordIsGone(data) {
            const guard = createGuard(true)
            guard.secureStorage.bootLoginRecord = data.record
            if (data.status !== undefined)
                guard.secureStorage.recordDeleteFailures = [data.status]

            verify(guard.quit())
            compare(guard.secureStorage.recordDeleteCalls, 1)
        }

        function test_quitRetriesAFailedRecordDeleteOnce() {
            const guard = createGuard(true)
            guard.secureStorage.recordDeleteFailures = [SecureStorage.StatusGenericError]

            verify(guard.quit())
            compare(guard.secureStorage.recordDeleteCalls, 2)
            compare(guard.secureStorage.bootLoginRecord, "")
        }

        // The record may survive: the caller warns instead of quitting into a boot login
        function test_quitFailsWhenTheRecordDeleteFailsTwice() {
            const guard = createGuard(true)
            guard.secureStorage.recordDeleteFailures = [SecureStorage.StatusGenericError,
                                                        SecureStorage.StatusUnavailable]

            verify(!guard.quit())
            compare(guard.secureStorage.recordDeleteCalls, 2)
        }

        readonly property string currentRecord: "{\"version\":1,\"keyUid\":\"uid_1\",\"loginRequest\":{}}"

        // A resumed session (e.g. the app opened after a boot login) runs no post-login
        // tasks: it must still leave a record for the next phone restart
        function test_resumedSessionWritesAMissingRecord() {
            const guard = createGuard(true)
            guard.secureStorage.bootLoginRecord = ""

            guard.keepCurrent(currentRecord)

            compare(guard.secureStorage.bootLoginRecord, currentRecord)
        }

        function test_resumedSessionRewritesAStaleRecord() {
            const guard = createGuard(true)

            guard.keepCurrent(currentRecord)

            compare(guard.secureStorage.recordWrites, 1)
            compare(guard.secureStorage.bootLoginRecord, currentRecord)
        }

        function test_resumedSessionLogsAFailedWrite() {
            const guard = createGuard(true)
            guard.secureStorage.recordWriteStatus = SecureStorage.StatusUnavailable

            ignoreWarning(/keeping the boot-login record current failed/)
            guard.keepCurrent(currentRecord)

            compare(guard.secureStorage.recordWrites, 1)
        }

        function test_resumedSessionWithoutCredentialWritesNoRecord() {
            const guard = createGuard(true)
            guard.secureStorage.bootLoginRecord = ""
            delete guard.secureStorage.creds["uid_1"]

            guard.keepCurrent(currentRecord)

            compare(guard.secureStorage.recordWrites, 0)
            compare(guard.secureStorage.bootLoginRecord, "")
        }

        // Stay logged in off, a keycard profile, the flag off or not Android: Nim sends ""
        function test_resumedSessionWithoutRecordKeepsTheStoredOne() {
            const guard = createGuard(true)

            guard.keepCurrent("")

            compare(guard.secureStorage.recordWrites, 0)
            compare(guard.secureStorage.bootLoginRecord, "{\"version\":1}")
        }

        function test_flagOffResumedSessionWritesNoRecord() {
            const guard = createGuard(false)

            guard.keepCurrent(currentRecord)

            compare(guard.secureStorage.recordWrites, 0)
        }

        function test_keepCurrentReportsWhetherTheRecordWasWritten_data() {
            return [
                { tag: "written", flagOn: true, record: currentRecord, credential: true,
                  writeStatus: SecureStorage.StatusSuccess, written: true },
                { tag: "write failed", flagOn: true, record: currentRecord, credential: true,
                  writeStatus: SecureStorage.StatusGenericError, written: false, warns: true },
                { tag: "no credential", flagOn: true, record: currentRecord, credential: false,
                  writeStatus: SecureStorage.StatusSuccess, written: false },
                { tag: "no record", flagOn: true, record: "", credential: true,
                  writeStatus: SecureStorage.StatusSuccess, written: false },
                { tag: "flag off", flagOn: false, record: currentRecord, credential: true,
                  writeStatus: SecureStorage.StatusSuccess, written: false }
            ]
        }

        function test_keepCurrentReportsWhetherTheRecordWasWritten(data) {
            const guard = createGuard(data.flagOn)
            guard.secureStorage.recordWriteStatus = data.writeStatus
            if (!data.credential)
                delete guard.secureStorage.creds["uid_1"]
            if (data.warns ?? false)
                ignoreWarning(/keeping the boot-login record current failed/)

            compare(guard.keepCurrent(data.record), data.written)
        }
    }
}
