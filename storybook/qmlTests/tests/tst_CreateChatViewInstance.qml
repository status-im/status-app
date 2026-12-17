import QtQuick
import QtTest

// CreateChatViewInstance is loaded by URL from AppMain, so it is not a mainui type.
Item {
    id: root
    width: 1200
    height: 800

    readonly property url instanceUrl: Qt.resolvedUrl("../../../ui/app/mainui/CreateChatViewInstance.qml")

    ListModel { id: contacts }

    QtObject {
        id: contactsStore
        property var contactsModel: contacts
        signal resolvedENS(string publicKey, string address, string uuid)
        function resolveENS(address) {}
        function populateContactDetails(pubkey) {}
    }

    QtObject { id: currencyStore }
    QtObject { id: tokensStore }

    Loader {
        id: loader
        asynchronous: false
    }

    TestCase {
        name: "CreateChatViewInstance"
        when: windowShown

        function initTestCase() {
            loader.setSource(root.instanceUrl, {
                chatContactsStore: contactsStore,
                chatCurrencyStore: currencyStore,
                chatCommunityTokensStore: tokensStore,
                openCreateChat: false,
                mutualContactsModel: contacts,
                defaultWidth: 320,
                maxWidth: 2000
            })
            tryCompare(loader, "status", Loader.Ready)
        }

        function test_widthFollowsDefaultWidthBelowImplicitWidth() {
            compare(loader.status, Loader.Ready)
            const page = loader.item
            verify(!!page)
            verify(page.implicitWidth > 320,
                   "the check needs a view wider than defaultWidth, implicitWidth is %1"
                   .arg(page.implicitWidth))
            verify(page.maxWidth > 320)
            compare(page.width, 320)
        }
    }
}
