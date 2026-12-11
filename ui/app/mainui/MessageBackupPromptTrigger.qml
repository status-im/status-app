import QtQml

QtObject {
    id: root

    required property bool sessionReady
    property bool freshProfile: false
    property bool messengerChatVisible: false

    signal promptRequested()

    function recordSuccessfulCommunityRequest() {
        if (root.sessionReady && root.freshProfile)
            root.promptRequested()
    }

    onSessionReadyChanged: Qt.callLater(d.recordVisibleChat)
    onFreshProfileChanged: Qt.callLater(d.recordVisibleChat)
    onMessengerChatVisibleChanged: Qt.callLater(d.recordVisibleChat)
    Component.onCompleted: Qt.callLater(d.recordVisibleChat)

    readonly property QtObject _d: QtObject {
        id: d

        property bool visibleChatRecorded: false

        function recordVisibleChat() {
            if (!root.sessionReady || !root.freshProfile || !root.messengerChatVisible || visibleChatRecorded)
                return

            visibleChatRecorded = true
            root.promptRequested()
        }
    }
}
