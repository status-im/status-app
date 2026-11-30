import QtQuick
import QtQuick.Layouts

import StatusQ.Components
import StatusQ.Controls
import StatusQ.Core.Theme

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

    signal shareOwnProfileRequested()
    signal startChatClicked()

    StatusNavigationPanelHeadline {
        Layout.fillWidth: true
        objectName: "ContactsColumnView_MessagesHeadline"
        text: qsTr("Messages")
    }

    StatusToolBarButton {
        objectName: "shareProfileButton"
        icon.name: "add-contact"
        tooltip.text: qsTr("Invite contacts")
        onClicked: root.shareOwnProfileRequested()
    }

    StatusToolBarButton {
        objectName: "startChatButton"
        icon.name: "chat-commands"
        checkable: true
        checked: root.createChatOpened
        tooltip.text: qsTr("Start chat")
        onClicked: root.startChatClicked()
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
