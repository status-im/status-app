import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models

import utils

import StatusQ
import StatusQ.Controls
import StatusQ.Controls.Validators
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Popups.Dialog

import AppLayouts.Profile.helpers
import AppLayouts.Profile.stores
import AppLayouts.stores as AppLayoutStores
import shared.stores as SharedStores

StatusDialog {
    id: root

    property AppLayoutStores.ContactsStore contactsStore
    property SharedStores.UtilsStore utilsStore

    title: qsTr("Send Contact Request to chat key")
    padding: d.contentMargins
    fullScreenSheet: true

    QtObject {
        id: d

        readonly property int maxMsgLength: 280
        readonly property int minMsgLength: 1
        readonly property int msgHeight: 152
        readonly property int contentSpacing: 5
        readonly property int contentMargins: 16

        property string realChatKey: ""
        property string elidedChatKey: realChatKey.length > 32?
                                           realChatKey.substring(0, 15) + "..." + realChatKey.substring(realChatKey.length - 16) :
                                           realChatKey

        readonly property bool validChatKey: lookup.result !== ContactLookup.Result.None
                                             && lookup.result !== ContactLookup.Result.NotFound
        readonly property bool isOwnKey: lookup.result === ContactLookup.Result.OwnKey
        property bool showPasteButton: true
        readonly property bool showChatKeyValidationIndicator: lookup.result !== ContactLookup.Result.None
        property int showChatKeyValidationIndicatorSize: 24

        function textChanged(text) {
            d.realChatKey = text
            if (text === "")
                d.showPasteButton = true
            lookup.find(text)
            // A profile link gives way to the key it holds
            if (Utils.isStatusDeepLink(text) && lookup.lookupKey)
                d.realChatKey = lookup.lookupKey
        }
    }

    ContactLookup {
        id: lookup

        contactsStore: root.contactsStore
        utilsStore: root.utilsStore
        parseContactUrl: link => Utils.parseContactUrl(link)
        onResultChanged: {
            if (lookup.result !== ContactLookup.Result.None)
                d.showPasteButton = false
        }
    }

    Component {
        id: chatKeyValidationIndicator
        Item {
            implicitWidth: d.showChatKeyValidationIndicatorSize
            implicitHeight: d.showChatKeyValidationIndicatorSize
            anchors.verticalCenter: parent.verticalCenter
            StatusIcon {
                anchors.fill: parent
                icon: d.validChatKey && !d.isOwnKey ? "checkmark-circle" : "close-circle"
                color: d.validChatKey && !d.isOwnKey? Theme.palette.successColor1 : Theme.palette.dangerColor1
            }
        }
    }

    Component {
        id: pasteButtonComponent
        StatusPasteButton {
            anchors.verticalCenter: parent.verticalCenter
            onPasted: (text) => {
                d.realChatKey = text
                d.showPasteButton = false
                d.textChanged(d.realChatKey)
            }
        }
    }

    contentItem: ColumnLayout {
        id: content
        spacing: d.contentSpacing
        width: root.width

        StatusInput {
            id: chatKeyInput
            input.edit.objectName: "SendContactRequestModal_ChatKey_Input"
            Layout.preferredWidth: parent.width
            placeholderText: qsTr("Enter chat key here")
            input.text: input.edit.focus? d.realChatKey : d.elidedChatKey
            input.rightComponent: {
                if(d.showPasteButton)
                    return pasteButtonComponent
                else if(d.showChatKeyValidationIndicator)
                    return chatKeyValidationIndicator
                else
                    return null
            }
            input.onTextChanged: {
                if(input.edit.focus)
                {
                    d.textChanged(text)
                }
            }
            errorMessageCmp {
                visible: !!chatKeyInput.errorMessageCmp.text
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSize(13)
                text: {
                    switch (lookup.result) {
                    case ContactLookup.Result.OwnKey:
                        return qsTr("Cannot send a contact request to oneself")
                    case ContactLookup.Result.Blocked:
                        return qsTr("This user is blocked. Unblock to send a contact request.")
                    case ContactLookup.Result.Pending:
                        return qsTr("You already sent a contact request.")
                    case ContactLookup.Result.Received:
                        return qsTr("This user already sent you a contact request.")
                    case ContactLookup.Result.Contacts:
                        return qsTr("You are already contacts.")
                    default:
                        return ""
                    }
                }
            }
        }

        StatusInput {
            id: messageInput
            input.edit.objectName: "SendContactRequestModal_SayWhoYouAre_Input"
            charLimit: d.maxMsgLength
            Layout.preferredWidth: parent.width
            placeholderText: qsTr("Say who you are / why you want to become a contact...")
            input.multiline: true
            minimumHeight: d.msgHeight
            maximumHeight: d.msgHeight
            input.verticalAlignment: TextEdit.AlignTop

            validators: [StatusMinLengthValidator {
                    minLength: d.minMsgLength
                    errorMessage: Utils.getErrorMessage(messageInput.errors, qsTr("who are you"))
                }]
        }

        Item {
            Layout.fillHeight: true
        }
    }

    footer: StatusDialogFooter {
        spacing: Theme.padding

        rightButtons: ObjectModel {
            StatusButton {
                enabled: lookup.result === ContactLookup.Result.Found
                         && (messageInput.valid || messageInput.composing)
                focusPolicy: Qt.TabFocus
                objectName: "SendContactRequestModal_Send_Button"
                text: qsTr("Send Contact Request")
                onClicked: {
                    if (!messageInput.commitAndValidate())
                        return

                    root.contactsStore.sendContactRequest(lookup.publicKey, messageInput.text)
                    root.close()
                }
            }
        }
    }
}
