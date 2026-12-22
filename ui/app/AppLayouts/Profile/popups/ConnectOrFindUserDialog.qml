import QtQuick
import QtQuick.Layouts

import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups.Dialog

import AppLayouts.Profile.helpers
import AppLayouts.stores as AppLayoutStores
import shared.stores as SharedStores

StatusDialog {
    id: root

    required property AppLayoutStores.ContactsStore contactsStore
    required property SharedStores.UtilsStore utilsStore
    // Gives the contact data a profile link holds, or null
    property var parseContactUrl: link => null

    // A ContactLookup.Result
    readonly property int searchResult: lookup.result

    signal myQrCodeRequested()
    signal scanQrRequested()
    signal sendContactRequestRequested(string publicKey)
    signal reviewContactRequestRequested(string publicKey)

    function findUser(text: string) : void {
        input.text = text.trim()
    }

    function connectTo(link: string) : void {
        d.scannedLink = link
        scanLookup.find(link)
    }

    title: qsTr("Connect or find user")
    footer: null
    width: 360
    fillHeightOnBottomSheet: true
    topPadding: 20
    // Pinned on the dialog: it hands its own padding on to the content
    Theme.padding: Theme.defaultPadding

    QtObject {
        id: d

        readonly property bool resultIsGood: lookup.result === ContactLookup.Result.Found
                                             || lookup.result === ContactLookup.Result.Contacts
                                             || lookup.result === ContactLookup.Result.Received
        readonly property bool resultIsBad: lookup.result === ContactLookup.Result.NotFound
                                            || lookup.result === ContactLookup.Result.OwnKey
                                            || lookup.result === ContactLookup.Result.Blocked
        property string scannedLink
        readonly property int textIndent: 2
        readonly property int inputButtonMargin: 4
    }

    ContactLookup {
        id: lookup

        contactsStore: root.contactsStore
        utilsStore: root.utilsStore
        parseContactUrl: root.parseContactUrl
    }

    ContactLookup {
        id: scanLookup

        contactsStore: root.contactsStore
        utilsStore: root.utilsStore
        parseContactUrl: root.parseContactUrl
        onResultChanged: {
            if (!d.scannedLink || result === ContactLookup.Result.None)
                return
            const link = d.scannedLink
            d.scannedLink = ""
            if (result === ContactLookup.Result.Found)
                root.sendContactRequestRequested(publicKey)
            else
                root.findUser(link)
        }
    }

    contentItem: ColumnLayout {
        spacing: Theme.halfPadding

        StatusBaseText {
            objectName: "connectTitle"
            Layout.fillWidth: true
            Layout.leftMargin: d.textIndent
            Layout.rightMargin: d.textIndent
            text: qsTr("Connect")
            font.weight: Font.DemiBold
        }

        StatusBaseText {
            objectName: "connectText"
            Layout.fillWidth: true
            Layout.topMargin: -4
            Layout.leftMargin: d.textIndent
            Layout.rightMargin: d.textIndent
            text: qsTr("Scan another user's profile QR code or show them yours to start a contact request")
            lineHeightMode: Text.FixedHeight
            lineHeight: 22
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 10
            spacing: Theme.halfPadding
            uniformCellSizes: true

            StatusButton {
                objectName: "myQrButton"
                Layout.fillWidth: true
                icon.name: "qr"
                text: qsTr("My QR")
                onClicked: root.myQrCodeRequested()
            }

            StatusButton {
                objectName: "scanQrButton"
                Layout.fillWidth: true
                icon.name: "qr-scan"
                text: qsTr("Scan QR")
                onClicked: root.scanQrRequested()
            }
        }

        StatusBaseText {
            objectName: "findTitle"
            Layout.fillWidth: true
            Layout.topMargin: Theme.padding
            Layout.leftMargin: d.textIndent
            Layout.rightMargin: d.textIndent
            text: qsTr("Find")
            font.weight: Font.DemiBold
        }

        StatusBaseText {
            objectName: "findText"
            Layout.fillWidth: true
            Layout.leftMargin: d.textIndent
            Layout.rightMargin: d.textIndent
            text: qsTr("Search users on Status")
        }

        StatusTextArea {
            id: input
            objectName: "findUserInput"
            Layout.fillWidth: true
            implicitHeight: Math.max(implicitBackgroundHeight, contentHeight + topPadding + bottomPadding)
            leftPadding: 12
            rightPadding: Math.max(clearButton.width, pasteButton.width) + d.inputButtonMargin
            topPadding: 13
            bottomPadding: 13
            verticalAlignment: TextEdit.AlignVCenter
            wrapMode: TextEdit.WrapAnywhere
            font.pixelSize: Theme.additionalTextSize
            placeholderText: qsTr("Paste a chat key, ENS name or profile link")
            placeholderWrapMode: Text.NoWrap
            Accessible.name: SQUtils.Utils.formatAccessibleName(placeholderText, objectName)
            EnterKey.type: Qt.EnterKeyDone
            Keys.onReturnPressed: event => event.accepted = true
            Keys.onEnterPressed: event => event.accepted = true
            Keys.onTabPressed: input.nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocusReason)
            Keys.onBacktabPressed: input.nextItemInFocusChain(false).forceActiveFocus(Qt.BacktabFocusReason)
            onTextChanged: {
                // a paste or the on-screen keyboard can still bring a line break
                const oneLine = input.text.replace(/[\r\n\t]+/g, "")
                if (oneLine !== input.text) {
                    input.text = oneLine
                    input.cursorPosition = input.length
                    return
                }
                lookup.find(input.text)
            }

            background: Rectangle {
                implicitHeight: 44
                radius: Theme.radius
                color: Theme.palette.statusAppNavBar.backgroundColor
                border.width: 1
                border.color: input.cursorVisible ? Theme.palette.primaryColor1
                                                  : input.hovered ? Theme.palette.primaryColor2 : Theme.palette.primaryColor3
            }

            Rectangle {
                objectName: "resultBorder"
                anchors.fill: parent
                radius: Theme.radius
                color: StatusColors.transparent
                border.width: 1
                border.color: d.resultIsGood ? Theme.palette.successColor1 : Theme.palette.dangerColor1
                visible: d.resultIsGood || d.resultIsBad
            }

            StatusPasteButton {
                id: pasteButton
                objectName: "pasteButton"
                anchors.right: parent.right
                anchors.rightMargin: d.inputButtonMargin
                anchors.verticalCenter: parent.verticalCenter
                iconOnly: true
                visible: !input.length
                onPasted: text => root.findUser(text)
            }

            StatusClearButton {
                id: clearButton
                objectName: "clearButton"
                anchors.right: parent.right
                anchors.rightMargin: d.inputButtonMargin
                anchors.top: parent.top
                anchors.topMargin: 6
                visible: !!input.length
                Accessible.name: tooltip.text
                onClicked: {
                    input.clear()
                    input.forceActiveFocus()
                }
            }
        }

        // Its height is kept, so a result does not resize the dialog
        Item {
            Layout.fillWidth: true
            Layout.topMargin: 4
            implicitHeight: sendButton.implicitHeight

            StatusButton {
                id: sendButton
                objectName: "sendContactRequestButton"
                anchors.fill: parent
                type: StatusBaseButton.Type.Primary
                text: qsTr("Send contact request")
                visible: lookup.result === ContactLookup.Result.Found
                onClicked: root.sendContactRequestRequested(lookup.publicKey)
            }

            StatusButton {
                objectName: "reviewContactRequestButton"
                anchors.fill: parent
                type: StatusBaseButton.Type.Primary
                text: qsTr("Review contact request")
                visible: lookup.result === ContactLookup.Result.Received
                onClicked: root.reviewContactRequestRequested(lookup.publicKey)
            }

            RowLayout {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width)
                spacing: Theme.halfPadding

                StatusIcon {
                    icon: "time"
                    color: Theme.palette.secondaryText
                    visible: lookup.result === ContactLookup.Result.Pending
                }

                StatusBaseText {
                    objectName: "resultText"
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: !!text
                    color: d.resultIsGood ? Theme.palette.successColor1
                                          : d.resultIsBad ? Theme.palette.dangerColor1 : Theme.palette.secondaryText
                    text: {
                        switch (lookup.result) {
                        case ContactLookup.Result.NotFound:
                            return qsTr("No matching profile. Check your input")
                        case ContactLookup.Result.OwnKey:
                            return qsTr("Cannot send a contact request to oneself")
                        case ContactLookup.Result.Blocked:
                            return qsTr("This user is blocked. Unblock to send a contact request.")
                        case ContactLookup.Result.Contacts:
                            return qsTr("You are already contacts")
                        case ContactLookup.Result.Pending:
                            return qsTr("Contact request pending")
                        }
                        return ""
                    }
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
