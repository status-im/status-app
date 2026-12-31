import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Controls.Validators

import utils
import "../controls"

Item {
    id: root

    property alias displayName: displayNameInput
    property alias bio: bioInput

    property string savedDisplayName
    property var checkDisplayNameDuplicate: null
    readonly property bool displayNameValid: !d.edited ||
        (displayNameInput.valid && (!d.needsDuplicateCheck ||
         (d.checkedName === displayNameInput.text && !d.duplicate)))

    QtObject {
        id: d

        readonly property bool edited: !displayNameInput.input.edit.readOnly &&
                                       displayNameInput.text !== root.savedDisplayName
        readonly property bool needsDuplicateCheck: edited && !!root.checkDisplayNameDuplicate
        property var checkedName: null
        property bool duplicate: false

        function scheduleDuplicateCheck() {
            checkedName = null
            if (needsDuplicateCheck && displayNameInput.valid)
                duplicateCheck.restart()
            else
                duplicateCheck.stop()
        }

        onNeedsDuplicateCheckChanged: scheduleDuplicateCheck()
    }

    onCheckDisplayNameDuplicateChanged: d.scheduleDuplicateCheck()

    Timer {
        id: duplicateCheck

        interval: 250
        onTriggered: {
            if (!d.needsDuplicateCheck || !displayNameInput.valid)
                return

            const name = displayNameInput.text
            d.duplicate = root.checkDisplayNameDuplicate(name)
            d.checkedName = name
        }
    }

    implicitHeight: layout.implicitHeight
    implicitWidth: layout.implicitWidth

    ColumnLayout {
        id: layout
        anchors.fill: parent

        spacing: 19 // by design

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StatusInput {
                id: displayNameInput
                objectName: "displayNameInput"

                Layout.fillWidth: true

                validationMode: StatusInput.ValidationMode.Always
                label: qsTr("Display name")
                placeholderText: qsTr("Display Name")
                charLimit: Constants.displayName.nameLengthMax
                errorMessageCmp.visible: d.edited && !valid && !!errorMessageCmp.text

                input.tabNavItem: bioInput.input.edit

                onTextChanged: d.scheduleDuplicateCheck()
                onValidChanged: d.scheduleDuplicateCheck()
            }

            StatusBaseText {
                Layout.fillWidth: true
                visible: d.needsDuplicateCheck && displayNameInput.valid &&
                         d.checkedName === displayNameInput.text && d.duplicate
                text: qsTr("This Display Name is already in use in one of your joined communities")
                font.pixelSize: Theme.tertiaryTextFontSize
                color: Theme.palette.dangerColor1
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignRight
            }
        }

        StatusInput {
            id: bioInput
            objectName: "bioInput"

            Layout.fillWidth: true
            Layout.topMargin: 5 // by design

            label: qsTr("Bio")
            placeholderText: qsTr("Tell us about yourself")
            input.maximumLength : 32767
            charLimit: 240
            multiline: true
            minimumHeight: 108
            maximumHeight: 108
            input.verticalAlignment: TextEdit.AlignTop
            validationMode: StatusInput.ValidationMode.Always
            validators: [
                StatusValidator {
                    name: "maxLengthValidator"
                    validate: function (t) { return t.length <= bioInput.charLimit}
                    errorMessage: qsTr("Bio can't be longer than %n character(s)", "", bioInput.charLimit)
                },
                StatusRegularExpressionValidator {
                    regularExpression: Constants.regularExpressions.textWithEmoji
                    errorMessage: qsTr("Invalid characters. Standard keyboard characters and emojis only.")
                }
            ]
            input.tabNavItem: displayNameInput.input.edit
        }
    }
}
