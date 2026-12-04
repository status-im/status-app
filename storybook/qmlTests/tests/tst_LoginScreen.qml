import QtQuick

import QtTest

import AppLayouts.Onboarding.enums
import AppLayouts.Onboarding.pages

Item {
    id: root

    width: 600
    height: 800

    ListModel {
        id: accounts

        ListElement {
            keyUid: "uid_1"
            username: "Bob"
            thumbnailImage: ""
            colorId: 1
            order: 1
            keycardCreatedAccount: false
        }
    }

    Component {
        id: componentUnderTest

        LoginScreen {
            keycardState: Onboarding.KeycardState.NoPCSCService
            keycardUID: ""
            keycardKeyUID: ""
            keycardRemainingPinAttempts: 3
            keycardRemainingPukAttempts: 5
            loginAccountsModel: accounts
            availableLanguages: ["en"]
            currentLanguage: "en"
            isBiometricsLogin: true
            lastSelectedProfileKeyUid: "uid_1"
        }
    }

    TestCase {
        name: "LoginScreen"
        when: windowShown

        function test_loginHintAfterABiometricLoginEnablesLogInAgain() {
            const screen = createTemporaryObject(componentUnderTest, root)
            verify(!!screen)
            compare(screen.selectedProfileKeyId, "uid_1")
            const loginButton = findChild(screen, "loginButton")
            verify(!!loginButton)

            screen.setBiometricResponse("password", "")
            verify(!loginButton.enabled)

            // The login hit a transport error (the service died under it)
            screen.showInterruptedHint()

            verify(loginButton.enabled, "Log In must be usable again after the hint")
        }
    }
}
