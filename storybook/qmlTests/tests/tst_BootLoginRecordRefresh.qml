import QtQuick
import QtTest

import StatusQ

import mainui

Item {
    id: root

    Component {
        id: refreshComponent

        BootLoginRecordRefresh {
            id: refresh

            property int reloginCalls: 0
            property int holdIntakeCalls: 0
            property int holdCallsAtRelogin: -1

            enabled: true
            secureStorage: SecureStorage {
                property bool fromOtherVersion: false
                property int recordWriteStatus: SecureStorage.StatusSuccess
                property var writtenRecords: []

                function isBootLoginRecordFromOtherVersion() {
                    return fromOtherVersion
                }
                function hasCredential(keyUid) {
                    return SecureStorage.StatusSuccess
                }
                // The write stamps this version's versionCode into the record
                function setBootLoginRecord(record) {
                    writtenRecords.push(record)
                    if (recordWriteStatus === SecureStorage.StatusSuccess)
                        fromOtherVersion = false
                    return recordWriteStatus
                }
            }
            bootLoginRecordGuard: BootLoginRecordGuard {
                secureStorage: refresh.secureStorage
                resumeAfterRestartEnabled: true
            }

            onReloginNeeded: {
                reloginCalls++
                holdCallsAtRelogin = holdIntakeCalls
            }
            onIntakeHoldNeeded: holdIntakeCalls++
        }
    }

    readonly property string record: JSON.stringify({ version: 1, keyUid: "uid_1", versionCode: 2 })

    TestCase {
        name: "BootLoginRecordRefresh"

        function createRefresh(fromOtherVersion, props) {
            const refresh = createTemporaryObject(refreshComponent, root, props ?? {})
            refresh.secureStorage.fromOtherVersion = fromOtherVersion
            return refresh
        }

        function test_recordFromOtherVersionRequestsOneReloginOnceTheAdoptFinished() {
            const refresh = createRefresh(true)

            compare(refresh.keepCurrent(root.record), "uid_1")
            refresh.startRelogin()
            compare(refresh.reloginStarted, true)
            compare(refresh.reloginCalls, 0)

            refresh.adoptFinished()
            compare(refresh.reloginCalls, 1)
            refresh.adoptFinished()
            compare(refresh.reloginCalls, 1)
            compare(refresh.reloginStarted, true)
        }

        function test_theReloginHoldsTheIntakeBeforeItIsRequested() {
            const refresh = createRefresh(true)

            refresh.keepCurrent(root.record)
            refresh.startRelogin()
            compare(refresh.holdIntakeCalls, 1)

            refresh.adoptFinished()
            compare(refresh.holdCallsAtRelogin, 1)
            compare(refresh.holdIntakeCalls, 1)
        }

        function test_noReloginCandidate_data() {
            return [
                { tag: "this version", enabled: true, fromOtherVersion: false },
                { tag: "flag off", enabled: false, fromOtherVersion: true }
            ]
        }

        // The record is kept current on every adopt
        function test_noReloginCandidate(data) {
            const refresh = createRefresh(data.fromOtherVersion, { enabled: data.enabled })

            compare(refresh.keepCurrent(root.record), "")
            compare(refresh.secureStorage.writtenRecords, [root.record])
            refresh.adoptFinished()
            compare(refresh.reloginCalls, 0)
            compare(refresh.holdIntakeCalls, 0)
            compare(refresh.reloginStarted, false)
        }

        // The relogin's write would fail too, and every start would relogin again
        function test_noReloginWhenTheRecordCannotBeWritten() {
            const refresh = createRefresh(true)
            refresh.secureStorage.recordWriteStatus = SecureStorage.StatusGenericError

            ignoreWarning(/keeping the boot-login record current failed/)
            ignoreWarning(/no relogin: this version's record wasn't kept/)
            compare(refresh.keepCurrent(root.record), "")
            compare(refresh.secureStorage.writtenRecords, [root.record])
        }

        // The rewrite removes the version mismatch, so it is read first
        function test_theVersionIsReadBeforeTheRewrite() {
            const refresh = createRefresh(true)

            compare(refresh.keepCurrent(root.record), "uid_1")
            compare(refresh.secureStorage.fromOtherVersion, false)
        }
    }
}
