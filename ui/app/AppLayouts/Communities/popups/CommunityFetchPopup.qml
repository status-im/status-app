import QtQuick
import QtQuick.Layouts

import StatusQ.Components
import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Popups.Dialog

import utils

StatusAdaptiveDialog {
    id: root

    property int state: Constants.CommunityFetchState.Idle
    property int timeoutSeconds: 60
    property string communityName

    signal cancelRequested()
    signal timeoutRequested()
    signal dismissFailedRequested()
    signal retryRequested()

    QtObject {
        id: d

        property int secondsLeft: root.timeoutSeconds
        readonly property bool fetching: root.state === Constants.CommunityFetchState.Fetching
        readonly property bool failed: root.state === Constants.CommunityFetchState.Failed
        readonly property string communityName: root.communityName.trim()
        readonly property int designHeight: 316
        readonly property int bodyTop: failed ? 148 : 132

        function resetCountdown() {
            secondsLeft = root.timeoutSeconds
        }

        function closeOrCancel() {
            if (failed)
                root.dismissFailedRequested()
            else
                root.cancelRequested()
        }
    }

    title: d.communityName ? qsTr("Community - %1").arg(d.communityName) : qsTr("Community")
    titleElide: Text.ElideRight
    maximumWidthOverride: 480
    closeOnOverlayClick: false
    escapeKeyCloses: false
    showHeaderDivider: false
    focus: true

    onStateChanged: {
        if (d.fetching)
            d.resetCountdown()
    }

    onTimeoutSecondsChanged: {
        if (d.fetching)
            d.resetCountdown()
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        running: d.fetching
        onTriggered: {
            d.secondsLeft = Math.max(0, d.secondsLeft - 1)
            if (d.secondsLeft === 0) {
                stop()
                root.timeoutRequested()
            }
        }
    }

    Connections {
        target: root.headerActions.closeButton

        function onClicked() {
            d.closeOrCancel()
        }
    }

    Shortcut {
        enabled: root.opened
        sequences: [StandardKey.Cancel]
        onActivated: d.closeOrCancel()
    }

    contentComponent: Item {
        id: content

        readonly property real edgePadding: Math.max(Theme.padding, 8)
        readonly property real topInset: Math.max(0, d.bodyTop - root.implicitHeaderHeight - edgePadding)

        implicitHeight: Math.max(topInset + body.implicitHeight,
                                 d.designHeight - root.implicitHeaderHeight - 2 * edgePadding)

        ColumnLayout {
            id: body

            objectName: "communityFetchBody"
            anchors.top: parent.top
            anchors.topMargin: content.topInset
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Theme.padding + (d.failed ? -1 : 1) * Theme.halfPadding / 2

            CountdownProgressIndicator {
                Layout.alignment: Qt.AlignHCenter
                indicatorSize: 64
                visible: !d.failed
                running: d.fetching
                timeoutSeconds: root.timeoutSeconds
                secondsLeft: d.secondsLeft
            }

            StatusBaseText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: d.failed ? qsTr("Unable to fetch the community") :
                                 qsTr("We're fetching community...")
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSize(19)
                font.weight: Font.Medium
            }

            StatusBaseText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: d.failed ? qsTr("It may be offline, or Status couldn't reach it") : ""
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSize(15)
                visible: d.failed
            }

            StatusButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.maximumWidth: 316
                Layout.preferredHeight: 40
                Layout.topMargin: Theme.halfPadding
                visible: d.failed
                size: StatusBaseButton.Size.Small
                text: qsTr("Retry")
                type: StatusBaseButton.Type.Primary
                onClicked: root.retryRequested()
            }
        }
    }
}
