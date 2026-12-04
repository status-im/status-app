import QtQml

import StatusQ.Core.Utils as StatusQUtils

import AppLayouts.Onboarding.enums

QtObject {
    id: root

    signal appShellReady()
    signal appLoaded()
    signal saveBiometricsRequested(string keyUid, string credential)
    signal deleteBiometricsRequested(string keyUid)
    signal stayLoggedInSaveRequested(string keyUid, string credential, bool enablePreference, string bootLoginRecord)
    signal stayLoggedInDeleteRequested(string keyUid)
    signal bootLoginRecordDeleteRequested()
    signal bootLoginRecordKeepCurrentRequested(string bootLoginRecord)

    readonly property QtObject d: StatusQUtils.QObject {
        id: d
        readonly property var onboardingModuleInst: onboardingModule

        Component.onCompleted: {
            d.onboardingModuleInst.appShellReady.connect(root.appShellReady)
            d.onboardingModuleInst.appLoaded.connect(root.appLoaded)
            d.onboardingModuleInst.accountLoginError.connect(root.accountLoginError)
            d.onboardingModuleInst.loginAdopted.connect(root.loginAdopted)
            d.onboardingModuleInst.adoptedLoginFailed.connect(root.adoptedLoginFailed)
            d.onboardingModuleInst.loginCredentialUnverified.connect(root.loginCredentialUnverified)
            d.onboardingModuleInst.saveBiometricsRequested.connect(root.saveBiometricsRequested)
            d.onboardingModuleInst.deleteBiometricsRequested.connect(root.deleteBiometricsRequested)
            d.onboardingModuleInst.stayLoggedInSaveRequested.connect(root.stayLoggedInSaveRequested)
            d.onboardingModuleInst.stayLoggedInDeleteRequested.connect(root.stayLoggedInDeleteRequested)
            d.onboardingModuleInst.bootLoginRecordDeleteRequested.connect(root.bootLoginRecordDeleteRequested)
            d.onboardingModuleInst.bootLoginRecordKeepCurrentRequested.connect(root.bootLoginRecordKeepCurrentRequested)
        }
    }

    readonly property var loginAccountsModel: d.onboardingModuleInst.loginAccountsModel

    // The profile the app created silently; not in loginAccountsModel
    readonly property string zeroOnboardedKeyUid: d.onboardingModuleInst.zeroOnboardedKeyUid
    readonly property bool zeroOnboardingAllowed: d.onboardingModuleInst.zeroOnboardingAllowed

    // Listed on the login screen, or the silent profile
    function canLogIn(keyUid: string) : bool {
        return keyUid !== "" && (keyUid === root.zeroOnboardedKeyUid
                                 || !!StatusQUtils.ModelUtils.getByKey(root.loginAccountsModel, "keyUid", keyUid))
    }

    function startZeroOnboarding() : string {
        return d.onboardingModuleInst.startZeroOnboarding()
    }

    readonly property var zeroOnboardedCredentialsToRemove: JSON.parse(d.onboardingModuleInst.zeroOnboardedCredentialsToRemove || "[]")

    function confirmZeroOnboardedCredentialRemoved(keyUid: string) : void {
        d.onboardingModuleInst.confirmZeroOnboardedCredentialRemoved(keyUid)
    }
    // The login state at startup, cf. enum Onboarding.LoginState
    readonly property int startupLoginState: d.onboardingModuleInst.startupLoginState

    readonly property bool stayLoggedIn: localAccountSettings.stayLoggedIn

    function setStayLoggedIn(value) {
        localAccountSettings.stayLoggedIn = value
    }

    // Binds localAccountSettings before login; "" for a profile being created
    function selectLoginAccount(keyUid) {
        d.onboardingModuleInst.setSelectedLoginAccount(keyUid)
    }

    function setAutoLoginSuppressed(keyUid, value) {
        return localAppSettings.setAutoLoginSuppressed(keyUid, value)
    }

    // keycard
    readonly property int keycardState: d.onboardingModuleInst.keycardState // cf. enum Onboarding.KeycardState
    readonly property string keycardUID: d.onboardingModuleInst.keycardUID
    readonly property string keycardKeyUID: d.onboardingModuleInst.keycardKeyUID
    readonly property bool keycardInitialized: d.onboardingModuleInst.keycardInitialized
    readonly property int convertKeycardAccountState: d.onboardingModuleInst.convertKeycardAccountState // cf. enum Onboarding.ProgressState
    readonly property bool convertKeycardAccountRestartRequired: d.onboardingModuleInst.convertKeycardAccountRestartRequired
    readonly property int keycardRemainingPinAttempts: d.onboardingModuleInst.keycardRemainingPinAttempts
    readonly property int keycardRemainingPukAttempts: d.onboardingModuleInst.keycardRemainingPukAttempts
    readonly property bool keycardStatusAvailable: d.onboardingModuleInst.keycardStatusAvailable
    readonly property int keycardAvailableSlots: d.onboardingModuleInst.keycardAvailableSlots
    readonly property bool keycardPairingSupported: d.onboardingModuleInst.keycardPairingSupported
    readonly property bool keycardCertificateTrusted: d.onboardingModuleInst.keycardCertificateTrusted
    readonly property string keycardCardMetadataName: d.onboardingModuleInst.keycardCardMetadataName
    readonly property string keycardCardMetadataWalletAccountsJson: d.onboardingModuleInst.keycardCardMetadataWalletAccountsJson

    function finishOnboardingFlow(flow: int, data: Object) : string {
        return d.onboardingModuleInst.finishOnboardingFlow(flow, JSON.stringify(data))
    }

    function loginRequested(keyUid: string, method: int, data: Object) : void {
        d.onboardingModuleInst.loginRequested(keyUid, method, JSON.stringify(data))
    }

    // The error, "" when the profile was deleted
    function deleteMultiaccountRequested(keyUid: string) : string {
        return d.onboardingModuleInst.requestDeleteMultiaccount(keyUid)
    }

    function cleanupAfterMainTransition() : void {
        d.onboardingModuleInst.cleanupAfterMainTransition()
    }

    // password
    signal accountLoginError(string error, bool wrongPassword)
    // The UI's login request was rejected because another login runs; that login was
    // adopted, its node.login decides
    signal loginAdopted()
    // A login the UI didn't start (running at startup or adopted) failed: not the UI's
    // login error
    signal adoptedLoginFailed(string error)
    // The UI's login request was rejected because another login runs or ran, and is
    // reported as a login error: its credential was never tested
    signal loginCredentialUnverified()

    function getPasswordStrengthScore(password: string) : int {
        return d.onboardingModuleInst.getPasswordStrengthScore(password, "") // The second argument is username
    }

    function isProfileMigratedToDEKEncryption(keyUid: string) : bool {
        return d.onboardingModuleInst.isProfileMigratedToDEKEncryption(keyUid)
    }

    // seedphrase/mnemonic
    function validMnemonic(mnemonic: string) : bool {
        return d.onboardingModuleInst.validMnemonic(mnemonic)
    }
    function isMnemonicDuplicate(mnemonic: string) : bool {
        return d.onboardingModuleInst.isMnemonicDuplicate(mnemonic)
    }

    // sync
    readonly property int syncState: d.onboardingModuleInst.syncState // cf. enum Onboarding.ProgressState
    function validateLocalPairingConnectionString(connectionString: string) : bool {
        return d.onboardingModuleInst.validateLocalPairingConnectionString(connectionString)
    }
    function inputConnectionStringForBootstrapping(connectionString: string) : void {
        d.onboardingModuleInst.inputConnectionStringForBootstrapping(connectionString)
    }
}
