import QtQuick

import utils

import AppLayouts.Chat.panels

Item {
    id: root

    MessagesListHeader {
        Tracer {}
        anchors.centerIn: parent
        width: 400
        onSearchCheckedChanged: console.info("MessagesListHeader::onSearchCheckedChanged:", searchChecked)
        onStartChatClicked: console.info("MessagesListHeader::onStartChatClicked")
        onConnectOrFindRequested: console.info("MessagesListHeader::onConnectOrFindRequested")
        onInviteToStatusRequested: console.info("MessagesListHeader::onInviteToStatusRequested")
        onChatToBotRequested: console.info("MessagesListHeader::onChatToBotRequested")
    }
}

// category: Panels
// status: good
