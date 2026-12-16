import QtQuick

QtObject {
    property bool showUsersList: false

    function setShowUsersList(show) {
        showUsersList = show
    }

    property bool chatLandingPage: true

    function setChatLandingPage(showLandingPage) {
        chatLandingPage = showLandingPage
    }

    property bool termsBannerDismissed: false

    function dismissTermsBanner() {
        termsBannerDismissed = true
    }
}
