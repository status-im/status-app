import QtQuick
import QtTest

import StatusQ
import StatusQ.TestHelpers
import StatusQ.Core.Utils as SQUtils

import AppLayouts.Onboarding
import AppLayouts.Onboarding.stores
import AppLayouts.Onboarding.enums

import utils

import Models

Item {
    id: root

    property var pendingCredentialsAtStart: []

    width: 1200
    height: 700

    readonly property string dummyDekHex: "a".repeat(64)
    property var loginModel: accountsModel
    readonly property string dummyRecord: JSON.stringify({
        version: 1, keyUid: "uid_1",
        initRequest: { dataDir: "/data" },
        loginRequest: { keyUid: "uid_1", kdfIterations: 3200 } })

    QtObject {
        id: flagsOff
        readonly property bool keycardEnabled: false
        readonly property bool privacyModeFeatureEnabled: false
        readonly property bool resumeAfterRestartEnabled: false
    }

    // The login state the next wrapper's store reports at startup
    property int startupLoginState: Onboarding.LoginState.None

    LoginAccountsModel {
        id: accountsModel
    }

    ListModel {
        id: emptyModel
    }

    Component {
        id: wrapperComponent

        StartupOnboardingWrapper {
            anchors.fill: parent

            featureFlagsStore: QtObject {
                readonly property bool keycardEnabled: false
                readonly property bool privacyModeFeatureEnabled: false
                readonly property bool resumeAfterRestartEnabled: true
            }
            languageStore: QtObject {
                readonly property var availableLanguages: ["en"]
                readonly property string currentLanguage: "en"
                function changeLanguage(code, restart) {}
            }

            keychain: Keychain {
                readonly property bool available: false
                function hasCredential(account) { return Keychain.StatusNotFound }
                function saveCredential(account, credential) { return Keychain.StatusSuccess }
                function deleteCredential(account) { return Keychain.StatusSuccess }
                function requestGetCredential(reason, account) {}
                function cancelActiveRequest() {}
            }

            secureStorage: SecureStorage {
                property bool available: true
                property int getStatus: SecureStorage.StatusSuccess
                property var creds: ({})
                property var deleteCalls: []

                function hasCredential(account) {
                    return creds[account] !== undefined ? SecureStorage.StatusSuccess
                                                        : SecureStorage.StatusNotFound
                }
                function getCredential(account) {
                    if (getStatus !== SecureStorage.StatusSuccess)
                        return { status: getStatus, credential: "" }
                    const value = creds[account]
                    return { status: value === undefined ? SecureStorage.StatusNotFound
                                                         : SecureStorage.StatusSuccess,
                             credential: value === undefined ? "" : value }
                }
                property int setStatus: SecureStorage.StatusSuccess
                function setCredential(account, credential) {
                    if (setStatus !== SecureStorage.StatusSuccess)
                        return setStatus
                    creds[account] = credential
                    return SecureStorage.StatusSuccess
                }
                property int deleteStatus: SecureStorage.StatusSuccess
                function deleteCredential(account) {
                    deleteCalls.push(account)
                    if (deleteStatus !== SecureStorage.StatusSuccess)
                        return deleteStatus
                    if (creds[account] === undefined)
                        return SecureStorage.StatusNotFound
                    delete creds[account]
                    return SecureStorage.StatusSuccess
                }

                property string bootLoginRecord: ""
                property int recordDeleteCalls: 0
                property int recordSetStatus: SecureStorage.StatusSuccess
                function setBootLoginRecord(record) {
                    if (recordSetStatus !== SecureStorage.StatusSuccess)
                        return recordSetStatus
                    bootLoginRecord = record
                    return SecureStorage.StatusSuccess
                }
                function deleteBootLoginRecord() {
                    recordDeleteCalls++
                    if (bootLoginRecord === "")
                        return SecureStorage.StatusNotFound
                    bootLoginRecord = ""
                    return SecureStorage.StatusSuccess
                }
                property int recordDeleteForStatus: SecureStorage.StatusSuccess
                function deleteBootLoginRecordFor(keyUid) {
                    if (recordDeleteForStatus !== SecureStorage.StatusSuccess)
                        return recordDeleteForStatus
                    if (bootLoginRecord === "" || JSON.parse(bootLoginRecord).keyUid !== keyUid)
                        return SecureStorage.StatusNotFound
                    bootLoginRecord = ""
                    return SecureStorage.StatusSuccess
                }
            }

            lastSelectedProfileKeyUid: "uid_1"

            // The storybook stub of OnboardingStore is empty; the API used by the
            // wrapper and layout is declared here (same pattern as tst_OnboardingLayout)
            onboardingStore: OnboardingStore {
                property var loginAccountsModel: root.loginModel

                readonly property int keycardState: -1
                readonly property string keycardUID: ""
                readonly property string keycardKeyUID: ""
                readonly property int syncState: 0
                property int keycardRemainingPinAttempts: 5
                property int keycardRemainingPukAttempts: 5
                readonly property bool keycardStatusAvailable: false
                readonly property int keycardAvailableSlots: 0
                readonly property string keycardCardMetadataName: ""
                readonly property string keycardCardMetadataWalletAccountsJson: ""
                readonly property int convertKeycardAccountState: 0
                readonly property bool convertKeycardAccountRestartRequired: false

                function getPasswordStrengthScore(password) { return 4 }
                function isProfileMigratedToDEKEncryption(keyUid) { return true }
                function validMnemonic(mnemonic) { return true }
                function isMnemonicDuplicate(mnemonic) { return false }
                function validateLocalPairingConnectionString(connectionString) { return false }
                function inputConnectionStringForBootstrapping(connectionString) {}
                // Called by finishOnboardingFlow when set, e.g. to emit loginAdopted
                property var finishOnboardingFlowHook: null
                function finishOnboardingFlow(flow, data) {
                    return finishOnboardingFlowHook ? finishOnboardingFlowHook() : ""
                }
                property var loginRequestedCalls: []
                function loginRequested(keyUid, method, data) {
                    loginRequestedCalls.push({ keyUid, method, data })
                }

                property string zeroOnboardedKeyUid: ""
                function canLogIn(keyUid) {
                    return keyUid === zeroOnboardedKeyUid
                            || !!SQUtils.ModelUtils.getByKey(loginAccountsModel, "keyUid", keyUid)
                }
                property bool zeroOnboardingAllowed: false
                property int startZeroOnboardingCalls: 0
                // Called by startZeroOnboarding when set, e.g. to report an error while it runs
                property var startZeroOnboardingHook: null
                function startZeroOnboarding() {
                    startZeroOnboardingCalls++
                    return startZeroOnboardingHook ? startZeroOnboardingHook() : ""
                }
                property var deleteMultiaccountCalls: []
                function deleteMultiaccountRequested(keyUid) {
                    deleteMultiaccountCalls.push(keyUid)
                    if (keyUid === zeroOnboardedKeyUid)
                        zeroOnboardedKeyUid = ""
                    return ""
                }
                property var zeroOnboardedCredentialsToRemove: root.pendingCredentialsAtStart.slice()
                function confirmZeroOnboardedCredentialRemoved(keyUid) {
                    zeroOnboardedCredentialsToRemove = zeroOnboardedCredentialsToRemove.filter(k => k !== keyUid)
                }

                readonly property int startupLoginState: root.startupLoginState
                signal appShellReady()
                signal appLoaded()
                property var selectLoginAccountCalls: []
                function selectLoginAccount(keyUid) {
                    selectLoginAccountCalls.push(keyUid)
                }

                signal accountLoginError(string error, bool wrongPassword)
                signal loginAdopted()
                signal adoptedLoginFailed(string error)
                signal loginCredentialUnverified()
                signal stayLoggedInSaveRequested(string keyUid, string credential, bool enablePreference, string bootLoginRecord)
                signal stayLoggedInDeleteRequested(string keyUid)
                signal bootLoginRecordDeleteRequested()
                signal bootLoginRecordKeepCurrentRequested(string bootLoginRecord)

                // Settings wrappers the real store exposes (store-layer rule)
                property bool stayLoggedIn: false
                property var suppressionCalls: []
                function setStayLoggedIn(value) { stayLoggedIn = value }
                function setAutoLoginSuppressed(keyUid, value) {
                    suppressionCalls.push({ keyUid, value })
                    return true
                }
            }
        }
    }

    StatusTestCase {
        name: "StartupOnboardingWrapper_autoLoginFallback"
        when: windowShown

        function init() {
            root.loginModel = accountsModel
        }

        property var wrapper: null

        function cleanup() {
            wrapper = null
        }

        // A failed silent auto-login must delete the ATTEMPTED profile's credential
        // exactly once, through the wrapper's real error handler; a later manual-login
        // error while ANOTHER profile is selected must not touch that profile's
        // credential.
        function test_autoLoginFailureDeletesOnlyTheAttemptedProfile() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)

            const layout = findChild(wrapper, "startupOnboardingLayout")
            verify(!!layout)

            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.creds["uid_2"] = "dek:" + root.dummyDekHex

            wrapper.autoLoginEnabled = true // triggers the one-shot attempt (profile A)
            tryVerify(() => layout.autoLoginAttempted)

            // First login error: the auto-login failed — A's credential is deleted,
            // exactly once, using the RECORDED key UID
            wrapper.onboardingStore.accountLoginError("stale dek", false)
            compare(wrapper.secureStorage.deleteCalls.length, 1)
            compare(wrapper.secureStorage.deleteCalls[0], "uid_1")
            compare(wrapper.secureStorage.creds["uid_1"], undefined)

            // The user switches to profile B; a manual login fails. Were the handler
            // still keyed on the mutable current selection, B's valid credential would
            // be deleted here.
            wrapper.lastSelectedProfileKeyUid = "uid_2"
            wrapper.onboardingStore.accountLoginError("wrong password", false)

            compare(wrapper.secureStorage.deleteCalls.length, 1)
            compare(wrapper.secureStorage.creds["uid_2"], "dek:" + root.dummyDekHex)
        }

        // A busy rejection of the silent auto-login, reported as a login error (nothing to
        // adopt, or the login state unreadable), never tested the credential: it stays.
        function test_autoLoginBusyRejectionKeepsTheCredential() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)

            const layout = findChild(wrapper, "startupOnboardingLayout")
            verify(!!layout)

            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)

            wrapper.onboardingStore.loginCredentialUnverified()
            wrapper.onboardingStore.accountLoginError("already logged in", false)

            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
        }

        // Lifecycle cleanup (keycard conversion): the store's delete request removes
        // the silent credential through the wrapper's real handler.
        function test_stayLoggedInDeleteRequestRemovesCredential() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)

            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.onboardingStore.stayLoggedIn = true
            wrapper.onboardingStore.stayLoggedInDeleteRequested("uid_1")

            compare(wrapper.secureStorage.creds["uid_1"], undefined)
            compare(wrapper.secureStorage.deleteCalls.length, 1)
            compare(wrapper.secureStorage.deleteCalls[0], "uid_1")
            compare(wrapper.onboardingStore.stayLoggedIn, false) // verified deletion -> pref off
        }

        // Onboarding opt-in: the preference becomes stored only on a VERIFIED credential
        // write — an unverified write (e.g. locked keyring) must not leave the toggle ON
        // with nothing stored. Every explicit login lifts the auto-login suppression.
        function test_stayLoggedInSavePreferenceRequiresVerifiedWrite() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const store = wrapper.onboardingStore

            wrapper.secureStorage.setStatus = SecureStorage.StatusUnavailable
            store.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex, true, "")
            compare(store.stayLoggedIn, false)
            compare(store.suppressionCalls.length, 1)
            compare(store.suppressionCalls[0].keyUid, "uid_1")
            compare(store.suppressionCalls[0].value, false)

            wrapper.secureStorage.setStatus = SecureStorage.StatusSuccess
            store.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex, true, "")
            compare(store.stayLoggedIn, true)
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
        }

        // A failed MANUAL login must keep showing the error on the login screen
        // (red border + "Password incorrect") — the wrapper's splash cleanup must not
        // recreate the screen and lose the error state the layout just set (#23055).
        function test_manualLoginErrorStaysVisibleOnTheLoginScreen() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)

            const layout = findChild(wrapper, "startupOnboardingLayout")
            verify(!!layout)
            layout.restartFlow()
            tryVerify(() => !!layout.stack.currentItem)

            const userSelector = findChild(layout.stack.currentItem, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection("uid_1")

            // Manual login via the LAYOUT's signal — the wrapper reacts by pushing the
            // splash screen above the login screen (the production sequence)
            layout.loginRequested("uid_1", Onboarding.LoginMethod.Password, { password: "wrong" })
            tryVerify(() => layout.stack.currentItem !== layout.stack.loginScreen,
                      2000, "the splash must be pushed above the login screen")

            wrapper.onboardingStore.accountLoginError("login failed", true)

            // back in place at once, no slide-in transition
            compare(layout.stack.currentItem, layout.stack.loginScreen)
            verify(!layout.stack.busy)

            // Back on a login screen that SHOWS the error (red border via validationError)
            tryVerify(() => {
                const screen = layout.stack.loginScreen
                if (!screen)
                    return false
                const passwordBox = findChild(screen, "passwordBox")
                return !!passwordBox && passwordBox.validationError.indexOf("Password incorrect") >= 0
            }, 2000, "login screen must display the manual-login error")
        }

        // Even with the preference ON — e.g. a keycard profile converted while the
        // preference survived — an empty-credential request is reconciliation-only:
        // never store an empty string, remove any leftover credential.
        function test_stayLoggedInSaveEmptyNeverStores() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.onboardingStore.stayLoggedIn = true
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "", false, "")

            compare(wrapper.secureStorage.creds["uid_1"], undefined)
        }

        // Preference OFF: the task sends an empty credential (no DEK export) and any
        // stale stored credential is reconciled away.
        function test_stayLoggedInSavePrefOffReconcilesStaleCredential() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)

            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "", false, "")

            compare(wrapper.secureStorage.creds["uid_1"], undefined)
            compare(wrapper.onboardingStore.stayLoggedIn, false)
        }

        function test_stayLoggedInIndeterminateEnable_data() {
            return [
                { tag: "cleanup verified", deleteStatus: SecureStorage.StatusSuccess,
                    enabled: false, warned: false },
                { tag: "cleanup unverified", deleteStatus: SecureStorage.StatusIndeterminate,
                    enabled: true, warned: true },
            ]
        }

        function test_stayLoggedInIndeterminateEnable(data) {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const unconfirmedSpy = signalSpy.createObject(wrapper, {
                target: wrapper, signalName: "stayLoggedInSaveUnconfirmed" })
            wrapper.secureStorage.setStatus = SecureStorage.StatusIndeterminate
            wrapper.secureStorage.deleteStatus = data.deleteStatus

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex, true, "")

            compare(wrapper.secureStorage.deleteCalls.length, 1)
            compare(wrapper.onboardingStore.stayLoggedIn, data.enabled)
            compare(unconfirmedSpy.count, data.warned ? 1 : 0)
        }

        function test_selectLoginAccountBindsInitialProfileAndDetachesForNewProfile() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            verify(!!layout)
            const store = wrapper.onboardingStore
            store.selectLoginAccountCalls = []
            const profileSpy = signalSpy.createObject(wrapper, {
                target: wrapper, signalName: "profileSelected" })

            layout.restartFlow()
            tryVerify(() => store.selectLoginAccountCalls.length > 0)
            compare(store.selectLoginAccountCalls[store.selectLoginAccountCalls.length - 1], "uid_1")
            compare(profileSpy.count, 0)

            const loginScreen = layout.stack.loginScreen
            verify(!!loginScreen)
            store.selectLoginAccountCalls = []
            loginScreen.onboardingCreateProfileFlowRequested()
            tryVerify(() => store.selectLoginAccountCalls.length > 0)
            compare(store.selectLoginAccountCalls[store.selectLoginAccountCalls.length - 1], "")
        }

        // Without an opt-in the preference is already ON; next login reconciles
        function test_stayLoggedInIndeterminateFollowStoredKeepsCredential() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.onboardingStore.stayLoggedIn = true
            wrapper.secureStorage.setStatus = SecureStorage.StatusIndeterminate

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex, false, "")

            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(wrapper.onboardingStore.stayLoggedIn, true)
        }
    }

    StatusTestCase {
        name: "StartupOnboardingWrapper_zeroOnboarding"
        when: windowShown

        readonly property string zeroKeyUid: "uid_zero"

        function init() {
            root.loginModel = emptyModel
        }

        function cleanup() {
            root.startupLoginState = Onboarding.LoginState.None
        }

        // A device whose only profile, if any, is the zero-onboarded one (left out of the login list)
        function createWrapper(zeroOnboardedKeyUid, zeroOnboardingAllowed) {
            const wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.onboardingStore.zeroOnboardedKeyUid = zeroOnboardedKeyUid
            wrapper.onboardingStore.zeroOnboardingAllowed = zeroOnboardingAllowed
            tryCompare(layoutOf(wrapper), "currentPageName", "WelcomePage")
            return wrapper
        }

        function layoutOf(wrapper) {
            return findChild(wrapper, "startupOnboardingLayout")
        }

        function test_createsProfileWhenAllowed() {
            const wrapper = createWrapper("", true)
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 1)
            tryVerify(() => layoutOf(wrapper).stack.currentItem.objectName === "splashScreenV2")
        }

        function test_noCreationWithoutSecureStorage() {
            const wrapper = createWrapper("", true)
            wrapper.secureStorage.available = false
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 0)
            compare(layoutOf(wrapper).currentPageName, "WelcomePage")
        }

        // Reachable but refusing writes (Linux locked keyring)
        function test_noCreationWhenStorageRefusesWrites_data() {
            return [
                { tag: "unavailable", status: SecureStorage.StatusUnavailable },
                { tag: "indeterminate", status: SecureStorage.StatusIndeterminate },
            ]
        }
        function test_noCreationWhenStorageRefusesWrites(data) {
            const wrapper = createWrapper("", true)
            wrapper.secureStorage.setStatus = data.status
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 0)
            compare(layoutOf(wrapper).currentPageName, "WelcomePage")
        }

        function test_writeProbeLeavesNothingStored() {
            const wrapper = createWrapper("", true)
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 1)
            compare(Object.keys(wrapper.secureStorage.creds).length, 0)
            compare(wrapper.secureStorage.deleteCalls.length, 1)
        }

        function test_noCreationWhenNotAllowed() {
            const wrapper = createWrapper("", false)
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 0)
        }

        // A failed creation shows Welcome and is not retried in that run
        function test_failedCreationFallsBackToWelcomeOnce() {
            const wrapper = createWrapper("", true)
            wrapper.autoLoginEnabled = true
            wrapper.onboardingStore.accountLoginError("creation failed", false)
            tryCompare(layoutOf(wrapper), "currentPageName", "WelcomePage")

            wrapper.autoLoginEnabled = false
            wrapper.autoLoginEnabled = true
            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 1)
        }

        function notice(wrapper) {
            return findChild(wrapper, "existingProfileUnavailableNotice")
        }

        // The profile exists but could not be opened this run
        function test_unavailableProfileNotice_data() {
            return [
                { tag: "storage unreachable", unreachable: true, unavailable: false, missing: false, loginFails: false },
                { tag: "storage unavailable", unreachable: false, unavailable: true, missing: false, loginFails: false },
                { tag: "credential not found", unreachable: false, unavailable: false, missing: true, loginFails: false },
                { tag: "login failed", unreachable: false, unavailable: false, missing: false, loginFails: true },
            ]
        }
        function test_unavailableProfileNotice(data) {
            const wrapper = createWrapper(zeroKeyUid, false)
            if (!data.missing)
                wrapper.secureStorage.creds[zeroKeyUid] = "dek:" + root.dummyDekHex
            if (data.unreachable)
                wrapper.secureStorage.getStatus = SecureStorage.StatusUnavailable
            if (data.unavailable)
                wrapper.secureStorage.available = false
            wrapper.autoLoginEnabled = true
            if (data.loginFails)
                wrapper.onboardingStore.accountLoginError("file is not a database", false)

            tryCompare(layoutOf(wrapper), "currentPageName", "WelcomePage")
            tryVerify(() => !!notice(wrapper) && notice(wrapper).visible)
            compare(notice(wrapper).text, qsTr("Your existing profile couldn't be opened on this device. Restart the app to try again. Creating a new profile or logging in will delete it."))
        }

        // After "Create / Log in" → Continue the user already knows
        function test_noNoticeAfterSignOut() {
            const wrapper = createWrapper(zeroKeyUid, false)
            wrapper.secureStorage.getStatus = SecureStorage.StatusUnavailable
            verify(!notice(wrapper) || !notice(wrapper).visible)
        }

        function test_noNoticeWithoutZeroOnboardedProfile() {
            const wrapper = createWrapper("", false)
            wrapper.secureStorage.available = false
            wrapper.autoLoginEnabled = true
            verify(!notice(wrapper) || !notice(wrapper).visible)
        }

        // The boot-login record follows the credential: a removed profile's record goes too
        function test_removedProfilesBootLoginRecordDeleted() {
            const wrapper = createWrapper("", false)
            wrapper.secureStorage.bootLoginRecord = JSON.stringify({ version: 1, keyUid: "uid_old" })
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old"]

            compare(wrapper.secureStorage.bootLoginRecord, "")
        }

        function test_removedProfilesFailedBootLoginRecordDeleteWarns() {
            const wrapper = createWrapper("", false)
            wrapper.secureStorage.bootLoginRecord = JSON.stringify({ version: 1, keyUid: "uid_old" })
            wrapper.secureStorage.recordDeleteForStatus = SecureStorage.StatusUnavailable
            ignoreWarning(new RegExp("boot-login record: delete failed"))
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old"]

            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, [])
        }

        function test_otherProfilesBootLoginRecordKept() {
            const wrapper = createWrapper("", false)
            const record = JSON.stringify({ version: 1, keyUid: "uid_1" })
            wrapper.secureStorage.bootLoginRecord = record
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old"]

            compare(wrapper.secureStorage.bootLoginRecord, record)
        }

        function test_removedProfilesCredentialsDeleted() {
            const wrapper = createWrapper("", false)
            wrapper.secureStorage.creds["uid_old"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.deleteCalls = []
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old", "uid_older"]

            compare(wrapper.secureStorage.deleteCalls, ["uid_old", "uid_older"])
            verify(wrapper.secureStorage.creds["uid_old"] === undefined)
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, [])
        }

        // The start-up removal runs before the wrapper exists, and the storage arrives later
        function test_credentialsPendingAtStartDeleted() {
            root.pendingCredentialsAtStart = ["uid_old"]
            const wrapper = createWrapper("", false)
            root.pendingCredentialsAtStart = []
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, [])

            const storage = wrapper.secureStorage
            wrapper.secureStorage = null
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_older"]
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, ["uid_older"])
            wrapper.secureStorage = storage
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, [])
        }

        // NotSupported comes only from the stub backend, which never stored anything
        function test_notSupportedCountsAsRemoved() {
            const wrapper = createWrapper("", false)
            wrapper.secureStorage.deleteStatus = SecureStorage.StatusNotSupported
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old"]
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, [])
        }

        function test_failedCredentialDeletionStaysPending() {
            const wrapper = createWrapper("", false)
            wrapper.secureStorage.deleteStatus = SecureStorage.StatusUnavailable
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old"]
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, ["uid_old"])

            wrapper.secureStorage.deleteStatus = SecureStorage.StatusSuccess
            wrapper.secureStorage = wrapper.secureStorage
            wrapper.onboardingStore.zeroOnboardedCredentialsToRemove = ["uid_old"]
            compare(wrapper.onboardingStore.zeroOnboardedCredentialsToRemove, [])
        }

        // Opened although it is not in the login list
        function test_opensZeroOnboardedProfile() {
            const wrapper = createWrapper(zeroKeyUid, false)
            wrapper.secureStorage.creds[zeroKeyUid] = "dek:" + root.dummyDekHex
            wrapper.autoLoginEnabled = true

            const calls = wrapper.onboardingStore.loginRequestedCalls
            compare(calls.length, 1)
            compare(calls[0].keyUid, zeroKeyUid)
            compare(calls[0].data.dek, root.dummyDekHex)
            tryVerify(() => layoutOf(wrapper).stack.currentItem.objectName === "splashScreenV2")
        }

        // "Not found" only means this build can't see it (another access group, a restored data dir)
        function test_keepsProfileWhenCredentialCannotBeRead_data() {
            return [
                { tag: "unavailable", status: SecureStorage.StatusUnavailable, credential: undefined },
                { tag: "generic error", status: SecureStorage.StatusGenericError, credential: undefined },
                { tag: "not found", status: SecureStorage.StatusSuccess, credential: undefined },
                { tag: "not supported", status: SecureStorage.StatusNotSupported, credential: undefined },
                { tag: "not a DEK", status: SecureStorage.StatusSuccess, credential: "password" },
            ]
        }

        function test_keepsProfileWhenCredentialCannotBeRead(data) {
            const wrapper = createWrapper(zeroKeyUid, false)
            wrapper.secureStorage.getStatus = data.status
            if (data.credential !== undefined)
                wrapper.secureStorage.creds[zeroKeyUid] = data.credential
            wrapper.autoLoginEnabled = true

            const store = wrapper.onboardingStore
            compare(store.loginRequestedCalls.length, 0)
            compare(store.deleteMultiaccountCalls.length, 0)
            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(layoutOf(wrapper).currentPageName, "WelcomePage")

            // No new zero-onboarded profile in this run
            store.zeroOnboardingAllowed = true
            wrapper.autoLoginEnabled = false
            wrapper.autoLoginEnabled = true
            compare(store.startZeroOnboardingCalls, 0)
        }

        // The previous UI's login was interrupted (the Android status-go service died under
        // it): no silent creation on this start, a creation that kills the service must not loop
        function test_noCreationWhenLoginInterrupted() {
            const wrapper = createWrapper("", true)
            wrapper.loginInterrupted = true
            // Assigning the storage runs the start-up attempt
            const storage = wrapper.secureStorage
            wrapper.secureStorage = null
            wrapper.secureStorage = storage
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 0)
            compare(layoutOf(wrapper).currentPageName, "WelcomePage")
        }

        // No login screen on this start: a login screen a later unwind creates has no hint
        function test_loginInterruptedWithoutLoginScreenLeavesNoStaleHint() {
            const wrapper = createTemporaryObject(wrapperComponent, root, { loginInterrupted: true })
            verify(!!wrapper)
            const layout = layoutOf(wrapper)
            tryCompare(layout, "currentPageName", "WelcomePage")

            root.loginModel = accountsModel
            layout.unwindToLoginScreen()

            tryVerify(() => !!layout.stack.loginScreen)
            const passwordBox = findChild(layout.stack.loginScreen, "passwordBox")
            verify(!!passwordBox)
            compare(passwordBox.validationError, "")
        }

        // Not reopened on this start either: the notice says a restart tries again
        function test_interruptedLoginKeepsZeroOnboardedProfileClosed() {
            const wrapper = createWrapper(zeroKeyUid, false)
            wrapper.secureStorage.creds[zeroKeyUid] = "dek:" + root.dummyDekHex
            wrapper.loginInterrupted = true
            const storage = wrapper.secureStorage
            wrapper.secureStorage = null
            wrapper.secureStorage = storage
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.loginRequestedCalls.length, 0)
            compare(wrapper.secureStorage.creds[zeroKeyUid], "dek:" + root.dummyDekHex)
            tryVerify(() => !!notice(wrapper) && notice(wrapper).visible)
        }

        // A login the UI didn't start (e.g. the boot login) opened the zero-onboarded profile,
        // or its reopen was rejected and waited for it, and it failed: the notice is the only
        // warning before a new profile deletes it
        function test_failedAdoptedLoginOfZeroOnboardedProfileShowsTheNotice_data() {
            return [
                { tag: "in progress at startup", inProgress: true, busyError: false, ended: false },
                { tag: "reopen rejected, running login adopted", inProgress: false, busyError: false, ended: false },
                { tag: "reopen rejected, adopted login ended unseen", inProgress: false, busyError: false, ended: true },
                { tag: "reopen rejected, reported as busy", inProgress: false, busyError: true, ended: false },
            ]
        }
        function test_failedAdoptedLoginOfZeroOnboardedProfileShowsTheNotice(data) {
            root.startupLoginState = data.inProgress ? Onboarding.LoginState.InProgress
                                                     : Onboarding.LoginState.None
            const wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const store = wrapper.onboardingStore
            store.zeroOnboardedKeyUid = zeroKeyUid
            wrapper.secureStorage.creds[zeroKeyUid] = "dek:" + root.dummyDekHex
            const storage = wrapper.secureStorage
            wrapper.secureStorage = null
            wrapper.secureStorage = storage
            wrapper.autoLoginEnabled = true
            compare(store.loginRequestedCalls.length, data.inProgress ? 0 : 1)

            if (data.busyError) {
                store.loginCredentialUnverified()
                store.accountLoginError("already logged in", false)
            } else {
                if (!data.inProgress)
                    store.loginAdopted()
                store.adoptedLoginFailed(data.ended ? "" : "node.login failed")
            }

            tryCompare(layoutOf(wrapper), "currentPageName", "WelcomePage")
            tryVerify(() => !!notice(wrapper) && notice(wrapper).visible)
            compare(store.deleteMultiaccountCalls.length, 0)
            compare(wrapper.secureStorage.creds[zeroKeyUid], "dek:" + root.dummyDekHex)
        }

        // The creation's busy rejection is reported while startZeroOnboarding still runs
        // (the login state can't be read): silent like any failed creation, no error dialog
        function test_creationRejectedWhileStartingShowsNoErrorDialog() {
            const wrapper = createWrapper("", true)
            const store = wrapper.onboardingStore
            store.startZeroOnboardingHook = () => {
                store.accountLoginError("failed to read the login state", false)
                return "createAccountAndLogin failed: a login is already in progress"
            }
            wrapper.autoLoginEnabled = true

            compare(store.startZeroOnboardingCalls, 1)
            tryCompare(layoutOf(wrapper), "currentPageName", "WelcomePage")
            verify(!findChild(layoutOf(wrapper), "accountsLoadErrorDialog"))
        }

        // A wrong key and a corrupted database look the same: never delete on a login error
        function test_loginErrorOfZeroOnboardedProfile_data() {
            return [
                { tag: "wrong key", wrongPassword: true, removed: false },
                { tag: "transient", wrongPassword: false, removed: false },
            ]
        }

        function test_loginErrorOfZeroOnboardedProfile(data) {
            const wrapper = createWrapper(zeroKeyUid, false)
            wrapper.secureStorage.creds[zeroKeyUid] = "dek:" + root.dummyDekHex
            wrapper.autoLoginEnabled = true

            wrapper.onboardingStore.accountLoginError("login failed", data.wrongPassword)

            compare(wrapper.onboardingStore.deleteMultiaccountCalls.length, data.removed ? 1 : 0)
            compare(wrapper.secureStorage.creds[zeroKeyUid] === undefined, data.removed)
            tryCompare(layoutOf(wrapper), "currentPageName", "WelcomePage")
        }
    }

    StatusTestCase {
        name: "StartupOnboardingWrapper_startupLoginState"
        when: windowShown

        property var wrapper: null
        property var layout: null

        function cleanup() {
            wrapper = null
            layout = null
            root.startupLoginState = Onboarding.LoginState.None
        }

        function create(loginState) {
            root.startupLoginState = loginState
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            layout = findChild(wrapper, "startupOnboardingLayout")
            verify(!!layout)
        }

        function createWithStoredCredential(loginState) {
            create(loginState)
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.autoLoginEnabled = true
        }

        function onLoginScreen() {
            return !!layout.stack.loginScreen && layout.stack.currentItem === layout.stack.loginScreen
        }

        function verifyCredentialKept() {
            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
        }

        function isSplashOnTop() {
            const item = layout.stack.currentItem
            return !!item && item.objectName === "splashScreenV2"
        }

        // None: today's startup, the silent "Stay logged in" login is requested
        function test_noneRequestsTheSilentLogin() {
            createWithStoredCredential(Onboarding.LoginState.None)

            tryVerify(() => layout.autoLoginAttempted)
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 1)
            compare(wrapper.onboardingStore.loginRequestedCalls[0].keyUid, "uid_1")
        }

        // In progress: a login the UI didn't start is running. Loading screen, no
        // login request; when it succeeds the app opens and the credential is kept.
        function test_inProgressWaitsAndAdoptsOnSuccess() {
            createWithStoredCredential(Onboarding.LoginState.InProgress)
            const moveSpy = signalSpy.createObject(wrapper, {
                target: wrapper, signalName: "requestMoveToAppMain" })

            tryVerify(() => isSplashOnTop(), 2000, "the loading screen must be shown")
            verify(!layout.autoLoginAttempted)
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 0)

            wrapper.onboardingStore.appLoaded()

            compare(moveSpy.count, 1)
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 0)
            verifyCredentialKept()
        }

        // A login the UI didn't start runs: no zero-onboarded profile is created or reopened
        // over it (logged in, the module allows no creation)
        function test_adoptingCreatesOrOpensNoZeroOnboardedProfile_data() {
            return [
                { tag: "in progress, create", state: Onboarding.LoginState.InProgress, zeroKeyUid: "" },
                { tag: "in progress, reopen", state: Onboarding.LoginState.InProgress, zeroKeyUid: "uid_zero" },
            ]
        }
        function test_adoptingCreatesOrOpensNoZeroOnboardedProfile(data) {
            root.startupLoginState = data.state
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.onboardingStore.zeroOnboardedKeyUid = data.zeroKeyUid
            wrapper.onboardingStore.zeroOnboardingAllowed = data.zeroKeyUid === ""
            if (data.zeroKeyUid !== "")
                wrapper.secureStorage.creds[data.zeroKeyUid] = "dek:" + root.dummyDekHex
            const storage = wrapper.secureStorage
            wrapper.secureStorage = null
            wrapper.secureStorage = storage
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.startZeroOnboardingCalls, 0)
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 0)
        }

        // In progress, then node.login fails: the login screen, no silent "Stay logged
        // in" retry, no error shown, and the stored credential is never deleted (the
        // one-shot failure rule is for logins the UI started).
        function test_inProgressFailureEndsOnTheLoginScreenWithoutSilentRetry() {
            createWithStoredCredential(Onboarding.LoginState.InProgress)
            tryVerify(() => isSplashOnTop(), 2000, "the loading screen must be shown")

            wrapper.onboardingStore.adoptedLoginFailed("node.login failed")

            tryVerify(() => onLoginScreen(), 2000, "the login screen must be shown")
            verifyCredentialKept()
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 0)

            compare(loginScreenError(), "")
        }

        // None, then the silent login request is rejected because a login the UI didn't
        // start (the boot login) runs: the module adopts it. When it fails: the login
        // screen without an error, no silent retry, and the credential is kept.
        function test_rejectedSilentLoginAdoptsTheRunningLoginAndKeepsTheCredentialOnFailure() {
            createWithStoredCredential(Onboarding.LoginState.None)
            tryVerify(() => layout.autoLoginAttempted)
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 1)

            wrapper.onboardingStore.loginAdopted()
            verify(isSplashOnTop(), "the loading screen stays while the adopted login runs")

            wrapper.onboardingStore.adoptedLoginFailed("node.login failed")

            tryVerify(() => onLoginScreen(), 2000, "the login screen must be shown")
            verifyCredentialKept()
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 1)

            compare(loginScreenError(), "")
        }

        // The adopted login succeeds: the app opens, the credential is kept.
        function test_rejectedSilentLoginAdoptsTheRunningLoginOnSuccess() {
            createWithStoredCredential(Onboarding.LoginState.None)
            tryVerify(() => layout.autoLoginAttempted)
            const moveSpy = signalSpy.createObject(wrapper, {
                target: wrapper, signalName: "requestMoveToAppMain" })

            wrapper.onboardingStore.loginAdopted()
            wrapper.onboardingStore.appLoaded()

            compare(moveSpy.count, 1)
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 1)
            verifyCredentialKept()
        }

        function loginScreenError() {
            const passwordBox = findChild(layout.stack.loginScreen, "passwordBox")
            verify(!!passwordBox)
            return passwordBox.validationError
        }

        // A password typed on the login screen, a stored "Stay logged in" credential
        // for the same profile, no silent login attempted.
        function typePasswordWithStoredCredential() {
            create(Onboarding.LoginState.None)
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            layout.restartFlow()
            tryVerify(() => !!layout.stack.currentItem)
            const userSelector = findChild(layout.stack.currentItem, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection("uid_1")

            layout.loginRequested("uid_1", Onboarding.LoginMethod.Password, { password: "typed" })
            verify(!layout.autoLoginAttempted)
        }

        // While an adopted login runs, any error other than its failure is shown, e.g.
        // the accounts failing to load or the messenger failing to start.
        function test_errorOtherThanTheAdoptedLoginsFailureIsShown_data() {
            return [
                { tag: "typed request rejected", loginState: Onboarding.LoginState.None },
                { tag: "in progress at startup", loginState: Onboarding.LoginState.InProgress },
            ]
        }

        function test_errorOtherThanTheAdoptedLoginsFailureIsShown(data) {
            if (data.loginState === Onboarding.LoginState.None) {
                typePasswordWithStoredCredential()
                wrapper.onboardingStore.loginAdopted()
            } else {
                createWithStoredCredential(data.loginState)
            }
            tryVerify(() => isSplashOnTop())

            wrapper.onboardingStore.accountLoginError("Failed to load accounts", false)

            tryVerify(() => onLoginScreen(), 2000, "the login screen must be shown")
            verify(loginScreenError().indexOf("Login failed") >= 0)
        }

        // A rejected request adopted the running login, which then fails (node.login
        // error, or ended unseen). The module reports the silent "Stay logged in"
        // request's case as adoptedLoginFailed (the user typed nothing: no error) and a
        // typed password's as a login error that isn't a wrong password (the hint). The
        // stored credential was never tested: kept in both cases.
        function test_rejectedRequestsAdoptedLoginFails_data() {
            return [
                { tag: "silent request", silent: true },
                { tag: "typed password", silent: false },
            ]
        }

        function test_rejectedRequestsAdoptedLoginFails(data) {
            if (data.silent) {
                createWithStoredCredential(Onboarding.LoginState.None)
                tryVerify(() => layout.autoLoginAttempted)
            } else {
                typePasswordWithStoredCredential()
            }
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 1)

            wrapper.onboardingStore.loginAdopted()
            tryVerify(() => isSplashOnTop())

            if (data.silent)
                wrapper.onboardingStore.adoptedLoginFailed("node.login failed")
            else
                wrapper.onboardingStore.accountLoginError("node.login failed", false)

            tryVerify(() => onLoginScreen(), 2000, "the login screen must be shown")
            if (data.silent) {
                compare(loginScreenError(), "")
            } else {
                verify(loginScreenError().indexOf("Login failed") >= 0)
                verify(loginScreenError().indexOf("Password incorrect") < 0)
            }
            verifyCredentialKept()
            compare(wrapper.onboardingStore.loginRequestedCalls.length, 1)
        }

        // finishOnboardingFlow's request was rejected and the running login adopted
        // (loginAdopted pushed the loading screen): no second loading screen.
        function test_onboardingFlowAdoptingTheRunningLoginPushesOneLoadingScreen_data() {
            return [
                { tag: "no error returned", error: "" },
                { tag: "busy error returned", error: "createAccountAndLogin failed: a login is already in progress" },
            ]
        }

        function test_onboardingFlowAdoptingTheRunningLoginPushesOneLoadingScreen(data) {
            create(Onboarding.LoginState.None)
            const store = wrapper.onboardingStore
            store.finishOnboardingFlowHook = () => {
                store.loginAdopted()
                return data.error
            }
            const depth = layout.stack.depth

            layout.finished(Onboarding.OnboardingFlow.CreateProfileWithPassword, {})

            compare(layout.stack.depth, depth + 1)
            verify(isSplashOnTop())
        }

        // A completed pairing logged in without node.login: the module adopts that
        // session directly (loginAdopted), the app opens once its shell is ready.
        function test_pairingAdoptingItsSessionOpensTheApp() {
            create(Onboarding.LoginState.None)
            const store = wrapper.onboardingStore
            store.finishOnboardingFlowHook = () => {
                store.loginAdopted()
                return ""
            }
            const moveSpy = signalSpy.createObject(wrapper, {
                target: wrapper, signalName: "requestMoveToAppMain" })
            const depth = layout.stack.depth

            layout.finished(Onboarding.OnboardingFlow.LoginWithSyncing, {})

            compare(layout.stack.depth, depth + 1)
            verify(isSplashOnTop())

            store.appShellReady()
            tryCompare(moveSpy, "count", 1)
        }

        // The flow's login request failed while it ran (the login screen shows the
        // error): no loading screen over it.
        function test_onboardingFlowFailingToTheLoginScreenPushesNoLoadingScreen() {
            create(Onboarding.LoginState.None)
            tryVerify(() => onLoginScreen())
            const store = wrapper.onboardingStore
            store.finishOnboardingFlowHook = () => {
                store.accountLoginError("already logged in", false)
                return ""
            }

            layout.finished(Onboarding.OnboardingFlow.LoginWithSyncing, {})

            verify(layout.stack.currentItem === layout.stack.loginScreen)
            verify(!isSplashOnTop())
        }

        // finishOnboardingFlow answered an IPC transport error (the service died before the
        // request was accepted): back to the login screen with the interrupted hint
        function test_onboardingFlowTransportErrorShowsTheInterruptedHint_data() {
            return [
                { tag: "the request's prefixed error", error: "createAccountAndLogin failed: status-go service died", hint: true },
                { tag: "a bare transport error", error: "status-go service not connected", hint: true },
                { tag: "another error", error: "createAccountAndLogin failed: bad password", hint: false },
            ]
        }

        function test_onboardingFlowTransportErrorShowsTheInterruptedHint(data) {
            create(Onboarding.LoginState.None)
            tryVerify(() => onLoginScreen())
            const flowPage = layout.stack.push(dummyPageComponent)
            wrapper.onboardingStore.finishOnboardingFlowHook = () => data.error

            layout.finished(Onboarding.OnboardingFlow.CreateProfileWithPassword, {})

            const passwordBox = findChild(layout.stack.loginScreen, "passwordBox")
            verify(!!passwordBox)
            if (data.hint) {
                compare(layout.stack.currentItem, layout.stack.loginScreen)
                compare(passwordBox.validationError, "Status was interrupted. Try again.")
            } else {
                compare(layout.stack.currentItem, flowPage)
                compare(passwordBox.validationError, "")
            }
        }

        // A fresh device (no login screen): the flow's login failed while it ran. No
        // loading screen over the error, it would never end.
        function test_freshDeviceFlowFailingPushesNoLoadingScreen_data() {
            return [
                { tag: "login error", adopted: false },
                { tag: "adopted login failed", adopted: true },
            ]
        }

        function test_freshDeviceFlowFailingPushesNoLoadingScreen(data) {
            create(Onboarding.LoginState.None)
            const store = wrapper.onboardingStore
            store.loginAccountsModel = createTemporaryObject(emptyModelComponent, root)
            layout.restartFlow()
            tryVerify(() => !!layout.stack.currentItem && !layout.stack.loginScreen)
            store.finishOnboardingFlowHook = () => {
                if (data.adopted)
                    store.adoptedLoginFailed("node.login failed")
                else
                    store.accountLoginError("node.login failed", false)
                return ""
            }

            layout.finished(Onboarding.OnboardingFlow.LoginWithSyncing, {})

            verify(!isSplashOnTop())
        }
    }

    Component {
        id: emptyModelComponent
        ListModel {}
    }

    Component {
        id: dummyPageComponent
        Item {}
    }

    StatusTestCase {
        name: "StartupOnboardingWrapper_bootLoginRecord"
        when: windowShown

        property var wrapper: null

        function cleanup() {
            wrapper = null
        }

        function test_loginWithStayLoggedInWritesTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex,
                                                              true, root.dummyRecord)

            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
        }

        function test_failedCredentialWriteRemovesTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord
            wrapper.secureStorage.setStatus = SecureStorage.StatusGenericError

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex,
                                                              true, root.dummyRecord)

            compare(wrapper.secureStorage.bootLoginRecord, "")
        }

        // "Stay logged in" off, or a keycard profile: the request carries no credential
        function test_stayLoggedInOffRemovesTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "", false, "")

            compare(wrapper.secureStorage.bootLoginRecord, "")
        }

        // Keycard conversion, or the login-screen toggle turned off
        function test_stayLoggedInDeleteRequestRemovesTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.onboardingStore.stayLoggedInDeleteRequested("uid_1")

            compare(wrapper.secureStorage.bootLoginRecord, "")
        }

        function test_failedAutoLoginRemovesTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.accountLoginError("stale dek", false)

            compare(wrapper.secureStorage.bootLoginRecord, "")
        }

        // The record of another profile (the one that resumes after a phone restart)
        // outlives this profile's failed auto-login
        function test_failedAutoLoginKeepsAnotherProfilesRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            const otherRecord = JSON.stringify({ version: 1, keyUid: "uid_2" })
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = otherRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.accountLoginError("stale dek", false)

            compare(wrapper.secureStorage.bootLoginRecord, otherRecord)
            compare(wrapper.secureStorage.recordDeleteCalls, 0)
        }

        // A busy rejection of the silent auto-login never tested the credential: the
        // profile's record stays with it
        function test_autoLoginBusyRejectionKeepsTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.loginCredentialUnverified()
            wrapper.onboardingStore.accountLoginError("already logged in", false)

            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            compare(wrapper.secureStorage.recordDeleteCalls, 0)
        }

        // The silent login of a relogin the user didn't request (the boot-login record
        // refresh): a failure keeps the credential and record unless the password was wrong
        function test_unrequestedReloginFailureKeepsTheCredentialUnlessWrongPassword_data() {
            return [
                { tag: "other error", wrongPassword: false, kept: true },
                { tag: "wrong password", wrongPassword: true, kept: false }
            ]
        }

        function test_unrequestedReloginFailureKeepsTheCredentialUnlessWrongPassword(data) {
            wrapper = createTemporaryObject(wrapperComponent, root, { unrequestedRelogin: true })
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.accountLoginError("login failed", data.wrongPassword)

            if (data.kept) {
                compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
                compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            } else {
                compare(wrapper.secureStorage.creds["uid_1"], undefined)
                compare(wrapper.secureStorage.bootLoginRecord, "")
            }
        }

        // A declined session (a signed-out profile's boot login) never tested the
        // silent attempt's credential, nor the user's next request: both stay, with
        // the record
        function test_declinedSessionKeepsTheCredentialAndRecord_data() {
            return [
                { tag: "declined on the busy rejection", adopted: false,
                  retryError: "Please try again" },
                { tag: "adopted, then declined", adopted: true,
                  retryError: "Please try again" },
                { tag: "the declined session's logout failed", adopted: false,
                  retryError: "Couldn't sign out the previous session" },
            ]
        }

        function test_declinedSessionKeepsTheCredentialAndRecord(data) {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            if (data.adopted)
                wrapper.onboardingStore.loginAdopted()
            else
                wrapper.onboardingStore.loginCredentialUnverified()
            wrapper.onboardingStore.adoptedLoginFailed("")

            // The user's request, dropped by the declined session
            wrapper.onboardingStore.loginCredentialUnverified()
            wrapper.onboardingStore.accountLoginError(data.retryError, false)

            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            compare(wrapper.secureStorage.recordDeleteCalls, 0)
        }

        // A silent request held at the teardown gate, its re-check declining a session: no
        // busy rejection reaches the UI, and the next manual-login error isn't the silent one's
        function test_declinedAtTheGateKeepsTheSilentCredential() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.adoptedLoginFailed("")

            wrapper.onboardingStore.accountLoginError("wrong password", true)

            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            compare(wrapper.secureStorage.recordDeleteCalls, 0)
        }

        function startFailedSilentLogin(error) {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.accountLoginError(error, false)

            compare(layout.stack.currentItem, layout.stack.loginScreen)
            const passwordBox = findChild(layout.stack.loginScreen, "passwordBox")
            verify(!!passwordBox)
            return passwordBox
        }

        // The Android IPC transport's own errors: the login never reached status-go, or its
        // answer never came back. Nothing was wrong with the credential.
        function ipcTransportErrors() {
            return [
                "status-go service died",
                "status-go service not connected",
                "status-go service call failed",
                "status-go service returned null",
                "status-go transaction too large",
                "shared memory request failed",
                "status-go stub not initialized",
                "StatusGoStub not initialized",
                "java exception in status-go stub",
                "unreadable status-go response",
                "request transfer failed",
                "shared memory transfer failed",
                "null response",
            ].map(error => ({ tag: error, error })).concat([
                { tag: "the request's prefixed error", error: "loginAccount failed: status-go service died" },
                { tag: "a twice-prefixed error", error: "loginAccount failed: call: status-go service died" }
            ])
        }

        function test_transportErrorSilentLoginKeepsTheCredentialAndShowsAHint_data() {
            return ipcTransportErrors()
        }

        function test_transportErrorSilentLoginKeepsTheCredentialAndShowsAHint(data) {
            const passwordBox = startFailedSilentLogin(data.error)

            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            compare(wrapper.secureStorage.deleteCalls.length, 0)
            compare(passwordBox.validationError, "Status was interrupted. Try again.")
        }

        function startFailedManualLogin(keyUid, error) {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            layout.restartFlow()
            tryVerify(() => !!layout.stack.currentItem)
            const userSelector = findChild(layout.stack.currentItem, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection(keyUid)

            wrapper.onboardingStore.accountLoginError(error, false)

            compare(layout.stack.currentItem, layout.stack.loginScreen)
            return layout.stack.loginScreen
        }

        function test_transportErrorManualPasswordLoginShowsTheHint_data() {
            return ipcTransportErrors()
        }

        function test_transportErrorManualPasswordLoginShowsTheHint(data) {
            const screen = startFailedManualLogin("uid_1", data.error)
            const passwordBox = findChild(screen, "passwordBox")
            verify(!!passwordBox)

            compare(passwordBox.validationError, "Status was interrupted. Try again.")
            compare(passwordBox.detailedError, "")
        }

        // Keycard profiles have no silent login: the hint replaces the raw transport error
        function test_transportErrorManualKeycardLoginShowsTheHint() {
            const screen = startFailedManualLogin("uid_4", "status-go service died")
            verify(screen.selectedProfileIsKeycard)
            const keycardBox = findChild(screen, "keycardBox")
            verify(!!keycardBox)

            compare(keycardBox.loginError, "")
            compare(keycardBox.loginHint, "Status was interrupted. Try again.")
        }

        function test_otherManualKeycardLoginErrorIsShownAsIs() {
            const screen = startFailedManualLogin("uid_4", "keycard says no")
            verify(screen.selectedProfileIsKeycard)
            const keycardBox = findChild(screen, "keycardBox")
            verify(!!keycardBox)

            compare(keycardBox.loginError, "keycard says no")
            compare(keycardBox.loginHint, "")
        }

        function test_otherSilentLoginErrorRemovesTheCredentialWithoutAHint_data() {
            return [
                { tag: "another error", error: "stale dek" },
                { tag: "a transport error's text mid-string",
                  error: "loginAccount failed: status-go service died: migration aborted" },
                { tag: "a transport error's text without the separator",
                  error: "loginAccount failed status-go service died" }
            ]
        }

        function test_otherSilentLoginErrorRemovesTheCredentialWithoutAHint(data) {
            const passwordBox = startFailedSilentLogin(data.error)

            compare(wrapper.secureStorage.creds["uid_1"], undefined)
            compare(wrapper.secureStorage.bootLoginRecord, "")
            compare(passwordBox.validationError, "")
        }

        // The previous UI was restarted because the service died during its login: no
        // silent login on this start, the credential and the record stay, the hint says why
        function test_loginInterruptedSkipsTheSilentLoginOnceAndShowsTheHint() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.loginInterrupted = true
            wrapper.autoLoginEnabled = true

            compare(wrapper.onboardingStore.loginRequestedCalls.length, 0)
            verify(!layout.autoLoginAttempted)
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            compare(layout.stack.currentItem, layout.stack.loginScreen)
            const passwordBox = findChild(layout.stack.loginScreen, "passwordBox")
            verify(!!passwordBox)
            compare(passwordBox.validationError, "Status was interrupted. Try again.")
        }

        // Set before the login screen exists: the hint waits for it
        function test_loginInterruptedSetAtCreationShowsTheHint() {
            wrapper = createTemporaryObject(wrapperComponent, root, { loginInterrupted: true })
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            tryVerify(() => !!layout.stack.loginScreen)

            const passwordBox = findChild(layout.stack.loginScreen, "passwordBox")
            verify(!!passwordBox)
            compare(passwordBox.validationError, "Status was interrupted. Try again.")
        }

        // The silent login's FollowStored save replaces a stored record (here from another
        // version) with the one it was given. The relogin and the versionCode stamp are not
        // this unit's: see tst_BootLoginRecordRefresh and the Android SecureStorageHelper.
        function test_silentLoginSaveReplacesTheStoredRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            const layout = findChild(wrapper, "startupOnboardingLayout")
            const oldRecord = JSON.stringify({ version: 1, keyUid: "uid_1", versionCode: 1 })
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = oldRecord
            wrapper.onboardingStore.stayLoggedIn = true

            wrapper.autoLoginEnabled = true
            tryVerify(() => layout.autoLoginAttempted)
            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex,
                                                              false, root.dummyRecord)

            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
        }

        // A login that stores no credential (recovery phrase, a profile not yet
        // migrated to the DEK scheme) must not leave the previous login's record
        function test_recordDeleteRequestRemovesOnlyTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.secureStorage.creds["uid_1"] = "dek:" + root.dummyDekHex
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord

            wrapper.onboardingStore.bootLoginRecordDeleteRequested()

            compare(wrapper.secureStorage.bootLoginRecord, "")
            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
        }

        // An adopted login (the boot login) runs no stay-logged-in task: the record is
        // kept current by the window, under the resumed-session rule
        function test_adoptedLoginHandsTheRecordOnToKeepItCurrent() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.secureStorage.bootLoginRecord = root.dummyRecord
            const keepSpy = signalSpy.createObject(wrapper, {
                target: wrapper, signalName: "bootLoginRecordKeepCurrentRequested" })

            wrapper.onboardingStore.bootLoginRecordKeepCurrentRequested(root.dummyRecord)

            compare(keepSpy.count, 1)
            compare(keepSpy.signalArguments[0][0], root.dummyRecord)
            compare(wrapper.secureStorage.bootLoginRecord, root.dummyRecord)
            compare(wrapper.secureStorage.recordDeleteCalls, 0)
        }

        // A record that can't be written is logged: the session won't resume after a
        // phone restart
        function test_failedRecordWriteIsLogged() {
            wrapper = createTemporaryObject(wrapperComponent, root)
            verify(!!wrapper)
            wrapper.secureStorage.recordSetStatus = SecureStorage.StatusUnavailable

            ignoreWarning(new RegExp("boot-login record: write failed"))
            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex,
                                                              true, root.dummyRecord)

            compare(wrapper.secureStorage.bootLoginRecord, "")
        }

        function test_flagOffNeverWritesTheRecord() {
            wrapper = createTemporaryObject(wrapperComponent, root, { featureFlagsStore: flagsOff })
            verify(!!wrapper)

            wrapper.onboardingStore.stayLoggedInSaveRequested("uid_1", "dek:" + root.dummyDekHex,
                                                              true, root.dummyRecord)

            compare(wrapper.secureStorage.creds["uid_1"], "dek:" + root.dummyDekHex)
            compare(wrapper.secureStorage.bootLoginRecord, "")
        }
    }

    Component {
        id: signalSpy
        SignalSpy {}
    }
}
