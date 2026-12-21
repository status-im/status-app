import QtQuick
import QtTest

import StatusQ.Core.Theme

import AppLayouts.Chat.panels

Item {
    id: root
    width: 800
    height: 800

    Component {
        id: panelComponent
        EmptyChatPanel {
            anchors.fill: parent
        }
    }

    Item {
        id: phone
        width: 360
        height: 640
    }

    Item {
        id: tightPaddingPhone
        width: 360
        height: 800
        Theme.padding: Theme.defaultPadding * ThemeUtils.paddingFactorXXS
    }

    Item {
        id: sidewaysPhone
        width: 844
        height: 390
    }

    TestCase {
        name: "EmptyChatPanel"
        when: windowShown

        readonly property var signalNames: [
            "inviteToStatusRequested", "connectOrFindRequested", "supportBotChatRequested",
            "selfNotesRequested", "termsOfUseRequested", "privacyPolicyRequested"
        ]

        function createPanel(parent = root) {
            const panel = createTemporaryObject(panelComponent, parent)
            verify(!!panel)
            waitForRendering(panel)
            return panel
        }

        function spyAll(panel) {
            const spies = {}
            for (const name of signalNames)
                spies[name] = createTemporaryObject(spyComponent, root, { target: panel, signalName: name })
            return spies
        }

        function compareEmitted(spies, expected) {
            for (const name of signalNames)
                compare(spies[name].count, name === expected ? 1 : 0, name)
        }

        Component {
            id: spyComponent
            SignalSpy {}
        }

        function test_tiles_data() {
            return [
                { tag: "invite", tile: "inviteToStatusTile", signalName: "inviteToStatusRequested",
                  title: "Invite to Status", subTitle: "Invite people to join you on Status",
                  icon: "add-contact", tinted: true },
                { tag: "connect", tile: "connectOrFindTile", signalName: "connectOrFindRequested",
                  title: "Connect or find user", subTitle: "Connect to or find a user already on Status",
                  icon: "search", tinted: true },
                { tag: "bot", tile: "chatToBotTile", signalName: "supportBotChatRequested",
                  title: "Chat to Status team bot", subTitle: "Get welcome messages, tips, or share feedback",
                  icon: "status-flat", tinted: false },
                { tag: "notes", tile: "selfNotesTile", signalName: "selfNotesRequested",
                  title: "Start self-notes",
                  subTitle: "A space for your notes, links, ideas, synced across devices",
                  icon: "file", tinted: false },
            ]
        }

        function test_tiles(data) {
            const panel = createPanel()
            const tile = findChild(panel, data.tile)
            verify(!!tile)
            compare(tile.text, data.title)
            compare(tile.subTitle, data.subTitle)
            compare(tile.icon.name, data.icon)
            compare(tile.tinted, data.tinted)
            compare(tile.background.border.width, data.tinted ? 0 : 1)
            compare(tile.Accessible.name, data.title)
            verify(tile.height >= 70)

            const spies = spyAll(panel)
            mouseClick(tile)
            compareEmitted(spies, data.signalName)
        }

        function test_tileKeys_data() {
            return [
                { tag: "space", key: Qt.Key_Space },
                { tag: "return", key: Qt.Key_Return },
                { tag: "enter", key: Qt.Key_Enter },
            ]
        }

        function test_tileKeys(data) {
            const panel = createPanel()
            const tile = findChild(panel, "connectOrFindTile")
            const spies = spyAll(panel)
            tile.forceActiveFocus()
            verify(tile.activeFocus)
            keyClick(data.key)
            compareEmitted(spies, "connectOrFindRequested")
        }

        function test_tilesOrder() {
            const panel = createPanel()
            const names = ["inviteToStatusTile", "connectOrFindTile", "chatToBotTile", "selfNotesTile"]
            const tops = names.map(name => findChild(panel, name).mapToItem(panel, 0, 0).y)
            for (let i = 1; i < tops.length; i++)
                verify(tops[i] > tops[i - 1], names[i])
        }

        function test_termsLinks_data() {
            return [
                { tag: "terms", link: "#terms", signalName: "termsOfUseRequested" },
                { tag: "privacy", link: "#privacy", signalName: "privacyPolicyRequested" },
            ]
        }

        function test_termsLinks(data) {
            const panel = createPanel()
            const spies = spyAll(panel)
            findChild(panel, "termsText").linkActivated(data.link)
            compareEmitted(spies, data.signalName)
        }

        function test_headline() {
            const panel = createPanel()
            compare(findChild(panel, "headlineText").text, "Start your\nprivate chat on Status")
            compare(findChild(panel, "subtitleText").text,
                    "End-to-end encrypted. On a decentralised messaging network run by its users. "
                    + "No ads, no tracking, no data collection")
        }

        function test_columnIsCentredAndCapped() {
            const panel = createPanel()
            const tile = findChild(panel, "inviteToStatusTile")
            compare(tile.width, 328)
            compare(tile.mapToItem(panel, 0, 0).x, (panel.width - 328) / 2)
        }

        function test_spacingIgnoresThePaddingFactor() {
            const panel = createPanel(tightPaddingPhone)
            const rectOf = name => {
                const item = findChild(panel, name)
                return item.mapToItem(panel, 0, 0, item.width, item.height)
            }
            const invite = rectOf("inviteToStatusTile")
            const connect = rectOf("connectOrFindTile")
            const bot = rectOf("chatToBotTile")
            compare(invite.x, 16)
            compare(invite.width, 328)
            compare(connect.y - (invite.y + invite.height), 8)
            compare(bot.y - (connect.y + connect.height), 20)
            compare(findChild(panel, "inviteToStatusTile").padding, 8)
        }

        function test_contentFillsATallPanel() {
            const panel = createPanel()
            const content = findChild(panel, "emptyChatPanelImage").parent
            compare(content.mapToItem(panel, 0, 0, content.width, content.height),
                    Qt.rect(0, 0, panel.width, panel.height))
        }

        function test_nothingIsClippedOnAShortPhone() {
            const panel = createPanel(phone)
            const logo = findChild(panel, "emptyChatPanelImage")
            verify(logo.height < 110, "logo did not shrink: " + logo.height)

            let previousBottom = 0
            const names = ["emptyChatPanelImage", "headlineText", "subtitleText", "inviteToStatusTile",
                           "connectOrFindTile", "chatToBotTile", "selfNotesTile", "termsText"]
            for (const name of names) {
                const item = findChild(panel, name)
                const rect = item.mapToItem(panel, 0, 0, item.width, item.height)
                verify(rect.x >= 0 && rect.x + rect.width <= panel.width, name + " sticks out sideways")
                verify(rect.y >= previousBottom, name + " overlaps the item above")
                previousBottom = rect.y + rect.height
            }
            verify(previousBottom <= panel.height, "content is taller than the panel")
            for (const name of ["headlineText", "subtitleText", "termsText"])
                verify(!findChild(panel, name).truncated, name)
            compare(panel.flickable.contentHeight, panel.height)
        }

        function test_aPanelShorterThanThePageScrolls() {
            const panel = createPanel(sidewaysPhone)
            compare(findChild(panel, "emptyChatPanelImage").height, 56)
            const flickable = panel.flickable
            verify(flickable.contentHeight > flickable.height)

            const terms = findChild(panel, "termsText")
            const termsBottom = () => terms.mapToItem(panel, 0, terms.height).y
            verify(termsBottom() > panel.height)
            flickable.contentY = flickable.contentHeight - flickable.height
            verify(termsBottom() <= panel.height)

            const spies = spyAll(panel)
            mouseClick(findChild(panel, "selfNotesTile"))
            compareEmitted(spies, "selfNotesRequested")
        }
    }
}
