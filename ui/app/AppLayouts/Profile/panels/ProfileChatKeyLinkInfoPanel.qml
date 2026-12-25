import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Controls

import shared.controls
import utils

ColumnLayout {
    id: root

    required property string compressedKey
    required property string linkToProfile
    property bool isMobile: SQUtils.Utils.isMobile

    spacing: 4

    signal showMyQrCodeRequested()

    // chat key
    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        StatusBaseText {
            text: qsTr("Profile ID / Chat key")
            font.weight: Font.DemiBold
        }
        InfoTipButton {
            Layout.topMargin: (26 - implicitHeight) / 2
            Layout.bottomMargin: Layout.topMargin
            objectName: "chatKeyInfoButton"
            type: StatusFlatRoundButton.Type.Primary
            tooltip.timeout: shownOnTap ? 6000 : -1
            tooltip.text: qsTr("A unique public address on Status that you can share to connect and communicate privately. It is a public key derived cryptographically, without using or containing any personal data")
        }
    }
    StatusBaseText {
        Layout.fillWidth: true
        text: qsTr("Share your chat key so others can find and contact you")
        color: Theme.palette.secondaryText
        wrapMode: Text.Wrap
    }
    StatusTextField {
        Layout.fillWidth: true
        Layout.topMargin: 4
        readOnly: true
        placeholderText: SQUtils.Utils.elideText(root.compressedKey, 3, 6)
        rightPadding: keyButtonsRow.width + keyButtonsRow.anchors.rightMargin*2

        Row {
            id: keyButtonsRow
            spacing: 12
            anchors.right: parent.right
            anchors.rightMargin: Theme.defaultPadding
            anchors.verticalCenter: parent.verticalCenter
            CopyButton {
                textToCopy: root.compressedKey
                color: Theme.palette.primaryColor1
            }
            ShareButton {
                //: %1 is the user's chat key, %2 is the Status website. Keep the line breaks
                textToShare: qsTr("Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network run by its users, with no specific relay operators or centralised message routing. No ads, no tracking, no data collection.\n\nUse my chat key to find and connect with me:\n\n%1\n\nDownload Status at %2")
                    .arg(root.compressedKey).arg(Constants.externalStatusLinkWithHttps)
                visible: root.isMobile
                color: Theme.palette.primaryColor1
            }
        }
    }

    // profile link
    StatusBaseText {
        Layout.topMargin: 18
        text: qsTr("Profile link")
        font.weight: Font.DemiBold
    }
    StatusBaseText {
        Layout.fillWidth: true
        text: qsTr("Share your profile link or let others scan your QR code to download Status and contact you")
        color: Theme.palette.secondaryText
        wrapMode: Text.Wrap
    }
    StatusTextField {
        Layout.fillWidth: true
        Layout.topMargin: 4
        readOnly: true
        placeholderText: root.linkToProfile
        rightPadding: linkButtonsRow.width + linkButtonsRow.anchors.rightMargin*2

        Row {
            id: linkButtonsRow
            spacing: 12
            anchors.right: parent.right
            anchors.rightMargin: Theme.defaultPadding
            anchors.verticalCenter: parent.verticalCenter
            CopyButton {
                objectName: "userStatusCopyLinkAction"
                textToCopy: root.linkToProfile
                color: Theme.palette.primaryColor1
            }
            StatusIconWithTooltip {
                Accessible.role: Accessible.Button
                icon: "qr"
                color: Theme.palette.primaryColor1
                tooltipText: qsTr("Display my QR code")
                onClicked: root.showMyQrCodeRequested()
            }
            ShareButton {
                //: %1 is the user's profile link. Keep the line break
                textToShare: qsTr("Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network run by its users, with no specific relay operators or centralised message routing. No ads, no tracking, no data collection.\n\nUse my profile link to download Status and connect with me: %1")
                    .arg(root.linkToProfile)
                visible: root.isMobile
                color: Theme.palette.primaryColor1
            }
        }
    }
}
