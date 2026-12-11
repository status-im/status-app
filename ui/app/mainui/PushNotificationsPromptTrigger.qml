import QtQml

/**
  * Decides when to offer the push notifications prompt.
  * A Fresh Profile is first asked after its first community join request or
  * once a Messenger chat view is open; an Existing Profile is first asked at
  * login. After the first answer, any profile is asked again once per minor
  * version, once a Messenger chat view is open. A prompt that is due is also
  * requested right away when another prompt is about to show, so it goes
  * first. Requests at most once per session.
  */
QtObject {
    id: root

    required property QtObject settings
    required property bool sessionReady
    required property bool freshProfile
    required property string currentMinorVersion
    required property bool chatViewOpen

    signal promptRequested()

    function recordCommunityJoinRequest() {
        if (root.sessionReady && d.firstAskPending && root.freshProfile)
            d.request()
    }

    function recordCompetingPrompt() {
        d.evaluate()
    }

    onFreshProfileChanged: Qt.callLater(d.evaluate)
    onChatViewOpenChanged: Qt.callLater(d.evaluate)
    onSessionReadyChanged: Qt.callLater(d.evaluate)
    Component.onCompleted: Qt.callLater(d.evaluate)

    readonly property QtObject _d: QtObject {
        id: d

        property bool requested

        readonly property bool firstAskPending: !root.settings.enablePushNotificationsFreshInstallSeen
        readonly property bool reAskDue: !firstAskPending && !root.settings.enablePushNotificationsDontAskAgain &&
                                         root.currentMinorVersion !== "" &&
                                         root.settings.enablePushNotificationsLastShownVersion !== root.currentMinorVersion

        function evaluate() {
            if (!root.sessionReady)
                return
            if (firstAskPending && !root.freshProfile)
                request()
            else if (root.chatViewOpen && (firstAskPending || reAskDue))
                request()
        }

        function request() {
            if (requested)
                return
            requested = true
            root.promptRequested()
        }
    }
}
