import QtQml

import utils

/**
  * Decides when to offer the push notifications prompt.
  * A Fresh Profile is first asked after its first community join request or
  * once a Messenger chat view is open; an Existing Profile is first asked at
  * login. After the first answer, any profile is asked again once per minor
  * version, once a Messenger chat view is open. A prompt that is due is also
  * requested right away when another prompt is about to show, so it goes
  * first. Requests only while the prompt may show (same rule as the popup)
  * and at most once per session.
  */
QtObject {
    id: root

    required property QtObject settings
    required property bool sessionReady
    required property bool freshProfile
    required property string currentMinorVersion
    required property bool chatViewOpen
    required property bool notificationsEnabled
    required property bool permissionGranted

    signal promptRequested()

    function recordCommunityJoinRequest() {
        if (root.sessionReady && d.due && d.firstAskPending && root.freshProfile)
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

        readonly property bool firstAskPending: !!root.settings && !root.settings.enablePushNotificationsFreshInstallSeen
        readonly property bool due: !!root.settings && Utils.pushNotificationsPromptDue(
                                                    root.settings, root.currentMinorVersion,
                                                    root.notificationsEnabled, root.permissionGranted)

        onDueChanged: Qt.callLater(d.evaluate)

        function evaluate() {
            if (!root.sessionReady || !due)
                return
            if ((firstAskPending && !root.freshProfile) || root.chatViewOpen)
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
