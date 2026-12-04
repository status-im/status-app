import QtQuick

// What SessionRoot sets on and listens to from its login / onboarding flow
Item {
    id: root
    objectName: "fakeStartupOnboardingFlow"

    property var featureFlagsStore
    property var languageStore
    property var keychain
    property var secureStorage
    property string lastSelectedProfileKeyUid
    property bool biometricFlowPending
    property bool loginInterrupted
    property bool autoLoginEnabled
    property string zeroOnboardedKeyUid
    readonly property string autoLoginKeyUid: zeroOnboardedKeyUid || lastSelectedProfileKeyUid
    property var loginAccountsModel: ListModel {
        ListElement { keyUid: "uid_1" }
    }

    signal requestMoveToAppMain()
    signal bootLoginRecordKeepCurrentRequested(string bootLoginRecord)
}
