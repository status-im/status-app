pragma ComponentBehavior: Bound

import QtQuick

import utils
import shared.stores

import mainui.sectionLoaders
import AppLayouts.stores as AppStores
import AppLayouts.Profile.stores as ProfileStores

import StatusQ
import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Backpressure


// The UI of one session: the login / onboarding flow, then the app. The window (main.qml)
// unloads it when the session ends and loads a new one for the next session.
Item {
    id: root

    required property AppStores.FeatureFlagsStore featureFlagsStore
    required property ProfileStores.LanguageStore languageStore
    required property UtilsStore utilsStore
    required property SecureStorage secureStorage
    required property bool systemTrayIconAvailable
    required property bool portraitLayout
    // The profile the login screen logs in silently ("Stay logged in")
    required property string selectedProfileKeyUid
    // Whether the login screen may log in silently with the stored credential of a profile:
    // (keyUid) => bool
    required property var allowsAutoLogin
    required property BootLoginRecordGuard bootLoginRecordGuard
    // The session started for a relogin the user didn't request (the boot-login record
    // refresh); read once, when the login / onboarding flow loads
    required property bool unrequestedRelogin
    // Replaced by tests: neither loads in the storybook
    property url startupOnboardingFlowUrl: Qt.resolvedUrl("../AppLayouts/Onboarding/StartupOnboardingWrapper.qml")
    property url appMainUrl: QmlCompiler.appMainUrl
    // () => bool: true once after Android restarted the UI for a login the service died under
    required property var consumeLoginInterrupted

    readonly property bool userLoggedIn: appMainLoader.item !== null
    // The session moves to the app: AppMain loads once mainModule is available
    readonly property bool appMainRequested: d.appMainTriggered

    signal contentLoaded()
    signal storeAppStateRequested()
    // End the session: the next one starts at the login screen
    signal signOutRequested()
    // End the session for one silent relogin the user didn't request (AutoLoginPolicy.AllowOnce)
    signal reloginRequested()
    // Links, shares and notification taps wait for the next session
    signal intakeHoldRequested()
    // Within the adopt, before Nim loads the app: the session ends for the relogin, so Nim
    // doesn't load the app, start the messenger or deliver the intake for it
    signal appLoadSkipRequested()

    // Provided by Nim before the session's UI loads (see AppController.initializeQmlContext())
    readonly property bool skipOnboarding: typeof skipOnboardingContextProperty !== "undefined"
                                           ? skipOnboardingContextProperty
                                           : false
    // The resumed session's boot-login record, "" when none may be kept (see BootLoginRecordGuard)
    readonly property string resumedBootLoginRecord: typeof resumedBootLoginRecordContextProperty !== "undefined"
                                                     ? resumedBootLoginRecordContextProperty
                                                     : ""

    function tryGoBack() : bool {
        return !!appMainLoader.item && !!appMainLoader.item.tryGoBack && appMainLoader.item.tryGoBack()
    }

    QtObject {
        id: d

        property bool appMainTriggered: false
        property bool appIsReady: false
        property bool biometricFlowPending: false
        property bool showSkippedBiometricFlow: false
        property bool showStayLoggedInSaveUnconfirmed: false

        // waits for the toast listener, which loads only once AppMain is ready
        readonly property bool stayLoggedInWarningDeliverable: d.showStayLoggedInSaveUnconfirmed
                                                               && !!appMainLoader.item?.toastsManager
        onStayLoggedInWarningDeliverableChanged: {
            if (!d.stayLoggedInWarningDeliverable)
                return
            d.showStayLoggedInSaveUnconfirmed = false
            Global.displayToastMessage(
                        qsTr("Saving the password could not be confirmed — the option was left enabled and will be verified at your next login"),
                        "", "warning", false, Constants.ephemeralNotificationType.danger, "")
        }

        readonly property KeycardStateStore keycardStateStore: KeycardStateStore {}

        property bool loginInterrupted: false
        property bool loginInterruptedTaken: false

        // Whichever of the session's creation and the login screen's load comes first
        function takeLoginInterrupted() : bool {
            if (!d.loginInterruptedTaken) {
                d.loginInterruptedTaken = true
                d.loginInterrupted = root.consumeLoginInterrupted()
            }
            return d.loginInterrupted
        }

        function moveToAppMain() : void {
            if (bootLoginRecordRefresh.reloginStarted)
                return
            d.appMainTriggered = true
        }

        // On every adopt (logged in at start, or a boot login still in progress adopted by the
        // login screen), before its appReady. True when the session ends for the record
        // refresh relogin, which follows once the adopt has finished.
        function adopt(record: string) : bool {
            const keyUid = bootLoginRecordRefresh.keepCurrent(record)
            if (keyUid === "")
                return false
            if (!d.canReloginSilently(keyUid)) {
                console.warn("boot-login record from another app version, no relogin: the silent login can't log in this profile")
                return false
            }
            bootLoginRecordRefresh.startRelogin()
            root.appLoadSkipRequested()
            Qt.callLater(bootLoginRecordRefresh.adoptFinished)
            return true
        }

        // Mirrors the next session's silent login (OnboardingLayout.tryAutoLogin): without it
        // the relogin would sign the user out. Keycard profiles have no record to adopt.
        function canReloginSilently(keyUid: string) : bool {
            return keyUid === root.selectedProfileKeyUid
                    && root.allowsAutoLogin(keyUid)
                    && d.hasReadableDek(keyUid)
                    && d.silentLoginCanOpen(keyUid)
        }

        function hasReadableDek(keyUid: string) : bool {
            const result = root.secureStorage.getCredential(keyUid)
            return result.status === SecureStorage.StatusSuccess
                    && result.credential.startsWith(Constants.keychain.dekPrefix)
        }

        // The login screen logs in silently only a profile it lists, or the zero-onboarded one.
        // Logged in at start no login screen is loaded, and the next one lists the profile.
        function silentLoginCanOpen(keyUid: string) : bool {
            const flow = startupOnboardingLoader.item
            if (!flow)
                return true
            return keyUid === flow.zeroOnboardedKeyUid
                    || !!SQUtils.ModelUtils.getByKey(flow.loginAccountsModel, "keyUid", keyUid)
        }

        function setAppReady() : void {
            Global.appIsReady = true
            d.appIsReady = true
            root.storeAppStateRequested()
        }
    }

    Component.onCompleted: {
        d.takeLoginInterrupted()
        // Logged in at start: runs within AppController.start() (engine.load)
        if (root.skipOnboarding && !d.adopt(root.resumedBootLoginRecord))
            d.moveToAppMain()
    }

    BootLoginRecordRefresh {
        id: bootLoginRecordRefresh

        enabled: root.featureFlagsStore.resumeAfterRestartEnabled
        secureStorage: root.secureStorage
        bootLoginRecordGuard: root.bootLoginRecordGuard

        onIntakeHoldNeeded: root.intakeHoldRequested()
        onReloginNeeded: root.reloginRequested()
    }

    Component.onDestruction: Global.appIsReady = false

    OpacityAnimator {
        id: appMainFadeIn
        target: appMainLoader
        from: 0
        to: 1
        duration: 120
        running: false
    }

    AppMainLoader {
        id: appMainLoader

        anchors.fill: parent
        anchors.topMargin: SQUtils.Utils.isMacOS && !root.portraitLayout ? 0
                                                                         : root.SafeArea.margins.top
        anchors.bottomMargin: root.SafeArea.margins.bottom
        anchors.leftMargin: root.portraitLayout ? root.SafeArea.margins.left
                                                : 0 // the PrimaryNavSidebar is visible in landscape and already has it
        anchors.rightMargin: root.SafeArea.margins.right

        opacity: 0
        visible: !startupOnboardingLoader.active

        Behavior on opacity {
            NumberAnimation { duration: 120 }
        }

        active: d.appMainTriggered && (typeof mainModule !== "undefined")
        mainReady: typeof mainModule !== "undefined" && (mainModule?.mainLoaded ?? false)
        appMainUrl: root.appMainUrl

        featureFlagsStore: root.featureFlagsStore
        languageStore: root.languageStore
        keychain: appKeychain
        secureStorage: root.secureStorage
        systemTrayIconAvailable: root.systemTrayIconAvailable
        utilsStore: root.utilsStore

        onLoaded: {
            // Remember the logged-in profile as the last selected one. The login
            // screen's profileSelected only covers profiles picked THERE — a freshly
            // onboarded profile never passes through it, yet startup auto-login
            // ("Stay logged in") targets exactly this key UID on the next launch.
            if (typeof userProfile !== "undefined" && userProfile.keyUid) {
                localAppSettings.selectedProfileKeyUid = userProfile.keyUid
                localAppSettings.mainAppProfileKeyUid = userProfile.keyUid
            }

            appMainFadeIn.running = true
            // Before the startup screen goes: it deletes the removed profiles' stored credentials
            if (typeof onboardingModule !== "undefined" && !!onboardingModule)
                onboardingModule.removeZeroOnboardedAfterLogin()
            startupOnboardingLoader.active = false
            root.contentLoaded()
            if (typeof onboardingModule !== "undefined"
                    && !!onboardingModule) {
                Qt.callLater(() => onboardingModule.cleanupAfterMainTransition())
            }
            if (mainReady)
                d.setAppReady()
            if (mainReady && d.showSkippedBiometricFlow) {
                d.showSkippedBiometricFlow = false
                appMainLoader.item.showEnableBiometricsFlow()
            }
        }

        onStatusChanged: {
            if (status === Loader.Error) {
                console.error("Failed to load AppMain.qml")
                Qt.exit(-1)
            }
        }
    }

    Connections {
        target: typeof mainModule !== "undefined" ? mainModule : null

        function onMainLoadedChanged() {
            if (!mainModule.mainLoaded || startupOnboardingLoader.active)
                return
            d.setAppReady()
            if (d.showSkippedBiometricFlow && appMainLoader.item) {
                d.showSkippedBiometricFlow = false
                appMainLoader.item.showEnableBiometricsFlow()
            }
        }
    }

    Loader {
        id: startupOnboardingLoader

        anchors.fill: parent
        anchors.topMargin: Qt.platform.os === SQUtils.Utils.mac ? 0 : root.SafeArea.margins.top
        anchors.leftMargin: root.SafeArea.margins.left
        anchors.rightMargin: root.SafeArea.margins.right
        anchors.bottomMargin: root.SafeArea.margins.bottom
        active: !root.skipOnboarding

        source: active ? root.startupOnboardingFlowUrl : ""

        onLoaded: {
            item.featureFlagsStore = root.featureFlagsStore
            item.languageStore = root.languageStore
            item.keychain = appKeychain
            // Before the storage: assigning it may already create a zero-onboarded profile
            item.loginInterrupted = d.takeLoginInterrupted()
            item.unrequestedRelogin = root.unrequestedRelogin
            item.secureStorage = root.secureStorage
            item.lastSelectedProfileKeyUid = Qt.binding(() => root.selectedProfileKeyUid)
            item.biometricFlowPending = Qt.binding(() => d.biometricFlowPending)
            // MUST be assigned LAST: enabling triggers the one-shot auto-login
            // attempt, which needs the key UID (and storage) already in place.
            // Assigning the storage may already create a zero-onboarded profile.
            // Decided (and logged) on the Nim side: the login screen does not
            // auto-login after a sign-out or a logout.
            item.autoLoginEnabled = root.allowsAutoLogin(item.autoLoginKeyUid)
            root.contentLoaded()
            Backpressure.debounce(root, 750, () => {
                Qt.callLater(() => QmlCompiler.precompileAll()) // precompile all components after onboarding is loaded to speed up the login flow
            })()
        }
    }

    Connections {
        target: startupOnboardingLoader.item
        ignoreUnknownSignals: true

        function onAppReady() : void {
            d.appIsReady = true
        }
        function onStoreAppStateRequested() : void {
            root.storeAppStateRequested()
        }
        function onRequestMoveToAppMain() : void {
            d.moveToAppMain()
        }
        function onBiometricFlowStarted() : void {
            d.biometricFlowPending = true
        }
        function onSkippedBiometricFlow(available: bool) : void {
            d.showSkippedBiometricFlow = available
        }
        function onStayLoggedInSaveUnconfirmed() : void {
            d.showStayLoggedInSaveUnconfirmed = true
        }
        function onProfileSelected(keyUid: string) : void {
            localAppSettings.selectedProfileKeyUid = keyUid
        }
        function onNewSessionRequested() : void {
            root.signOutRequested()
        }
        // Within the login's post-login tasks, before the app loads
        function onBootLoginRecordKeepCurrentRequested(bootLoginRecord: string) : void {
            d.adopt(bootLoginRecord)
        }
    }

    Keychain {
        id: appKeychain

        service: "StatusDesktop"

        // These signal handlers keep the compatibility with the old keychain approach,
        // which is used by `keycard_popup` (any auth inside the app) and the old onboarding.
        // NOTE: this hack won't work if changes are made with another Keychain instance.
        onCredentialSaved: function (account) {
            d.biometricFlowPending = false
            // load appMain if not already after biometric flow is complete
            if (!appMainLoader.item && d.appIsReady) {
                d.moveToAppMain()
            }
            localAccountSettings.storeToKeychainValue = Constants.keychain.storedValue.store
        }
        onCredentialDeleted: (account) => localAccountSettings.storeToKeychainValue = Constants.keychain.storedValue.never
        onGetCredentialRequestCompleted: function(status, secret) {
            // Handle Failure to safely move on to appMain
            if (status !== Keychain.StatusSuccess &&
                    !appMainLoader.item &&
                    d.appIsReady) {
                d.moveToAppMain()
            }
        }
    }

    // created on the first non-idle keycard state, released when closed in idle
    SQUtils.DeferredComponent {
        id: keycardChannelDrawer

        readonly property bool idle: d.keycardStateStore.state === Constants.keycardChannelState.idle

        module: "shared.popups"
        typeName: "KeycardChannelDrawer"
        single: true
        properties: ({ currentState: Qt.binding(() => d.keycardStateStore.state) })

        function sync() {
            if (SQUtils.Utils.isAndroid && !keycardChannelDrawer.idle)
                keycardChannelDrawer.createObject(root)
        }

        onCreated: drawer => {
            drawer.dismissed.connect(() => d.keycardStateStore.keycardDismissed())
            drawer.closed.connect(() => Qt.callLater(() => {
                if (keycardChannelDrawer.idle)
                    keycardChannelDrawer.destroyInstance()
            }))
        }
        onIdleChanged: keycardChannelDrawer.sync()
        Component.onCompleted: keycardChannelDrawer.sync()
    }
}
