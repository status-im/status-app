pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

import shared.panels

import AppLayouts.Onboarding
import AppLayouts.Onboarding.enums
import AppLayouts.Onboarding.stores
import AppLayouts.Onboarding.pages

import StatusQ
import StatusQ.Core
import StatusQ.Core.Utils as SQUtils
import StatusQ.Platform

Item {
    id: root

    property var featureFlagsStore
    property var languageStore
    property var keychain
    property var secureStorage
    property bool autoLoginEnabled
    property string lastSelectedProfileKeyUid
    property bool biometricFlowPending
    // Set once at load: this session started for a relogin the user didn't request
    property bool unrequestedRelogin: false

    // The profile a silent login at start targets
    readonly property string autoLoginKeyUid: root.onboardingStore.zeroOnboardedKeyUid
                                              || root.lastSelectedProfileKeyUid

    // The Android service died during the previous UI's login: no silent login on this
    // start, so such a login can't loop. The credential and the record stay; the login
    // screen says why.
    property bool loginInterrupted

    // Injectable for tests; the default instance is backed by the onboarding module
    // context property, exactly as before.
    property var onboardingStore: defaultOnboardingStore

    // The profiles the login screen lists, and the unlisted one it opens without the list:
    // its silent login logs in only one of them
    readonly property var loginAccountsModel: root.onboardingStore.loginAccountsModel
    readonly property string zeroOnboardedKeyUid: root.onboardingStore.zeroOnboardedKeyUid

    signal appReady()
    signal requestMoveToAppMain()
    signal storeAppStateRequested()
    signal profileSelected(string keyUid)
    signal biometricFlowStarted()
    signal skippedBiometricFlow(bool available)
    signal stayLoggedInSaveUnconfirmed()
    signal contentLoaded()
    // The converted profile's databases need a fresh backend: end the session, the next
    // one starts at the login screen
    signal newSessionRequested()
    // An adopted login (the boot login): keep its boot-login record current (see
    // BootLoginRecordGuard.keepCurrent)
    signal bootLoginRecordKeepCurrentRequested(string bootLoginRecord)

    OnboardingStore {
        id: defaultOnboardingStore
    }

    QtObject {
        id: d

        property bool loginRequestSent: false
        property bool removingCredentials: false

        // Also run at creation: the start-up removal happens before main.qml exists
        function removeZeroOnboardedCredentials() : void {
            const keyUids = root.onboardingStore.zeroOnboardedCredentialsToRemove
            // Each confirmation changes the list, which calls back in here
            if (d.removingCredentials || !root.secureStorage || !keyUids || keyUids.length === 0)
                return
            d.removingCredentials = true
            for (const keyUid of keyUids) {
                const status = root.secureStorage.deleteCredential(keyUid)
                // The boot-login record follows the credential
                d.deleteBootLoginRecordFor(keyUid)
                if (status === SecureStorage.StatusSuccess || status === SecureStorage.StatusNotFound
                        || status === SecureStorage.StatusNotSupported)
                    root.onboardingStore.confirmZeroOnboardedCredentialRemoved(keyUid)
                else
                    console.warn("zero-onboarding: removing the credential of", keyUid, "failed (status:", status + ")")
            }
            d.removingCredentials = false
        }

        // The onboarding flow's login failed while finishOnboardingFlow ran: no loading
        // screen over the error (on a fresh device there is no login screen to return to).
        property bool finishingOnboarding: false
        property bool loginFailedWhileFinishing: false

        // The Android IPC transport's own errors: the request never reached status-go, or its
        // answer never came back
        readonly property var ipcTransportErrors: [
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
            "null response"
        ]

        // Also behind the onboarding requests' prefixes ("<request> failed: <error>")
        function isIpcTransportError(error) {
            return d.ipcTransportErrors.some(e => error === e || error.endsWith(": " + e))
        }

        // A login the UI didn't start is in progress: wait for its node.login. (Logged in
        // at startup never gets here: the resume path opens the session directly.)
        readonly property bool adoptingLogin:
            root.onboardingStore.startupLoginState === Onboarding.LoginState.InProgress

        // Pops back to the existing login screen: recreating it would discard its error state
        function returnToLoginScreen() {
            const loginScreen = onboardingLayout.stack.loginScreen
            if (loginScreen) {
                if (onboardingLayout.stack.currentItem !== loginScreen)
                    onboardingLayout.stack.pop(loginScreen, StackView.Immediate)
            } else {
                onboardingLayout.unwindToLoginScreen()
            }
        }

        // Waits for the login screen; none comes without listed profiles
        property bool interruptedHintPending: false

        function showInterruptedHint() {
            const loginScreen = onboardingLayout.stack.loginScreen
            d.interruptedHintPending = !loginScreen
                    && !root.onboardingStore.loginAccountsModel.ModelCount.empty
            if (loginScreen)
                loginScreen.showInterruptedHint()
        }

        function deleteBootLoginRecordFor(keyUid: string) : void {
            const status = root.secureStorage.deleteBootLoginRecordFor(keyUid)
            if (status !== SecureStorage.StatusSuccess && status !== SecureStorage.StatusNotFound
                    && status !== SecureStorage.StatusNotSupported)
                console.warn("boot-login record: delete failed, status", status)
        }

        // The boot-login record follows the "Stay logged in" credential
        function storeBootLoginRecord(record) {
            if (record !== "" && root.featureFlagsStore.resumeAfterRestartEnabled) {
                const status = root.secureStorage.setBootLoginRecord(record)
                if (status !== SecureStorage.StatusSuccess)
                    console.warn("boot-login record: write failed, status", status)
            } else {
                root.secureStorage.deleteBootLoginRecord()
            }
        }
    }

    onSecureStorageChanged: d.removeZeroOnboardedCredentials()

    Component {
        id: splashScreenV2
        DidYouKnowSplashScreen {
            objectName: "splashScreenV2"
            readonly property bool backAvailableHint: false
            property bool runningProgressAnimation: true
            messagesEnabled: true
            infiniteLoading: runningProgressAnimation
        }
    }

    onLoginInterruptedChanged: {
        if (loginInterrupted)
            d.showInterruptedHint()
    }

    // An initial value emits no change
    Component.onCompleted: {
        d.removeZeroOnboardedCredentials()
        if (loginInterrupted)
            d.showInterruptedHint()
    }

    Connections {
        target: onboardingLayout.stack
        enabled: d.interruptedHintPending

        function onLoginScreenChanged() {
            d.showInterruptedHint()
        }
    }

    Connections {
        target: root.onboardingStore

        function onZeroOnboardedCredentialsToRemoveChanged() {
            d.removeZeroOnboardedCredentials()
        }

        function onAppLoaded() {
            root.appReady()
            root.storeAppStateRequested()

            if (!root.biometricFlowPending) {
                root.requestMoveToAppMain()
            }
        }

        function onAppShellReady() {
            if (!root.biometricFlowPending) {
                Qt.callLater(() => root.requestMoveToAppMain())
            }
        }

        function onAccountLoginError(error, wrongPassword) {
            d.loginRequestSent = false
            if (d.finishingOnboarding)
                d.loginFailedWhileFinishing = true

            // A failed silent auto-login falls back to the normal login screen. The
            // stored credential is stale (e.g. the DEK was rotated elsewhere, or a
            // rekey is pending) — remove it so the next launch doesn't retry. The
            // preference survives: the next successful manual login re-stores a
            // fresh credential. Consume-once with the RECORDED key UID: a later
            // manual-login error (possibly on another profile) finds nothing to
            // delete.
            // The silent login of an unrequested relogin used the credential the session
            // just ran with: only a wrong password makes it stale.
            // An interrupted silent login (IPC transport error) keeps the credential and the
            // record, with no retry: a login that kills the service would loop.
            // The silent profile's credential is its only key, and a wrong key looks like a
            // corrupted database: keep both for the next start.
            const staleAutoLoginKeyUid = onboardingLayout.consumeAutoLoginFailure()
            const interrupted = staleAutoLoginKeyUid !== "" && d.isIpcTransportError(error)
            if (staleAutoLoginKeyUid !== "" && !interrupted && root.secureStorage
                    && staleAutoLoginKeyUid !== root.onboardingStore.zeroOnboardedKeyUid) {
                if (root.unrequestedRelogin && !wrongPassword) {
                    console.info("auto-login: the unrequested relogin's silent login failed, keeping the credential of",
                                 staleAutoLoginKeyUid)
                } else {
                    root.secureStorage.deleteCredential(staleAutoLoginKeyUid)
                    d.deleteBootLoginRecordFor(staleAutoLoginKeyUid)
                }
            }

            d.returnToLoginScreen()

            if (interrupted)
                d.showInterruptedHint()
        }

        // Not the UI's login: no stored credential to drop, no error.
        function onAdoptedLoginFailed(error) {
            d.loginRequestSent = false
            if (d.finishingOnboarding)
                d.loginFailedWhileFinishing = true
            d.returnToLoginScreen()
        }

        function onLoginAdopted() {
            const item = onboardingLayout.stack.currentItem
            if (!item || item.objectName !== "splashScreenV2")
                onboardingLayout.stack.push(splashScreenV2, { runningProgressAnimation: true }, StackView.Immediate)
        }

        function onSaveBiometricsRequested(account, credential) {
            root.biometricFlowStarted()
            root.keychain.saveCredential(account, credential)
        }

        function onDeleteBiometricsRequested(account) {
            root.keychain.deleteCredential(account)
        }

        function onStayLoggedInSaveRequested(account, credential, enablePreference, bootLoginRecord) {
            // The credential is guaranteed dek-tagged (enforced Nim-side; empty when the
            // preference is OFF, where the task skips the DEK export). The preference
            // survives logout by design: with it ON, an explicit login silently
            // re-stores the credential; with it OFF, any stale credential is reconciled
            // away (the final safety net for a mutation that committed after its
            // caller timed out).
            // An explicit login happened: lift any auto-login suppression recorded by a
            // sign-out whose credential deletion could not be verified.
            root.onboardingStore.setAutoLoginSuppressed(account, false)
            if (credential === "") {
                // Reconciliation-only request (preference OFF, or a keycard profile
                // where the feature is out of scope): never store, only remove any
                // leftover credential.
                if (root.secureStorage.hasCredential(account) === SecureStorage.StatusSuccess)
                    root.secureStorage.deleteCredential(account)
                root.secureStorage.deleteBootLoginRecord()
                return
            }
            // A non-empty credential is only sent when the preference is ON or the
            // onboarding opt-in was taken (enforced Nim-side).
            const status = root.secureStorage.setCredential(account, credential)
            if (status !== SecureStorage.StatusSuccess)
                console.warn("stay logged in: saving the credential for", account, "failed (status:", status + ")")
            d.storeBootLoginRecord(status === SecureStorage.StatusSuccess ? bootLoginRecord : "")
            if (!enablePreference)
                return
            if (status === SecureStorage.StatusSuccess) {
                root.onboardingStore.setStayLoggedIn(true)
            } else if (status === SecureStorage.StatusIndeterminate) {
                // The write may have committed: converge to OFF, else match the worst case (ON)
                const cleanupStatus = root.secureStorage.deleteCredential(account)
                if (cleanupStatus !== SecureStorage.StatusSuccess
                        && cleanupStatus !== SecureStorage.StatusNotFound) {
                    root.onboardingStore.setStayLoggedIn(true)
                    root.stayLoggedInSaveUnconfirmed()
                }
            }
        }

        function onStayLoggedInDeleteRequested(account) {
            // Lifecycle cleanup (e.g. keycard conversion — the profile stops being
            // password-based): remove the silent credential, and only when the
            // deletion verifiably succeeded turn the preference off (delete-first
            // ordering; startup trusts credential presence).
            const status = root.secureStorage.deleteCredential(account)
            root.secureStorage.deleteBootLoginRecord()
            if (status === SecureStorage.StatusSuccess
                    || status === SecureStorage.StatusNotFound
                    || status === SecureStorage.StatusNotSupported)
                root.onboardingStore.setStayLoggedIn(false)
        }

        // A login that stored no credential: the previous login's record must not
        // resume a different profile after a phone restart
        function onBootLoginRecordDeleteRequested() {
            root.secureStorage.deleteBootLoginRecord()
        }

        function onBootLoginRecordKeepCurrentRequested(bootLoginRecord) {
            root.bootLoginRecordKeepCurrentRequested(bootLoginRecord)
        }

        function onKeycardStateChanged() {
            if (d.loginRequestSent && root.onboardingStore.keycardState === Onboarding.KeycardState.NotEmpty) {
                // Show the splash screen if it's not already on top (on mobile it's pushed as soon as the login is requested)
                const currentItem = onboardingLayout.stack.currentItem
                if (!currentItem || currentItem.objectName !== "splashScreenV2")
                    onboardingLayout.stack.push(splashScreenV2, { runningProgressAnimation: true }, StackView.Immediate)
            } else if (root.onboardingStore.keycardState === Onboarding.KeycardState.Cancelled) {
                onboardingLayout.unwindToLoginScreen()
            }
        }
    }

    OnboardingLayout {
        id: onboardingLayout
        objectName: "startupOnboardingLayout"
        anchors.fill: parent

        isKeycardEnabled: root.featureFlagsStore.keycardEnabled
        lastSelectedProfileKeyUid: root.lastSelectedProfileKeyUid
        networkChecksEnabled: true
        isInterruptedLoginError: d.isIpcTransportError

        onboardingStore: root.onboardingStore

        currentLanguage: root.languageStore.currentLanguage
        availableLanguages: root.languageStore.availableLanguages
        onChangeLanguageRequested: (newLanguageCode) => root.languageStore.changeLanguage(newLanguageCode, true)

        keychain: root.keychain
        secureStorage: root.secureStorage
        loadingScreen: splashScreenV2
        autoLoginEnabled: root.autoLoginEnabled && !root.loginInterrupted
        loginInterrupted: root.loginInterrupted
        adoptingLogin: d.adoptingLogin

        privacyModeFeatureEnabled: root.featureFlagsStore.privacyModeFeatureEnabled
        resumesAfterRestart: SQUtils.Utils.isAndroid
                             && !!root.featureFlagsStore?.resumeAfterRestartEnabled

        onFinished: function(flow, data) {
            d.finishingOnboarding = true
            d.loginFailedWhileFinishing = false
            const error = root.onboardingStore.finishOnboardingFlow(flow, data)
            d.finishingOnboarding = false

            if (error !== "") {
                console.error("!!! ONBOARDING FINISHED WITH ERROR:", error)
                // Nothing was created; without a login screen (fresh device) the flow's page stays
                if (d.isIpcTransportError(error) && !!onboardingLayout.stack.loginScreen) {
                    d.returnToLoginScreen()
                    d.showInterruptedHint()
                }
                return
            }
            if (d.loginFailedWhileFinishing)
                return

            // Its login request was rejected and the running login adopted: the loading
            // screen is already up (onLoginAdopted). Or it failed meanwhile: the login
            // screen shows the error.
            const currentItem = onboardingLayout.stack.currentItem
            if (!!currentItem && currentItem.objectName === "splashScreenV2")
                return
            if (!!currentItem && currentItem === onboardingLayout.stack.loginScreen)
                return

            if (flow === Onboarding.OnboardingFlow.LoginWithLostKeycardSeedphrase) {
                convertingKeycardAccountPage.adopt(onboardingLayout.stack.push(convertingKeycardAccountPage.component(), convertingKeycardAccountPage.properties))
            } else {
                onboardingLayout.stack.push(splashScreenV2, {runningProgressAnimation: true})
            }
        }

        onProfileSelected: function (keyUid) {
            // Before the filter: the initial selection must bind too
            root.onboardingStore.selectLoginAccount(keyUid)
            if (root.lastSelectedProfileKeyUid === keyUid) {
                return
            }
            root.profileSelected(keyUid)
        }

        onNewProfileFlowStarted: root.onboardingStore.selectLoginAccount("")


        onLoginRequested: function (keyUid, method, data) {
            if (!root.onboardingStore.canLogIn(keyUid)) {
                console.error("cannot resolve selected profile")
                return
            }

            // Keycard login on desktop blocks until a card is inserted. The splash screen is pushed from onKeycardStateChanged
            // once the card is read. On mobile the OS NFC prompts for the card, so the splash is pushed right away.
            if (method !== Onboarding.LoginMethod.Keycard || SQUtils.Utils.isMobile)
                onboardingLayout.stack.push(splashScreenV2, { runningProgressAnimation: true }, StackView.Immediate)

            d.loginRequestSent = true
            root.onboardingStore.loginRequested(keyUid, method, data)
        }

        onSkippedBiometricFlow: () => {
            root.skippedBiometricFlow(root.keychain.available)
        }

        Component.onCompleted: {
            if (d.adoptingLogin)
                onboardingLayout.stack.push(splashScreenV2, { runningProgressAnimation: true }, StackView.Immediate)
            root.contentLoaded()
        }

        SQUtils.DeferredComponent {
            id: convertingKeycardAccountPage

            module: "AppLayouts.Onboarding.pages"
            typeName: "ConvertKeycardAccountPage"
            properties: ({
                convertKeycardAccountState: Qt.binding(() => root.onboardingStore.convertKeycardAccountState),
                restartRequired: Qt.binding(() => root.onboardingStore.convertKeycardAccountRestartRequired)
            })

            onCreated: page => {
                page.newSessionRequested.connect(root.newSessionRequested)
                page.backToLoginRequested.connect(() => {
                    d.loginRequestSent = false
                    onboardingLayout.unwindToLoginScreen()
                })
            }
        }
    }
}
