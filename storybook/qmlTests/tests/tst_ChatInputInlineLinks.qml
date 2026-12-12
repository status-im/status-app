import QtQuick
import QtTest

import shared.status
import utils

import AppLayouts.Chat.controls
import AppLayouts.Chat.stores as ChatStores

import "helpers"

/*
 The chat column resolves the Status links in its input, and the input shows
 the resolved ones as links. A link is sent as the link it stands for.
*/
Item {
    id: root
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
            // Code queued with Qt.callLater must not run on a view torn down
            // in the meantime (a chat or section switch).
            failOnWarning(/QQmlVMEMetaObject: Internal error|exception occurred during delayed function evaluation/)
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

    // ChatInputInlineLinks on its own, as the thread, share and new chat
    // inputs use it.
    Component {
        id: helperComponent

        Item {
            readonly property alias input: helperInput
            readonly property alias links: helperLinks

            width: 600
            height: 200

            StatusChatInput {
                id: helperInput
                width: parent.width
            }

            ChatInputInlineLinks {
                id: helperLinks
                chatInput: helperInput
                // Resolves every Status link as the #general channel of Status.
                messageStore: ChatStores.MessageStore {
                    function parseInlineLink(url) {
                        return {url, kind: "channel", communityId: "0x03c", communityName: "Status",
                                chatId: "0x03cgeneral", chatName: "general"}
                    }
                    function resolveInlineLink(target) { return target }
                }
            }
        }
    }

    TestCase {
        name: "ChatInputInlineLinksHelper"
        when: windowShown

        readonly property string url: "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"

        function test_enablesInlineLinks() {
            const item = createTemporaryObject(helperComponent, root)
            verify(item.input.textInput.inlineLinksEnabled)
        }

        function test_resolverOnlyWithALink() {
            const item = createTemporaryObject(helperComponent, root)
            item.input.setText("plain text")
            wait(400)
            verify(!item.links.resolver.active, "no link to resolve")

            item.input.setText("See " + url + " now")
            tryVerify(() => item.links.resolver.active, 2000)
            compare(item.links.resolver.item.urls, [url])
        }

        function test_resolvedLinkShowsAsInlineLink() {
            const item = createTemporaryObject(helperComponent, root)
            const textInput = item.input.textInput
            item.input.setText("See " + url + " now")
            tryVerify(() => textInput.inlineLinksModel.rowCount() === 1, 2000)
            compare(item.input.getTextWithPublicKeys(), "See " + url + " now")
        }

        function replyText(item) {
            return findChild(item.input, "statusChatInputReplyText")
        }

        // The message replied to shows its Status links as inline links in
        // the reply preview, resolved apart from the input's.
        function test_replyPreviewShowsInlineLinks() {
            const item = createTemporaryObject(helperComponent, root)
            item.input.showReplyArea("Bob", "", "red", "See " + url + " now", {}, 0)
            verify(item.input.isReply)
            compare(item.links.replyResolver.urls, [url])
            tryVerify(() => item.links.replyResolver.active)
            compare(item.links.replyResolver.item.urls, [url])
            tryCompare(replyText(item), "text", "Bob See Status \u203a # general now")
            verify(!item.links.resolver.active, "the input itself holds no link")
            compare(item.input.getTextWithPublicKeys(), "")

            // Gone with the reply.
            item.input.resetReplyArea()
            verify(!item.links.replyResolver.active)
        }

        function test_replyPreviewWithoutLinks() {
            const item = createTemporaryObject(helperComponent, root)
            item.input.showReplyArea("Bob", "", "red", "plain **text**", {}, 0)
            verify(!item.links.replyResolver.active)
            compare(replyText(item).text, "Bob plain text")
        }

        function test_replyPreviewMention() {
            const item = createTemporaryObject(helperComponent, root)
            const key = "0x04" + "b2".repeat(64)
            item.input.showReplyArea("Bob", "", "red", "@" + key + " see " + url, {[key]: "Alice"}, 0)
            tryCompare(replyText(item), "text", "Bob @Alice see Status \u203a # general")
        }

        function test_replyPreviewSticker() {
            const item = createTemporaryObject(helperComponent, root)
            item.input.showReplyArea("Bob", "", "red", url, {}, Constants.messageContentType.stickerType,
                                     "", "", 0, {})
            verify(!item.links.replyResolver.active)
            compare(replyText(item).text, "Bob Sticker")
        }

        function test_refreshTakesLinksInAtOnce() {
            const item = createTemporaryObject(helperComponent, root)
            item.input.textInput.loadText("See " + url, {})
            item.links.refresh()
            compare(item.links.urls, [url])
        }
    }
}
