import QtCore
import QtQuick

import QtQuick.Controls

import StatusQ
import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Popups.Dialog

import AppLayouts.Onboarding.stores
import AppLayouts.Onboarding.enums

import StatusQ.Core.Utils as SQUtils

import utils

Page {
    id: root

    required property OnboardingStore onboardingStore
    required property Keychain keychain

    // Prompt-free secure storage backing the "Stay logged in" opt-in. Optional:
    // instantiation sites without it (tests, storybook) simply don't offer the opt-in.
    property SecureStorage secureStorage: null
    // Android boot login is on: the "Stay logged in" section says the password also
    // signs in after a phone restart
    property bool resumesAfterRestart: false

    // Enables the silent auto-login attempt at startup. Kill-switched off in test
    // environments: the OS secure store is not per-data-dir, so a leftover developer
    // credential must never hijack an e2e run.
    property bool autoLoginEnabled: false

    // Shown while a silent profile is created
    property Component loadingScreen: null

    // The previous UI's login was interrupted (the Android service died under it): no silent
    // zero-onboarded creation or reopen on this start, so such a login can't loop
    property bool loginInterrupted: false

    // A login the UI didn't start is running: no auto-login attempt, and its failure
    // falls back to the login screen without an error and without a silent "Stay
    // logged in" retry (that login most likely used the same credential).
    property bool adoptingLogin: false

    // (error) => bool: whether a login error means the login was interrupted, not refused;
    // the login screen then shows a hint instead of the error
    property var isInterruptedLoginError: error => false

    // One-shot marker: a failed auto-login must fall back to the normal login screen,
    // never retry (the wrapper also uses it to drop the stale credential on error).
    readonly property alias autoLoginAttempted: d.autoLoginAttempted

    // Consumed by the wrapper on the FIRST login error after an auto-login attempt:
    // returns the key UID whose stored credential is stale, then clears itself — so a
    // later manual-login error (possibly for a DIFFERENT profile) can never delete that
    // profile's valid credential.
    function consumeAutoLoginFailure() : string {
        const keyUid = d.autoLoginPendingKeyUid
        d.autoLoginPendingKeyUid = ""
        if (keyUid !== "" && keyUid === root.onboardingStore.zeroOnboardedKeyUid)
            d.zeroOnboardedProfileUnavailable = true
        return keyUid
    }

    onAutoLoginEnabledChanged: d.tryAutoLogin()
    onSecureStorageChanged: d.tryAutoLogin()
    required property bool privacyModeFeatureEnabled

    // list of language/locale codes, e.g. ["cs_CZ","ko","fr"]
    required property var availableLanguages
    // language currently selected for translations, e.g. "cs"
    required property string currentLanguage

    property bool isKeycardEnabled: true
    property string lastSelectedProfileKeyUid

    property bool networkChecksEnabled: true

    property alias keycardPinInfoPageDelay: onboardingFlow.keycardPinInfoPageDelay

    readonly property alias stack: onboardingFlow // TODO remove external stack access
    readonly property string currentPageName: {
        if (!stack.topLevelItem)
            return ""

        const item = stack.topLevelItem instanceof Loader ? stack.topLevelItem.item
                                                          : stack.topLevelItem
        return Utils.objectTypeName(item)
    }

    signal changeLanguageRequested(string newLanguageCode)

    signal skippedBiometricFlow()

    // flow: Onboarding.OnboardingFlow
    signal finished(int flow, var data)

    // -> "keyUid:string": User ID to login; "method:int": password or keycard (cf Onboarding.LoginMethod.*) enum;
    //    "data:var": contains "password" or "pin"
    signal loginRequested(string keyUid, int method, var data)
    signal profileSelected(string keyUid)
    signal newProfileFlowStarted()

    function restartFlow() : void {
        unload()
        onboardingFlow.restart()
    }

    function unload() : void {
        onboardingFlow.clear()
        d.resetState()
    }

    // clear the stack and load the LoginScreen
    // the purpose is to return from main/splash screen in case of a late stage error
    // and use the below error handler (onAccountLoginError)
    function unwindToLoginScreen() : void {
        restartFlow()
    }

    QtObject {
        id: d

        // constants
        readonly property int numWordsToVerify: 4

        // state collected
        property string password
        property string keycardPin
        property bool enableBiometrics
        property bool stayLoggedIn
        property string seedphrase
        property string keyUid // Used in LoginWithLostKeycardSeedphrase
        property url backupImportFileUrl

        property var keycardPayload: null

        // silent auto-login (one-shot per app run — deliberately NOT reset in resetState)
        property bool autoLoginAttempted
        property string autoLoginPendingKeyUid // set with the attempt, consumed on its failure
        property bool autoLoginErrorPending: false
        // The zero-onboarded profile exists but could not be opened in this run
        property bool zeroOnboardedProfileUnavailable: false

        // login screen state
        property string selectedProfileKeyId

        property bool thirdpartyServicesEnabled: true

        function resetState() : void {
            d.password = ""
            d.keycardPin = ""
            d.enableBiometrics = false
            d.stayLoggedIn = false
            d.seedphrase = ""
            d.keyUid = ""
            d.backupImportFileUrl = ""
            d.selectedProfileKeyId = ""
            d.thirdpartyServicesEnabled = true
            d.keycardPayload = null
        }

        readonly property var settings: Settings { /* https://bugreports.qt.io/browse/QTBUG-135039 */
            property bool keycardPromoShown // whether we've seen the keycard promo banner on KeycardIntroPage

            function reset() : void {
                keycardPromoShown = false
            }
        }

        function finishFlow(flow: int) : void {
            const keyUid = onboardingFlow.loginScreen ? onboardingFlow.loginScreen.selectedProfileKeyId : ""
            const data = {
                selectedProfileKeyUid: keyUid, // used to determine whether import seed phrase was done for the login or onboarding purpose
                password: d.password,
                keycardPin: d.keycardPin,
                seedphrase: d.seedphrase,
                keyUid: d.keyUid,
                backupImportFileUrl: d.backupImportFileUrl,
                enableBiometrics: d.enableBiometrics,
                stayLoggedIn: d.stayLoggedIn,
                thirdpartyServicesEnabled: d.thirdpartyServicesEnabled,
                keycardPayload: d.keycardPayload
            }

            root.finished(flow, data)
        }

        // Startup auto-login: the trigger is the PRESENCE of a silently readable
        // credential for the last-used profile (the per-account preference isn't
        // readable pre-login; logout already deleted the credential when auto-login
        // shouldn't fire). Rides the exact same rails as a biometric DEK login — the
        // wrapper's onLoginRequested pushes the splash screen, so the login screen
        // never flashes.
        // The bail reasons are logged (key UIDs are public identifiers, the credential
        // itself is never logged) — auto-login failures are otherwise invisible: the
        // app just shows the ordinary login screen.
        function tryAutoLogin() : void {
            if (d.autoLoginAttempted)
                return
            // Also no zero-onboarded profile is created or opened over it
            if (root.adoptingLogin) {
                console.info("auto-login: a login is already running, waiting for it")
                return
            }
            const zeroOnboardedKeyUid = root.onboardingStore.zeroOnboardedKeyUid
            if (root.loginInterrupted) {
                // A restart opens it again
                if (zeroOnboardedKeyUid !== "")
                    d.zeroOnboardedProfileUnavailable = true
                return
            }
            if (zeroOnboardedKeyUid === "" && root.onboardingStore.zeroOnboardingAllowed) {
                d.tryZeroOnboarding()
                return
            }
            // No log for the disabled case: the attempt always runs once before
            // main.qml enables auto-login; main.qml logs the real "disabled" reasons.
            // After a sign-out the silent profile stays closed until the next start.
            if (!root.autoLoginEnabled)
                return
            if (!root.secureStorage || !root.secureStorage.available) {
                console.info("auto-login: secure storage unavailable")
                if (root.secureStorage && zeroOnboardedKeyUid !== "")
                    d.zeroOnboardedProfileUnavailable = true
                return
            }
            if (zeroOnboardedKeyUid !== "") {
                d.openZeroOnboardedProfile(zeroOnboardedKeyUid)
                return
            }

            const keyUid = root.lastSelectedProfileKeyUid
            if (keyUid === "") {
                console.info("auto-login: no last selected profile recorded")
                return
            }

            const profile = SQUtils.ModelUtils.getByKey(root.onboardingStore.loginAccountsModel,
                                                        "keyUid", keyUid)
            if (!profile || profile.keycardCreatedAccount) {
                // unknown profile, or keycard (out of scope for auto-login)
                console.info("auto-login: profile", keyUid,
                             !profile ? "not in the accounts model" : "is a keycard profile")
                return
            }

            const result = root.secureStorage.getCredential(keyUid)
            if (result.status !== SecureStorage.StatusSuccess) {
                // nothing stored (or a storage hiccup) -> normal login screen
                console.info("auto-login: no stored credential for", keyUid, "(status:", result.status + ")")
                return
            }

            if (!result.credential.startsWith(Constants.keychain.dekPrefix)) {
                // The silent store must only ever hold a tagged DEK — drop anything else
                console.warn("auto-login: dropping a non-DEK credential for", keyUid)
                root.secureStorage.deleteCredential(keyUid)
                return
            }

            console.info("auto-login: attempting silent login for", keyUid)
            d.requestDekLogin(keyUid, result.credential)
        }

        function requestDekLogin(keyUid: string, credential: string) : void {
            d.autoLoginAttempted = true
            d.autoLoginPendingKeyUid = keyUid
            d.autoLoginErrorPending = true
            root.loginRequested(keyUid, Onboarding.LoginMethod.Password,
                                { dek: credential.slice(Constants.keychain.dekPrefix.length),
                                  autoLogin: true })
        }

        // Needs storage for the credential that reopens the profile. Once per run.
        function tryZeroOnboarding() : void {
            if (!root.secureStorage)
                return
            if (!root.secureStorage.available) {
                console.info("zero-onboarding: secure storage unavailable")
                return
            }
            d.autoLoginAttempted = true
            // available alone doesn't prove writes on Linux (a locked keyring refuses them)
            const probeAccount = "zero-onboarding-probe"
            const probeStatus = root.secureStorage.setCredential(probeAccount, "probe")
            if (probeStatus !== SecureStorage.StatusSuccess) {
                console.info("zero-onboarding: secure storage refuses writes (status:", probeStatus + ")")
                return
            }
            root.secureStorage.deleteCredential(probeAccount)
            // A login failure falls back to Welcome without an error dialog, also one
            // reported while the creation is requested
            d.autoLoginErrorPending = true
            const error = root.onboardingStore.startZeroOnboarding()
            if (error !== "") {
                d.autoLoginErrorPending = false
                console.warn("zero-onboarding: creating the profile failed:", error)
                return
            }
            if (root.loadingScreen)
                onboardingFlow.push(root.loadingScreen, {}, StackView.Immediate)
        }

        // Kept whatever the store says: "not found" may only mean this build can't see the credential
        function openZeroOnboardedProfile(keyUid: string) : void {
            d.autoLoginAttempted = true
            const result = root.secureStorage.getCredential(keyUid)
            if (result.status !== SecureStorage.StatusSuccess
                    || !result.credential.startsWith(Constants.keychain.dekPrefix)) {
                console.warn("zero-onboarding: no usable credential for", keyUid, "(status:", result.status
                             + "), keeping the profile for the next start")
                d.zeroOnboardedProfileUnavailable = true
                return
            }
            console.info("zero-onboarding: opening the profile", keyUid)
            d.requestDekLogin(keyUid, result.credential)
        }

        function removeProfile(keyUid: string) : void {
            // A profile still on the device keeps its credential and boot-login record
            if (root.onboardingStore.deleteMultiaccountRequested(keyUid) !== "")
                return
            if (!root.secureStorage)
                return
            root.secureStorage.deleteCredential(keyUid)
            const recordStatus = root.secureStorage.deleteBootLoginRecordFor(keyUid)
            if (recordStatus !== SecureStorage.StatusSuccess && recordStatus !== SecureStorage.StatusNotFound
                    && recordStatus !== SecureStorage.StatusNotSupported)
                console.warn("boot-login record: delete failed, status", recordStatus)
        }

        Component.onCompleted: d.tryAutoLogin()
    }

    background: Rectangle {
        color: Theme.palette.background
    }

    OnboardingFlow {
        id: onboardingFlow
        objectName: "onboardingFlow"

        existingProfileUnavailable: d.zeroOnboardedProfileUnavailable

        anchors.fill: parent

        loginAccountsModel: root.onboardingStore.loginAccountsModel
        availableLanguages: root.availableLanguages
        currentLanguage: root.currentLanguage

        keycardState: root.onboardingStore.keycardState
        keycardUID: root.onboardingStore.keycardUID
        keycardKeyUID: root.onboardingStore.keycardKeyUID
        keycardInitialized: root.onboardingStore.keycardInitialized
        syncState: root.onboardingStore.syncState

        displayKeycardPromoBanner: !d.settings.keycardPromoShown

        biometricsAvailable: root.keychain.available
        stayLoggedInAvailable: root.secureStorage ? root.secureStorage.available : false
        resumesAfterRestart: root.resumesAfterRestart
        stayLoggedIn: root.onboardingStore.stayLoggedIn
        isKeycardEnabled: root.isKeycardEnabled
        lastSelectedProfileKeyUid: root.lastSelectedProfileKeyUid
        networkChecksEnabled: root.networkChecksEnabled

        isBiometricsLogin: (account) => root.keychain.hasCredential(account) === Keychain.StatusSuccess
        passwordStrengthScoreFunction: root.onboardingStore.getPasswordStrengthScore
        isProfileMigratedToDEKEncryption: root.onboardingStore.isProfileMigratedToDEKEncryption
        isSeedPhraseValid: root.onboardingStore.validMnemonic
        isSeedPhraseDuplicate: root.onboardingStore.isMnemonicDuplicate
        validateConnectionString: root.onboardingStore.validateLocalPairingConnectionString
        // tryToSetPukFunction: root.onboardingStore.setPuk
        remainingPinAttempts: root.onboardingStore.keycardRemainingPinAttempts
        remainingPukAttempts: root.onboardingStore.keycardRemainingPukAttempts
        keycardStatusAvailable: root.onboardingStore.keycardStatusAvailable
        keycardAvailableSlots: root.onboardingStore.keycardAvailableSlots
        keycardPairingSupported: root.onboardingStore.keycardPairingSupported
        keycardCertificateTrusted: root.onboardingStore.keycardCertificateTrusted
        keycardCardMetadataName: root.onboardingStore.keycardCardMetadataName
        keycardCardMetadataWalletAccountsJson: root.onboardingStore.keycardCardMetadataWalletAccountsJson

        onChangeLanguageRequested: (newLanguageCode) => root.changeLanguageRequested(newLanguageCode)

        onLoginRequested: (keyUid, method, data) => root.loginRequested(keyUid, method, data)
        onProfileSelected: (keyUid) => root.profileSelected(keyUid)
        onNewProfileFlowStarted: root.newProfileFlowStarted()

        onSyncProceedWithConnectionString: (connectionString) =>
            root.onboardingStore.inputConnectionStringForBootstrapping(connectionString)
        onSeedphraseSubmitted: (seedphrase) => d.seedphrase = seedphrase
        onKeyUidSubmitted: (keyUid) => d.keyUid = keyUid
        onSetPasswordRequested: (password) => d.password = password
        onEnableBiometricsRequested: (enabled) => d.enableBiometrics = enabled
        onStayLoggedInRequested: (enabled) => d.stayLoggedIn = enabled
        onLinkActivated: (link) => Qt.openUrlExternally(link)
        onImportLocalBackupRequested: (importFilePath) => d.backupImportFileUrl = importFilePath
        onOnboardingKeycardFlowCompletedWithData: (flow, dataJson) => {
                                                      try {
                                                          const payload = JSON.parse(dataJson)
                                                          d.keycardPayload = payload
                                                          if (flow === Constants.keycard.flow.startUsingProfileWithoutKeycard) {
                                                              d.keyUid = payload.keyUid ?? ""
                                                              d.seedphrase = payload.seedPhrase ?? ""
                                                              d.password = payload.password ?? ""
                                                          }
                                                      } catch (e) {
                                                          console.warn("OnboardingLayout: failed to parse keycard popup payload:", e.message)
                                                          d.keycardPayload = null
                                                      }
                                                  }
        onFinished: (flow) => d.finishFlow(flow)

        onBiometricsRequested: (profileId) => {
            const isKeycardProfile = SQUtils.ModelUtils.getByKey(
                                       onboardingStore.loginAccountsModel, "keyUid",
                                       profileId, "keycardCreatedAccount")

            const reason = isKeycardProfile ? qsTr("fetch pin") : qsTr("fetch password")

            root.keychain.requestGetCredential(reason, profileId)
        }

        onDismissBiometricsRequested: {
            if (root.keychain && root.keychain.loading)
                root.keychain.cancelActiveRequest()
        }

        privacyModeFeatureEnabled: root.privacyModeFeatureEnabled
        thirdpartyServicesEnabled: d.thirdpartyServicesEnabled
        onToggleThirdpartyServicesEnabledRequested: {
            d.thirdpartyServicesEnabled = !d.thirdpartyServicesEnabled
        }

        onSkippedBiometricFlow: root.skippedBiometricFlow()
        onDeleteMultiaccountRequested: keyUid => d.removeProfile(keyUid)
    }

    // needs to be on top of the stack
    // we're here only to provide the Back button feature
    StatusMouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton
        cursorShape: undefined // don't override the cursor coming from the stack
        enabled: backButton.visible
        onClicked: onboardingFlow.popTopLevelItem()
    }

    StatusBackButton {
        id: backButton

        width: 44
        height: 44
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Theme.padding

        opacity: onboardingFlow.depth > 1 && !onboardingFlow.topLevelStack.busy &&
                 onboardingFlow.backAvailable ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: 100 }
        }

        onClicked: onboardingFlow.popTopLevelItem()
    }

    Keys.onPressed: function(e) {
        if (e.key === Qt.Key_Back && backButton.visible) {
            e.accepted = true
            onboardingFlow.popTopLevelItem()
        }
    }

    Connections {
        target: onboardingFlow.topLevelItem
        ignoreUnknownSignals: true

        function onRequestOpenLink(link: string) : void {
            Qt.openUrlExternally(link)
        }
    }

    Component {
        id: accountsLoadErrorDialog

        StatusMessageDialog {
            objectName: "accountsLoadErrorDialog"
            title: qsTr("Error loading accounts")
            text: qsTr("Failed to load accounts. Please restart the app and try again.")
            icon: StatusMessageDialog.StandardIcon.Critical
            destroyOnClose: true
        }
    }

    Connections {
        target: root.onboardingStore

        function onAccountLoginError(error: string, wrongPassword: bool) : void {
            if (d.autoLoginErrorPending) {
                d.autoLoginErrorPending = false
                console.info("auto-login: silent attempt failed (", error, ") — falling back to the login screen")
                return
            }
            const loginScreen = onboardingFlow.loginScreen
            if (loginScreen) {
                if (root.isInterruptedLoginError(error))
                    loginScreen.showInterruptedHint()
                else
                    loginScreen.setAccountLoginError(error, wrongPassword)
                return
            }
            accountsLoadErrorDialog.createObject(root).open()
        }

        // The UI's own request lost to a login the UI didn't start: that login's
        // failure is not the UI's (no credential deletion, no error, no retry).
        function onLoginAdopted() : void {
            console.info("login request rejected: waiting for the login already running")
            d.autoLoginPendingKeyUid = ""
            d.autoLoginErrorPending = false
        }

        // The next login error is a busy rejection: the silent attempt's credential
        // was never tested, so it isn't stale. The zero-onboarded profile stays closed.
        function onLoginCredentialUnverified() : void {
            if (d.autoLoginPendingKeyUid !== ""
                    && d.autoLoginPendingKeyUid === root.onboardingStore.zeroOnboardedKeyUid)
                d.zeroOnboardedProfileUnavailable = true
            d.autoLoginPendingKeyUid = ""
        }

        // The zero-onboarded profile is the only one when it exists: the failed login
        // (in progress at startup, or waited for by its rejected reopen) was its.
        // Also a declined session: the silent attempt's login error never comes, and its
        // credential was never tested.
        function onAdoptedLoginFailed(error: string) : void {
            console.info("login the UI didn't start failed (", error, ") — login screen, no silent retry")
            d.autoLoginErrorPending = false
            d.autoLoginPendingKeyUid = ""
            if (root.onboardingStore.zeroOnboardedKeyUid !== "")
                d.zeroOnboardedProfileUnavailable = true
        }
    }

    Connections {
        target: root.keychain

        function onGetCredentialRequestCompleted(status, secret) {
            if (status === Keychain.StatusSuccess)
                onboardingFlow.setBiometricResponse(secret, "")
            else if (status === Keychain.StatusNotFound)
                onboardingFlow.setBiometricResponse("", qsTr("Credentials not found."))
            else if (status === Keychain.StatusFallbackSelected)
                onboardingFlow.setBiometricResponse("", "")
            else if (status !== Keychain.StatusCancelled)
                onboardingFlow.setBiometricResponse("", qsTr("Fetching credentials failed."))
        }
    }
}
