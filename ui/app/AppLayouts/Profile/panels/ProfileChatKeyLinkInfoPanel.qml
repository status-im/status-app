import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Controls

import shared.controls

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
        }
        InfoTipButton {
            type: StatusFlatRoundButton.Type.Primary
            tooltip.text: qsTr("A unique public address on Status that you can share to connect and communicate privately. It is a public key derived cryptographically, without using or containing any personal data")
        }
    }
    StatusBaseText {
        Layout.fillWidth: true
        text: qsTr("Share your chat key so others can find and contact you")
        font.pixelSize: Theme.fontSize(11)
        color: Theme.palette.secondaryText
        wrapMode: Text.Wrap
    }
    StatusTextField {
        Layout.fillWidth: true
        readOnly: true
        placeholderText: SQUtils.Utils.elideText(root.compressedKey, 3, 6)
        rightPadding: keyButtonsRow.width + keyButtonsRow.anchors.rightMargin*2

        Row {
            id: keyButtonsRow
            spacing: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            CopyButton {
                textToCopy: root.compressedKey
                color: Theme.palette.primaryColor1
            }
            ShareButton {
                textToShare: root.compressedKey
                visible: root.isMobile
                color: Theme.palette.primaryColor1
            }
        }
    }

    // profile link
    StatusBaseText {
        Layout.topMargin: Theme.padding
        text: qsTr("Profile link")
    }
    StatusBaseText {
        Layout.fillWidth: true
        text: qsTr("Share your profile link or let others scan your QR code to download Status and contact you")
        font.pixelSize: Theme.fontSize(11)
        color: Theme.palette.secondaryText
        wrapMode: Text.Wrap
    }
    StatusTextField {
        Layout.fillWidth: true
        readOnly: true
        placeholderText: root.linkToProfile
        rightPadding: linkButtonsRow.width + linkButtonsRow.anchors.rightMargin*2

        Row {
            id: linkButtonsRow
            spacing: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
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
                textToShare: root.linkToProfile
                visible: root.isMobile
                color: Theme.palette.primaryColor1
            }
        }
    }
}
