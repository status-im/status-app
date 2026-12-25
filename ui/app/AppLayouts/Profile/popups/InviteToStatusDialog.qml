import QtQuick
import QtQuick.Layouts

import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups.Dialog

import AppLayouts.Profile.panels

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
            onShowMyQrCodeRequested: root.qrCodeRequested()
        }
    }
}
