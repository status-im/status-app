import QtQuick
import AppLayouts.stores.Messaging as MessagingStores

QtObject {
    readonly property MessagingStores.MessagingRootStore messagingRootStore: MessagingStores.MessagingRootStore {}
    property bool isProduction: false
    property bool navToMsgDetails: false
    property bool navToMsgList: false
    property bool thirdpartyServicesEnabled: false

    signal communityMembershipRequestsRequested(string communityId)

    function setNavToMsgDetailsFlag(navigate) {
        if (navigate)
            navToMsgDetails = false
        navToMsgDetails = navigate
    }

    function setNavToMsgListFlag(navigate) {
        navToMsgList = navigate
    }
}
