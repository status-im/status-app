import QtQuick
import QtTest

import StatusQ

import AppLayouts.Profile.stores

import mainui

Item {
    id: root

    PrivacyStore {
        id: privacyStoreStub

        readonly property string keyUid: "uid_zero"
        property bool zeroOnboarded: false
        property string sessionCredential: "dek:session"
        property var stayLoggedInCalls: []

        function setStayLoggedIn(value) { stayLoggedInCalls.push(value) }
        function getZeroOnboardedCredentialForStorage(keyUid) { return sessionCredential }
    }

    SecureStorage {
        id: secureStorageStub

        property bool available: true
        property int hasStatus: SecureStorage.StatusNotFound
        property int setStatus: SecureStorage.StatusSuccess
        property var setCalls: []
        property int hasCalls: 0

        function hasCredential(account) {
            hasCalls++
            return hasStatus
        }
        function setCredential(account, credential) {
            setCalls.push({ account, credential })
            return setStatus
        }
    }

    Component {
        id: keeperComponent

        ZeroOnboardedCredentialKeeper {
            privacyStore: privacyStoreStub
            secureStorage: secureStorageStub
            applicationActive: false
        }
    }

    TestCase {
        name: "ZeroOnboardedCredentialKeeper"

        function init() {
            privacyStoreStub.zeroOnboarded = true
            privacyStoreStub.sessionCredential = "dek:session"
            privacyStoreStub.stayLoggedInCalls = []
            secureStorageStub.available = true
            secureStorageStub.hasStatus = SecureStorage.StatusNotFound
            secureStorageStub.setStatus = SecureStorage.StatusSuccess
            secureStorageStub.setCalls = []
            secureStorageStub.hasCalls = 0
        }

        function activate(keeper) {
            keeper.applicationActive = false
            keeper.applicationActive = true
        }

        // E.g. the app stopped after the profile was created but before its credential was saved
        function test_missingCredentialStored() {
            createTemporaryObject(keeperComponent, root)

            compare(secureStorageStub.setCalls, [{ account: "uid_zero", credential: "dek:session" }])
            compare(privacyStoreStub.stayLoggedInCalls, [true])
        }

        // The main app may get its store after the keeper exists
        function test_storedOnceTheStoreArrives() {
            const keeper = createTemporaryObject(keeperComponent, root, { privacyStore: null })
            compare(secureStorageStub.setCalls, [])

            keeper.privacyStore = privacyStoreStub
            compare(secureStorageStub.setCalls.length, 1)

            keeper.privacyStore = null
            keeper.privacyStore = privacyStoreStub
            compare(secureStorageStub.setCalls.length, 1)
        }

        function test_nothingStored_data() {
            return [
                { tag: "regular profile", zeroOnboarded: false, available: true,
                    hasStatus: SecureStorage.StatusNotFound, credential: "dek:session" },
                { tag: "credential present", zeroOnboarded: true, available: true,
                    hasStatus: SecureStorage.StatusSuccess, credential: "dek:session" },
                { tag: "storage unavailable", zeroOnboarded: true, available: false,
                    hasStatus: SecureStorage.StatusNotFound, credential: "dek:session" },
                { tag: "storage unreachable", zeroOnboarded: true, available: true,
                    hasStatus: SecureStorage.StatusUnavailable, credential: "dek:session" },
                { tag: "export refused", zeroOnboarded: true, available: true,
                    hasStatus: SecureStorage.StatusNotFound, credential: "" },
            ]
        }
        function test_nothingStored(data) {
            privacyStoreStub.zeroOnboarded = data.zeroOnboarded
            privacyStoreStub.sessionCredential = data.credential
            secureStorageStub.available = data.available
            secureStorageStub.hasStatus = data.hasStatus
            createTemporaryObject(keeperComponent, root)

            compare(secureStorageStub.setCalls, [])
            compare(privacyStoreStub.stayLoggedInCalls, [])
        }

        function test_preferenceUntouchedWhenStoringFails() {
            secureStorageStub.setStatus = SecureStorage.StatusGenericError
            createTemporaryObject(keeperComponent, root)

            compare(secureStorageStub.setCalls.length, 1)
            compare(privacyStoreStub.stayLoggedInCalls, [])
        }

        // Undecided at session start: tried again when the app comes back
        function test_retriedWhenActivated_data() {
            return [
                { tag: "storage unavailable", available: false, hasStatus: SecureStorage.StatusNotFound,
                    setStatus: SecureStorage.StatusSuccess },
                { tag: "storage unreachable", available: true, hasStatus: SecureStorage.StatusUnavailable,
                    setStatus: SecureStorage.StatusSuccess },
                { tag: "write failed", available: true, hasStatus: SecureStorage.StatusNotFound,
                    setStatus: SecureStorage.StatusGenericError },
            ]
        }
        function test_retriedWhenActivated(data) {
            secureStorageStub.available = data.available
            secureStorageStub.hasStatus = data.hasStatus
            secureStorageStub.setStatus = data.setStatus
            const keeper = createTemporaryObject(keeperComponent, root)
            compare(privacyStoreStub.stayLoggedInCalls, [])

            secureStorageStub.available = true
            secureStorageStub.hasStatus = SecureStorage.StatusNotFound
            secureStorageStub.setStatus = SecureStorage.StatusSuccess
            activate(keeper)

            compare(secureStorageStub.setCalls[secureStorageStub.setCalls.length - 1],
                    { account: "uid_zero", credential: "dek:session" })
            compare(privacyStoreStub.stayLoggedInCalls, [true])
        }

        function test_notRetriedOnceDecided_data() {
            return [
                { tag: "stored", zeroOnboarded: true, hasStatus: SecureStorage.StatusNotFound },
                { tag: "credential present", zeroOnboarded: true, hasStatus: SecureStorage.StatusSuccess },
                { tag: "regular profile", zeroOnboarded: false, hasStatus: SecureStorage.StatusNotFound },
            ]
        }
        function test_notRetriedOnceDecided(data) {
            privacyStoreStub.zeroOnboarded = data.zeroOnboarded
            secureStorageStub.hasStatus = data.hasStatus
            const keeper = createTemporaryObject(keeperComponent, root)
            const hasCalls = secureStorageStub.hasCalls

            secureStorageStub.hasStatus = SecureStorage.StatusNotFound
            activate(keeper)

            compare(secureStorageStub.hasCalls, hasCalls)
        }
    }
}
