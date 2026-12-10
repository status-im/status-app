import QtQuick

QtObject {
    property bool showUsersList: false

    function setShowUsersList(show) {
        showUsersList = show
    }

    property bool chatListEmpty: false

    function setChatListEmpty(empty) {
        chatListEmpty = empty
    }

    property bool termsBannerDismissed: false

    function dismissTermsBanner() {
        termsBannerDismissed = true
    }
}
