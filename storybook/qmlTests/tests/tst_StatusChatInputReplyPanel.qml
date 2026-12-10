import QtQuick
import QtTest

import StatusQ

import shared.status

/*
 The preview of the message being replied to, above the chat input. It shows
 the message as the quote of a reply in the chat does: Status links as inline
 links, mentions as names, on at most three lines, with the sender's name
 first and what else the message holds (images, a sticker) last.
*/
Item {
    id: root
    width: 800
    height: 400

    Component {
        id: panelComponent

        StatusChatInputReplyPanel {
            width: 500
            nameText: "Mr Pink"
        }
    }

    TestCase {
        name: "StatusChatInputReplyPanel"
        when: windowShown

        readonly property string communityUrl: "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
        readonly property string channelUrl: "https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
        readonly property string profileUrl: "https://status.app/u/CwyACgoKCEFsaWNlIEIDAQ==#zQ3shUeGm5mRcsTqWEdNkR6JZ7jrEEpBG1JyfYB5ZcQhhy9iV"
        readonly property string threadUrl: "https://status.app/cc/G-EAAAh?thread-id=0x7a1b#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
        readonly property string alicePubKey: "0x04" + "a1".repeat(64)

        // What the resolver hands over for the links above.
        readonly property var links: ({
            [communityUrl]: {title: "Status", path: [], trailingIcons: []},
            [channelUrl]: {title: "Status", path: [{text: "# general"}], trailingIcons: []},
            [profileUrl]: {title: "Alice", image: ""},
            [threadUrl]: {title: "Status", path: [{text: "# general"}, {text: "Release plan", icon: "thread"}],
                          trailingIcons: []}
        })

        function createPanel(properties) {
            const panel = createTemporaryObject(panelComponent, root, properties)
            verify(!!panel)
            return panel
        }

        function textItem(panel) {
            const item = findChild(panel, "statusChatInputReplyText")
            verify(!!item)
            return item
        }

        function test_plainText() {
            const panel = createPanel({messageText: "Hello **world**"})
            compare(textItem(panel).text, "Mr Pink Hello world")
            compare(textItem(panel).segments[0].text, "Mr Pink")
            verify(textItem(panel).segments[0].bold)
        }

        function test_statusLinksShowAsInlineLinks_data() {
            return [
                {tag: "community", url: communityUrl, label: "Status", icons: 1},
                {tag: "channel", url: channelUrl, label: "Status › # general", icons: 1},
                {tag: "profile", url: profileUrl, label: "Alice", icons: 1},
                {tag: "thread", url: threadUrl, label: "Status › # general › Release plan", icons: 2}
            ]
        }

        function test_statusLinksShowAsInlineLinks(data) {
            const panel = createPanel({messageText: `See ${data.url} now`, inlineLinks: links})
            const item = textItem(panel)
            compare(item.text, `Mr Pink See ${data.label} now`)
            verify(!item.displayedText.includes("status.app"))
            tryCompare(item, "inlineIconCount", data.icons)
            const link = item.segments.find(segment => segment.href === data.url)
            verify(link.mention)
            compare(link.copyText, data.url)
            // Its avatar is placed in the text.
            tryVerify(() => !!findChild(item, "inlineLinkAvatar"))
        }

        function test_unresolvedLinksStayUrls() {
            const panel = createPanel({messageText: `See ${communityUrl} now`})
            compare(textItem(panel).text, `Mr Pink See ${communityUrl} now`)
            compare(textItem(panel).inlineIconCount, 0)
        }

        function test_otherLinksStayUrls() {
            const panel = createPanel({messageText: `See https://example.com and ${communityUrl}`, inlineLinks: links})
            compare(textItem(panel).text, "Mr Pink See https://example.com and Status")
        }

        function test_labelledAndCodeLinksStayAsTheyAre() {
            const panel = createPanel({messageText: `[docs](${communityUrl}) \`${channelUrl}\``, inlineLinks: links})
            compare(textItem(panel).text, `Mr Pink docs ${channelUrl}`)
            compare(textItem(panel).inlineIconCount, 0)
        }

        function test_multipleLinks() {
            const panel = createPanel({messageText: `${communityUrl} and ${channelUrl} and ${communityUrl}`,
                                       inlineLinks: links})
            compare(textItem(panel).text, "Mr Pink Status and Status › # general and Status")
            tryCompare(textItem(panel), "inlineIconCount", 3)
        }

        function test_linkOnlyMessage() {
            const panel = createPanel({messageText: threadUrl, inlineLinks: links})
            compare(textItem(panel).text, "Mr Pink Status › # general › Release plan")
            tryCompare(textItem(panel), "inlineIconCount", 2)
        }

        function test_mentionShowsTheName() {
            const panel = createPanel({messageText: `@${alicePubKey} look`,
                                       mentionsMap: {[alicePubKey]: "Alice"}})
            compare(textItem(panel).text, "Mr Pink @Alice look")
            verify(textItem(panel).segments.some(segment => segment.mention && segment.text === "@Alice"))
        }

        function test_nameIsNotMarkup() {
            const panel = createPanel({nameText: "<b>Bob</b>", messageText: "hi"})
            compare(textItem(panel).text, "<b>Bob</b> hi")
        }

        function test_extraContent() {
            const panel = createPanel({messageText: "Look", extraContentText: "2 Images"})
            compare(textItem(panel).text, "Mr Pink Look 2 Images")
            // Only images or a sticker.
            panel.messageText = ""
            compare(textItem(panel).text, "Mr Pink 2 Images")
        }

        // A long message is elided on its third line. The name and the extra
        // content stay.
        function test_longTextIsElided() {
            const panel = createPanel({width: 300, extraContentText: "2 Images", inlineLinks: links,
                                       messageText: "A really long message. ".repeat(10)
                                                    + `${communityUrl} ${channelUrl} ${threadUrl}`})
            const item = textItem(panel)
            verify(item.truncated)
            verify(item.displayedText.startsWith("Mr Pink A really"))
            verify(item.displayedText.endsWith("… 2 Images"), item.displayedText)
            // Links past the cut have no icons.
            compare(item.inlineIconCount, 0)
            const oneLine = createPanel({messageText: "Hi"})
            verify(panel.implicitHeight > oneLine.implicitHeight)

            // Wide enough for all of it.
            panel.width = 3000
            verify(!item.truncated)
            tryCompare(item, "inlineIconCount", 4)
        }

        function test_linksResolvedLater() {
            const panel = createPanel({messageText: `See ${communityUrl}`})
            compare(textItem(panel).text, `Mr Pink See ${communityUrl}`)
            panel.inlineLinks = links
            compare(textItem(panel).text, "Mr Pink See Status")
            panel.inlineLinks = {}
            compare(textItem(panel).text, `Mr Pink See ${communityUrl}`)
        }
    }
}
