import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls

import utils

Control {
    id: root

    property bool wrongPassword: false
    property bool savedPasswordOutdated: false
    property bool autoFocusInput: true

    readonly property string password: passwordInput.text
    readonly property bool passwordValid: passwordInput.text !== "" && !root.wrongPassword

    signal accepted()

    function focusInputIfRequested() {
        if (root.autoFocusInput)
            passwordInput.forceActiveFocus(Qt.MouseFocusReason)
    }

    onAutoFocusInputChanged: root.focusInputIfRequested()

    topPadding: Theme.halfPadding
    bottomPadding: Theme.halfPadding
    leftPadding: Theme.xlPadding
    rightPadding: Theme.xlPadding

    contentItem: ColumnLayout {
        spacing: Theme.padding

        Image {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            Layout.preferredHeight: Constants.keycard.shared.imageHeight
            Layout.maximumHeight: Constants.keycard.shared.imageHeight
            Layout.preferredWidth: Constants.keycard.shared.imageWidth
            source: Assets.png("keycard/authenticate")
            fillMode: Image.PreserveAspectFit
            mipmap: true
        }

        StatusBaseText {
            Layout.alignment: Qt.AlignCenter
            Layout.maximumWidth: parent.width
            text: qsTr("Enter your password")
            font.weight: Font.Bold
            font.pixelSize: Theme.fontSize(22)
        }

        StatusPasswordInput {
            id: passwordInput
            objectName: "authenticationPasswordInput"

            property bool showPassword

            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: parent.width
            placeholderText: qsTr("Password")
            selectByMouse: true
            focus: root.autoFocusInput
            echoMode: showPassword ? TextInput.Normal : TextInput.Password
            rightPadding: showHideButton.width + showHideButton.anchors.rightMargin + Theme.halfPadding

            onTextChanged: {
                root.wrongPassword = false
                root.savedPasswordOutdated = false
                if (text === "")
                    showPassword = false
            }

            onAccepted: {
                if (root.passwordValid)
                    root.accepted()
            }

            StatusFlatButton {
                id: showHideButton
                objectName: "authenticationShowHidePasswordButton"
                visible: passwordInput.text !== ""
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: Theme.padding
                width: 24
                height: 24
                horizontalPadding: 0
                verticalPadding: 0
                focusPolicy: Qt.TabFocus
                highlighted: visualFocus
                display: AbstractButton.IconOnly
                text: passwordInput.showPassword ? qsTr("Hide password") : qsTr("Show password")
                tooltip.text: text
                icon.name: passwordInput.showPassword ? "hide" : "show"
                icon.color: Theme.palette.baseColor1

                onClicked: passwordInput.showPassword = !passwordInput.showPassword
            }
        }

        StatusBaseText {
            objectName: "authenticationPasswordError"
            Layout.alignment: Qt.AlignCenter
            Layout.maximumWidth: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: {
                if (root.wrongPassword)
                    return qsTr("Password incorrect")
                if (root.savedPasswordOutdated)
                    return qsTr("The password saved for biometrics is out of date. Enter your current password.")
                return ""
            }
            color: Theme.palette.dangerColor1
            visible: text !== ""
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }

    Component.onCompleted: root.focusInputIfRequested()
}
