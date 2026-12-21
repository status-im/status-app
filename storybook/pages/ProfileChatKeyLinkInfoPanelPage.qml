import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import utils

import AppLayouts.Profile.panels

Item {
    id: root

    ProfileChatKeyLinkInfoPanel {
        width: 400
        anchors.centerIn: parent

        Tracer {
            border.color: ctrlTracer.checked ? 'blue' : 'transparent'
        }

        isMobile: ctrlMobile.checked
        compressedKey: "zQ3cccccbtkefhgntkhreckddgrrnurlndjhflnieintiriaBZ1pP"
        linkToProfile: Constants.userLinkPrefix + compressedKey
        chatKeyShareText: ctrlShareMessage.checked ? "Find me on Status: %1".arg(compressedKey) : compressedKey
        profileLinkShareText: ctrlShareMessage.checked ? "Find me on Status: %1".arg(linkToProfile) : linkToProfile

        onShowMyQrCodeRequested: console.warn("ProfileChatKeyLinkInfoPanel::showMyQrCodeRequested")
    }

    Row {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.margins: 12
        spacing: 20

        Switch {
            id: ctrlMobile
            text: "Is Mobile"
        }
        Switch {
            id: ctrlShareMessage
            text: "Share with a message"
        }
        Switch {
            id: ctrlTracer
            text: "Tracer"
            checked: true
        }
    }
}

// category: Panels
// status: good
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21342-393633&m=dev
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21526-350406&m=dev
