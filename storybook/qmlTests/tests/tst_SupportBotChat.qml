import QtQuick
import QtTest

import mainui
import utils

Item {
    id: root
    width: 400
    height: 300

    readonly property string currentBotKey: "0xcurrentbot"

    SupportBotChat {
        id: supportBotChat
    }

    SignalSpy {
        id: contactSpy
        target: Global
        signalName: "openContactRequestPopupWithDefaultMessage"
    }

    TestCase {
        name: "SupportBotChat"
        when: windowShown

        property var joinCalls: []

        function init() {
            joinCalls = []
            contactSpy.clear()
        }

        function joinPrivateChat(publicKey) {
            joinCalls.push(publicKey)
        }

        function test_missingKeyDoesNothing() {
            supportBotChat.go("", false, true, joinPrivateChat)
            compare(joinCalls.length, 0)
            compare(contactSpy.count, 0)
        }

        function test_existingConversationOpensTheCurrentBotChat() {
            supportBotChat.go(root.currentBotKey, true, false, joinPrivateChat)
            compare(joinCalls, [root.currentBotKey])
            compare(contactSpy.count, 0)
        }

        function test_freshProfileAsksForAContactRequestWithWelcomeIntro() {
            supportBotChat.go(root.currentBotKey, false, true, joinPrivateChat)
            compare(contactSpy.count, 1)
            compare(contactSpy.signalArguments[0][0], root.currentBotKey)
            compare(contactSpy.signalArguments[0][2], supportBotChat.introMessage(true))
            compare(contactSpy.signalArguments[0][3], false)
            verify(supportBotChat.introMessage(true).indexOf("welcome messages") >= 0)
        }

        function test_existingProfileAsksForAContactRequestWithUpdatesIntro() {
            supportBotChat.go(root.currentBotKey, false, false, joinPrivateChat)
            compare(contactSpy.count, 1)
            compare(contactSpy.signalArguments[0][2], supportBotChat.introMessage(false))
            verify(supportBotChat.introMessage(false).indexOf("Status updates") >= 0)
        }
    }
}
