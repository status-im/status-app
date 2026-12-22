import QtQuick

import StatusQ.Core.Theme

import Storybook

import AppLayouts.Chat.panels

import utils

Item {
    id: root

    Rectangle {
        anchors.fill: parent
        color: Theme.palette.background

        EmptyChatPanel {
            Tracer {}
            width: Math.min(480, parent.width)
            height: parent.height
            anchors.horizontalCenter: parent.horizontalCenter
            onShareChatKeyClicked: console.info("EmptyChatPanel::onShareChatKeyClicked")
            onSupportBotChatRequested: console.info("EmptyChatPanel::onSupportBotChatRequested")
            onTermsOfUseRequested: console.info("EmptyChatPanel::onTermsOfUseRequested")
            onPrivacyPolicyRequested: console.info("EmptyChatPanel::onPrivacyPolicyRequested")
        }
    }
}

// category: Panels
// status: good
