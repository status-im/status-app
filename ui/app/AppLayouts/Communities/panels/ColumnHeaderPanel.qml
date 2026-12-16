import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls

import utils

Control {
    id: root

    property string name
    property int membersCount
    property url image
    property color color
    property bool amISectionAdmin
    property alias searchActive: searchButton.checked

    signal infoButtonClicked
    signal communityMenuRequested(Item button)

    padding: Theme.halfPadding
    rightPadding: Theme.padding
    topPadding: Theme.smallPadding

    contentItem: RowLayout {
        StatusChatInfoButton {
            objectName: "communityHeaderButton"
            Layout.fillWidth: true
            title: root.name
            subTitle: qsTr("%n member(s)", "", root.membersCount)
            asset.name: root.image
            asset.color: root.color
            asset.isImage: true
            type: StatusChatInfoButton.Type.OneToOneChat
            hoverEnabled: root.amISectionAdmin
            onClicked: if(root.amISectionAdmin) root.infoButtonClicked()
        }

        StatusToolBarButton {
            id: searchButton
            objectName: "searchButton"
            icon.name: "search"
            checkable: true
            checked: false
            tooltip.text: qsTr("Search")
        }

        StatusToolBarButton {
            objectName: "communityMenuButton"
            icon.name: "more-v"
            tooltip.text: qsTr("Community menu")
            onClicked: root.communityMenuRequested(this)
        }
    }
}
