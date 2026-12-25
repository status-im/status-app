import QtQuick
import QtQuick.Controls // for Popup.xxx

import StatusQ // for RXValidator
import StatusQ.Components
import StatusQ.Controls
import StatusQ.Controls.Validators
import StatusQ.Core
import StatusQ.Core.Backpressure
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups.Dialog

import utils
import AppLayouts.Profile.helpers

StatusDialog {
    id: root
    objectName: "AddEditSavedAddressPopup"

    required property var isChecksumValidForAddress
    required property var getWalletAccount
    required property var getSavedAddress
    required property var remainingCapacityForSavedAddresses
    required property var savedAddressNameExists
    property var contactsModel

    signal populateContactDetails(string publicKey)
    signal fetchProfileShowcaseAccountsByAddressRequested(string address)
    signal createOrUpdateSavedAddressRequested(string name, string address, string ens, string colorId)
    signal scanQrRequested()

    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    width: 477
    fillHeightOnBottomSheet: true

    title: d.editMode? qsTr("Edit saved address") : qsTr("Add new saved address")
    subtitle: d.editMode? d.name : ""

    function initWithParams(params = {}) {
        d.storedName = params.name?? ""
        d.storedColorId = params.colorId?? ""

        d.editMode = params.edit?? false
        d.addAddress = params.addAddress?? false
        d.name = d.storedName
        nameInput.input.dirty = false
        d.address = params.address?? Constants.zeroAddress
        d.ens = params.ens?? ""
        d.colorId = d.storedColorId

        d.initialized = true

        if (d.colorId === "") {
            colorSelection.selectedColorIndex = Math.floor(Math.random() * colorSelection.model.length)
        }
        else {
            let ind = Utils.getColorIndexForId(Theme.palette, d.colorId)
            colorSelection.selectedColorIndex = ind
        }

        if (d.addressInputIsENS)
            addressInput.setPlainText(d.ens)
        else
            addressInput.setPlainText("%1".arg(d.address == Constants.zeroAddress? "" : d.address))

        nameInput.input.edit.forceActiveFocus()
    }

    function enterAddress(address: string) {
        addressInput.setPlainText(address.trim())
        addressInput.input.cursorPosition = addressInput.input.edit.length
    }

    function profileShowcaseAccountsByAddressFetched(accounts) {
        if (d.editMode || !d.addressInputIsAddress || d.addressAlreadyAddedToWalletError || d.addressAlreadyAddedToSavedAddressesError)
            return
        d.cardsModel.clear()
        d.checkingContactsAddressInProgress = false
        try {
            let accountsJson = JSON.parse(accounts)
            d.contactsWithSameAddress = accountsJson.length
            addressInput.errorMessageCmp.visible = d.contactsWithSameAddress > 0
            addressInput.errorMessageCmp.color = root.Theme.palette.warningColor1
            addressInput.errorMessageCmp.text = ""
            if (d.contactsWithSameAddress === 1)
                addressInput.errorMessageCmp.text = qsTr("This address belongs to a contact")
            if (d.contactsWithSameAddress > 1)
                addressInput.errorMessageCmp.text = qsTr("This address belongs to the following contacts")

            d.contactsToProcess = accountsJson.map(account => account.contactId)
            for (let i = 0; i < accountsJson.length; ++i) {
                const contactEntry = d.getContactModelEntry(accountsJson[i].contactId)
                if (!contactEntry.available) {
                    // Waiting for contact details to be populated
                    continue
                }
                d.processContactDetails(contactEntry.contactDetails)
            }
        }
        catch (e) {
            console.warn("error parsing fetched accounts for contact: ", e.message)
        }
    }

    enum CardType {
        Contact,
        WalletAccount,
        SavedAddress
    }

    QtObject {
        id: d

        property bool editMode: false
        property bool addAddress: false
        property alias name: nameInput.text
        readonly property string normalizedName: d.name.trim()
        property string address: Constants.zeroAddress // Setting as zero address since we don't have the address yet
        property string ens: ""
        property string colorId: ""

        property string storedName: ""
        property string storedColorId: ""

        property bool addressInputValid: d.editMode ||
                                         addressInput.input.dirty &&
                                         d.addressInputIsAddress &&
                                         !d.minAddressLengthRequestError &&
                                         !d.addressAlreadyAddedToWalletError &&
                                         !d.addressAlreadyAddedToSavedAddressesError
        readonly property bool valid: d.addressInputValid && nameInput.valid
        readonly property bool dirty: nameInput.input.dirty && (!d.editMode || d.storedName !== d.normalizedName)
                                      || !d.editMode
                                      || d.colorId.toUpperCase() !== d.storedColorId.toUpperCase()

        property bool incorrectChecksum: {
            // ENS resolves to a lowercase address, which has no checksum to verify
            if (d.addressInputIsAddress && !d.addressInputIsENS) {
                return !root.isChecksumValidForAddress(d.address)
            }
            return false
        }

        readonly property bool addressInputIsENS: !!d.ens &&
                                                  Utils.isValidEns(d.ens)
        readonly property bool addressInputIsAddress: !!d.address &&
                                                      d.address != Constants.zeroAddress &&
                                                      Utils.isAddress(d.address)
        readonly property bool addressInputHasError: !!addressInput.errorMessageCmp.text
        onAddressInputHasErrorChanged: addressInput.input.valid = !addressInputHasError // can't use binding because valid is overwritten in StatusInput

        property ListModel cardsModel: ListModel {}

        // possible errors/warnings
        readonly property int minAddressLen: 1
        property bool minAddressLengthRequestError: false
        property bool addressAlreadyAddedToWalletError: false
        property bool addressAlreadyAddedToSavedAddressesError: false
        property bool checkingContactsAddressInProgress: false
        property int contactsWithSameAddress: 0

        property var sharedContactModelEntryLoader: Loader {
            property string publicKey: ""

            active: false

            sourceComponent: ContactModelEntry {
                id: contactModelEntry
                publicKey: d.sharedContactModelEntryLoader.publicKey
                contactsModel: root.contactsModel
                onPopulateContactDetailsRequested: {
                    root.populateContactDetails(d.sharedContactModelEntryLoader.publicKey)
                }
                onAvailableChanged: {
                    if (contactModelEntry.available) {
                        d.processContactDetails(contactModelEntry.contactDetails)
                    }
                }
            }
        }

        function getContactModelEntry(pubkey) {
            d.sharedContactModelEntryLoader.active = false
            d.sharedContactModelEntryLoader.publicKey = pubkey
            d.sharedContactModelEntryLoader.active = true
            return d.sharedContactModelEntryLoader.item
        }

        function checkIfAddressIsAlreadyAddedToWallet(address) {
            let account = root.getWalletAccount(address)
            d.cardsModel.clear()
            d.addressAlreadyAddedToWalletError = !!account.name
            if (!d.addressAlreadyAddedToWalletError) {
                return
            }
            d.cardsModel.append({
                                    type: AddEditSavedAddressPopup.CardType.WalletAccount,
                                    address: account.mixedcaseAddress,
                                    title: account.name,
                                    icon: "",
                                    emoji: account.emoji,
                                    color: Utils.getColorForId(root.Theme.palette, account.colorId).toString().toUpperCase()
                                })
        }

        function checkIfAddressIsAlreadyAddedToSavedAddresses(address) {
            let savedAddress = root.getSavedAddress(address)
            d.cardsModel.clear()
            d.addressAlreadyAddedToSavedAddressesError = !!savedAddress.address
            if (!d.addressAlreadyAddedToSavedAddressesError) {
                return
            }
            d.cardsModel.append({
                                    type: AddEditSavedAddressPopup.CardType.SavedAddress,
                                    address: savedAddress.ens || savedAddress.address,
                                    title: savedAddress.name,
                                    icon: "",
                                    emoji: "",
                                    color: Utils.getColorForId(root.Theme.palette, savedAddress.colorId).toString().toUpperCase()
                                })
        }

        property bool resolvingEnsNameInProgress: false
        property string ensLookupId: Utils.uuid()
        readonly property var validateEnsAsync: Backpressure.debounce(root, 500, function (value) {
            if (value !== d.ens)
                return
            var name = value.startsWith("@") ? value.substring(1) : value
            mainModule.resolveENS(name, d.ensLookupId)
        });

        /// Ensures that the \c root.address is not reset when the initial text is set
        property bool initialized: false

        function resetAddressValues(fullReset) {
            if (fullReset) {
                d.ens = ""
                d.address = Constants.zeroAddress
            }

            d.cardsModel.clear()
            d.contactsToProcess = []
            d.ensLookupId = Utils.uuid()
            d.resolvingEnsNameInProgress = false
            d.checkingContactsAddressInProgress = false
        }

        function checkForAddressInputOwningErrorsWarnings() {
            d.addressAlreadyAddedToWalletError = false
            d.addressAlreadyAddedToSavedAddressesError = false

            if (d.addressInputIsAddress) {
                d.checkIfAddressIsAlreadyAddedToWallet(d.address)
                if (d.addressAlreadyAddedToWalletError) {
                    addressInput.errorMessageCmp.text = qsTr("You cannot add your own account as a saved address")
                    addressInput.errorMessageCmp.visible = true
                    return
                }
                d.checkIfAddressIsAlreadyAddedToSavedAddresses(d.address)
                if (d.addressAlreadyAddedToSavedAddressesError) {
                    addressInput.errorMessageCmp.text = qsTr("This address is already saved")
                    addressInput.errorMessageCmp.visible = true
                    return
                }

                d.checkingContactsAddressInProgress = true
                d.contactsWithSameAddress = 0
                root.fetchProfileShowcaseAccountsByAddressRequested(d.address)
                return
            }

            addressInput.errorMessageCmp.text = qsTr("Not registered ens address")
            addressInput.errorMessageCmp.visible = true
        }

        function checkForAddressInputErrorsWarnings() {
            addressInput.errorMessageCmp.visible = false
            addressInput.errorMessageCmp.color = root.Theme.palette.dangerColor1
            addressInput.errorMessageCmp.text = ""

            d.minAddressLengthRequestError = false

            if (d.editMode || !addressInput.input.dirty || !addressInput.plainText) {
                return
            }

            if (d.addressInputIsENS || d.addressInputIsAddress) {
                let value = d.ens || d.address
                if (value.trim().length < d.minAddressLen) {
                    d.minAddressLengthRequestError = true
                    addressInput.errorMessageCmp.text = qsTr("Please enter an ethereum address")
                    addressInput.errorMessageCmp.visible = true
                    return
                }
            }

            if (d.addressInputIsENS) {
                d.resolvingEnsNameInProgress = true
                d.validateEnsAsync(d.ens)
                return
            }

            if (d.addressInputIsAddress) {
                d.checkForAddressInputOwningErrorsWarnings()
                return
            }

            addressInput.errorMessageCmp.text = qsTr("Ethereum address invalid")
            addressInput.errorMessageCmp.visible = true
        }

        function submit(event) {
            if (!d.valid
                    || !d.dirty
                    || event !== undefined && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
                return

            if (!d.editMode && root.remainingCapacityForSavedAddresses() === 0) {
                Global.openLimitReachedPopup(Constants.LimitWarning.SavedAddresses)
                return
            }

            root.createOrUpdateSavedAddressRequested(d.normalizedName, d.address, d.ens, d.colorId)
            root.close()
        }

        property var contactsToProcess: []

        function processContactDetails(contactDetails) {
            let index = d.contactsToProcess.indexOf(contactDetails.publicKey)
            if (index === -1) {
                return
            }
            // Remove from the list
            d.contactsToProcess.splice(index, 1)
            // Process by adding to cards model
            d.cardsModel.append({
                type: AddEditSavedAddressPopup.CardType.Contact,
                address: contactDetails.address,
                title: ProfileUtils.displayName(contactDetails.localNickname, contactDetails.name, contactDetails.displayName, contactDetails.alias),
                icon: contactDetails.icon,
                emoji: "",
                color: Utils.colorForColorId(root.Theme.palette, contactDetails.colorId),
                onlineStatus: contactDetails.onlineStatus
            })
            // If there are still contacts to process, get their details
            if (d.contactsToProcess.length > 0) {
                const nextContactEntry = d.getContactModelEntry(d.contactsToProcess[0])
                if (!nextContactEntry.available) {
                    // Waiting for contact details to be populated
                    return
                }
                d.processContactDetails(nextContactEntry.contactDetails)
            }
        }
    }

    Connections {
        target: mainModule
        function onResolvedENS(resolvedPubKey: string, resolvedAddress: string, uuid: string) {
            if (uuid !== d.ensLookupId) {
                return
            }

            d.resolvingEnsNameInProgress = false
            d.address = resolvedAddress
            try { // allows to avoid issues in storybook without much refactoring
                d.checkForAddressInputOwningErrorsWarnings()
            }
            catch (e) {
            }
        }
    }

    StatusScrollView {
        id: scrollView

        anchors.fill: parent
        padding: 0
        topPadding: Theme.bigPadding
        contentWidth: availableWidth

        Column {
            id: column

            width: scrollView.availableWidth
            height: childrenRect.height

            spacing: Theme.xlPadding

            StatusInput {
                id: nameInput
                objectName: "savedAddressNameStatusInput"
                width: parent.width
                anchors.horizontalCenter: parent.horizontalCenter
                charLimit: 24
                input.edit.objectName: "savedAddressNameInput"
                placeholderText: qsTr("Address name")
                label: qsTr("Name")
                validators: [
                    StatusValidator {
                        name: "check-name-not-empty"
                        validate: (value) => {
                                      return value.trim().length > 0
                                  }
                        errorMessage: qsTr("Please name your saved address")
                    },
                    StatusValidator {
                        property bool isEmoji: false

                        name: "check-for-no-emojis"
                        validatorObj: RXValidator { regularExpression: Constants.regularExpressions.alphanumericalExpanded1 }
                        validate: (value) => {
                                      const normalizedValue = value.trim()
                                      if (!normalizedValue) {
                                          return true
                                      }

                                      Constants.regularExpressions.emoji.lastIndex = 0
                                      isEmoji = Constants.regularExpressions.emoji.test(normalizedValue)
                                      if (isEmoji){
                                          return false
                                      }

                                      return validatorObj.test(normalizedValue)
                                  }
                        errorMessage: isEmoji?
                                          Constants.errorMessages.emojRegExp
                                        : Constants.errorMessages.alphanumericalExpanded1RegExp
                    },
                    StatusValidator {
                        name: "check-saved-address-existence"
                        validate: (value) => {
                                      const normalizedValue = value.trim()
                                      return !root.savedAddressNameExists(normalizedValue)
                                      || d.editMode && d.storedName == normalizedValue
                                  }
                        errorMessage: qsTr("Name already in use")
                    }
                ]
                input.clearable: true
                input.rightPadding: 16
                input.tabNavItem: addressInput

                onKeyPressed: event => {
                    d.submit(event)
                }
            }

            StatusInput {
                id: addressInput
                width: parent.width
                anchors.horizontalCenter: parent.horizontalCenter
                label: qsTr("Address")
                objectName: "savedAddressAddressInput"
                input.edit.objectName: "savedAddressAddressInputEdit"
                placeholderText: qsTr("Enter ENS name or address")
                minimumHeight: Constants.addAccountPopup.itemHeight
                maximumHeight: Constants.addAccountPopup.itemHeight
                enabled: !(d.editMode || d.addAddress)
                input.inputMethodHints: SQUtils.Utils.isMobile ? Qt.ImhSensitiveData : Qt.ImhNone // no new lines from the mobile keyboard
                input.rightComponent: addressInputActions
                input.rightPadding: Theme.halfPadding
                input.leftIcon: false
                input.tabNavItem: nameInput

                warningMode: d.incorrectChecksum
                warningMessage: qsTr("Checksum of the entered address is incorrect")

                multiline: true

                readonly property bool loading: d.resolvingEnsNameInProgress || d.checkingContactsAddressInProgress
                property string plainText

                Component {
                    id: addressInputActions

                    Row {
                        objectName: "addressInputActions"

                        StatusLoadingIndicator {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: addressInput.loading
                        }

                        StatusIcon {
                            objectName: "addressValidIcon"
                            anchors.verticalCenter: parent.verticalCenter
                            width: 17
                            height: 17
                            visible: !addressInput.loading && d.addressInputValid && !d.editMode
                            icon: "checkbox"
                            color: addressInput.enabled ? Theme.palette.primaryColor1 : Theme.palette.baseColor1
                        }

                        StatusFlatRoundButton {
                            objectName: "scanButton"
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: 32
                            implicitHeight: 32
                            visible: addressInput.enabled
                            icon.name: "qr-scan"
                            tooltip.text: qsTr("Scan")
                            Accessible.name: tooltip.text
                            onClicked: root.scanQrRequested()
                        }

                        StatusPasteButton {
                            objectName: "pasteButton"
                            anchors.verticalCenter: parent.verticalCenter
                            visible: addressInput.enabled && !addressInput.input.edit.length
                            iconOnly: true
                            onPasted: (text) => root.enterAddress(text)
                        }

                        StatusClearButton {
                            objectName: "clearButton"
                            anchors.verticalCenter: parent.verticalCenter
                            visible: addressInput.enabled && !!addressInput.input.edit.length
                            Accessible.name: tooltip.text
                            onClicked: {
                                root.enterAddress("")
                                addressInput.input.edit.forceActiveFocus()
                            }
                        }
                    }
                }

                onTextChanged: {
                    if (!d.initialized)
                        return

                    const newText = text.trim()

                    if (plainText !== newText) {
                        plainText = newText
                        if (text !== plainText) {
                            const curPos = input.cursorPosition
                            setPlainText(plainText)
                            input.cursorPosition = Math.min(curPos, input.edit.length)
                        }

                        // Reset
                        d.resetAddressValues(plainText.length == 0)

                        if (plainText.length > 0 && !d.editMode) {
                            // Update root values
                            if (Utils.isLikelyEnsName(plainText)) {
                                d.ens = plainText
                                d.address = Constants.zeroAddress
                            }
                            else {
                                d.ens = ""
                                d.address = plainText
                            }
                        }

                        d.checkForAddressInputErrorsWarnings()
                    }
                }

                onKeyPressed: (event) => {
                    d.submit(event)
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        event.accepted = true
                }

                function setPlainText(newText) {
                    text = newText
                }
            }

            Column {
                objectName: "addressCards"
                width: scrollView.availableWidth
                visible: d.cardsModel.count > 0

                spacing: Theme.halfPadding

                Repeater {
                    model: d.cardsModel

                    StatusListItem {
                        width: parent.width
                        border.width: 1
                        border.color: Theme.palette.baseColor2
                        anchors.horizontalCenter: parent.horizontalCenter
                        title: model.title
                        subTitle: model.address
                        statusListItemSubTitle.font.pixelSize: Theme.tertiaryTextFontSize
                        sensor.hoverEnabled: false
                        statusListItemIcon.badge.visible: model.type === AddEditSavedAddressPopup.CardType.Contact
                        statusListItemIcon.badge.color: model.type === AddEditSavedAddressPopup.CardType.Contact && model.onlineStatus === 1?
                                                            Theme.palette.successColor1
                                                          : Theme.palette.baseColor1
                        statusListItemIcon.hoverEnabled: false

                        asset {
                            width: 40
                            height: 40
                            name: model.icon
                            isImage: model.icon !== ""
                            emoji: model.emoji
                            color: model.color
                            isLetterIdenticon: !model.icon
                            letterIdenticonBgWithAlpha: model.type === AddEditSavedAddressPopup.CardType.SavedAddress
                            charactersLen: 2
                        }
                    }
                }
            }

            StatusColorSelectorGrid {
                id: colorSelection
                objectName: "addSavedAddressColor"
                width: parent.width
                anchors.horizontalCenter: parent.horizontalCenter
                model: Theme.palette.customisationColorsArray
                title.color: Theme.palette.directColor1
                title.text: qsTr("Colour")
                selectedColorIndex: -1

                onSelectedColorChanged: {
                    d.colorId = Utils.getIdForColor(Theme.palette, selectedColor)
                }
            }
        }
    }

    footer: StatusDialogFooter {
       rightButtons: ObjectModel {
           StatusButton {
               text: d.editMode? qsTr("Save") : qsTr("Add address")
               enabled: d.valid && d.dirty
               onClicked: {
                   d.submit()
               }
               objectName: "addSavedAddress"
           }
       }
   }
}
