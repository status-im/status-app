import QtQuick
import QtQuick.Layouts

import StatusQ.Controls
import StatusQ.Core.Theme

import shared.views

OnboardingPage {
    id: root

    required property var passwordStrengthScoreFunction

    property bool stayLoggedInAvailable: false
    property bool biometricsAvailable: false

    signal setPasswordRequested(string password, bool stayLoggedIn, bool enableBiometrics)

    title: qsTr("Create profile password")

    QtObject {
        id: d

        readonly property int contentWidth: 400

        function submit() : void {
            if (!form.ready)
                return
            root.setPasswordRequested(form.password, form.stayLoggedIn, form.enableBiometrics)
        }
    }

    Component.onCompleted: form.forceInputFocus()

    contentItem: Item {
        ColumnLayout {
            spacing: Theme.padding * 2
            anchors.centerIn: parent
            width: Math.min(d.contentWidth, root.availableWidth)

            CreatePasswordForm {
                id: form
                Layout.fillWidth: true
                title: root.title
                passwordStrengthScoreFunction: root.passwordStrengthScoreFunction
                stayLoggedInAvailable: root.stayLoggedInAvailable
                biometricsAvailable: root.biometricsAvailable
                onSubmitRequested: d.submit()
            }
            StatusButton {
                objectName: "btnConfirmPassword"
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("Confirm")
                enabled: form.ready
                onClicked: d.submit()
            }
        }
    }
}
