import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as StatusQUtils
import StatusQ.Controls
import StatusQ.Controls.Validators

import utils

import "../stores"
import "../panels"
import "../../common"

Item {
    id: root

    property AddAccountStore store

    signal watchOnlyAccountsLimitReached()
    signal keypairLimitReached()
    signal derivationPathExpanded()

    implicitHeight: layout.implicitHeight

    Component.onCompleted: {
        if (root.store.addAccountModule.selectedColorId === "") {
            colorSelection.selectedColorIndex = Math.floor(Math.random() * colorSelection.model.length)
        }
        else {
            let ind = Utils.getColorIndexForId(Theme.palette, root.store.addAccountModule.selectedColorId)
            colorSelection.selectedColorIndex = ind
        }

        if (root.store.addAccountModule.selectedEmoji === "") {
            // TODO: Reuse status-go RandomWalletEmoji
            root.store.addAccountModule.selectedEmoji = StatusQUtils.Emoji.getRandomEmoji()
        }

        accountName.text = root.store.addAccountModule.accountName
        if (root.store.addAccountModule.selectedEmoji !== "") {
            accountName.input.asset.emoji = root.store.addAccountModule.selectedEmoji;
        } else {
            accountName.input.asset.isLetterIdenticon = true;
        }

        if (!StatusQUtils.Utils.isMobile) {
            accountName.input.edit.forceActiveFocus()
        }
        accountName.validate(true)
    }

    QtObject {
        id: d
        readonly property bool isEdit: root.store.editMode
        property var emojiPopup: null

        function openEmojiPopup(showLeft) {
            Global.openEmojiPopup({
                directParent: accountName,
                relativeY: accountName.height + Theme.halfPadding
            }, popup => {
                if (!showLeft) {
                    popup.relativeX = accountName.width - popup.width
                }
                d.emojiPopup = popup
            })
        }
    }

    Connections {
        target: d.emojiPopup

        function onEmojiSelected (emojiText, atCursor) {
            root.store.addAccountModule.selectedEmoji = emojiText
            accountName.input.asset.isLetterIdenticon = false
            accountName.input.asset.emoji = emojiText
        }
        function onClosed() {
            d.emojiPopup = null
        }
    }

    Component {
        id: spacer
        Rectangle {
            color: Theme.palette.baseColor4
        }
    }

    ColumnLayout {
        id: layout
        width: parent.width
        spacing: 0

        Loader {
            Layout.preferredHeight: root.Theme.defaultPadding
            Layout.fillWidth: true
            sourceComponent: spacer
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.padding

            Layout.margins: Theme.padding

            StatusInput {
                id: accountName
                objectName: "AddAccountPopup-AccountName"

                Layout.fillWidth: true

                placeholderText: qsTr("Account name")
                label: qsTr("Name")
                charLimit: 20
                text: root.store.addAccountModule.accountName
                input.isIconSelectable: true
                input.leftPadding: Theme.padding
                input.asset.color: Utils.getColorForId(Theme.palette, root.store.addAccountModule.selectedColorId)
                onIconClicked: {
                    d.openEmojiPopup(true)
                }
                input.rightComponent: StatusFlatRoundButton {
                    objectName: "AddAccountPopup-AccountEmoji"
                    width: 30
                    height: 30
                    radius: 30
                    icon.name: "emojis"
                    icon.width: 24
                    icon.height: 24
                    onClicked: {
                        d.openEmojiPopup(false)
                    }
                }
                validators: [
                    StatusMinLengthValidator {
                        errorMessage: qsTr("Account name must be at least %n character(s)", "", Constants.addAccountPopup.keyPairAccountNameMinLength)
                        minLength: Constants.addAccountPopup.keyPairAccountNameMinLength
                    },
                    StatusRegularExpressionValidator {
                        regularExpression: Constants.regularExpressions.alphanumericalWithSpace
                        errorMessage: Constants.errorMessages.alphanumericalWithSpaceRegExp
                    }
                ]

                onTextChanged: {
                    root.store.addAccountModule.accountName = text
                    if (input.asset.emoji === "") {
                        input.letterIconName = text;
                    }
                }

                onKeyPressed: event => {
                    root.store.submitPopup(event)
                }

                onValidChanged: {
                    root.store.accountNameIsValid = accountName.valid
                }
            }

            StatusColorSelectorGrid {
                id: colorSelection
                objectName: "AddAccountPopup-AccountColor"

                Layout.fillWidth: true
                model: Theme.palette.customisationColorsArray
                title.color: Theme.palette.directColor1
                title.text: qsTr("Colour")
                selectedColorIndex: -1

                onSelectedColorChanged: {
                    root.store.addAccountModule.selectedColorId = Utils.getIdForColor(Theme.palette, selectedColor)
                }
            }

            SelectOrigin {
                Layout.fillWidth: true

                userProfilePublicKey: root.store.userProfilePublicKey
                originModel: root.store.editMode? [] : root.store.originModel
                selectedOrigin: root.store.selectedOrigin
                caretVisible: !root.store.editMode
                enabled: !root.store.editMode

                onOriginSelected: {
                    if (keyUid === Constants.appTranslatableConstants.addAccountLabelOptionAddWatchOnlyAcc) {
                        if (root.store.remainingWatchOnlyAccountCapacity() === 0) {
                            root.watchOnlyAccountsLimitReached()
                            return
                        }
                    }
                    if (keyUid === Constants.appTranslatableConstants.addAccountLabelOptionAddNewMasterKey) {
                        if (root.store.remainingKeypairCapacity() === 0) {
                            root.keypairLimitReached()
                            return
                        }
                        root.store.currentState.doSecondaryAction()
                        return
                    }
                    root.store.changeSelectedOrigin(keyUid)
                }
            }

            WatchOnlyAddressSection {
                Layout.fillWidth: true

                spacing: Theme.padding
                visible: !root.store.editMode &&
                         root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.unknown &&
                         root.store.selectedOrigin.keyUid === Constants.appTranslatableConstants.addAccountLabelOptionAddWatchOnlyAcc

                store: root.store

                onVisibleChanged: {
                    reset()
                }
            }
        }

        Loader {
            Layout.preferredHeight: Theme.padding
            Layout.fillWidth: true
            sourceComponent: spacer
        }

        DerivationPathSection {
            id: derivationPathSection
            Layout.fillWidth: true
            visible: root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.profile ||
                     root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.seedImport
            store: root.store

            onExpanded: root.derivationPathExpanded()
        }

        AddressWithAddressDetails {
            id: addressWithDetails
            Layout.fillWidth: true
            Layout.margins: Theme.padding
            spacing: Theme.halfPadding
            revealNeedsPassword: root.store.addressRevealNeedsPassword
                                 && root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.privateKeyImport
            visible: root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.privateKeyImport ||
                     root.store.editMode &&
                     root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.unknown &&
                     root.store.selectedOrigin.keyUid === Constants.appTranslatableConstants.addAccountLabelOptionAddWatchOnlyAcc

            addressText: root.store.editMode? qsTr("Account") : qsTr("Public address of private key")
            addressDetailsItem: root.store.selectedOrigin.pairType === Constants.addAccountPopup.keyPairType.privateKeyImport?
                                    root.store.privateKeyAccAddress
                                  : root.store.watchOnlyAccAddress
            displayDetails: !root.store.editMode
            displayCopyButton: root.store.editMode
            addressColor: root.store.editMode? Theme.palette.baseColor1 : Theme.palette.directColor1
        }

        Loader {
            Layout.preferredHeight: Theme.padding
            Layout.fillWidth: true
            visible: derivationPathSection.visible || addressWithDetails.visible
            sourceComponent: spacer
        }
    }
}
