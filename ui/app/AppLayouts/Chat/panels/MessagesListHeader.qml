import QtQuick
import QtQuick.Layouts

import StatusQ.Components
import StatusQ.Controls
import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Theme
import StatusQ.Popups

// The Messages list headline row: title + invite / start-chat / search buttons.
// Used by ContactsColumnView and, in disabled form, by the section loading
// skeleton so the real header shows while the section incubates.
RowLayout {
    id: root

    property bool createChatOpened: false
    property alias searchChecked: searchBtn.checked
    // Search only acts on the loaded chat list; disabled while the section loads
    property alias searchEnabled: searchBtn.enabled
    property bool searchVisible: true
    property bool connectOrFindVisible: true

    signal startChatClicked()
    signal connectOrFindRequested()
    signal inviteToStatusRequested()
    signal chatToBotRequested()

    StatusNavigationPanelHeadline {
        Layout.fillWidth: true
        objectName: "ContactsColumnView_MessagesHeadline"
        text: qsTr("Messenger")
    }

    StatusToolBarButton {
        id: menuButton
        objectName: "addMenuButton"
        focusPolicy: SQUtils.Utils.isMobile ? Qt.NoFocus : Qt.StrongFocus
        icon.name: "add-circle"
        highlighted: menu?.opened ?? false
        tooltip.text: qsTr("Add...")
        tooltip.enabled: !highlighted
        readonly property StatusMenu menu: menuLoader.status === Loader.Ready
                                           ? menuLoader.item as StatusMenu : null
        Accessible.onPressAction: menuButton.clicked(null)
        Keys.onSpacePressed: menuButton.clicked(null)
        onClicked: {
            menuLoader.active = true
            if (menuButton.menu)
                menuButton.menu.popup(-menuButton.menu.width + menuButton.width, menuButton.height + 4)
        }

        Loader {
            id: menuLoader
            active: false
            sourceComponent: StatusMenu {
                objectName: "addContextMenu"
                StatusAction {
                    objectName: "startChatButton"
                    icon.name: "chat"
                    checked: root.createChatOpened
                    text: qsTr("New chat")
                    onTriggered: root.startChatClicked()
                }
                StatusAction {
                    objectName: "connectOrFindButton"
                    enabled: root.connectOrFindVisible
                    icon.name: "search"
                    text: qsTr("Connect or find user")
                    onTriggered: root.connectOrFindRequested()
                }
                StatusAction {
                    objectName: "inviteButton"
                    icon.name: "add-contact"
                    text: qsTr("Invite to Status")
                    onTriggered: root.inviteToStatusRequested()
                }
                StatusAction {
                    objectName: "chatToBotButton"
                    icon.name: "status-flat"
                    text: qsTr("Chat to Status bot")
                    onTriggered: root.chatToBotRequested()
                }
            }
        }
    }

    StatusToolBarButton {
        id: searchBtn
        objectName: "searchButton"
        icon.name: "search"
        tooltip.text: qsTr("Search")
        checkable: true
        visible: root.searchVisible
    }
}
