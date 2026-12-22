import QtQuick
import QtTest
import StatusQ.Core.Theme
import "../../../ui/app/AppLayouts/stores" as AppStores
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
        property int linkHandlersReadyCalls: 0
        function linkHandlersReady() {
            linkHandlersReadyCalls++
        }
        signal showToastThreadLinkFailed()
        signal showToastMessageLinkFailed()
        signal openCommunityMembershipRequestsView(string sectionId)
        signal showToastLinkFailed()
        signal navigationActionRequested(string action)
        signal settingsLinkActivated(string linkKey)
        function navigationLinks() {
            return '[{"name":"wallet","kind":"Section","target":"wallet","hasSubPaths":false}]'
        }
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
    SignalSpy { id: spy; signalName: "showToastThreadLinkFailed" }
    TestCase {
        name: "ThreadLinkToastForwarding"
        when: windowShown
        function test_failureForwarded() {
            const store = createTemporaryObject(storeComponent, parent)
            verify(store)
            spy.target = store
            verify(spy.valid)
            backend.showToastThreadLinkFailed()
            compare(spy.count, 1)
        }
    }
    SignalSpy { id: linkSpy }
    TestCase {
        name: "NavigationLinkForwarding"
        when: windowShown
        function test_linkTableExposed() {
            const store = createTemporaryObject(storeComponent, parent)
            compare(store.navigationLinks.length, 1)
            compare(store.navigationLinks[0].name, "wallet")
            compare(store.navigationLinks[0].kind, "Section")
        }
        function test_forwarded_data() {
            return [
                {tag: "showToastLinkFailed", args: []},
                {tag: "showToastMessageLinkFailed", args: []},
                {tag: "navigationActionRequested", args: ["send"]},
                {tag: "settingsLinkActivated", args: ["keycard"]},
                {tag: "communityMembershipRequestsRequested", from: "openCommunityMembershipRequestsView", args: ["0x1"]}
            ]
        }
        function test_forwarded(data) {
            const store = createTemporaryObject(storeComponent, parent)
            verify(store)
            linkSpy.clear()
            linkSpy.target = store
            linkSpy.signalName = data.tag
            verify(linkSpy.valid)
            backend[data.from ?? data.tag](...data.args)
            compare(linkSpy.count, 1)
            compare(linkSpy.signalArguments[0].length, data.args.length)
            if (data.args.length)
                compare(linkSpy.signalArguments[0][0], data.args[0])
        }
        function test_handlersReadyReachesBackend() {
            const store = createTemporaryObject(storeComponent, parent)
            backend.linkHandlersReadyCalls = 0
            store.notifyLinkHandlersReady()
            compare(backend.linkHandlersReadyCalls, 1)
        }
    }
}
