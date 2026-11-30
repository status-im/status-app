import QtQuick
import QtTest

import "helpers"

/*
 The chat column resolves the Status links in its input, and the input shows
 the resolved ones as links. A link is sent as the link it stands for.
*/
Item {
    width: 1000
    height: 700

    CommunityChatSectionHarness {
        id: harness
        anchors.fill: parent
    }

    TestCase {
        name: "ChatInputInlineLinks"
        when: windowShown

        readonly property string url: "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
        property var column: null
        property var input: null

        function init() {
            harness.mock.joined = true
            harness.mock.membersCount = 5
            harness.mock.categoriesCount = 1
            harness.mock.channelsPerCategory = 1
            harness.mock.messagesPerChannel = 2
            harness.mock.install()
            // A draft to recognise the chat's state by once the input shows it.
            harness.mock.d.contentModuleFor(harness.mock.activeChatId)
                    .inputAreaModule.preservedProperties.text = "loaded"

            harness.loader.active = true
            const loader = harness.loader.item
            tryVerify(() => loader.status === Loader.Ready, 120000)
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            column = harness.findChildByTypePrefix(view.centerPanel, "ChatColumnView")
            verify(!!column)
            input = harness.findChildByTypePrefix(column, "StatusChatInput")
            verify(!!input)
            tryVerify(() => input.enabled, 5000)
            // The input takes the chat's state a turn after the column gets
            // the chat, which can come after the section is ready: until
            // then, what is typed is replaced by the chat's draft.
            tryVerify(() => input.getTextWithPublicKeys() === "loaded", 5000, "the input shows the chat")
            input.setText("")
        }

        function cleanup() {
            if (column)
                column.rootStore.sendMessageHandler = null
            harness.loader.active = false
            harness.mock.uninstall()
            column = input = null
        }

        function resolverLoader() {
            return findChild(column, "chatInputLinkResolver")
        }

        function test_resolverOnlyWithALink() {
            input.setText("plain text")
            wait(400)
            verify(!resolverLoader().active, "no link to resolve")

            input.setText("See " + url + " now")
            tryVerify(() => resolverLoader().active, 2000)
            compare(resolverLoader().item.urls, [url])
        }

        function test_inlineLinkIsSentAsItsLink() {
            const textInput = input.textInput
            // What the resolver hands over once it resolves the link.
            textInput.inlineLinks = {[url]: {title: "Status", path: [{text: "# general"}], trailingIcons: []}}
            input.setText("See " + url + " now")
            textInput.cursorPosition = 0
            tryVerify(() => textInput.inlineLinksModel.rowCount() === 1)
            verify(textInput.text.includes(String.fromCharCode(0xFFFC)))
            compare(input.getTextWithPublicKeys(), "See " + url + " now")

            const sent = []
            column.rootStore.sendMessageHandler = (chatId, text) => {
                sent.push(text)
                return true
            }
            input.sendMessageRequested(false, "", false)
            compare(sent, ["See " + url + " now"])
        }
    }
}
