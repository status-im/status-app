import QtQuick

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls

StatusTextField {
    property bool showClearButton: text.length > 0
    property string iconName: "search"
    readonly property bool valid: acceptableInput

    placeholderText: qsTr("Search")

    leftPadding: Theme.halfPadding + searchIcon.width + searchIcon.anchors.leftMargin
    rightPadding: Theme.halfPadding + (clearButton.visible ? clearButton.width + clearButton.anchors.rightMargin : 0)

    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
    EnterKey.type: Qt.EnterKeySearch

    StatusIcon {
        id: searchIcon
        height: parent.height/2
        width: height
        anchors.left: parent.left
        anchors.leftMargin: Theme.halfPadding
        anchors.verticalCenter: parent.verticalCenter
        icon: parent.iconName
        color: parent.activeFocus ? Theme.palette.directColor1 : Theme.palette.baseColor1
        Behavior on color { ColorAnimation { duration: ThemeUtils.AnimationDuration.Fast } }
    }

    StatusClearButton {
        id: clearButton
        objectName: "searchBoxClearButton"
        height: parent.height/2
        width: height
        anchors.right: parent.right
        anchors.rightMargin: Theme.halfPadding
        anchors.verticalCenter: parent.verticalCenter
        visible: parent.showClearButton && !!parent.text
        onClicked: {
            parent.forceActiveFocus()
            parent.clear()
        }
    }
}
