import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Core.Utils as SQUtils

import shared.controls
import utils

// New password with the "Stay logged in" and biometrics opt-ins, both on by default
ColumnLayout {
    id: root

    property var passwordStrengthScoreFunction: (password) => { console.error("passwordStrengthScoreFunction: IMPLEMENT ME") }
    property bool stayLoggedInAvailable: false
    property bool biometricsAvailable: false
    property string title
    property bool titleVisible: true
    property string introText: qsTr("Can’t be recovered")
    // When set, the intro gets an info button with this tooltip
    property string introInfoText: qsTr("Your password is local to this device. Status doesn't know it and cannot recover or reset it")
    // A touch never raises a tooltip
    property bool introInfoShownOnTap: SQUtils.Utils.isMobile
    property bool fieldLabelsVisible: false
    property bool busy: false

    readonly property bool ready: passView.ready
    readonly property string password: passView.newPswText
    readonly property bool stayLoggedIn: root.stayLoggedInAvailable && d.stayLoggedIn
    readonly property bool enableBiometrics: root.biometricsAvailable && d.enableBiometrics

    signal submitRequested()

    function forceInputFocus() : void {
        passView.forceNewPswInputFocus()
    }

    spacing: Theme.padding

    QtObject {
        id: d

        property bool stayLoggedIn: true
        property bool enableBiometrics: true

        // Placed by the password view next to the minimum-length hint; a child of this layout would upset it
        readonly property Item introRow: RowLayout {
            spacing: Theme.halfPadding

            StatusBaseText {
                objectName: "createPasswordIntroText"
                text: root.introText
                font.pixelSize: Theme.tertiaryTextFontSize
                color: Theme.palette.baseColor1
            }
            InfoTipButton {
                objectName: "createPasswordInfoButton"
                Layout.alignment: Qt.AlignVCenter
                shownOnTap: root.introInfoShownOnTap
                tooltip.text: root.introInfoText
                tooltip.maxWidth: 300
            }
        }
    }

    PasswordView {
        id: passView
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignHCenter
        highSizeIntro: true
        title: root.title
        titleVisible: root.titleVisible
        introText: root.introInfoText ? "" : root.introText
        recoverText: ""
        strengthenText: qsTr("≥%1").arg(Constants.minPasswordLength)
        fieldLabelsVisible: root.fieldLabelsVisible
        componentHintsTopMargin: Theme.halfPadding
        leadingHint: root.introInfoText ? d.introRow : null
        passwordStrengthScoreFunction: root.passwordStrengthScoreFunction
        onReturnPressed: root.submitRequested()
    }
    StayLoggedInSectionView {
        objectName: "stayLoggedInSection"
        Layout.fillWidth: true
        Layout.topMargin: Theme.halfPadding
        visible: root.stayLoggedInAvailable
        storageAvailable: root.stayLoggedInAvailable
        profileMigrated: true // new profiles use the DEK encryption scheme from birth
        stayLoggedInEnabled: d.stayLoggedIn
        busy: root.busy
        onToggleStayLoggedIn: (checked) => d.stayLoggedIn = !checked
    }
    BiometricsSectionView {
        objectName: "biometricsSection"
        Layout.fillWidth: true
        visible: root.biometricsAvailable
        enabled: !root.busy
        biometricsAvailable: root.biometricsAvailable
        biometricsEnabled: d.enableBiometrics
        onToggleBiometrics: (checked) => d.enableBiometrics = !checked
    }
}
