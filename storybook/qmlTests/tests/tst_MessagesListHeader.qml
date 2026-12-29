import QtQuick
import QtTest

import AppLayouts.Chat.panels

Item {
    id: root
    width: 500
    height: 120

    Component {
        id: headerComponent
        MessagesListHeader {
            width: parent.width
        }
    }

    TestCase {
        name: "MessagesListHeader"
        when: windowShown

        function openAddMenu(header) {
            mouseClick(findChild(header, "addMenuButton"))
            const menu = findChild(header, "addContextMenu")
            tryVerify(() => !!menu && menu.visible)
            return menu
        }

        function test_messagesHeadlineIsVisible() {
            const header = createTemporaryObject(headerComponent, root)
            const headline = findChild(header, "ContactsColumnView_MessagesHeadline")
            verify(!!headline)
            compare(headline.text, "Messenger")
        }

        function test_addMenuEmitsStartChatClicked() {
            const header = createTemporaryObject(headerComponent, root)
            const spy = createTemporaryQmlObject("import QtTest; SignalSpy {}", root)
            spy.target = header
            spy.signalName = "startChatClicked"

            const menu = openAddMenu(header)
            findChild(menu, "startChatButton").triggered()
            compare(spy.count, 1)
        }

        function test_addMenuActions_data() {
            return [
                { tag: "connect", objectName: "connectOrFindButton", text: "Connect or find user",
                  signalName: "connectOrFindRequested" },
                { tag: "invite", objectName: "inviteButton", text: "Invite to Status",
                  signalName: "inviteToStatusRequested" },
                { tag: "bot", objectName: "chatToBotButton", text: "Chat to Status bot",
                  signalName: "chatToBotRequested" },
            ]
        }

        function test_addMenuActions(data) {
            const header = createTemporaryObject(headerComponent, root)
            const spy = createTemporaryQmlObject("import QtTest; SignalSpy {}", root)
            spy.target = header
            spy.signalName = data.signalName

            const menu = openAddMenu(header)
            const action = findChild(menu, data.objectName)
            verify(!!action)
            compare(action.text, qsTr(data.text))
            action.triggered()
            compare(spy.count, 1)
        }

        function test_connectOrFindDisabledWhenNotVisible() {
            const header = createTemporaryObject(headerComponent, root, { connectOrFindVisible: false })
            const connectOrFind = findChild(openAddMenu(header), "connectOrFindButton")
            verify(!!connectOrFind)
            verify(!connectOrFind.enabled)
        }

        function test_searchButtonRespectsSearchEnabled() {
            const header = createTemporaryObject(headerComponent, root, { searchEnabled: false })
            const searchButton = findChild(header, "searchButton")
            verify(!!searchButton)
            verify(!searchButton.enabled)
        }
    }
}