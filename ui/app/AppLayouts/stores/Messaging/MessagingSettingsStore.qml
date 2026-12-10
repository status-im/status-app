import QtQuick
import utils

import StatusQ.Core.Utils as StatusQUtils

StatusQUtils.QObject {
    id: root

    // **
    // ** Public API for UI region:
    // **

    // Privacy module related
    readonly property bool messagesFromContactsOnly: d.privacyModule.messagesFromContactsOnly
    readonly property bool syncingOnMobileNetwork: d.privacyModule.syncingOnMobileNetwork
    readonly property int urlUnfurlingMode: d.privacyModule.urlUnfurlingMode

    function setMessagesFromContactsOnly(value) {
        d.privacyModule.messagesFromContactsOnly = value
    }

    function setSyncingOnMobileNetwork(value) {
        d.privacyModule.syncingOnMobileNetwork = value
    }

    function setUrlUnfurlingMode(value) {
        d.privacyModule.urlUnfurlingMode = value
    }

    // **
    // ** Stores' internal API region:
    // **

    QtObject {
        id: d
        readonly property var profileSectionModuleInst: profileSectionModule
        readonly property var privacyModule: d.profileSectionModuleInst.privacyModule
    }
}
