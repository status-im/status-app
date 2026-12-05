import QtCore
import QtQuick

import QtQml.Models
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ
import StatusQ.Core
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Core.Theme
import StatusQ.Popups
import StatusQ.Popups.Dialog
import StatusQ.Core.Backpressure

import AppLayouts.Onboarding.enums
import AppLayouts.Onboarding.stores
import AppLayouts.Onboarding.controls
import AppLayouts.Onboarding.components

import utils
import shared.views

import QtModelsToolkit

OnboardingPage {
    id: root

    required property int keycardState
    required property string keycardUID
    required property string keycardKeyUID
    required property int keycardRemainingPinAttempts
    required property int keycardRemainingPukAttempts

    // [{keyUid:string, username:string, thumbnailImage:string, colorId:int, order:int, keycardCreatedAccount:bool}]
    required property var loginAccountsModel

    // list of language/locale codes, e.g. ["cs_CZ","ko","fr"]
    required property var availableLanguages
    // language currently selected for translations, e.g. "cs"
    required property string currentLanguage

    // allows to set if currently selected account can be logged in using biometrics
    property bool isBiometricsLogin
    property bool isKeycardEnabled: true

    // previously selected profile key UID (used to restore selection on startup)
    property string lastSelectedProfileKeyUid

    // "Save password" toggle: secure storage is usable on this device
    property bool stayLoggedInAvailable: false
    // Android boot login is on (see StayLoggedInSectionView)
    property bool resumesAfterRestart: false
    // stored "Save password" preference of the selected profile
    property bool stayLoggedIn: false
    property var isProfileMigratedToDEKEncryption: (keyUid) => false // (string keyUid) => bool

    readonly property string selectedProfileKeyId: loginUserSelector.selectedProfileKeyId
    readonly property bool selectedProfileIsKeycard: d.currentProfileIsKeycard

    signal biometricsRequested(string profileId)
    signal dismissBiometricsRequested
    signal changeLanguageRequested(string newLanguageCode)
    signal profileSelected(string keyUid)

    // rebinding the selected profile's settings (initial bind, return from another flow)
    onStayLoggedInChanged: d.stayLoggedInIntent = root.stayLoggedIn

    function setBiometricResponse(secret: string, error: string) : void {
        if (!root.isBiometricsLogin)
            return

        const hasError = !!error

        d.biometricsSuccessful = secret !== ""
        d.biometricsFailed = hasError

        if (hasError) {
            if (d.currentProfileIsKeycard) {
                keycardBox.clear()
            } else {
                passwordBox.validationError = error
                passwordBox.detailedError = ""
                passwordBox.clear()
                passwordBox.forceActiveFocus()
            }

            return
        }

        if (d.currentProfileIsKeycard) {
            keycardBox.setPin(secret) // automatic login, emits loginRequested() already
        } else if (secret.startsWith(Constants.keychain.dekPrefix)) {
            passwordBox.validationError = ""
            root.loginRequested(root.selectedProfileKeyId, Onboarding.LoginMethod.Password,
                                d.withStayLoggedInChoice({
                                    dek: secret.slice(Constants.keychain.dekPrefix.length)
                                }))
        } else {
            passwordBox.validationError = ""
            passwordBox.password = secret
            d.doPasswordLogin(secret)
        }
    }

    // -> "keyUid:string": User ID to login; "method:int": password or keycard (cf Onboarding.LoginMethod.*) enum;
    //    "data:var": contains "password" or "pin"
    signal loginRequested(string keyUid, int method, var data)

    // "internal" onboarding signals, starting other flows
    signal onboardingCreateProfileFlowRequested()
    signal onboardingLoginFlowRequested()
    signal unblockKeycardRequested(string keyUid)
    signal lostKeycardFlowRequested()
    signal onboardingManageProfilesFlowRequested()

    QtObject {
        id: d

        property bool biometricsSuccessful
        property bool biometricsFailed

        readonly property bool currentProfileIsKeycard: loginUserSelector.keycardCreatedAccount
        readonly property bool isWrongKeycard: !!root.keycardUID && loginUserSelector.selectedProfileKeyId !== root.keycardKeyUID

        readonly property int loginModelCount: root.loginAccountsModel.ModelCount.count
        onLoginModelCountChanged: setSelectedLoginUser()

        function setSelectedLoginUser() : void {
            if (loginModelCount > 0) {
                loginUserSelector.setSelection(root.lastSelectedProfileKeyUid)
                if (!d.currentProfileIsKeycard)
                    passwordBox.forceActiveFocus()
            }
        }


        function resetBiometricsResult() : void {
            d.biometricsSuccessful = false
            d.biometricsFailed = false
        }

        function doPasswordLogin(password: string) : void {
            if (password.length === 0)
                return

            root.loginRequested(root.selectedProfileKeyId, Onboarding.LoginMethod.Password,
                                d.withStayLoggedInChoice({
                                    password,
                                    updateBiometrics: root.isBiometricsLogin
                                }))
        }

        // "Save password" choice for the selected profile; applied only after a
        // successful login, so it is never written here
        property bool stayLoggedInIntent: root.stayLoggedIn

        readonly property bool stayLoggedInShown: !d.currentProfileIsKeycard
                                                  && !!loginUserSelector.selectedProfileKeyId
                                                  && root.stayLoggedInAvailable
        // cheap conditions first: the migration check is a synchronous backend call
        readonly property bool selectedProfileMigrated: d.stayLoggedInShown
                                                        && root.isProfileMigratedToDEKEncryption(loginUserSelector.selectedProfileKeyId)
        readonly property bool stayLoggedInUsable: d.selectedProfileMigrated

        // Adds "stayLoggedIn" to the login data only when the user changed the toggle;
        // without it the stored preference is followed.
        function withStayLoggedInChoice(data) {
            if (d.stayLoggedInUsable && d.stayLoggedInIntent !== root.stayLoggedIn)
                data.stayLoggedIn = d.stayLoggedInIntent
            return data
        }

        property string lastPin: ""

        function doKeycardLogin(pin: string) : void {
            if (pin.length === 0)
                return

            d.lastPin = pin

            root.loginRequested(root.selectedProfileKeyId, Onboarding.LoginMethod.Keycard, {
                                    pin,
                                    pairingPassword: keycardBox.pairingPassword
                                })
        }

        function retryKeycardLoginWithPairingPassword() {
            if (d.lastPin.length === 0 || keycardBox.pairingPassword.length === 0)
                return

            root.loginRequested(root.selectedProfileKeyId, Onboarding.LoginMethod.Keycard, {
                                    pin: d.lastPin,
                                    pairingPassword: keycardBox.pairingPassword
                                })
        }
    }

    // The login was interrupted (e.g. the service died under it), not refused
    function showInterruptedHint() : void {
        const hint = qsTr("Status was interrupted. Try again.")
        d.resetBiometricsResult()
        if (d.currentProfileIsKeycard) {
            keycardBox.loginError = ""
            keycardBox.loginHint = hint
            return
        }
        passwordBox.validationError = hint
        passwordBox.detailedError = ""
    }

    // login errors reporting
    function setAccountLoginError(error: string, wrongPassword: bool) : void {
        if (!error && !wrongPassword) {
            return
        }

        // reset the biometrics status in case of error
        d.biometricsFailed = false
        d.biometricsSuccessful = false

        if (d.currentProfileIsKeycard) { // Login with keycard
            keycardBox.loginHint = ""
            if (root.keycardState === Onboarding.KeycardState.PairingPasswordRequired) {
                keycardBox.loginError = ""
                return
            }

            if (wrongPassword) {
                keycardBox.loginError = ""
                keycardBox.markAsWrongPin()
            } else {
                keycardBox.loginError = error
            }
        } else { // Login with password
            if (wrongPassword) {
                passwordBox.validationError = qsTr("Password incorrect. %1").arg("<a href='#password'>" + qsTr("Forgot password?") + "</a>")
                passwordBox.detailedError = ""
            } else {
                passwordBox.validationError = qsTr("Login failed. %1").arg("<a href='#details'>" + qsTr("Show details.") + "</a>")
                passwordBox.detailedError = error
            }

            passwordBox.clear()
            passwordBox.forceActiveFocus()
        }
    }

    padding: 40

    contentItem: Item {
        ColumnLayout {
            width: Math.min(340, parent.width)
            anchors.centerIn: parent
            spacing: Theme.padding

            StatusImage {
                Layout.preferredWidth: 90
                Layout.preferredHeight: 90
                Layout.alignment: Qt.AlignHCenter
                source: Assets.png("status")
                mipmap: true
            }

            StatusBaseText {
                id: headerText
                Layout.fillWidth: true
                text: qsTr("Welcome back")
                font.pixelSize: Theme.fontSize(22)
                font.bold: true
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }

            LoginUserSelector {
                id: loginUserSelector
                objectName: "loginUserSelector"

                Layout.topMargin: 20
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                model: root.loginAccountsModel
                currentKeycardLocked: root.keycardState === Onboarding.KeycardState.BlockedPIN ||
                                      root.keycardState === Onboarding.KeycardState.BlockedPUK
                isKeycardEnabled: root.isKeycardEnabled

                onSelectedProfileKeyIdChanged: {
                    if (!selectedProfileKeyId) {
                        return
                    }

                    root.dismissBiometricsRequested()

                    d.resetBiometricsResult()
                    root.profileSelected(selectedProfileKeyId)
                    // the selected profile's settings are bound inside profileSelected
                    d.stayLoggedInIntent = root.stayLoggedIn

                    if (d.currentProfileIsKeycard) {
                        keycardBox.loginError = ""
                        keycardBox.loginHint = ""
                        keycardBox.clear()
                        d.lastPin = ""
                    } else {
                       passwordBox.validationError = ""
                       passwordBox.clear()
                       passwordBox.forceActiveFocus()
                    }

                    Qt.callLater(() => {
                        if (!root || !root.isBiometricsLogin)
                            return

                        root.biometricsRequested(loginUserSelector.selectedProfileKeyId)
                    })
                }
                onOnboardingCreateProfileFlowRequested: root.onboardingCreateProfileFlowRequested()
                onOnboardingLoginFlowRequested: root.onboardingLoginFlowRequested()
                onOnboardingManageProfilesFlowRequested: root.onboardingManageProfilesFlowRequested()
            }

            LoginPasswordBox {
                Layout.fillWidth: true
                id: passwordBox
                objectName: "passwordBox"
                visible: !d.currentProfileIsKeycard
                enabled: !!loginUserSelector.selectedProfileKeyId && !d.currentProfileIsKeycard
                isBiometricsLogin: root.isBiometricsLogin
                biometricsSuccessful: d.biometricsSuccessful
                biometricsFailed: d.biometricsFailed
                onPasswordEditedManually: {
                    // reset state when typing the pass manually; not to break the bindings inside the component
                    validationError = ""
                    d.resetBiometricsResult()
                }
                onDetailedErrorPopupRequested: detailedErrorPopupComp.createObject(root, {detailedError}).open()
                onBiometricsRequested: root.biometricsRequested(loginUserSelector.selectedProfileKeyId)
                onLoginRequested: (password) => d.doPasswordLogin(password)

                belowInputContent: StayLoggedInSectionView {
                    objectName: "loginStayLoggedInSection"
                    Layout.fillWidth: true
                    visible: d.stayLoggedInShown
                    storageAvailable: root.stayLoggedInAvailable
                    resumesAfterRestart: root.resumesAfterRestart
                    profileMigrated: d.selectedProfileMigrated
                    stayLoggedInEnabled: d.stayLoggedInIntent
                    migrationActionAllowed: false
                    onToggleStayLoggedIn: (checked) => d.stayLoggedInIntent = !checked
                }
            }

            LoginKeycardBox {
                id: keycardBox
                Layout.fillWidth: true
                objectName: "keycardBox"
                visible: d.currentProfileIsKeycard
                isBiometricsLogin: root.isBiometricsLogin
                biometricsSuccessful: d.biometricsSuccessful
                biometricsFailed: d.biometricsFailed
                keycardState: root.keycardState
                isWrongKeycard: d.isWrongKeycard
                keycardRemainingPinAttempts: root.keycardRemainingPinAttempts
                keycardRemainingPukAttempts: root.keycardRemainingPukAttempts
                onUnblockRequested: root.unblockKeycardRequested(loginUserSelector.selectedProfileKeyId)
                onPinEditedManually: {
                    // reset state when typing the PIN manually; not to break the bindings inside the component
                    loginError = ""
                    loginHint = ""
                    d.resetBiometricsResult()
                }
                onDetailedErrorPopupRequested: detailedErrorPopupComp.createObject(root, {detailedError: loginError}).open()
                onBiometricsRequested: root.biometricsRequested(loginUserSelector.selectedProfileKeyId)
                onLoginRequested: (pin) => d.doKeycardLogin(pin)
                onPairingPasswordSubmitted: d.retryKeycardLoginWithPairingPassword()
            }

            Item { Layout.fillHeight: true }

            StatusButton {
                objectName: "lostKeycardButon"

                Layout.alignment: Qt.AlignHCenter

                isOutline: true
                size: StatusBaseButton.Size.Small
                visible: d.currentProfileIsKeycard
                text: qsTr("Lost Keycard?")

                onClicked: root.lostKeycardFlowRequested()
            }
        }
    }

    StatusLanguageSelector {
        anchors.right: parent.right
        anchors.top: parent.top
        languageCodes: root.availableLanguages
        activeLanguageCodes: [root.currentLanguage || LanguageService.defaultLanguageCode]
        onLanguageSelected: (languageCode) => root.changeLanguageRequested(languageCode)
    }

    Component {
        id: detailedErrorPopupComp
        StatusSimpleTextPopup {
            property string detailedError

            title: qsTr("Login failed")
            width: 480
            destroyOnClose: true
            content.color: Theme.palette.dangerColor1
            content.text: detailedError
            footer: StatusDialogFooter {
                spacing: Theme.padding
                rightButtons: ObjectModel {
                    StatusFlatButton {
                        icon.name: "copy"
                        text: qsTr("Copy error message")
                        onClicked: {
                            icon.name = "tiny/checkmark"
                            ClipboardUtils.setText(detailedError)
                            Backpressure.debounce(this, 1500, () => icon.name = "copy")()
                        }
                    }
                    StatusButton {
                        text: qsTr("Close")
                        onClicked: close()
                    }
                }
            }
        }
    }
}
