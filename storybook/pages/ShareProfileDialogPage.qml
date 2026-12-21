import QtQuick
import QtQuick.Controls

import StatusQ.Core.Theme

import Storybook

import shared.views.profile

SplitView {
    id: root

    orientation: Qt.Vertical

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        ShareProfileDialog {
            id: dialog
            // workaround for QTBUG-142248
            Theme.style: root.Theme.style
            Theme.padding: root.Theme.padding
            Theme.fontSizeOffset: root.Theme.fontSizeOffset
            visible: true
            qrCodeOnly: ctrlQrCodeOnly.checked
            isCurrentUser: true
            publicKey: "0x04d1bed192343f470fa1a2d1ff0e3a9e1c2a1b6c5e9f1a0c8f3e0d2f1b3c4d5e6f"
            qrCode: "data:image/svg+xml;utf8,<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"84\" height=\"84\" viewBox=\"0 0 7 7\"><rect width=\"100%\" height=\"100%\" fill=\"#FFFFFF\"/><path d=\"M1,1h5v5h-5z M2,2v3h3v-3z M3,3h1v1h-1z\" fill=\"#000000\" fill-rule=\"evenodd\"/></svg>"
            linkToProfile: "https://status.app/u#zQ3shwQPhRuDJSjVGVBnTjCdgXy5i9WQaeVPdGJD6yTarJQSj"
            emojiHash: ["👨🏻‍🍼", "🏃🏿‍♂️", "🌇", "🤶🏿", "🏮", "🤷🏻‍♂️", "🤦🏻", "📣", "🤎", "👷🏽", "😺", "🥞", "🔃", "🧝🏽‍♂️"]
            colorId: 3
            displayName: "Alice"
            usesDefaultName: false
            largeImage: ""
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

        Switch {
            id: ctrlQrCodeOnly
            text: "QR code only"
        }
    }
}

// category: Popups
// status: decent
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21624-44962&m=dev
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21624-44702&m=dev
