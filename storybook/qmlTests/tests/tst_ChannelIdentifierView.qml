import QtQuick
import QtTest

import utils
import shared.views.chat

Item {
    id: root
    width: 400
    height: 300

    Component {
        id: viewComponent

        ChannelIdentifierView {
            width: 360
        }
    }

    TestCase {
        name: "ChannelIdentifierView"
        when: windowShown

        function descriptionText(chatType, chatName) {
            const view = createTemporaryObject(viewComponent, root, {
                chatType: chatType,
                chatName: chatName
            })
            verify(!!view)
            const desc = findChild(view, "channelIdentifierDescriptionText")
            verify(!!desc)
            return desc.text
        }

        function test_privateGroupWelcomeMessage() {
            const chatName = "Alpha&Beta"
            const text = descriptionText(Constants.chatType.privateGroupChat, chatName)
            verify(text.startsWith("Welcome to the beginning of the "))
            verify(text.endsWith(" group!"))
            verify(text.indexOf(chatName) >= 0)
        }

        function test_oneToOneHasNoGroupWelcomeSuffix() {
            const text = descriptionText(Constants.chatType.oneToOne, "Alpha&Beta")
            verify(!text.endsWith(" group!"))
        }

        function identifier(props) {
            const view = createTemporaryObject(viewComponent, root, props)
            verify(!!view)
            return view
        }

        function test_selfChatShowsYouAndPrivateCopy() {
            const view = identifier({
                chatType: Constants.chatType.oneToOne,
                chatName: "Ada",
                isSelfChat: true
            })
            const name = findChild(view, "channelIdentifierNameText")
            const desc = findChild(view, "channelIdentifierDescriptionText")
            verify(!!name)
            verify(!!desc)
            compare(name.text, "Ada (You)")
            compare(desc.text, "This is a private chat with yourself. Only you can read the messages you send here.")
        }

        function test_oneToOneKeepsThePeerCopy() {
            const view = identifier({
                chatType: Constants.chatType.oneToOne,
                chatName: "Ada",
                isSelfChat: false
            })
            const name = findChild(view, "channelIdentifierNameText")
            const desc = findChild(view, "channelIdentifierDescriptionText")
            verify(!!name)
            verify(!!desc)
            compare(name.text, "Ada")
            verify(desc.text.indexOf("Ada") >= 0)
            verify(desc.text.indexOf("yourself") < 0)
        }
    }
}
