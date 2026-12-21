import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core.Theme

import Storybook

import AppLayouts.Profile.popups

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        InviteToStatusDialog {
            id: dialog
            // workaround for QTBUG-142248
            Theme.style: root.Theme.style
            Theme.padding: root.Theme.padding
            Theme.fontSizeOffset: root.Theme.fontSizeOffset
            visible: true
            compressedKey: "zQ3shwQPhRuDJSjVGVBnTjCdgXy5i9WQaeVPdGJD6yTarJQSj"
            linkToProfile: "https://status.app/u/G10A4B0JdgwyRww90WXtnP1oNH1ZLQNM0yX0Ja9YyAMjrqSZIYINOHCbFhrnKRAcPGStPxCMJDSZlGCKzmZrJcimHY8BbcXlORrElv#" + compressedKey
            isMobile: ctrlMobile.checked

            onQrCodeRequested: logs.logEvent("qrCodeRequested")
        }

        Button {
            anchors.centerIn: parent
            text: "Reopen"

            onClicked: dialog.open()
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 100
        SplitView.preferredHeight: 150

        logsView.logText: logs.logText

        Switch {
            id: ctrlMobile
            text: "Is mobile"
        }
    }
}

// category: Popups
// status: good
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21342-393264&m=dev
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21342-393516&m=dev
