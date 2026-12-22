import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core.Theme

import Storybook

import AppLayouts.Profile.popups
import AppLayouts.stores as AppLayoutStores
import shared.stores as SharedStores

import utils

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    ListModel {
        id: contacts

        function hasUser(pubKey) {
            return pubKey === "0xfriend" || pubKey === "0xasked" || pubKey === "0xblocked"
        }

        Component.onCompleted: {
            append({ pubKey: "0xfriend", contactRequest: Constants.ContactRequestState.Mutual, isBlocked: false })
            append({ pubKey: "0xasked", contactRequest: Constants.ContactRequestState.Sent, isBlocked: false })
            append({ pubKey: "0xblocked", contactRequest: Constants.ContactRequestState.None, isBlocked: true })
        }
    }

    AppLayoutStores.ContactsStore {
        id: store

        property var contactsModel: contacts

        signal resolvedENS(string resolvedPubKey, string resolvedAddress, string uuid)

        function resolveENS(value, uuid) {
            logs.logEvent("resolveENS", ["value"], [value])
            resolvedENS(ctrlAnswer.currentValue, "", uuid)
        }
        function populateContactDetails(publicKey) {}
    }

    SharedStores.UtilsStore {
        id: utils

        function isCompressedPubKey(key) { return false }
        function getDecompressedPk(key) { return key }
    }

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        ConnectOrFindUserDialog {
            id: dialog
            // workaround for QTBUG-142248
            Theme.style: root.Theme.style
            Theme.padding: root.Theme.padding
            Theme.fontSizeOffset: root.Theme.fontSizeOffset
            visible: true
            contactsStore: store
            utilsStore: utils

            onMyQrCodeRequested: logs.logEvent("myQrCodeRequested")
            onScanQrRequested: logs.logEvent("scanQrRequested")
            onSendContactRequestRequested: publicKey => logs.logEvent("sendContactRequestRequested", ["publicKey"], [publicKey])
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

        RowLayout {
            Label { text: "The search finds:" }

            ComboBox {
                id: ctrlAnswer
                textRole: "text"
                valueRole: "value"
                model: [
                    { text: "A user who is not a contact", value: "0xstranger" },
                    { text: "Nobody", value: "" },
                    { text: "A contact", value: "0xfriend" },
                    { text: "A user with a pending request", value: "0xasked" },
                    { text: "A blocked user", value: "0xblocked" },
                    { text: "The own profile", value: store.myPublicKey }
                ]
            }
        }
    }
}

// category: Popups
// status: good
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21342-393377&m=dev
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=21477-278968&m=dev
