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
            onInviteToStatusRequested: console.info("EmptyChatPanel::onInviteToStatusRequested")
            onConnectOrFindRequested: console.info("EmptyChatPanel::onConnectOrFindRequested")
            onSupportBotChatRequested: console.info("EmptyChatPanel::onSupportBotChatRequested")
            onSelfNotesRequested: console.info("EmptyChatPanel::onSelfNotesRequested")
            onTermsOfUseRequested: console.info("EmptyChatPanel::onTermsOfUseRequested")
            onPrivacyPolicyRequested: console.info("EmptyChatPanel::onPrivacyPolicyRequested")
        }
    }
}

// category: Panels
// status: good
