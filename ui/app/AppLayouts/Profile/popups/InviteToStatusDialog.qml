import QtQuick
import QtQuick.Layouts

import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups.Dialog

import AppLayouts.Profile.panels
import utils

StatusDialog {
    id: root

    required property string compressedKey
    required property string linkToProfile
    // The system share sheet, mobile only
    property bool isMobile: SQUtils.Utils.isMobile

    signal qrCodeRequested()

    title: qsTr("Invite to Status")
    footer: null
    width: 360
    topPadding: 20
    Theme.padding: Theme.defaultPadding

    contentItem: ColumnLayout {
        ProfileChatKeyLinkInfoPanel {
            objectName: "chatKeyLinkInfoPanel"
            Layout.fillWidth: true
            // A bottom sheet resets the dialog's own bottom padding
            Layout.bottomMargin: Theme.halfPadding
            compressedKey: root.compressedKey
            linkToProfile: root.linkToProfile
            isMobile: root.isMobile
            //: %1 is the user's chat key, %2 is the Status website. Keep the line breaks
            chatKeyShareText: qsTr("Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network run by its users, with no specific relay operators or centralised message routing. No ads, no tracking, no data collection.\n\nUse my chat key to find and connect with me:\n\n%1\n\nDownload Status at %2")
                .arg(root.compressedKey).arg(Constants.externalStatusLinkWithHttps)
            //: %1 is the user's profile link. Keep the line break
            profileLinkShareText: qsTr("Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network run by its users, with no specific relay operators or centralised message routing. No ads, no tracking, no data collection.\n\nUse my profile link to download Status and connect with me: %1")
                .arg(root.linkToProfile)
            onShowMyQrCodeRequested: root.qrCodeRequested()
        }
    }
}
