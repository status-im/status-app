import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Chat.views
import AppLayouts.Profile.helpers
import shared.stores as SharedStores

import Storybook

import utils

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    readonly property string ownKey: "0x04" + "ab".repeat(64)
    readonly property string ownCompressedKey: "zQ3shOwnKey"
    readonly property string vitalikKey: "0x04" + "cd".repeat(64)
    property string lastResult: ""

    readonly property var resolutionCases: [
        { label: qsTr("empty key"), key: "" },
        { label: qsTr("known contact"), key: "other-key" },
        { label: qsTr("own key"), key: ownKey },
        { label: qsTr("blocked"), key: "blocked-key" },
        { label: qsTr("pending request"), key: "pending-key" },
        { label: qsTr("resolved name"), key: vitalikKey }
    ]

    function findChildByName(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) {
            const found = findChildByName(kids[i], name)
            if (found)
                return found
        }
        if (item.contentItem) {
            const found = findChildByName(item.contentItem, name)
            if (found)
                return found
        }
        if (item.header)
            return findChildByName(item.header, name)
        return null
    }

    function makeContact(pubKey, overrides) {
        return Object.assign({
            pubKey: pubKey,
            displayName: "",
            preferredDisplayName: "",
            alias: "",
            ensName: "",
            localNickname: "",
            compressedPubKey: "",
            usesDefaultName: false,
            isEnsVerified: false,
            isBlocked: false,
            isVerified: false,
            isUntrustworthy: false,
            isContact: false,
            contactRequest: Constants.ContactRequestState.None,
            thumbnailImage: "",
            icon: "",
            trustStatus: 0,
            colorId: 0,
            onlineStatus: 0
        }, overrides || {})
    }

    function membersSelector() {
        return findChildByName(chatView, "createChatMembersSelector")
    }

    function note(text) {
        lastResult = text
        logs.logEvent(text)
    }

    function pasteQuery() {
        const selector = membersSelector()
        if (!selector) {
            note("members selector is missing")
            return
        }
        selector.textPasted(ctrlPaste.text)
        note("pasted \"" + ctrlPaste.text + "\"")
    }

    function resolveSelected() {
        const selector = membersSelector()
        if (!selector) {
            note("members selector is missing")
            return
        }
        const key = ctrlOutcome.currentValue
        contactsStore.resolvedENS(key, "", "")
        note("resolved \"" + ctrlOutcome.currentText + "\""
             + " pastedChatKey=" + selector.pastedChatKey
             + " selected=" + selector.model.count)
    }

    ListModel {
        id: contacts

        Component.onCompleted: {
            append(root.makeContact(root.ownKey, {
                displayName: "Alice Self",
                preferredDisplayName: "Alice Self",
                isContact: false
            }))
            append(root.makeContact("other-key", {
                displayName: "Alice",
                preferredDisplayName: "Alice",
                alias: "Alice",
                isContact: true
            }))
            append(root.makeContact(root.vitalikKey, {
                displayName: "vitalik.eth",
                preferredDisplayName: "vitalik.eth",
                ensName: "vitalik.eth",
                isEnsVerified: true
            }))
            append(root.makeContact("blocked-key", {
                displayName: "Blocked",
                preferredDisplayName: "Blocked",
                isBlocked: true
            }))
            append(root.makeContact("pending-key", {
                displayName: "Pending",
                preferredDisplayName: "Pending",
                contactRequest: Constants.ContactRequestState.Sent
            }))
        }
    }

    QtObject {
        id: contactsStore

        signal resolvedENS(string publicKey, string address, string uuid)

        function resolveENS(value) {
            root.note("resolveENS: " + value)
        }

        function joinPrivateChat(key) {
            root.note("joinPrivateChat: " + key)
        }

        function populateContactDetails(pubkey) {
            root.note("populateContactDetails: " + pubkey)
        }
    }

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        CreateChatView {
            id: chatView

            anchors.fill: parent
            mutualContactsModel: contacts
            allContactsModel: contacts
            utilsStore: SharedStores.UtilsStore {
                function isChatKey(value) { return value === root.ownKey || value === root.ownCompressedKey }
                function isCompressedPubKey(value) { return value === root.ownCompressedKey }
                function getDecompressedPk(value) { return value === root.ownCompressedKey ? root.ownKey : value }
            }
            createChatPropertiesStore: ChatStores.CreateChatPropertiesStore {}
            rootStore: ChatStores.RootStore {
                contactsStore: contactsStore
            }
            selfContact: ContactDetails {
                publicKey: root.ownKey
                compressedPubKey: root.ownCompressedKey
                preferredDisplayName: "Alice Self"
            }
        }
    }

    Connections {
        target: Global

        function onOpenContactRequestPopup(publicKey) {
            root.note("openContactRequestPopup: " + publicKey)
        }

        function onOpenProfilePopupRequested(publicKey) {
            root.note("openProfilePopup: " + publicKey)
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 120
        SplitView.preferredHeight: 240

        logsView.logText: logs.logText

        ColumnLayout {
            RowLayout {
                Label { text: qsTr("Paste:") }
                TextField {
                    id: ctrlPaste
                    Layout.preferredWidth: 240
                    text: "vitalik.eth"
                }
                Button {
                    text: qsTr("Paste")
                    onClicked: root.pasteQuery()
                }
            }

            RowLayout {
                Label { text: qsTr("Resolve as:") }
                ComboBox {
                    id: ctrlOutcome
                    Layout.preferredWidth: 220
                    textRole: "label"
                    valueRole: "key"
                    model: root.resolutionCases
                }
                Button {
                    text: qsTr("Resolve")
                    onClicked: root.resolveSelected()
                }
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.lastResult
            }
        }
    }
}

// category: Chat
