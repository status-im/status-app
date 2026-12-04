import QtCore
import QtQuick
import QtTest

import StatusQ // ClipboardUtils
import StatusQ.Core.Theme
import StatusQ.TestHelpers

import AppLayouts.Onboarding
import AppLayouts.Onboarding.pages
import AppLayouts.Onboarding.stores
import AppLayouts.Onboarding.enums

import shared.stores as SharedStores

import utils

import Models

Item {
    id: root

    width: 1200
    height: 700

    QtObject {
        id: mockDriver
        property int keycardState // enum Onboarding.KeycardState
        property bool biometricsAvailable
        property string existingPin
        property bool profileEncryptionMigrated: false
        property bool secureStorageAvailable: true
        property bool stayLoggedIn: false

        readonly property string mnemonic: "apple banana cat country catalog catch category cattle dog elephant fish grape"
        readonly property string dummyNewPassword: "0123456789"
    }

    // Mirrors OnboardingLayout's internal persistent setting. It survives ON DISK across
    // test functions and even across runs, and the keycard promo navigation depends on
    // it — reset it before every test so page sequences stay deterministic.
    Settings {
        id: persistentOnboardingSettings
        property bool keycardPromoShown
    }

    LoginAccountsModel {
        id: loginAccountsModel
    }

    ListModel {
        id: emptyModel
    }

    Component {
        id: profilesListModelComponent
        ListModel {}
    }

    Component {
        id: componentUnderTest

        OnboardingLayout {
            anchors.fill: parent

            networkChecksEnabled: false
            keycardPinInfoPageDelay: 0

            availableLanguages: ["de", "cs", "en", "en_CA", "ko", "ar", "fr", "fr_CA", "pt_BR", "pt", "uk", "ja", "el"]
            currentLanguage: "en"

            keychain: Keychain {
                readonly property bool available: mockDriver.biometricsAvailable
                function hasCredential(account) {
                    return mockDriver.biometricsAvailable ? Keychain.StatusSuccess
                                                          : Keychain.StatusNotFound
                }
            }

            secureStorage: SecureStorage {
                readonly property bool available: mockDriver.secureStorageAvailable
                property var creds: ({})

                function hasCredential(account) {
                    return creds[account] !== undefined ? SecureStorage.StatusSuccess
                                                        : SecureStorage.StatusNotFound
                }
                function getCredential(account) {
                    const value = creds[account]
                    return { status: value === undefined ? SecureStorage.StatusNotFound
                                                         : SecureStorage.StatusSuccess,
                             credential: value === undefined ? "" : value }
                }
                function setCredential(account, credential) {
                    creds[account] = credential
                    return SecureStorage.StatusSuccess
                }
                function deleteCredential(account) {
                    if (creds[account] === undefined)
                        return SecureStorage.StatusNotFound
                    delete creds[account]
                    return SecureStorage.StatusSuccess
                }

                property string bootLoginRecord: ""
                property int recordDeleteCalls: 0
                function deleteBootLoginRecord() {
                    recordDeleteCalls++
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

            onboardingStore: OnboardingStore {
                readonly property string zeroOnboardedKeyUid: ""
                readonly property bool zeroOnboardingAllowed: false
                function startZeroOnboarding() { return "" }
                readonly property int keycardState: mockDriver.keycardState // enum Onboarding.KeycardState
                readonly property string keycardUID: "kc_uid_4"
                readonly property string keycardKeyUID: "uid_4"
                property int keycardRemainingPinAttempts: Constants.onboarding.defaultPinAttempts
                property int keycardRemainingPukAttempts: Constants.onboarding.defaultPukAttempts
                property bool keycardPairingSupported: true
                readonly property bool keycardCertificateTrusted: true
                readonly property bool keycardInitialized: true
                property var loginAccountsModel: emptyModel

                // password
                function getPasswordStrengthScore(password: string) {
                    return Math.min(password.length-1, 4)
                }

                function isProfileMigratedToDEKEncryption(keyUid: string) { // -> bool
                    return mockDriver.profileEncryptionMigrated
                }

                // stored "Save password" preference of the selected profile
                readonly property bool stayLoggedIn: mockDriver.stayLoggedIn

                function finishOnboardingFlow(flow: int, data: Object) { // -> bool
                    return true
                }

                // seedphrase/mnemonic
                function validMnemonic(mnemonic: string) { // -> bool
                    return mnemonic === mockDriver.mnemonic
                }

                function isMnemonicDuplicate(mnemonic: string) { // -> bool
                    return false
                }

                readonly property int syncState: Onboarding.ProgressState.InProgress // enum Onboarding.ProgressState
                function validateLocalPairingConnectionString(connectionString: string) {
                    return !Number.isNaN(parseInt(connectionString))
                }
                function inputConnectionStringForBootstrapping(connectionString: string) {}

                // The error the next profile delete returns, "" on success
                property string deleteMultiaccountError: ""
                function deleteMultiaccountRequested(keyUid: string) {
                    if (deleteMultiaccountError !== "")
                        return deleteMultiaccountError
                    const model = loginAccountsModel
                    if (!model || typeof model.get !== "function" || typeof model.remove !== "function")
                        return ""
                    for (let i = 0; i < model.count; i++) {
                        if (model.get(i).keyUid === keyUid) {
                            model.remove(i)
                            return ""
                        }
                    }
                    return ""
                }

                // password signals
                signal accountLoginError(string error, bool wrongPassword)
                signal loginAdopted()
                signal adoptedLoginFailed(string error)
                signal loginCredentialUnverified()
            }

            // false: login requests get no simulated answer
            property bool simulateLoginResult: true

            onLoginRequested: (keyUid, method, data) => {
                // SIMULATION: emit an error in case of wrong password/PIN (a DEK is taken as valid)
                if (simulateLoginResult && ((method === Onboarding.LoginMethod.Password && !data.dek && data.password !== mockDriver.dummyNewPassword) ||
                    (method === Onboarding.LoginMethod.Keycard && data.pin !== mockDriver.existingPin))) {
                    onboardingStore.accountLoginError("", true)
                }
            }

            privacyModeFeatureEnabled: false
        }
    }

    SignalSpy {
        id: dynamicSpy

        function setup(t, s) {
            clear()
            target = t
            signalName = s
        }

        function cleanup() {
            target = null
            signalName = ""
            clear()
        }
    }

    SignalSpy {
        id: finishedSpy
        target: controlUnderTest
        signalName: "finished"
    }

    SignalSpy {
        id: loginSpy
        target: controlUnderTest
        signalName: "loginRequested"
    }

    property OnboardingLayout controlUnderTest: null

    StatusTestCase {
        name: "OnboardingLayout"

        function disableTransitions(stack) {
            stack.pushEnter = null
            stack.pushExit = null
            stack.popEnter = null
            stack.popExit = null
            stack.replaceEnter = null
            stack.replaceExit = null
        }

        function init() {
            // Reset the disk-persisted onboarding state BEFORE the control is created,
            // so its own Settings instance reads a clean value.
            persistentOnboardingSettings.keycardPromoShown = false
            persistentOnboardingSettings.sync()

            controlUnderTest = createTemporaryObject(componentUnderTest, root)

            // disable animated transitions to speed-up tests
            const stack = controlUnderTest.stack

            disableTransitions(stack)
            stack.topLevelStackChanged.connect(() => {
                disableTransitions(stack.topLevelStack)
            })
        }

        function cleanup() {
            // If a test aborted mid-dialog, its modal popups keep grabbing input from
            // the shared window overlay while teardown is deferred — close them here so
            // one failure cannot cascade into the following tests (Escape is a no-op
            // when nothing is open; the control is discarded right after anyway).
            for (let i = 0; i < 3; ++i)
                keyClick(Qt.Key_Escape)

            // The control itself is a temporary object: qmltest destroys it right after
            // this cleanup — an explicit destroy() here would fight that lifecycle.
            controlUnderTest = null
            mockDriver.keycardState = -1
            mockDriver.biometricsAvailable = false
            mockDriver.existingPin = ""
            mockDriver.profileEncryptionMigrated = false
            mockDriver.secureStorageAvailable = true
            mockDriver.stayLoggedIn = false
            dynamicSpy.cleanup()
            finishedSpy.clear()
            loginSpy.clear()
        }

        function getCurrentPage(stack, pageClass) {
            if (!stack || !pageClass)
                fail("getCurrentPage: expected param 'stack' or 'pageClass' empty")
            verify(!!stack)
            tryCompare(stack, "topLevelStackBusy", false) // wait for page transitions to stop

            const currentItem = () => stack.topLevelItem instanceof Loader ? stack.topLevelItem.item
                                                                           : stack.topLevelItem
            // The busy flag can clear a beat before the final item lands (nested stacks,
            // queued pushes): retry instead of sampling once, and name the offender when
            // it genuinely never arrives.
            tryVerify(() => currentItem() instanceof pageClass, 5000,
                      "getCurrentPage: expected " + pageClass + ", current: "
                      + (currentItem() ? Utils.objectTypeName(currentItem()) : "null"))
            return currentItem()
        }

        // Clicks a navigation button until the expected page becomes current. The first
        // click of a row can be swallowed while the previous row's control is still being
        // torn down deferredly — retry the click instead of failing on a single lost one.
        function clickToPage(button, stack, pageClass) {
            verify(!!button)
            for (let attempt = 0; attempt < 5; ++attempt) {
                if (attempt > 0 && button.Window.window) {
                    // A whole cluster of lost clicks means the window stopped receiving
                    // synthesized input for a while (occlusion/focus loss on a busy
                    // desktop) — nudge it back to the foreground before retrying.
                    button.Window.window.requestActivate()
                    wait(50)
                }
                if (attempt < 2 || button.clicked === undefined)
                    mouseClick(button) // exercise real input delivery first
                else
                    button.clicked() // input-outage fallback: emit directly — navigation
                                     // must not depend on the desktop's input health
                for (let i = 0; i < 20; ++i) {
                    wait(25)
                    const item = stack.topLevelItem instanceof Loader ? stack.topLevelItem.item
                                                                      : stack.topLevelItem
                    if (item instanceof pageClass)
                        return getCurrentPage(stack, pageClass) // also settles the busy flag
                }
            }
            return getCurrentPage(stack, pageClass) // emits the diagnostic failure
        }

        function createProfilesModel(entries) {
            const model = createTemporaryObject(profilesListModelComponent, root)
            verify(!!model)
            for (let i = 0; i < entries.length; i++)
                model.append(entries[i])
            return model
        }

        function profileEntry(keyUid, username, order) {
            return {
                order: order,
                keycardCreatedAccount: false,
                colorId: 1,
                username: username,
                thumbnailImage: "",
                keyUid: keyUid
            }
        }

        function setupLoginWithProfiles(entries) {
            const model = createProfilesModel(entries)
            controlUnderTest.onboardingStore.loginAccountsModel = model
            controlUnderTest.restartFlow()
            return model
        }

        function openManageProfilesDialog() {
            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            verify(!!page)

            const loginUserSelector = findChild(page, "loginUserSelector")
            verify(!!loginUserSelector)
            mouseClick(loginUserSelector)

            const dropdown = findChild(loginUserSelector, "dropdown")
            verify(!!dropdown)
            tryCompare(dropdown, "opened", true)

            const menuDelegate = findChild(dropdown, "manageProfilesDelegate")
            verify(!!menuDelegate)
            mouseClick(menuDelegate)

            const manageProfilesDialog = findChild(controlUnderTest, "manageProfilesDialog")
            verify(!!manageProfilesDialog)
            tryVerify(() => manageProfilesDialog.opened)
            return manageProfilesDialog
        }

        function openDeleteConfirmation(manageProfilesDialog, keyUid) {
            const manageProfilesListView = findChild(manageProfilesDialog, "manageProfilesListView")
            verify(!!manageProfilesListView)

            const profileDelegate = findChild(manageProfilesListView, "manageProfilesDelegate-" + keyUid)
            verify(!!profileDelegate)

            const deleteButton = findChild(profileDelegate, "deleteProfileButton-" + keyUid)
            verify(!!deleteButton)
            mouseClick(deleteButton)

            const confirmDialog = findChild(controlUnderTest, "deleteMultiaccountConfirmationDialog")
            verify(!!confirmDialog)
            tryVerify(() => confirmDialog.opened)
            return confirmDialog
        }

        function confirmDeleteProfile(keyUid) {
            const confirmDialog = openDeleteConfirmation(openManageProfilesDialog(), keyUid)
            const confirmDeleteButton = findChild(confirmDialog, "confirmDeleteMultiaccountBtn")
            verify(!!confirmDeleteButton)
            mouseClick(confirmDeleteButton)
        }

        // Generic variant of clickToPage for non-navigation consequences (spies, popups
        // opening): clicks until `predicate` holds, with the same input-outage fallback.
        function clickUntil(button, predicate) {
            verify(!!button)
            for (let attempt = 0; attempt < 5; ++attempt) {
                if (attempt > 0 && button.Window.window) {
                    button.Window.window.requestActivate()
                    wait(50)
                }
                if (attempt < 2 || button.clicked === undefined)
                    mouseClick(button)
                else
                    button.clicked()
                for (let i = 0; i < 20; ++i) {
                    wait(25)
                    if (predicate())
                        return
                }
            }
            verify(predicate())
        }

        // common variant data for all flow related TDD tests
        function init_data() {
            return [ { tag: "bioEnabled", biometrics: true, bioEnabled: true },
                   { tag: "bioDisabled", biometrics: true, bioEnabled: false },
                   { tag: "noBiometrics", biometrics: false },
                    ]
        }

        function test_basicGeometry() {
            verify(!!controlUnderTest)
            verify(controlUnderTest.width > 0)
            verify(controlUnderTest.height > 0)
        }

        function test_accountLoginError_showsDialogWhenNoLoginScreen_data() {
            return [{ tag: "no login screen" }]
        }

        function test_accountLoginError_showsDialogWhenNoLoginScreen() {
            getCurrentPage(controlUnderTest.stack, WelcomePage)

            // built on demand
            compare(findChild(controlUnderTest, "accountsLoadErrorDialog"), null)

            controlUnderTest.onboardingStore.accountLoginError("ignored", false)

            const dialog = findChild(controlUnderTest, "accountsLoadErrorDialog")
            verify(!!dialog)
            tryCompare(dialog, "opened", true)
            compare(dialog.title, qsTr("Error loading accounts"))
            compare(dialog.text, qsTr("Failed to load accounts. Please restart the app and try again."))
            getCurrentPage(controlUnderTest.stack, WelcomePage)
        }

        function test_accountLoginError_usesLoginScreenWhenPresent_data() {
            return [{ tag: "login screen present" }]
        }

        function test_accountLoginError_usesLoginScreenWhenPresent() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()

            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection("uid_1")

            controlUnderTest.onboardingStore.accountLoginError("login failed", false)

            compare(findChild(controlUnderTest, "accountsLoadErrorDialog"), null)
            const passwordBox = findChild(page, "passwordBox")
            verify(!!passwordBox)
            compare(passwordBox.detailedError, "login failed")
        }

        function test_accountLoginError_interruptedLoginShowsTheHint() {
            controlUnderTest.isInterruptedLoginError = error => error.endsWith("service died")
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()

            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection("uid_1")

            controlUnderTest.onboardingStore.accountLoginError("loginAccount failed: status-go service died", false)

            const passwordBox = findChild(page, "passwordBox")
            verify(!!passwordBox)
            compare(passwordBox.validationError, "Status was interrupted. Try again.")
            compare(passwordBox.detailedError, "")
        }

        // FLOW: Create Profile -> Start fresh (create profile with new password)
        function test_flow_createProfile_withPassword(data) {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = data.biometrics

            const stack = controlUnderTest.stack
            verify(!!stack)

            // PAGE 1: Welcome
            let page = getCurrentPage(stack, WelcomePage)
            waitForRendering(page)

            const btnCreateProfile = findChild(controlUnderTest, "btnCreateProfile")
            verify(!!btnCreateProfile)

            // PAGE 2: Create profile
            page = clickToPage(btnCreateProfile, stack, CreateProfilePage)

            const btnCreateWithPassword = findChild(controlUnderTest, "btnCreateWithPassword")
            verify(!!btnCreateWithPassword)
            mouseClick(btnCreateWithPassword)

            // PAGE 3: Create password
            page = getCurrentPage(stack, CreatePasswordPage)

            let infoButton = findChild(controlUnderTest, "infoButton")
            verify(!!infoButton)
            mouseClick(infoButton)
            const passwordDetailsPopup = findChild(controlUnderTest, "passwordDetailsPopup")
            verify(!!passwordDetailsPopup)
            tryVerify(() => passwordDetailsPopup.opened)
            keyClick(Qt.Key_Escape) // close the popup
            tryVerify( () => passwordDetailsPopup.exit ? !passwordDetailsPopup.exit.running : true)

            // "Stay logged in" opt-in: offered and ON by default for new users
            const stayLoggedInSwitch = findChild(controlUnderTest, "stayLoggedInSwitch")
            verify(!!stayLoggedInSwitch)
            tryVerify(() => stayLoggedInSwitch.visible)
            compare(stayLoggedInSwitch.checked, true)

            const btnConfirmPassword = findChild(controlUnderTest, "btnConfirmPassword")
            verify(!!btnConfirmPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPassword = findChild(controlUnderTest, "passwordViewNewPassword")
            verify(!!passwordViewNewPassword)
            mouseClick(passwordViewNewPassword)
            compare(passwordViewNewPassword.activeFocus, true)
            compare(passwordViewNewPassword.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPasswordConfirm = findChild(controlUnderTest, "passwordViewNewPasswordConfirm")
            verify(!!passwordViewNewPasswordConfirm)
            mouseClick(passwordViewNewPasswordConfirm)
            compare(passwordViewNewPasswordConfirm.activeFocus, true)
            compare(passwordViewNewPasswordConfirm.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, true)

            // Biometrics opt-in: inline on the password page (replaces the former
            // dedicated page); ON by default whenever biometrics exist (opt-out)
            const biometricsSwitch = findChild(controlUnderTest, "biometricsSwitch")
            verify(!!biometricsSwitch)
            compare(biometricsSwitch.visible, data.biometrics)
            compare(biometricsSwitch.checked, data.biometrics)
            if (data.biometrics && !data.bioEnabled)
                mouseClick(biometricsSwitch) // explicit opt-out
            compare(biometricsSwitch.checked, data.biometrics && data.bioEnabled)

            mouseClick(btnConfirmPassword)

            // FINISH
            tryCompare(finishedSpy, "count", 1)
            compare(finishedSpy.signalArguments[0][0], Onboarding.OnboardingFlow.CreateProfileWithPassword)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.password, mockDriver.dummyNewPassword)
            compare(resultData.enableBiometrics, data.biometrics && data.bioEnabled)
            compare(resultData.keycardPin, "")
            compare(resultData.seedphrase, "")
            compare(resultData.stayLoggedIn, true) // default-checked opt-in carried through
        }

        // Navigates Welcome -> Create profile -> Create password (password flow)
        function navigateToCreatePasswordPage() {
            const stack = controlUnderTest.stack
            verify(!!stack)

            let page = getCurrentPage(stack, WelcomePage)
            waitForRendering(page)

            clickToPage(findChild(controlUnderTest, "btnCreateProfile"),
                        stack, CreateProfilePage)
            return clickToPage(findChild(controlUnderTest, "btnCreateWithPassword"),
                               stack, CreatePasswordPage)
        }

        // Fills both password fields and submits the create-password page
        function submitCreatePassword() {
            const passwordViewNewPassword = findChild(controlUnderTest, "passwordViewNewPassword")
            verify(!!passwordViewNewPassword)
            mouseClick(passwordViewNewPassword)
            keyClickSequence(mockDriver.dummyNewPassword)

            const passwordViewNewPasswordConfirm = findChild(controlUnderTest, "passwordViewNewPasswordConfirm")
            verify(!!passwordViewNewPasswordConfirm)
            mouseClick(passwordViewNewPasswordConfirm)
            keyClickSequence(mockDriver.dummyNewPassword)

            const btnConfirmPassword = findChild(controlUnderTest, "btnConfirmPassword")
            verify(!!btnConfirmPassword)
            tryVerify(() => btnConfirmPassword.enabled)
            mouseClick(btnConfirmPassword)
        }

        function test_stayLoggedIn_optOut_data() {
            return [{ tag: "available + unchecked -> false" }]
        }

        // An explicit opt-out must reach the finish data as false.
        function test_stayLoggedIn_optOut() {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = false // skip the biometrics page

            navigateToCreatePasswordPage()

            const stayLoggedInSwitch = findChild(controlUnderTest, "stayLoggedInSwitch")
            verify(!!stayLoggedInSwitch)
            tryVerify(() => stayLoggedInSwitch.visible)
            compare(stayLoggedInSwitch.checked, true)
            mouseClick(stayLoggedInSwitch) // explicit opt-out
            compare(stayLoggedInSwitch.checked, false)

            submitCreatePassword()

            tryCompare(finishedSpy, "count", 1)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.stayLoggedIn, false)
        }

        function test_stayLoggedIn_unavailable_data() {
            return [{ tag: "storage unavailable -> hidden and false" }]
        }

        // Without platform secure storage the opt-in must not be offered, and the
        // finish data must not opt the user in.
        function test_stayLoggedIn_unavailable() {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = false // skip the biometrics page
            mockDriver.secureStorageAvailable = false

            navigateToCreatePasswordPage()

            const stayLoggedInSwitch = findChild(controlUnderTest, "stayLoggedInSwitch")
            verify(!!stayLoggedInSwitch)
            verify(!stayLoggedInSwitch.visible)

            submitCreatePassword()

            tryCompare(finishedSpy, "count", 1)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.stayLoggedIn, false)
        }

        readonly property string dummyDekHex: "a".repeat(64)

        function setupAutoLogin(keyUid, credential) {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.lastSelectedProfileKeyUid = keyUid
            if (credential !== undefined)
                controlUnderTest.secureStorage.creds[keyUid] = credential
            loginSpy.clear()
            controlUnderTest.autoLoginEnabled = true // triggers the one-shot attempt
        }

        function test_autoLogin_success_data() {
            return [{ tag: "stored DEK -> silent login" }]
        }

        // A silently stored tagged DEK for the last-used password profile logs in
        // without any prompt, via the standard {dek} login path.
        function test_autoLogin_success() {
            setupAutoLogin("uid_1", "dek:" + dummyDekHex)

            tryCompare(loginSpy, "count", 1)
            compare(loginSpy.signalArguments[0][0], "uid_1")
            compare(loginSpy.signalArguments[0][1], Onboarding.LoginMethod.Password)
            compare(loginSpy.signalArguments[0][2].dek, dummyDekHex)
            // marked silent: the module shows no error if a login it adopts fails
            compare(loginSpy.signalArguments[0][2].autoLogin, true)
            // silent auto-login follows the stored preference: no choice is sent
            compare(loginSpy.signalArguments[0][2].stayLoggedIn, undefined)
            compare(controlUnderTest.autoLoginAttempted, true)

            // The failure consumer yields the attempted profile exactly once: a later
            // (manual) login error finds nothing to delete, so another profile's valid
            // credential can never be wiped by the fallback.
            controlUnderTest.secureStorage.creds["uid_2"] = "dek:" + dummyDekHex
            compare(controlUnderTest.consumeAutoLoginFailure(), "uid_1")
            compare(controlUnderTest.consumeAutoLoginFailure(), "")
            compare(controlUnderTest.secureStorage.creds["uid_2"], "dek:" + dummyDekHex)
        }

        function test_biometricDekLogin_notSilent_errorResetsBiometrics_data() {
            return [{ tag: "biometric DEK login, adopted login fails" }]
        }

        // A DEK from the biometric prompt is the user's request: not marked silent, so a
        // failure of the login it adopts is shown, and the biometric state is reset so
        // Log In is usable again.
        function test_biometricDekLogin_notSilent_errorResetsBiometrics() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()
            mockDriver.biometricsAvailable = true

            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection("uid_1")
            tryCompare(userSelector, "selectedProfileKeyId", "uid_1")

            const passwordBox = findChild(page, "passwordBox")
            verify(!!passwordBox)
            const loginButton = findChild(page, "loginButton")
            verify(!!loginButton)
            const passwordInput = findChild(page, "loginPasswordInput")
            verify(!!passwordInput)
            tryCompare(passwordInput, "activeFocus", true)
            tryCompare(passwordBox, "isBiometricsLogin", true)

            loginSpy.clear()
            controlUnderTest.keychain.getCredentialRequestCompleted(
                        Keychain.StatusSuccess, "dek:" + dummyDekHex)
            tryCompare(passwordBox, "biometricsSuccessful", true)
            tryCompare(loginSpy, "count", 1)
            compare(loginSpy.signalArguments[0][2].dek, dummyDekHex)
            compare(loginSpy.signalArguments[0][2].autoLogin, undefined)

            controlUnderTest.onboardingStore.accountLoginError("the login already running failed", false)

            tryCompare(passwordBox, "biometricsSuccessful", false)
            compare(passwordBox.detailedError, "the login already running failed")
            passwordInput.text = "typed"
            compare(loginButton.enabled, true)
        }

        function test_autoLogin_declinedSessionKeepsTheNextLoginError_data() {
            return [{ tag: "busy rejection by a signed-out profile's session" }]
        }

        // The silent attempt rejected by a declined session never gets its login error:
        // the next one (a password typed on the login screen) must still be shown.
        function test_autoLogin_declinedSessionKeepsTheNextLoginError() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()
            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            findChild(page, "loginUserSelector").setSelection("uid_1")

            controlUnderTest.simulateLoginResult = false
            setupAutoLogin("uid_1", "dek:" + dummyDekHex)
            tryCompare(loginSpy, "count", 1)

            controlUnderTest.onboardingStore.loginCredentialUnverified()
            controlUnderTest.onboardingStore.adoptedLoginFailed("")
            controlUnderTest.onboardingStore.accountLoginError("login failed", false)

            compare(findChild(page, "passwordBox").detailedError, "login failed")
        }

        function test_declinedSession_dropsTheTypedLogin_data() {
            return [{ tag: "typed login dropped by a signed-out profile's session" }]
        }

        // A typed login dropped by a declined session was never tried: "try again" on
        // the login screen, also after a silent attempt that session declined first.
        function test_declinedSession_dropsTheTypedLogin() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()
            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            findChild(page, "loginUserSelector").setSelection("uid_1")

            controlUnderTest.simulateLoginResult = false
            setupAutoLogin("uid_1", "dek:" + dummyDekHex)
            tryCompare(loginSpy, "count", 1)
            controlUnderTest.onboardingStore.adoptedLoginFailed("")
            compare(controlUnderTest.consumeAutoLoginFailure(), "")

            controlUnderTest.onboardingStore.loginCredentialUnverified()
            controlUnderTest.onboardingStore.accountLoginError("Please try again", false)

            compare(findChild(page, "passwordBox").detailedError, "Please try again")
        }

        function test_autoLogin_declinedSessionRetryErrorIsSilent_data() {
            return [{ tag: "silent attempt dropped by a signed-out profile's session" }]
        }

        // The silent attempt dropped by a declined session: its try-again error is not
        // shown, its credential kept, the next login error shown.
        function test_autoLogin_declinedSessionRetryErrorIsSilent() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()
            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            findChild(page, "loginUserSelector").setSelection("uid_1")

            controlUnderTest.simulateLoginResult = false
            setupAutoLogin("uid_1", "dek:" + dummyDekHex)
            tryCompare(loginSpy, "count", 1)

            controlUnderTest.onboardingStore.loginCredentialUnverified()
            controlUnderTest.onboardingStore.accountLoginError("Please try again", false)

            compare(findChild(page, "passwordBox").detailedError, "")
            compare(controlUnderTest.consumeAutoLoginFailure(), "")
            compare(controlUnderTest.secureStorage.creds["uid_1"], "dek:" + dummyDekHex)

            controlUnderTest.onboardingStore.accountLoginError("login failed", false)
            compare(findChild(page, "passwordBox").detailedError, "login failed")
        }

        function test_autoLogin_noAttempt_data() {
            return [
                { tag: "no stored credential" },
                { tag: "keycard profile", keyUid: "uid_4", credential: "dek:" + "a".repeat(64) },
                { tag: "kill-switched off", disabled: true, credential: "dek:" + "a".repeat(64) },
            ]
        }

        // No credential, a keycard profile, or the test-environment kill-switch:
        // no login attempt is made and the login screen appears normally.
        function test_autoLogin_noAttempt(data) {
            const keyUid = data.keyUid ?? "uid_1"
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.lastSelectedProfileKeyUid = keyUid
            if (data.credential !== undefined)
                controlUnderTest.secureStorage.creds[keyUid] = data.credential
            loginSpy.clear()
            if (!data.disabled)
                controlUnderTest.autoLoginEnabled = true

            compare(loginSpy.count, 0)
            compare(controlUnderTest.autoLoginAttempted, false)
            if (data.credential !== undefined) // an unused credential is left untouched
                compare(controlUnderTest.secureStorage.creds[keyUid], data.credential)
        }

        function test_autoLogin_garbageCredentialIsDropped_data() {
            return [{ tag: "untagged value -> deleted, no attempt" }]
        }

        // The silent store must only ever hold a tagged DEK: anything else is dropped
        // and no login is attempted with it.
        function test_autoLogin_garbageCredentialIsDropped() {
            setupAutoLogin("uid_1", "not-a-dek")

            compare(loginSpy.count, 0)
            compare(controlUnderTest.autoLoginAttempted, false)
            compare(controlUnderTest.secureStorage.creds["uid_1"], undefined)
        }

        function test_autoLogin_productionInitOrder_data() {
            return [{ tag: "loader order: keyUid before enable" }]
        }

        // Mirrors ui/main.qml's Loader.onLoaded assignment order — the key UID binding
        // is assigned before the enable flag, and enabling triggers the attempt.
        function test_autoLogin_productionInitOrder() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.secureStorage.creds["uid_1"] = "dek:" + dummyDekHex
            loginSpy.clear()

            controlUnderTest.lastSelectedProfileKeyUid = "uid_1"
            controlUnderTest.autoLoginEnabled = true // last, as in production

            tryCompare(loginSpy, "count", 1)
            compare(loginSpy.signalArguments[0][0], "uid_1")
        }

        function test_autoLogin_enableBeforeKeyUidDoesNotFire_data() {
            return [{ tag: "wrong order stays inert (documented contract)" }]
        }

        // The attempt triggers ONLY on enabling (and at creation): assigning the key UID
        // afterwards deliberately does NOT retry — auto-login must never fire off a
        // login-screen profile selection. This pins the requirement that production
        // assigns the enable flag LAST.
        function test_autoLogin_enableBeforeKeyUidDoesNotFire() {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.secureStorage.creds["uid_1"] = "dek:" + dummyDekHex
            loginSpy.clear()

            controlUnderTest.autoLoginEnabled = true // wrong order: key UID still empty
            controlUnderTest.lastSelectedProfileKeyUid = "uid_1"

            compare(loginSpy.count, 0)
            compare(controlUnderTest.autoLoginAttempted, false)
        }


        // FLOW: Create Profile -> Use a recovery phrase (create profile with seedphrase)
        function test_flow_createProfile_withSeedphrase(data) {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = data.biometrics

            const stack = controlUnderTest.stack
            verify(!!stack)

            // PAGE 1: Welcome
            let page = getCurrentPage(stack, WelcomePage)
            waitForRendering(page)

            const btnCreateProfile = findChild(controlUnderTest, "btnCreateProfile")
            verify(!!btnCreateProfile)

            // PAGE 2: Create profile
            page = clickToPage(btnCreateProfile, stack, CreateProfilePage)

            const btnCreateWithSeedPhrase = findChild(controlUnderTest, "btnCreateWithSeedPhrase")
            verify(!!btnCreateWithSeedPhrase)
            mouseClick(btnCreateWithSeedPhrase)

            // PAGE 3: Create profile using a recovery phrase
            page = getCurrentPage(stack, SeedphrasePage)

            const btnContinue = findChild(page, "btnContinue")
            verify(!!btnContinue)
            compare(btnContinue.enabled, false)

            const firstInput = findChild(page, "enterSeedPhraseInputField1")
            verify(!!firstInput)
            tryCompare(firstInput, "activeFocus", true)
            ClipboardUtils.setText(mockDriver.mnemonic)
            keySequence(StandardKey.Paste)
            compare(btnContinue.enabled, true)
            mouseClick(btnContinue)

            // PAGE 4: Create password
            page = getCurrentPage(stack, CreatePasswordPage)

            const btnConfirmPassword = findChild(controlUnderTest, "btnConfirmPassword")
            verify(!!btnConfirmPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPassword = findChild(controlUnderTest, "passwordViewNewPassword")
            verify(!!passwordViewNewPassword)
            mouseClick(passwordViewNewPassword)
            compare(passwordViewNewPassword.activeFocus, true)
            compare(passwordViewNewPassword.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPasswordConfirm = findChild(controlUnderTest, "passwordViewNewPasswordConfirm")
            verify(!!passwordViewNewPasswordConfirm)
            mouseClick(passwordViewNewPasswordConfirm)
            compare(passwordViewNewPasswordConfirm.activeFocus, true)
            compare(passwordViewNewPasswordConfirm.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, true)

            // Biometrics opt-in: inline on the password page (replaces the former
            // dedicated page); ON by default whenever biometrics exist (opt-out)
            const biometricsSwitch = findChild(controlUnderTest, "biometricsSwitch")
            verify(!!biometricsSwitch)
            compare(biometricsSwitch.visible, data.biometrics)
            compare(biometricsSwitch.checked, data.biometrics)
            if (data.biometrics && !data.bioEnabled)
                mouseClick(biometricsSwitch) // explicit opt-out
            compare(biometricsSwitch.checked, data.biometrics && data.bioEnabled)

            mouseClick(btnConfirmPassword)

            // FINISH
            tryCompare(finishedSpy, "count", 1)
            compare(finishedSpy.signalArguments[0][0], Onboarding.OnboardingFlow.CreateProfileWithSeedphrase)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.password, mockDriver.dummyNewPassword)
            compare(resultData.enableBiometrics, data.biometrics && data.bioEnabled)
            compare(resultData.keycardPin, "")
            compare(resultData.seedphrase, mockDriver.mnemonic)
            compare(resultData.stayLoggedIn, true) // opt-in forwarded through the recovery-phrase flow too
        }

        // FLOW: Log in -> Log in with recovery phrase
        function test_flow_login_withSeedphrase(data) {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = data.biometrics

            const stack = controlUnderTest.stack
            verify(!!stack)

            // PAGE 1: Welcome
            let page = getCurrentPage(stack, WelcomePage)
            waitForRendering(page)

            const btnLogin = findChild(controlUnderTest, "btnLogin")
            verify(!!btnLogin)

            // PAGE 2: Log in -> Enter recovery phrase
            page = clickToPage(btnLogin, stack, NewAccountLoginPage)
            const btnWithSeedphrase = findChild(page, "btnWithSeedphrase")
            verify(!!btnWithSeedphrase)
            mouseClick(btnWithSeedphrase)

            // PAGE 3: Sign in with your Status recovery phrase
            page = getCurrentPage(stack, SeedphrasePage)

            const btnContinue = findChild(page, "btnContinue")
            verify(!!btnContinue)
            compare(btnContinue.enabled, false)

            const firstInput = findChild(page, "enterSeedPhraseInputField1")
            verify(!!firstInput)
            tryCompare(firstInput, "activeFocus", true)
            ClipboardUtils.setText(mockDriver.mnemonic)
            keySequence(StandardKey.Paste)
            compare(btnContinue.enabled, true)
            mouseClick(btnContinue)

            // PAGE 4: Create password
            page = getCurrentPage(stack, CreatePasswordPage)

            const btnConfirmPassword = findChild(controlUnderTest, "btnConfirmPassword")
            verify(!!btnConfirmPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPassword = findChild(controlUnderTest, "passwordViewNewPassword")
            verify(!!passwordViewNewPassword)
            mouseClick(passwordViewNewPassword)
            compare(passwordViewNewPassword.activeFocus, true)
            compare(passwordViewNewPassword.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPasswordConfirm = findChild(controlUnderTest, "passwordViewNewPasswordConfirm")
            verify(!!passwordViewNewPasswordConfirm)
            mouseClick(passwordViewNewPasswordConfirm)
            compare(passwordViewNewPasswordConfirm.activeFocus, true)
            compare(passwordViewNewPasswordConfirm.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, true)

            // Biometrics opt-in: inline on the password page (replaces the former
            // dedicated page); ON by default whenever biometrics exist (opt-out)
            const biometricsSwitch = findChild(controlUnderTest, "biometricsSwitch")
            verify(!!biometricsSwitch)
            compare(biometricsSwitch.visible, data.biometrics)
            compare(biometricsSwitch.checked, data.biometrics)
            if (data.biometrics && !data.bioEnabled)
                mouseClick(biometricsSwitch) // explicit opt-out
            compare(biometricsSwitch.checked, data.biometrics && data.bioEnabled)

            mouseClick(btnConfirmPassword)

            // PAGE 5: Local import
            page = getCurrentPage(stack, ImportLocalBackupPage)

            const btnSkipImport = findChild(controlUnderTest, "btnSkipImport")
            verify(!!btnSkipImport)
            mouseClick(btnSkipImport)

            tryCompare(finishedSpy, "count", 1)
            compare(finishedSpy.signalArguments[0][0], Onboarding.OnboardingFlow.LoginWithSeedphrase)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.password, mockDriver.dummyNewPassword)
            compare(resultData.enableBiometrics, data.biometrics && data.bioEnabled)
            compare(resultData.keycardPin, "")
            compare(resultData.seedphrase, mockDriver.mnemonic)
            compare(resultData.backupImportFileUrl, "")
        }

        // FLOW: Log in -> Log in by syncing
        function test_flow_login_bySyncing(data) {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = data.biometrics

            const stack = controlUnderTest.stack
            verify(!!stack)

            // PAGE 1: Welcome
            let page = getCurrentPage(stack, WelcomePage)
            waitForRendering(page)

            const btnLogin = findChild(controlUnderTest, "btnLogin")
            verify(!!btnLogin)

            // PAGE 2: Log in
            page = clickToPage(btnLogin, stack, NewAccountLoginPage)
            const btnBySyncing = findChild(page, "btnBySyncing")
            verify(!!btnBySyncing)
            mouseClick(btnBySyncing)

            const loginWithSyncAckPopup = findChild(page, "loginWithSyncAckPopup")
            verify(!!loginWithSyncAckPopup)
            tryVerify(() => loginWithSyncAckPopup.opened)

            let btnContinue = findChild(loginWithSyncAckPopup, "btnContinue")
            verify(!!btnContinue)
            compare(btnContinue.enabled, true)
            dynamicSpy.setup(page, "loginWithSyncingRequested")
            mouseClick(btnContinue)
            compare(btnContinue.enabled, false)
            tryCompare(dynamicSpy, "count", 1)
            //wait for the popup to close and to be removed
            tryVerify(() => !findChild(page, "loginWithSyncAckPopup"))

            // PAGE 3: Log in by syncing
            page = getCurrentPage(stack, LoginBySyncingPage)

            const enterCodeTabBtn = findChild(page, "secondTab_StatusSwitchTabButton")
            verify(!!enterCodeTabBtn)
            mouseClick(enterCodeTabBtn)

            btnContinue = findChild(page, "continue_StatusButton")
            verify(!!btnContinue)
            tryCompare(btnContinue, "enabled", false)

            const syncCodeInput = findChild(page, "syncCodeInput")
            verify(!!syncCodeInput)
            mouseClick(syncCodeInput)
            compare(syncCodeInput.input.edit.activeFocus, true)
            keyClickSequence("1234")
            tryCompare(btnContinue, "enabled", true)
            mouseClick(btnContinue)

            // PAGE 4: Profile sync in progress
            page = getCurrentPage(stack, SyncProgressPage)
            tryCompare(page, "syncState", Onboarding.LocalPairingState.Transferring)
            page.syncState = Onboarding.LocalPairingState.Finished // SIMULATION
            const btnLogin2 = findChild(page, "btnLogin") // TODO test other flows/buttons here as well
            verify(!!btnLogin2)
            tryCompare(btnLogin2, "visible", true)
            compare(btnLogin2.enabled, true)
            mouseClick(btnLogin2)

            // FINISH
            tryCompare(finishedSpy, "count", 1)
            compare(finishedSpy.signalArguments[0][0], Onboarding.OnboardingFlow.LoginWithSyncing)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.password, "")
            compare(resultData.keycardPin, "")
            compare(resultData.seedphrase, "")
        }

        // LOGIN SCREEN
        function test_loginScreen_data() {
            return [
              // password based profile ("uid_1")
              { tag: "correct password", keyUid: "uid_1", password: mockDriver.dummyNewPassword, biometrics: false },
              { tag: "correct password+biometrics", keyUid: "uid_1", password: mockDriver.dummyNewPassword, biometrics: true },
              { tag: "wrong password", keyUid: "uid_1", password: "foobar", biometrics: false },
              { tag: "wrong password+biometrics", keyUid: "uid_1", password: "foobar", biometrics: true },
              { tag: "non existing user", keyUid: "uid_xxx", password: "foobar", biometrics: false },
              { tag: "empty user", keyUid: "", password: "foobar", biometrics: false },
              // keycard based profile ("uid_4")
              { tag: "correct PIN", keyUid: "uid_4", pin: "111111", biometrics: false },
              { tag: "correct PIN+biometrics", keyUid: "uid_4", pin: "111111", biometrics: true },
              { tag: "wrong PIN", keyUid: "uid_4", pin: "123321", biometrics: false },
              { tag: "wrong PIN+biometrics", keyUid: "uid_4", pin: "123321", biometrics: true },
            ]
        }
        function test_loginScreen(data) {
            verify(!!controlUnderTest)
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()

            mockDriver.biometricsAvailable = data.biometrics // both available _and_ enabled for this profile
            mockDriver.existingPin = "111111" // let this be the correct PIN

            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)

            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection(data.keyUid) // select the right profile, keycard or regular one (password)

            expectFail("non existing user")
            expectFail("empty user")

            tryCompare(userSelector, "selectedProfileKeyId", data.keyUid)
            tryCompare(userSelector, "keycardCreatedAccount", !!data.pin && data.pin !== "")

            if (!!data.password) { // regular profile, no keycard
                const loginButton = findChild(page, "loginButton")
                verify(!!loginButton)
                tryCompare(loginButton, "visible", true)
                compare(loginButton.enabled, false)

                const passwordBox = findChild(page, "passwordBox")
                verify(!!passwordBox)

                const passwordInput = findChild(page, "loginPasswordInput")
                verify(!!passwordInput)
                tryCompare(passwordInput, "activeFocus", true)
                if (data.biometrics) { // biometrics + password
                    if (data.password === mockDriver.dummyNewPassword) { // expecting correct fingerprint
                        // simulate the external biometrics response
                        controlUnderTest.keychain.getCredentialRequestCompleted(
                                    Keychain.StatusSuccess, data.password)

                        tryCompare(passwordBox, "biometricsSuccessful", true)
                        tryCompare(passwordBox, "biometricsFailed", false)
                        tryCompare(passwordBox, "validationError", "")

                        // this fills the password and submits it, emits the loginRequested() signal below
                        tryCompare(passwordInput, "text", data.password)
                    } else { // expecting failed fetching credentials via biometrics
                        // simulate the external biometrics response
                        controlUnderTest.keychain.getCredentialRequestCompleted(
                                    Keychain.StatusGenericError, "")

                        tryCompare(passwordBox, "biometricsSuccessful", false)
                        tryCompare(passwordBox, "biometricsFailed", true)
                        tryCompare(passwordBox, "validationError", "Fetching credentials failed.")

                        // this fails and switches to the password method; so just verify we have an error and can enter the pass manually
                        tryCompare(passwordInput, "hasError", true)
                        tryCompare(passwordInput, "activeFocus", true)
                        tryCompare(passwordInput, "text", "")
                        expectFail(data.tag, "Biometrics failed, expected to fail to login")
                    }
                } else { // manual password
                    keyClickSequence(data.password)
                    tryCompare(passwordInput, "text", data.password)
                    compare(loginButton.enabled, true)
                    mouseClick(loginButton)
                }

                // verify the final "loginRequested" signal emission and params
                tryCompare(loginSpy, "count", 1)
                compare(loginSpy.signalArguments[0][0], data.keyUid)
                compare(loginSpy.signalArguments[0][1], Onboarding.LoginMethod.Password)
                const resultData = loginSpy.signalArguments[0][2]
                verify(!!resultData)
                compare(resultData.password, data.password)
                // a keychain item exists while biometrics is on -> ask the backend to refresh it post-login
                compare(!!resultData.updateBiometrics, !!data.biometrics)

                // verify validation & pass error
                tryCompare(passwordInput, "hasError", data.password !== mockDriver.dummyNewPassword)
                if (data.password !== mockDriver.dummyNewPassword && !data.biometrics) {
                    verify(passwordBox.validationError.indexOf(qsTr("Password incorrect")) !== -1)
                }
            } else if (!!data.pin) { // keycard profile
                const pinInput = findChild(page, "pinInput")
                verify(!!pinInput)

                const keycardBox = findChild(page, "keycardBox")
                verify(!!keycardBox)

                if (data.biometrics) { // biometrics + PIN
                    mockDriver.keycardState = Onboarding.KeycardState.NotEmpty // shows PIN input, biometrics is requested on profile selection
                    waitForRendering(keycardBox)
                    waitForItemPolished(keycardBox)

                    if (data.pin === mockDriver.existingPin) { // expecting correct fingerprint
                        // simulate the external biometrics response
                        controlUnderTest.keychain.getCredentialRequestCompleted(
                                    Keychain.StatusSuccess, data.pin)

                        tryCompare(keycardBox, "biometricsSuccessful", true)
                        tryCompare(keycardBox, "biometricsFailed", false)

                        // this fills the password and submits it, emits the loginRequested() signal below
                        tryCompare(pinInput, "pinInput", data.pin)
                    } else { // expecting failed fetching credentials via biometrics
                        // simulate the external biometrics response
                        controlUnderTest.keychain.getCredentialRequestCompleted(
                                    Keychain.StatusGenericError, "")

                        tryCompare(keycardBox, "biometricsSuccessful", false)
                        tryCompare(keycardBox, "biometricsFailed", true)

                        // this fails and lets the user enter the PIN manually; so just verify we have an error and empty PIN
                        tryCompare(pinInput, "pinInput", "")
                        expectFail(data.tag, "Biometrics failed, expected to fail to login")
                    }
                } else { // manual PIN
                    mockDriver.keycardState = Onboarding.KeycardState.NotEmpty // shows PIN input
                    tryCompare(pinInput, "visible", true)
                    compare(pinInput.pinInput, "")

                    waitForRendering(keycardBox)
                    waitForItemPolished(keycardBox)

                    keyClickSequence(data.pin)
                    if (data.pin !== mockDriver.existingPin) {
                        // Everything will still be called as with a good pin, the wrong pin return is async
                    }
                }

                // verify the final "loginRequested" signal emission and params
                tryCompare(loginSpy, "count", 1)
                compare(loginSpy.signalArguments[0][0], data.keyUid)
                compare(loginSpy.signalArguments[0][1], Onboarding.LoginMethod.Keycard)
                const resultData = loginSpy.signalArguments[0][2]
                verify(!!resultData)
                compare(resultData.pin, data.pin)
            }
        }

        function test_loginScreen_biometricsWithDek_data() {
            return [{ tag: "dek-tagged biometric secret" }] // dummy to skip global data, and run just once
        }

        // Biometric login for a DEK-migrated profile: the keychain returns a dek-tagged
        // secret which must be submitted as { dek } (raw, un-hashed path) — never as a
        // password, and never shown in the password box.
        function test_loginScreen_biometricsWithDek() {
            verify(!!controlUnderTest)
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()

            mockDriver.biometricsAvailable = true

            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection("uid_1")
            tryCompare(userSelector, "selectedProfileKeyId", "uid_1")

            const passwordInput = findChild(page, "loginPasswordInput")
            verify(!!passwordInput)
            const passwordBox = findChild(page, "passwordBox")
            verify(!!passwordBox)

            const dekHex = "8a9f7d2b6c1e4f3a5d8b9c0e2f4a6b8d0c2e4f6a8b0d2c4e6f8a0b2d4c6e8f0a"
            controlUnderTest.keychain.getCredentialRequestCompleted(
                        Keychain.StatusSuccess, "dek:" + dekHex)

            // the DEK is not a password: it never appears in the password box
            compare(passwordInput.text, "")

            tryCompare(loginSpy, "count", 1)
            compare(loginSpy.signalArguments[0][0], "uid_1")
            compare(loginSpy.signalArguments[0][1], Onboarding.LoginMethod.Password)
            const resultData = loginSpy.signalArguments[0][2]
            verify(!!resultData)
            compare(resultData.dek, dekHex)
            compare(resultData.password, undefined)
        }

        // "Save password" toggle on the login screen

        function test_createPassword_restartHint_data() {
            return [
                { tag: "boot login on", resumes: true },
                { tag: "boot login off", resumes: false },
            ]
        }

        // The restart hint only shows where a boot login can actually follow
        function test_createPassword_restartHint(data) {
            verify(!!controlUnderTest)
            mockDriver.biometricsAvailable = false
            controlUnderTest.resumesAfterRestart = data.resumes

            navigateToCreatePasswordPage()

            const hint = findChild(controlUnderTest, "resumesAfterRestartText")
            verify(!!hint)
            tryCompare(hint, "visible", data.resumes)
        }

        function openLoginScreenWithProfile(keyUid) {
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()
            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection(keyUid)
            tryCompare(userSelector, "selectedProfileKeyId", keyUid)
            return page
        }

        function loginStayLoggedInSwitch(page) {
            const section = findChild(page, "loginStayLoggedInSection")
            verify(!!section)
            const toggle = findChild(section, "stayLoggedInSwitch")
            verify(!!toggle)
            return toggle
        }

        function setLoginStayLoggedIn(page, checked) {
            const toggle = loginStayLoggedInSwitch(page)
            tryCompare(toggle, "enabled", true)
            if (toggle.checked !== checked)
                clickUntil(toggle, () => toggle.checked === checked)
        }

        function submitLoginPassword(page, password) {
            const passwordInput = findChild(page, "loginPasswordInput")
            verify(!!passwordInput)
            mouseClick(passwordInput)
            keyClickSequence(password)
            const loginButton = findChild(page, "loginButton")
            verify(!!loginButton)
            tryCompare(loginButton, "enabled", true)
            const count = loginSpy.count
            mouseClick(loginButton)
            tryCompare(loginSpy, "count", count + 1)
            return loginSpy.signalArguments[count][2]
        }

        function test_loginScreen_stayLoggedIn_visibility_data() {
            return [
                { tag: "migrated password profile", keyUid: "uid_1", migrated: true,
                    storage: true, visible: true, enabled: true },
                { tag: "non-migrated password profile", keyUid: "uid_1", migrated: false,
                    storage: true, visible: true, enabled: false },
                { tag: "keycard profile", keyUid: "uid_4", migrated: true,
                    storage: true, visible: false },
                { tag: "secure storage unavailable", keyUid: "uid_1", migrated: true,
                    storage: false, visible: false },
            ]
        }

        function test_loginScreen_stayLoggedIn_visibility(data) {
            mockDriver.profileEncryptionMigrated = data.migrated
            mockDriver.secureStorageAvailable = data.storage
            const page = openLoginScreenWithProfile(data.keyUid)

            const section = findChild(page, "loginStayLoggedInSection")
            verify(!!section)
            tryCompare(section, "visible", data.visible)
            if (!data.visible)
                return

            compare(loginStayLoggedInSwitch(page).enabled, data.enabled)
            const hint = findChild(section, "migrationHintText")
            verify(!!hint)
            compare(hint.visible, !data.migrated)
            // migration cannot be started from the login screen
            const migrateButton = findChild(section, "migrateToNewEncryptionButton")
            verify(!!migrateButton)
            compare(migrateButton.visible, false)
        }

        function test_loginScreen_restartHint_data() {
            return [
                { tag: "boot login on", resumes: true },
                { tag: "boot login off", resumes: false },
            ]
        }

        function test_loginScreen_restartHint(data) {
            mockDriver.profileEncryptionMigrated = true
            mockDriver.secureStorageAvailable = true
            controlUnderTest.resumesAfterRestart = data.resumes
            const page = openLoginScreenWithProfile("uid_1")

            const section = findChild(page, "loginStayLoggedInSection")
            verify(!!section)
            tryCompare(section, "visible", true)
            const hint = findChild(section, "resumesAfterRestartText")
            verify(!!hint)
            compare(hint.visible, data.resumes)
        }

        function test_loginScreen_stayLoggedIn_followsStoredPreference_data() {
            return [{ tag: "intent re-initialised from the stored preference" }]
        }

        function test_loginScreen_stayLoggedIn_followsStoredPreference() {
            mockDriver.profileEncryptionMigrated = true
            mockDriver.stayLoggedIn = true
            const page = openLoginScreenWithProfile("uid_1")
            const toggle = loginStayLoggedInSwitch(page)
            tryCompare(toggle, "checked", true)

            // the user's change is local until login
            setLoginStayLoggedIn(page, false)

            // switching profile resets the intent to that profile's stored preference
            const userSelector = findChild(page, "loginUserSelector")
            userSelector.setSelection("uid_2")
            tryCompare(userSelector, "selectedProfileKeyId", "uid_2")
            tryCompare(toggle, "checked", true)

            // a rebind (stored preference changes) re-initialises it too
            mockDriver.stayLoggedIn = false
            tryCompare(toggle, "checked", false)
        }

        function test_loginScreen_stayLoggedIn_loginData_data() {
            return [
                { tag: "untouched, stored OFF", stored: false, choice: false, expected: undefined },
                { tag: "untouched, stored ON", stored: true, choice: true, expected: undefined },
                { tag: "turned ON", stored: false, choice: true, expected: true },
                { tag: "turned OFF", stored: true, choice: false, expected: false },
            ]
        }

        function test_loginScreen_stayLoggedIn_loginData(data) {
            mockDriver.profileEncryptionMigrated = true
            mockDriver.stayLoggedIn = data.stored
            const page = openLoginScreenWithProfile("uid_1")
            setLoginStayLoggedIn(page, data.choice)

            const loginData = submitLoginPassword(page, mockDriver.dummyNewPassword)
            compare(loginData.password, mockDriver.dummyNewPassword)
            compare(loginData.stayLoggedIn, data.expected)
        }

        function test_loginScreen_stayLoggedIn_notSentForNonMigratedProfile_data() {
            return [{ tag: "non-migrated profile never sends a choice" }]
        }

        function test_loginScreen_stayLoggedIn_notSentForNonMigratedProfile() {
            mockDriver.profileEncryptionMigrated = false
            mockDriver.stayLoggedIn = true
            const page = openLoginScreenWithProfile("uid_1")
            const loginData = submitLoginPassword(page, mockDriver.dummyNewPassword)
            compare(loginData.stayLoggedIn, undefined)
        }

        function test_loginScreen_stayLoggedIn_keptAfterLoginError_data() {
            return [{ tag: "choice survives a wrong password" }]
        }

        function test_loginScreen_stayLoggedIn_keptAfterLoginError() {
            mockDriver.profileEncryptionMigrated = true
            const page = openLoginScreenWithProfile("uid_1")
            setLoginStayLoggedIn(page, true)

            // the mock reports a wrong password through setAccountLoginError
            const first = submitLoginPassword(page, "wrong-password")
            compare(first.stayLoggedIn, true)
            const passwordInput = findChild(page, "loginPasswordInput")
            tryCompare(passwordInput, "hasError", true)

            compare(loginStayLoggedInSwitch(page).checked, true)
            const second = submitLoginPassword(page, mockDriver.dummyNewPassword)
            compare(second.stayLoggedIn, true)
        }

        function test_loginScreen_stayLoggedIn_biometricsWithDek_data() {
            return [
                { tag: "turned ON", stored: false, choice: true, expected: true },
                { tag: "turned OFF", stored: true, choice: false, expected: false },
                { tag: "untouched", stored: true, choice: true, expected: undefined },
            ]
        }

        function test_loginScreen_stayLoggedIn_biometricsWithDek(data) {
            mockDriver.profileEncryptionMigrated = true
            mockDriver.biometricsAvailable = true
            mockDriver.stayLoggedIn = data.stored
            const page = openLoginScreenWithProfile("uid_1")
            setLoginStayLoggedIn(page, data.choice)

            loginSpy.clear()
            controlUnderTest.keychain.getCredentialRequestCompleted(
                        Keychain.StatusSuccess, "dek:" + dummyDekHex)
            tryCompare(loginSpy, "count", 1)
            const loginData = loginSpy.signalArguments[0][2]
            compare(loginData.dek, dummyDekHex)
            compare(loginData.stayLoggedIn, data.expected)
        }

        function test_loginScreen_profileSelectionIsSavedAndRestoredAfterWrongPassword_data() {
            return [{ tag: "profile selection persisted after wrong password" }] // dummy to skip global data, and run just once
        }

        function test_loginScreen_profileSelectionIsSavedAndRestoredAfterWrongPassword() {
            verify(!!controlUnderTest)
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.lastSelectedProfileKeyUid = "uid_1"
            controlUnderTest.restartFlow()

            let page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            let userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            tryCompare(userSelector, "selectedProfileKeyId", "uid_1")

            dynamicSpy.setup(controlUnderTest, "profileSelected")
            userSelector.setSelection("uid_2")

            // Validate that profile change notification is emitted so caller can persist it.
            tryCompare(dynamicSpy, "count", 1)
            compare(dynamicSpy.signalArguments[0][0], "uid_2")
            tryCompare(userSelector, "selectedProfileKeyId", "uid_2")

            // Simulate StartupOnboardingWrapper persisting selected profile UID.
            controlUnderTest.lastSelectedProfileKeyUid = dynamicSpy.signalArguments[0][0]

            const passwordInput = findChild(page, "loginPasswordInput")
            verify(!!passwordInput)
            mouseClick(passwordInput)
            keyClickSequence("wrong-password")

            const loginButton = findChild(page, "loginButton")
            verify(!!loginButton)
            tryCompare(loginButton, "enabled", true)
            mouseClick(loginButton)

            tryCompare(loginSpy, "count", 1)
            tryCompare(passwordInput, "hasError", true)

            // Simulate startup wrapper behavior on failed login.
            controlUnderTest.unwindToLoginScreen()

            page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            // Validate that after a failed login attempt, the previously selected profile is still selected
            // (instead of resetting to default or first profile).
            tryCompare(userSelector, "selectedProfileKeyId", "uid_2")
        }

        function test_loginScreen_launchesExternalFlow_data() {
            return [
              { tag: "onboarding: create profile", delegateName: "createProfileDelegate", signalName: "onboardingCreateProfileFlowRequested", landingPage: CreateProfilePage },
              { tag: "onboarding: log in", delegateName: "logInDelegate", signalName: "onboardingLoginFlowRequested", landingPage: NewAccountLoginPage },
            ]
        }
        function test_loginScreen_launchesExternalFlow(data) {
            verify(!!controlUnderTest)
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()

            let page = getCurrentPage(controlUnderTest.stack, LoginScreen)

            const loginUserSelector = findChild(page, "loginUserSelector")
            verify(!!loginUserSelector)
            const dropdown = findChild(loginUserSelector, "dropdown")
            verify(!!dropdown)
            clickUntil(loginUserSelector, () => dropdown.opened)

            const menuDelegate = findChild(dropdown, data.delegateName)
            verify(!!menuDelegate)
            dynamicSpy.setup(page, data.signalName)
            mouseClick(menuDelegate)
            tryCompare(dynamicSpy, "count", 1)

            // PAGE 2: CreateProfilePage or NewAccountLoginPage
            tryVerify(() => {
                const currentPage = controlUnderTest.stack.currentItem
                return !!currentPage && currentPage instanceof data.landingPage
            })

            // third-party services toggle is reachable when adding another profile
            const thirdPartyServices = findChild(controlUnderTest.stack.currentItem, "thirdPartyServices")
            verify(!!thirdPartyServices)
            controlUnderTest.privacyModeFeatureEnabled = false
            tryCompare(thirdPartyServices, "visible", false)
            controlUnderTest.privacyModeFeatureEnabled = true
            tryCompare(thirdPartyServices, "visible", true)
        }

        function test_loginScreenLostKeycardSeedphraseLoginFlow_data() {
            return [{ tag: "lost keycard: start using without keycard" }] // dummy to skip global data, and run just once
        }

        function test_loginScreenLostKeycardSeedphraseLoginFlow() {
            skip("Lost keycard flow buttons are temporarily unavailable")
            verify(!!controlUnderTest)
            controlUnderTest.onboardingStore.loginAccountsModel = loginAccountsModel
            controlUnderTest.restartFlow()

            const stack = controlUnderTest.stack
            verify(!!stack)

            // PAGE 1: Login screen
            let page = getCurrentPage(stack, LoginScreen)
            const keyUid = "uid_4"

            const userSelector = findChild(page, "loginUserSelector")
            verify(!!userSelector)
            userSelector.setSelection(keyUid)
            tryCompare(userSelector, "selectedProfileKeyId", keyUid)
            tryCompare(userSelector, "keycardCreatedAccount", true)

            const lostKeycardButon = findChild(page, "lostKeycardButon")
            verify(!!lostKeycardButon)
            mouseClick(lostKeycardButon)

            // PAGE 2: Keycard lost page
            page = getCurrentPage(stack, KeycardLostPage)

            const startUsingWithoutKeycardButton = findChild(page, "startUsingWithoutKeycardButton")
            verify(!!startUsingWithoutKeycardButton)
            mouseClick(startUsingWithoutKeycardButton)

            // PAGE 3: Conversion acks page
            page = getCurrentPage(stack, ConvertKeycardAccountAcksPage)

            const continueButton = findChild(page, "continueButton")
            verify(!!continueButton)
            mouseClick(continueButton)

            // PAGE 4: Seedphrase
            page = getCurrentPage(stack, SeedphrasePage)

            const btnContinue = findChild(page, "btnContinue")
            verify(!!btnContinue)
            compare(btnContinue.enabled, false)

            const firstInput = findChild(page, "enterSeedPhraseInputField1")
            verify(!!firstInput)
            tryCompare(firstInput, "activeFocus", true)
            ClipboardUtils.setText(mockDriver.mnemonic)
            keySequence(StandardKey.Paste)
            compare(btnContinue.enabled, true)
            mouseClick(btnContinue)

            // PAGE 5: Create password
            page = getCurrentPage(stack, CreatePasswordPage)

            const btnConfirmPassword = findChild(page, "btnConfirmPassword")
            verify(!!btnConfirmPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPassword = findChild(page, "passwordViewNewPassword")
            verify(!!passwordViewNewPassword)
            mouseClick(passwordViewNewPassword)
            compare(passwordViewNewPassword.activeFocus, true)
            compare(passwordViewNewPassword.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, false)

            const passwordViewNewPasswordConfirm = findChild(page, "passwordViewNewPasswordConfirm")
            verify(!!passwordViewNewPasswordConfirm)
            mouseClick(passwordViewNewPasswordConfirm)
            compare(passwordViewNewPasswordConfirm.activeFocus, true)
            compare(passwordViewNewPasswordConfirm.text, "")

            keyClickSequence(mockDriver.dummyNewPassword)
            compare(passwordViewNewPassword.text, mockDriver.dummyNewPassword)
            compare(btnConfirmPassword.enabled, true)

            mouseClick(btnConfirmPassword)

            // FINISH
            tryCompare(finishedSpy, "count", 1)
            compare(finishedSpy.signalArguments[0][0], Onboarding.OnboardingFlow.LoginWithLostKeycardSeedphrase)
            const resultData = finishedSpy.signalArguments[0][1]
            verify(!!resultData)
            compare(resultData.password, mockDriver.dummyNewPassword)
            compare(resultData.enableBiometrics, false)
            compare(resultData.keycardPin, "")
            compare(resultData.seedphrase, mockDriver.mnemonic)
            compare(resultData.keyUid, keyUid)
        }

        function test_privacyModeFeatureEnabled_showsThirdPartyServices() {
            verify(!!controlUnderTest)

            // Get current page from stack (adjust LoginScreen to your actual root page type)
            const page = getCurrentPage(controlUnderTest.stack, WelcomePage)
            verify(!!page)

            // Find the thirdPartyServices component
            const thirdPartyServices = findChild(page, "thirdPartyServices")
            verify(!!thirdPartyServices)

            // Verify visibility
            tryCompare(thirdPartyServices, "visible", false)

            // Enable privacy mode feature
            controlUnderTest.privacyModeFeatureEnabled = true

            // Verify visibility
            tryCompare(thirdPartyServices, "visible", true)
        }


        function test_loginScreen_deleteProfile_data() {
            return [{ tag: "delete profile" }] // dummy to skip global data, and run just once
        }

        function test_loginScreen_deleteProfile(data) {
            verify(!!controlUnderTest)
            setupLoginWithProfiles(loginAccountsModel.data)

            const page = getCurrentPage(controlUnderTest.stack, LoginScreen)
            verify(!!page)

            const onboardingFlow = findChild(controlUnderTest, "onboardingFlow")
            verify(!!onboardingFlow)

            const loginUserSelector = findChild(page, "loginUserSelector")
            verify(!!loginUserSelector)
            const dropdown = findChild(loginUserSelector, "dropdown")
            verify(!!dropdown)
            clickUntil(loginUserSelector, () => dropdown.opened)

            const menuDelegate = findChild(dropdown, "manageProfilesDelegate")
            verify(!!menuDelegate)
            dynamicSpy.setup(page, "onboardingManageProfilesFlowRequested")
            clickUntil(menuDelegate, () => dynamicSpy.count > 0)
            compare(dynamicSpy.count, 1)

            // Manage profile dialog
            const manageProfilesDialog = findChild(controlUnderTest, "manageProfilesDialog")
            verify(!!manageProfilesDialog)
            tryVerify( () => manageProfilesDialog.opened)

            const manageProfilesListView = findChild(manageProfilesDialog, "manageProfilesListView")
            verify(!!manageProfilesListView)

            const profileDelegate = findChild(manageProfilesListView, "manageProfilesDelegate-uid_3")
            verify(!!profileDelegate)

            const deleteButton = findChild(profileDelegate, "deleteProfileButton-uid_3")
            verify(!!deleteButton)
            dynamicSpy.setup(profileDelegate, "deleteProfileRequested")
            clickUntil(deleteButton, () => dynamicSpy.count > 0)
            compare(dynamicSpy.count, 1)

            // Confirmation dialog
            const deleteMultiaccountConfirmationDialog = findChild(controlUnderTest, "deleteMultiaccountConfirmationDialog")
            verify(!!deleteMultiaccountConfirmationDialog)
            tryVerify( () => deleteMultiaccountConfirmationDialog.opened)

            const confirmDeleteButton = findChild(deleteMultiaccountConfirmationDialog, "confirmDeleteMultiaccountBtn")
            verify(!!confirmDeleteButton)
            dynamicSpy.setup(onboardingFlow, "deleteMultiaccountRequested")
            clickUntil(confirmDeleteButton, () => dynamicSpy.count > 0)
            compare(dynamicSpy.count, 1)
        }

        function test_loginScreen_deleteLastProfile_showsWelcome_data() {
            return [{ tag: "delete last profile" }]
        }

        function test_loginScreen_deleteLastProfile_showsWelcome(data) {
            verify(!!controlUnderTest)
            setupLoginWithProfiles([profileEntry("uid_only", "Alice", 1)])
            confirmDeleteProfile("uid_only")

            tryVerify(() => {
                const dlg = findChild(controlUnderTest, "manageProfilesDialog")
                return !dlg || !dlg.opened
            })

            const welcome = getCurrentPage(controlUnderTest.stack, WelcomePage)
            verify(!!welcome)

            const createBtn = findChild(welcome, "btnCreateProfile")
            const loginBtn = findChild(welcome, "btnLogin")
            verify(!!createBtn)
            verify(!!loginBtn)
            tryCompare(createBtn, "visible", true)
            tryCompare(loginBtn, "visible", true)
        }

        function test_loginScreen_deleteOneOfManyProfiles_staysOnLogin_data() {
            return [{ tag: "delete one of many" }]
        }

        function test_loginScreen_deleteOneOfManyProfiles_staysOnLogin(data) {
            verify(!!controlUnderTest)
            const model = setupLoginWithProfiles([
                profileEntry("uid_1", "Alice", 1),
                profileEntry("uid_2", "Bob", 2)
            ])

            confirmDeleteProfile("uid_1")

            const manageProfilesDialog = findChild(controlUnderTest, "manageProfilesDialog")
            verify(!!manageProfilesDialog)
            tryCompare(model, "count", 1)
            tryVerify(() => manageProfilesDialog.opened)
            getCurrentPage(controlUnderTest.stack, LoginScreen)

            const manageProfilesListView = findChild(manageProfilesDialog, "manageProfilesListView")
            verify(!!manageProfilesListView)
            tryVerify(() => !findChild(manageProfilesListView, "manageProfilesDelegate-uid_1"))
            verify(!!findChild(manageProfilesListView, "manageProfilesDelegate-uid_2"))
        }

        // The single boot-login record belongs to one profile: deleting another
        // profile must not stop that one from resuming after a phone restart
        function test_loginScreen_deleteProfileDeletesOnlyItsOwnBootLoginRecord_data() {
            return [
                { tag: "record of the deleted profile", recordKeyUid: "uid_1", kept: false },
                { tag: "record of another profile", recordKeyUid: "uid_2", kept: true }
            ]
        }

        function test_loginScreen_deleteProfileDeletesOnlyItsOwnBootLoginRecord(data) {
            verify(!!controlUnderTest)
            const model = setupLoginWithProfiles([
                profileEntry("uid_1", "Alice", 1),
                profileEntry("uid_2", "Bob", 2)
            ])
            const record = JSON.stringify({ version: 1, keyUid: data.recordKeyUid })
            controlUnderTest.secureStorage.bootLoginRecord = record

            confirmDeleteProfile("uid_1")
            tryCompare(model, "count", 1)

            compare(controlUnderTest.secureStorage.bootLoginRecord, data.kept ? record : "")
            compare(controlUnderTest.secureStorage.recordDeleteCalls, 0)
        }

        function test_loginScreen_deleteProfileFailedBootLoginRecordDeleteWarns() {
            verify(!!controlUnderTest)
            const model = setupLoginWithProfiles([
                profileEntry("uid_1", "Alice", 1),
                profileEntry("uid_2", "Bob", 2)
            ])
            controlUnderTest.secureStorage.bootLoginRecord = JSON.stringify({ version: 1, keyUid: "uid_1" })
            controlUnderTest.secureStorage.recordDeleteForStatus = SecureStorage.StatusUnavailable
            ignoreWarning(new RegExp("boot-login record: delete failed"))

            confirmDeleteProfile("uid_1")
            tryCompare(model, "count", 1)
        }

        // A profile that stays on the device keeps its "Stay logged in" credential and
        // boot-login record
        function test_loginScreen_failedProfileDeleteKeepsCredentialAndRecord() {
            verify(!!controlUnderTest)
            const model = setupLoginWithProfiles([
                profileEntry("uid_1", "Alice", 1),
                profileEntry("uid_2", "Bob", 2)
            ])
            const record = JSON.stringify({ version: 1, keyUid: "uid_1" })
            controlUnderTest.secureStorage.bootLoginRecord = record
            controlUnderTest.secureStorage.creds["uid_1"] = "dek:" + "a".repeat(64)
            controlUnderTest.onboardingStore.deleteMultiaccountError = "delete failed"

            confirmDeleteProfile("uid_1")

            const confirmDialog = findChild(controlUnderTest, "deleteMultiaccountConfirmationDialog")
            tryVerify(() => !confirmDialog || !confirmDialog.opened)
            compare(model.count, 2)
            compare(controlUnderTest.secureStorage.bootLoginRecord, record)
            compare(controlUnderTest.secureStorage.creds["uid_1"], "dek:" + "a".repeat(64))
        }

        function test_loginScreen_deleteProfile_cancelKeepsLogin_data() {
            return [{ tag: "cancel delete profile" }]
        }

        function test_loginScreen_deleteProfile_cancelKeepsLogin(data) {
            verify(!!controlUnderTest)
            const model = setupLoginWithProfiles([profileEntry("uid_only", "Alice", 1)])

            const onboardingFlow = findChild(controlUnderTest, "onboardingFlow")
            verify(!!onboardingFlow)

            const manageProfilesDialog = openManageProfilesDialog()
            const confirmDialog = openDeleteConfirmation(manageProfilesDialog, "uid_only")

            dynamicSpy.setup(onboardingFlow, "deleteMultiaccountRequested")
            const cancelButton = findChild(confirmDialog, "confirmationDialogCancelButton")
            verify(!!cancelButton)
            mouseClick(cancelButton)

            tryCompare(dynamicSpy, "count", 0)
            tryCompare(model, "count", 1)
            tryVerify(() => {
                const dlg = findChild(controlUnderTest, "deleteMultiaccountConfirmationDialog")
                return !dlg || !dlg.opened
            })
            tryVerify(() => manageProfilesDialog.opened)
            getCurrentPage(controlUnderTest.stack, LoginScreen)
        }

        function test_welcomePage_languageSelectorEmitsChangeLanguageRequested() {
            const page = getCurrentPage(controlUnderTest.stack, WelcomePage)
            waitForRendering(page)

            const selector = findChild(page, "welcomeLanguageSelector")
            verify(!!selector)
            compare(selector.text, "EN")

            const dd = findChild(selector, "statusLanguageSelectorDropdown")
            verify(!!dd)
            clickUntil(selector, () => dd.opened) // first click occasionally lost (desktop input flake)
            waitForRendering(selector)

            const listView = findChild(dd.contentItem, "statusLanguageSelectorListView")
            verify(!!listView)
            waitForRendering(listView)
            const delegateDe = findChild(listView, "itemDelegate_de")
            verify(!!delegateDe)

            dynamicSpy.setup(controlUnderTest, "changeLanguageRequested")
            mouseClick(delegateDe)
            tryCompare(dynamicSpy, "count", 1)
            compare(dynamicSpy.signalArguments[0][0], "de")
        }

        function test_createProfile_invalidSeedPhraseDisablesContinue() {
            const stack = controlUnderTest.stack
            let page = getCurrentPage(stack, WelcomePage)
            waitForRendering(page)

            mouseClick(findChild(controlUnderTest, "btnCreateProfile"))
            page = getCurrentPage(stack, CreateProfilePage)
            mouseClick(findChild(controlUnderTest, "btnCreateWithSeedPhrase"))
            page = getCurrentPage(stack, SeedphrasePage)

            const btnContinue = findChild(page, "btnContinue")
            verify(!!btnContinue)
            compare(btnContinue.enabled, false)

            const firstInput = findChild(page, "enterSeedPhraseInputField1")
            verify(!!firstInput)
            tryCompare(firstInput, "activeFocus", true)
            ClipboardUtils.setText("pelican chief sudden oval media rare swamp elephant lawsuit wheal knife initial")
            keySequence(StandardKey.Paste)

            tryCompare(btnContinue, "enabled", false)
        }
    }
}
