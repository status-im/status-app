pragma Singleton

import QtQml

QtObject {
    id: root

    property bool appIsReady: false

    signal openPinnedMessagesPopupRequested(var store, var messageStore, var pinnedMessagesModel, string messageToPin, string chatId)
    signal openCommunityProfilePopupRequested(var store, var community, var chatCommunitySectionModule)

    signal openCreateChatView()
    signal closeCreateChatView()

    signal openQRScannerRequested()

    signal blockContactRequested(string publicKey)
    signal unblockContactRequested(string publicKey)

    signal displayToastMessage(string title, string subTitle, string icon, bool loading, int ephNotifType, string url)
    signal displayToastWithActionMessage(string title, string subTitle, string icon, string iconColor, bool loading, int ephNotifType, int actionType, string data)
    signal displayImageToastWithActionMessage(string title, string subTitle, string image, int ephNotifType, int actionType, string data)

    signal openPopupRequested(var popupComponent, var params)
    signal openEmojiPopupRequested(var params, var cb)
    signal openStickersPopupRequested(var params, var cb)
    signal closePopupRequested()
    signal openNicknamePopupRequested(string publicKey, var cb)
    signal openDownloadModalRequested(bool available, string version, string url)
    signal openChangeProfilePicPopup(var cb)
    signal openBackUpSeedPopup()
    signal openImagePopup(var image, string url)
    signal openVideoPopup(string url)
    signal openProfilePopupRequested(string publicKey, var parentPopup, var cb)
    signal openMarkAsIDVerifiedPopup(string publicKey, var cb)
    signal openRemoveIDVerificationDialog(string publicKey, var cb)
    signal openContactRequestPopup(string publicKey, var cb)
    signal openContactRequestPopupWithDefaultMessage(string publicKey, var cb, string defaultMessage, bool messageEditable)
    signal openReviewContactRequestPopup(string publicKey, var cb)
    signal markAsUntrustedRequested(string publicKey)
    signal removeContactRequested(string publicKey)
    signal openInviteFriendsToCommunityPopup(var community, var communitySectionModule, var cb)
    signal openInviteFriendsToCommunityByIdPopup(string communityId, var cb)
    signal openDeleteMessagePopup(string messageId, var messageStore)
    signal openDownloadImageDialog(string imageSource)
    signal openExportControlNodePopup(var community)
    signal openImportControlNodePopup(var community)
    signal openTransferOwnershipPopup(string communityId,
                                      string communityName,
                                      string communityLogo,
                                      var token)
    signal openFinaliseOwnershipPopup(string communityId)
    signal openDeclineOwnershipPopup(string communityId, string communityName)
    signal openFirstTokenReceivedPopup(string communityId,
                                       string communityName,
                                       string communityLogo,
                                       string tokenSymbol,
                                       string tokenName,
                                       string tokenAmount,
                                       int tokenType,
                                       string tokenImage)
    signal openConfirmHideAssetPopup(string assetKey, string assetSymbol, string assetName, string assetImage, bool isCommunityToken)
    signal openConfirmHideCollectiblePopup(string collectibleSymbol, string collectibleName, string collectibleImage, bool isCommunityToken)

    signal requestOpenLink(string link)
    // Own wallet addresses are revealed only once the profile has a password
    signal copyOwnAddressRequested(string address)
    signal openOwnAddressLinkRequested(string link)
    // Runs action at once, or after the profile gets a password; onCancel when it does not
    signal passwordRequiredFor(var action, var onCancel)
    /** inStatus: opened in the app's own browser **/
    signal linkOpenedExternally(string link, bool inStatus)
    signal activateDeepLink(string link)

    signal setNthEnabledSectionActive(int nthSection)
    signal appSectionBySectionTypeChanged(int sectionType, int subsection, int subSubsection, var data)

    signal switchToCommunity(string communityId)
    signal switchToCommunitySettings(string communityId)
    signal switchToCommunitySettingsSubsection(string communityId, int subsection, int subsectionItem)
    signal switchToCommunityChannelsView(string communityId)
    signal createCommunityPopupRequested(bool isDiscordImport)
    signal importCommunityPopupRequested()
    signal communityMenuRequested(var community, var button)
    signal communityIntroPopupRequested(string communityId, string name, string introMessage,
                                        string imageSrc, bool isInvitationPending)
    signal communityShareAddressesPopupRequested(string communityId, string name, string imageSrc)
    signal leaveCommunityRequested(string community, string communityId, string outroMessage)
    signal openEditSharedAddressesFlow(string communityId)

    signal shareProfileDialogRequested(string publicKey)
    signal profileQrCodeRequested(string publicKey)

    signal playSendMessageSound()
    signal playNotificationSound()
    signal playErrorSound()

    signal signOutRequested() // asks for confirmation
    signal signOutConfirmed()
    // Ends the session to apply a setting the backend reads at login: the next session
    // logs in silently once if a credential is stored, otherwise shows the login screen.
    signal reloginRequested()
    signal quitAppRequested()

    signal openTestnetPopup()

    signal privacyPolicyRequested()
    signal termsOfUseRequested()

    signal openPaymentRequestModalRequested(var onPaymentRequested, var callback)

    signal openNewsMessagePopupRequested(var notification)

    signal closeActivityCenterRequested()

    signal openInfoPopup(string title, string message)
    signal openLimitReachedPopupRequested(int warningType)
    signal openShakeToSharePopupRequested()

    // BuyCrypto
    signal openBuyCryptoModalRequested(var formDataParams)

    ///////////////// Global Authentication popup /////////////////
    // Note:
    // exportChatKey - will be considered only for the keycard users (no use case so far where we need it for regular(password) users)
    // chatPrivateKey - will be always empty, except in case of keycard users, if `exportChatKey` was set to `true`
    signal openAuthenticationPopup(string reason, string keyUid, bool exportChatKey)
    signal authenticationResult(string reason, string password, string pin, string keyUid, string chatPrivateKey)
    ///////////////////////////////////////////////////////////////

    ///////////////// Global Signing popup /////////////////////////
    signal openSigningPopup(string reason, string keyUid, string txHash, string path, string address)
    signal signingResult(string reason, string signature, string keyUid, string path, string address) // in case of canceling the flow, or any error, signature param is empty
    ///////////////////////////////////////////////////////////////

    ///////////////// Global Keycard Management popup //////////////
    signal openKeycardManagementPopup(string flow, string keyUid, string keycardUid,
                                      string cardMetadataName, string cardMetadataWalletAccountsJson,
                                      bool keycardInitialized)
    // keycardInfo: see KeycardManagementPopup.metadataResult
    signal keycardManagementResult(var keycardInfo)
    signal keycardFlowDone(string flow, string keyUid, string keycardUid, bool success)
    ///////////////////////////////////////////////////////////////

    signal openAddEditSavedAddressesPopup(var params)
    signal openDeleteSavedAddressesPopup(var params)
    signal openShowQRPopup(var params)
    signal openSavedAddressActivityPopup(var params)
    signal openCommunityMemberMessagesPopupRequested(var store, var chatCommunitySectionModule, var memberPubKey, var displayName)

    // Intent based launch send modal signals
    signal sendToRecipientRequested(string recipientAddress)

    function openProfilePopup(publicKey, parentPopup, cb) {
        root.openProfilePopupRequested(publicKey, parentPopup, cb)
    }

    function openPopup(popupComponent, params = {}) {
        root.openPopupRequested(popupComponent, params);
    }

    // params: directParent, relativeX, relativeY, closePolicy; cb receives the popup
    // instance, which is destroyed when it closes
    function openEmojiPopup(params, cb) {
        root.openEmojiPopupRequested(params, cb)
    }

    function openStickersPopup(params, cb) {
        root.openStickersPopupRequested(params, cb)
    }

    function closePopup() {
        root.closePopupRequested();
    }

    function openDownloadModal(available, version, url){
        root.openDownloadModalRequested(available, version, url);
    }

    function changeAppSectionBySectionType(sectionType, subsection = 0, subSubsection = -1, data = {}) {
        root.appSectionBySectionTypeChanged(sectionType, subsection, subSubsection, data)
    }

    function openMenu(menuComponent, menuParent, params = {}, point = undefined) {
        const menu = menuComponent.createObject(menuParent, params)
        if (point)
            menu.popup(point)
        else
            menu.popup()
        return menu
    }

    function displaySuccessToastMessage(title: string, subTitle = "") {
        root.displayToastMessage(
            title,
            subTitle,
            "checkmark-circle",
            false,
            Constants.ephemeralNotificationType.success,
            ""
        )
    }

    function openShakeToSharePopup() {
        root.openShakeToSharePopupRequested()
    }

    function openLimitReachedPopup(warningType) {
        root.openLimitReachedPopupRequested(warningType)
    }
}
