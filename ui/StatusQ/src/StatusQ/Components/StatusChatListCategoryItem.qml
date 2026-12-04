import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Components

Control {
    id: root

    implicitWidth: 288
    implicitHeight: 34

    horizontalPadding: Math.max(Theme.halfPadding, 8)

    property string text
    property bool opened: true
    property bool highlighted: false
    property bool showActionButtons: false
    property bool showMenuButton: showActionButtons
    property bool showAddButton: showActionButtons
    property bool hasUnreadMessages: false
    property bool muted: false
    property alias addButton: addButton
    property alias menuButton: menuButton
    property alias toggleButton: toggleButton
    property int cursorShape: Qt.PointingHandCursor

    signal clicked(var mouse)
    signal addButtonClicked(var mouse)
    signal menuButtonClicked(var mouse)
    signal toggleButtonClicked(var mouse)

    background: Rectangle {
        color: (hoverHandler.hovered || root.highlighted) ? Theme.palette.baseColor2 : "transparent"
        radius: Theme.radius
    }

    contentItem: RowLayout {
        HoverHandler {
            id: hoverHandler
            cursorShape: root.cursorShape
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: Math.max(categoryName.implicitHeight, toggleButton.height)

            StatusBaseText {
                id: categoryName
                objectName: "categoryItemName"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - toggleButton.width - toggleButton.labelSpacing)
                font.weight: root.hasUnreadMessages ? Font.Bold : Font.Medium
                elide: Text.ElideRight
                color: {
                    if (root.muted && !hoverHandler.hovered && !root.highlighted) {
                        return Theme.palette.directColor5
                    }
                    if (root.hasUnreadMessages || root.highlighted || hoverHandler.hovered) {
                        return Theme.palette.directColor1
                    }
                    return Theme.palette.directColor2
                }

                text: root.text
            }

            StatusChatListCollapseButton {
                id: toggleButton
                objectName: "categoryItemButtonToggle"
                readonly property real labelSpacing: Theme.smallPadding / 2
                x: Math.min(categoryName.contentWidth, categoryName.width) + labelSpacing
                anchors.verticalCenter: parent.verticalCenter
                opened: root.opened
                icon.color: categoryName.color
                onClicked: mouse => root.toggleButtonClicked(mouse)
            }
        }
        Row {
            spacing: 1
            StatusChatListCategoryItemButton {
                id: addButton
                objectName: "categoryItemButtonAdd"
                icon.name: "add"
                visible: (root.showAddButton && (hoverHandler.hovered || root.highlighted))
                onClicked: mouse => root.addButtonClicked(mouse)
                tooltip.text: qsTr("Add channel inside category")
            }
            StatusChatListCategoryItemButton {
                id: menuButton
                objectName: "categoryItemButtonMore"
                icon.name: "more"
                visible: (root.showMenuButton && (hoverHandler.hovered || root.highlighted))
                onClicked: mouse => root.menuButtonClicked(mouse)
                tooltip.text: qsTr("More")
            }
        }
    }
}

