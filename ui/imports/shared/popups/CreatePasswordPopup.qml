import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Popups
import StatusQ.Popups.Dialog

import shared.views

// First password of a profile created without one
StatusDialog {
    id: root

    property var passwordStrengthScoreFunction: (password) => { console.error("passwordStrengthScoreFunction: IMPLEMENT ME") }
    property bool stayLoggedInAvailable: false
    property bool biometricsAvailable: false
    property bool loading: false
    property string errorText

    signal submitted(string password, bool stayLoggedIn, bool enableBiometrics)

    implicitWidth: 480
    title: qsTr("Create password")
    fullScreenSheet: true
    closePolicy: root.loading ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
    closeHandler: () => {
        if (!root.loading)
            root.close()
    }

    QtObject {
        id: d

        function submit() : void {
            if (!form.ready || root.loading)
                return
            root.submitted(form.password, form.stayLoggedIn, form.enableBiometrics)
        }
    }

    onOpened: form.forceInputFocus()
    // Otherwise it can sit below the on-screen keyboard
    onErrorTextChanged: {
        if (root.errorText)
            Qt.callLater(scrollView.scrollEnd)
    }

    // The layout grows with the error only after the change above, and the keyboard can shrink the view later
    Connections {
        target: scrollView.flickable
        enabled: !!root.errorText

        function onContentHeightChanged() { scrollView.scrollEnd() }
        function onHeightChanged() { scrollView.scrollEnd() }
    }

    contentItem: StatusScrollView {
        id: scrollView
        objectName: "createPasswordScrollView"

        // The dialog's padding is enough
        padding: 0
        contentWidth: availableWidth

        ColumnLayout {
            width: scrollView.availableWidth
            spacing: Theme.padding

            CreatePasswordForm {
                id: form
                objectName: "createPasswordForm"
                Layout.fillWidth: true
                titleVisible: false
                passwordStrengthScoreFunction: root.passwordStrengthScoreFunction
                stayLoggedInAvailable: root.stayLoggedInAvailable
                biometricsAvailable: root.biometricsAvailable
                busy: root.loading
                onSubmitRequested: d.submit()
            }
            StatusBaseText {
                objectName: "createPasswordErrorText"
                Layout.fillWidth: true
                visible: !!root.errorText
                text: root.errorText
                color: Theme.palette.dangerColor1
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    footer: StatusDialogFooter {
        // From the dialog's parent: the keyboard is applied there on device, not on the footer's own parent
        bottomPadding: root.padding + root.parent.SafeArea.margins.bottom
        rightButtons: ObjectModel {
            StatusFlatButton {
                objectName: "createPasswordCancelButton"
                text: qsTr("Cancel")
                enabled: !root.loading
                onClicked: root.close()
            }
            StatusButton {
                objectName: "createPasswordConfirmButton"
                text: qsTr("Confirm")
                enabled: form.ready
                interactive: !root.loading
                loading: root.loading
                onClicked: d.submit()
            }
        }
    }
}
