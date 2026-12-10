import QtQml

import StatusQ.Core.Utils

QObject {
    id: root

    readonly property bool showUsersList: d.settings.expandUsersList

    function setShowUsersList(expanded: bool) {
        d.settings.expandUsersList = expanded
    }

    // As the messenger last saw it: known at a start before the chats are loaded
    readonly property bool chatListEmpty: d.settings.chatListEmpty

    function setChatListEmpty(empty: bool) {
        d.settings.chatListEmpty = empty
    }

    readonly property bool termsBannerDismissed: d.settings.termsBannerDismissed

    function dismissTermsBanner() {
        d.settings.termsBannerDismissed = true
    }

    QtObject {
        id: d

        readonly property var settings: localAccountSettings
    }
}
