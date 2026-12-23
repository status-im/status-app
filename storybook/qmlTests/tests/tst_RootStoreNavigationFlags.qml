import QtQuick
import QtTest
import StatusQ.Core.Theme
import "../../../ui/app/AppLayouts/stores" as AppStores

// The navigation flags are one-shot requests: every set to true must reach the
// consumer as a change, even when an earlier request was never reset (e.g. a
// section that consumed it while still loading, before its reset got wired).
Item {
    QtObject {
        id: backend
        property bool isOnline: true
        property bool isMessagingNetworkConnected: true
        property bool sectionsLoaded: true
        property var sectionsModel: null
        property var ephemeralNotificationModel: null
        property QtObject activeSection: QtObject {
            property string id: "chats"
            property int sectionType: 0
        }
        property QtObject appSearchModule: QtObject {
            property var locationMenuModel: null
            property var threadLocationMenuModel: null
            property var resultModel: null
            property var chatSearchModel: null
            property bool threadLocationsLoading: false
            property bool threadLocationsError: false
            signal appSearchCompleted()
        }
        function linkHandlersReady() {}
        function navigationLinks() { return "[]" }
    }

    Component {
        id: storeComponent
        AppStores.RootStore {
            property var mainModule: backend
            property bool production: false
            property var appSettings: null
            keychain: null
            palette: Theme.palette
            _walletRelatedMainModuleConnections.target: backend
            _walletRelatedMainModuleConnections.ignoreUnknownSignals: true
            _mainModuleConnections.ignoreUnknownSignals: true
            _notificationsRelatedMainModuleConnections.ignoreUnknownSignals: true
            _communityRelatedMainModuleConnections.ignoreUnknownSignals: true
            keycardRelatedMainModuleConnections.ignoreUnknownSignals: true
            communitiesModuleInst: QtObject {
                property string myRevealedAddressesStringForCurrentCommunity: "[]"
                property string myRevealedAirdropAddressForCurrentCommunity: ""
                property bool checkingPermissionToJoinInProgress: false
                property bool joinPermissionsCheckCompletedWithoutErrors: false
                property bool channelsPermissionsCheckSuccessful: false
                property var tokenList: null
                property var collectiblesModel: null
            }
        }
    }

    // Stands in for ChatView: it acts on each rising edge and never resets.
    Component {
        id: consumerComponent
        QtObject {
            property var store
            readonly property bool details: store.navToMsgDetails
            readonly property bool list: store.navToMsgList
            property int detailsRequests: 0
            property int listRequests: 0
            onDetailsChanged: if (details) detailsRequests++
            onListChanged: if (list) listRequests++
        }
    }

    TestCase {
        name: "RootStoreNavigationFlags"
        when: windowShown

        function test_unresetDetailsRequestStillReachesConsumer() {
            const store = createTemporaryObject(storeComponent, parent)
            const consumer = createTemporaryObject(consumerComponent, parent, { store })
            store.setNavToMsgDetailsFlag(true)
            compare(consumer.detailsRequests, 1)
            store.setNavToMsgDetailsFlag(true)
            compare(consumer.detailsRequests, 2)
            verify(store.navToMsgDetails)
        }

        function test_unresetListRequestStillReachesConsumer() {
            const store = createTemporaryObject(storeComponent, parent)
            const consumer = createTemporaryObject(consumerComponent, parent, { store })
            store.setNavToMsgListFlag(true)
            store.setNavToMsgListFlag(true)
            compare(consumer.listRequests, 2)
            verify(store.navToMsgList)
        }

        function test_resetIsNotARequest() {
            const store = createTemporaryObject(storeComponent, parent)
            const consumer = createTemporaryObject(consumerComponent, parent, { store })
            store.setNavToMsgDetailsFlag(true)
            store.setNavToMsgDetailsFlag(false)
            store.setNavToMsgDetailsFlag(false)
            compare(consumer.detailsRequests, 1)
            verify(!store.navToMsgDetails)
        }
    }
}
