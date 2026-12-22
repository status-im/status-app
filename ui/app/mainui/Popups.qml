import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtQml.Models
import QtQml

import StatusQ
import StatusQ.Core
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Popups
import StatusQ.Popups.Dialog
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils

import AppLayouts.stores as AppLayoutStores
import AppLayouts.Chat.popups
import AppLayouts.Profile.popups
import AppLayouts.Profile.stores as ProfileStores
import AppLayouts.Communities.popups
import AppLayouts.Communities.helpers
import AppLayouts.Wallet.popups.buy
import AppLayouts.Wallet.popups
import AppLayouts.Wallet.helpers
import AppLayouts.Communities.stores
import AppLayouts.Profile.helpers
import AppLayouts.Wallet.services.dapps

import AppLayouts.Wallet.stores as WalletStores
import AppLayouts.Chat.stores as ChatStores
import AppLayouts.stores.Messaging as MessagingStores
import AppLayouts.stores.Messaging.Community as CommunityStores

import shared.popups
import shared.popups.authentication
import shared.popups.authentication.stores 1.0 as AuthStores
import shared.popups.signing
import shared.popups.signing.stores 1.0 as SignStores
import shared.popups.keycard_new
import shared.popups.keycard_new.stores 1.0 as KeycardMgmtStores
import shared.status
import shared.stores
import shared.views
import shared.views.profile

import utils

QtObject {
    id: root

    required property var popupParent
    required property Keychain keychain
    required property SecureStorage secureStorage

    required property RootStore sharedRootStore
    required property AppLayoutStores.RootStore rootStore
    required property CommunityTokensStore communityTokensStore
    required property NetworksStore networksStore

    property AppLayoutStores.ContactsStore contactsStore
    property ChatStores.RootStore chatStore
    property UtilsStore utilsStore
    property CommunitiesStore communitiesStore
    property ProfileStores.ProfileStore profileStore
    property ProfileStores.DevicesStore devicesStore
    property CurrenciesStore currencyStore
    property WalletStores.WalletAssetsStore walletAssetsStore
    property WalletStores.CollectiblesStore walletCollectiblesStore
    property NetworkConnectionStore networkConnectionStore
    property WalletStores.BuyCryptoStore buyCryptoStore
    property ProfileStores.AdvancedStore advancedStore
    property ProfileStores.AboutStore aboutStore
    property ProfileStores.PrivacyStore privacyStore

    property MessagingStores.MessagingRootStore messagingRootStore

    readonly property AuthStores.AuthenticationStore authenticationStore: AuthStores.AuthenticationStore {
    }

    readonly property SignStores.SigningStore signingStore: SignStores.SigningStore {
    }

    readonly property ZeroOnboardingAuthentication zeroOnboardingAuthentication: ZeroOnboardingAuthentication {
        authenticationStore: root.authenticationStore
        signingStore: root.signingStore
        onPasswordRequired: (onSuccess, onCancel) => root.passwordRequired("", onSuccess, onCancel)
        onAuthenticated: (reason, password, keyUid) => {
            if (reason === Constants.keycard.flow.moveProfileKeyPair && !root.removeCredentialForKeycardMove())
                return
            Global.authenticationResult(reason, password, "", keyUid, "")
        }
        onSigned: (reason, signature, keyUid, path, address) => Global.signingResult(reason, signature, keyUid, path, address)
        onSigningFailed: Global.displayToastMessage(qsTr("Signing failed"), "", "warning", false,
                                                    Constants.ephemeralNotificationType.danger, "")
    }

    readonly property KeycardMgmtStores.KeycardManagementStore keycardManagementStore: KeycardMgmtStores.KeycardManagementStore {
        onKeycardMoveProfileKeyPairSuccess: {
            // The profile keypair moved to a keycard — keycard profiles are out of scope
            // for "Stay logged in". The credential was already verifiably removed when
            // the flow started (see openKeycardManagementPopup — a prerequisite, because
            // the rekey=false conversion keeps the same DEK); this re-delete is
            // defense-in-depth, and the preference flips off only on a verified-absent
            // result (delete-first ordering: startup trusts credential presence).
            const status = root.secureStorage.deleteCredential(userProfileKeyUid)
            if (status === SecureStorage.StatusSuccess
                    || status === SecureStorage.StatusNotFound
                    || status === SecureStorage.StatusNotSupported) {
                root.privacyStore.setStayLoggedIn(false)
            }
        }
    }

    // The encryption-migration flow must survive section navigation (the settings view
    // that starts it is unloaded when leaving the Profile section), so it is owned here.
    readonly property ProfileEncryptionMigrationFlow profileEncryptionMigrationFlow: ProfileEncryptionMigrationFlow {
        privacyStore: root.privacyStore
        keychain: root.keychain
        popupParent: root.popupParent
    }

    property string emojiSkinColor
    property bool isWalletEnabled

    property var allContactsModel
    property var mutualContactsModel

    property bool isDevBuild
    // Whether the app can restart itself (not on iOS): otherwise the user reopens Status
    property bool restartSupported: true

    signal openExternalLink(string link)
    signal saveDomainToUnfurledWhitelist(string domain)
    signal ownershipDeclined(string communityId, string communityName)
    signal transferOwnershipRequested(string tokenId, string senderAddress, string tokenName, string tokenImage)
    signal wcUriScanned(string uri)
    signal restartRequested()
    signal emojiSkinColorSelected(string skinColor)
    signal buyStickerPackRequested(string packId, string price)
    signal enableThirdpartyServicesRequested()
    // The profile has no password yet: set one first, then onSuccess(password); onCancel otherwise
    signal passwordRequired(string title, var onSuccess, var onCancel)

    onOwnershipDeclined: (communityId, communityName) => {
        const finalisePopup = finaliseOwnershipPopup.instance
        if (!finalisePopup)
            return
        finalisePopup.close()
        root.communityTokensStore.ownershipDeclined(communityId, communityName)
    }

    readonly property Connections imageSaveConnections: Connections {
        target: SystemUtils

        function onImageSavedToGallery(destination) {
            root.notifyImageSaveResult(true, destination)
        }

        function onImageSaveToGalleryFailed() {
            root.notifyImageSaveResult(false)
        }
    }

    readonly property SQUtils.DeferredComponent communityFetchPopupComponent: SQUtils.DeferredComponent {
        source: Qt.resolvedUrl("CommunityFetchPopupInstance.qml")
        single: true
        properties: ({ communitiesStore: root.communitiesStore })
    }

    readonly property Connections communityFetchConnections: Connections {
        target: root.communitiesStore

        function onCommunityFetchStateChanged() {
            root.syncCommunityFetchPopup()
        }
    }

    function syncCommunityFetchPopup() {
        const state = root.communitiesStore?.communityFetchState ?? Constants.CommunityFetchState.Idle
        if (state === Constants.CommunityFetchState.Idle) {
            root.communityFetchPopupComponent.instance?.close()
            return
        }
        root.communityFetchPopupComponent.open(root.popupParent)
    }

    // a fetch started before Popups was loaded
    Component.onCompleted: root.syncCommunityFetchPopup()

    property var activePopupComponents: []

    readonly property Component contactModelEntryComponent: ContactModelEntry {
        contactsModel: root.allContactsModel
        onPopulateContactDetailsRequested: root.contactsStore.populateContactDetails(publicKey)
    }

    // Each popup gets its own live ContactModelEntry
    function openContactPopup(popupComponent, publicKey, params = {}, cb = null) {
        const contactEntry = contactModelEntryComponent.createObject(root, { publicKey })
        const popup = openPopup(popupComponent, Object.assign({ publicKey, contactDetails: contactEntry.contactDetails }, params), cb)
        if (!popup) {
            contactEntry.destroy()
            return null
        }
        popup.closed.connect(() => contactEntry.destroy())
        return popup
    }

    function openContactAdaptivePopup(popupComponent, publicKey, params = {}, cb = null) {
        return openContactPopup(popupComponent, publicKey, Object.assign({
            compressedPublicKey: root.utilsStore.getCompressedPk(publicKey),
            emojiHash: root.utilsStore.getEmojiHash(publicKey)
        }, params), cb)
    }

    property var currentPopup
    function openPopup(popupComponent, params = {}, cb = null) {
        if (root.activePopupComponents.includes(popupComponent)) {
            return null
        }

        root.currentPopup = popupComponent.createObject(popupParent, params)
        root.currentPopup.open();
        if (cb)
            cb(root.currentPopup)

        root.activePopupComponents.push(popupComponent)

        root.currentPopup.closed.connect(() => {
            const removeIndex = root.activePopupComponents.indexOf(popupComponent)
            if (removeIndex !== -1) {
                root.activePopupComponents.splice(removeIndex, 1)
            }
        })
        return root.currentPopup
    }

    function closePopup() {
        if (!!root.currentPopup)
            root.currentPopup.close();
    }

    function openDownloadModal(available: bool, version: string, url: string) {
        const popupProperties = {
            newVersionAvailable: available,
            downloadURL: url,
            currentVersion: root.aboutStore.getCurrentVersion(),
            newVersion: version
        }
        openPopup(downloadPageComponent, popupProperties)
    }

    function openEmojiPopup(params, cb) {
        return openAnchoredPopup(emojiPopupComponent, params, cb)
    }

    function openStickersPopup(params, cb) {
        return openAnchoredPopup(stickersPopupComponent, params, cb)
    }

    // A typed property reads null once its object is destroyed; a plain JS
    // reference, like the one in a request's params, does not.
    readonly property QtObject anchorProbe: QtObject {
        property Item item
    }

    // The first open waits for Popups to load, so the requester (the popup's
    // directParent) may already be gone; the callback is then not called.
    function openAnchoredPopup(popupComponent, params, cb) {
        root.anchorProbe.item = params.directParent ?? null
        const anchored = !!root.anchorProbe.item
        root.anchorProbe.item = null
        if (!anchored)
            return null

        const popup = openPopup(popupComponent, params)
        if (popup)
            cb(popup)
        return popup
    }

    function openImagePopup(image, url) {
        openPopup(imagePopupComponent, {image, url})
    }

    function openVideoPopup(url) {
        openPopup(videoPopupComponent, { url })
    }

    function openProfilePopup(publicKey: string, parentPopup, cb) {
        openContactPopup(profilePopupComponent, publicKey, { parentPopup }, cb)
    }

    function openNicknamePopup(publicKey: string, cb) {
        openContactAdaptivePopup(nicknamePopupComponent, publicKey, {}, cb)
    }

    function openMarkAsUntrustedPopup(publicKey: string) {
        openContactAdaptivePopup(markAsUntrustedComponent, publicKey, {})
    }

    function openBlockContactPopup(publicKey: string) {
        openContactAdaptivePopup(blockContactConfirmationComponent, publicKey, {})
    }

    function openUnblockContactPopup(publicKey: string) {
        openContactAdaptivePopup(unblockContactConfirmationComponent, publicKey, {})
    }

    function openChangeProfilePicPopup(cb) {
        var popup = changeProfilePicComponent.createObject(popupParent, {callback: cb});
        popup.chooseImageToCrop()
    }

    function openBackUpSeedPopup() {
        Global.passwordRequiredFor(() => openPopup(backupSeedModalComponent), null)
    }

    function openAuthenticationPopup(reason, keyUid, exportChatKey) {
        let finalKeyUid = keyUid
        if (!finalKeyUid) {
            finalKeyUid = root.authenticationStore.userProfileKeyUid
        }
        if (root.privacyStore?.zeroOnboarded && root.zeroOnboardingAuthentication.authenticate(reason, finalKeyUid))
            return
        // A retry after a failed removal in the zero-onboarded path comes here
        if (reason === Constants.keycard.flow.moveProfileKeyPair && !root.removeCredentialForKeycardMove())
            return
        openPopup(authenticationPopupComponent, { reason: reason, keyUid: finalKeyUid, exportChatKey: exportChatKey })
    }

    function openSigningPopup(reason, keyUid, txHash, path, address) {
        let finalKeyUid = keyUid
        if (!finalKeyUid) {
            finalKeyUid = root.signingStore.userProfileKeyUid
        }
        if (root.privacyStore?.zeroOnboarded && root.zeroOnboardingAuthentication.sign(reason, finalKeyUid, txHash, path, address))
            return
        openPopup(signingPopupComponent, { reason: reason, keyUid: finalKeyUid, txHash: txHash, path: path, address: address })
    }

    function removeCredentialForKeycardMove() : bool {
        // Converting the profile to Keycard must not leave a usable silent DEK
        // behind (the rekey=false conversion rewraps the SAME DEK, so a stored
        // credential would keep decrypting the databases without the card). Verified
        // removal — or verified absence — is a prerequisite for the conversion,
        // and it must be established by deleteCredential, never by a bare
        // hasCredential probe: on Linux the delete is serialized against the
        // pending-mutation registry, so a credential write that timed out but may
        // still commit blocks the conversion, while a read would race past it and
        // report a stale NotFound. Success and NotFound are verified outcomes; the
        // stub-only NotSupported proves no build could ever have stored anything.
        // Any UNVERIFIED outcome (Unavailable — locked keyring, unsigned dev build,
        // pending mutation — GenericError, Indeterminate) refuses the conversion,
        // because a surviving credential would remain a usable decryption key once
        // the store is reachable again. Keycard logins additionally reconcile
        // leftovers as defense-in-depth, but best-effort cleanup is not a
        // substitute for the prerequisite.
        const deleteStatus = root.secureStorage.deleteCredential(root.keycardManagementStore.userProfileKeyUid)
        const verifiedAbsent = deleteStatus === SecureStorage.StatusSuccess
                            || deleteStatus === SecureStorage.StatusNotFound
                            || deleteStatus === SecureStorage.StatusNotSupported
        if (!verifiedAbsent)
            Global.displayToastMessage(
                        qsTr("Cannot move the profile key pair to Keycard: failed to remove the saved password, please try again"),
                        "", "warning", false, Constants.ephemeralNotificationType.danger, "")
        return verifiedAbsent
    }

    function openKeycardManagementPopup(flow, keyUid, keycardUid, cardMetadataName, cardMetadataWalletAccountsJson, keycardInitialized,
                                        useExistingKeycardWhenMigratingProfileToKeycard = false) {
        let finalFlow = flow
        let finalKeyUid = keyUid

        // if keyUid is set validate and adjust the flow, or if not set try to set it based on flow, or if cannot be determined just follow the flow
        if (!!finalKeyUid) {
            switch(flow) {
            case Constants.keycard.flow.moveKeyPair:
                if (finalKeyUid === root.keycardManagementStore.userProfileKeyUid) {
                    finalFlow = Constants.keycard.flow.moveProfileKeyPair
                }
                break
            case Constants.keycard.flow.stopUsingKeycard:
                if (finalKeyUid === root.keycardManagementStore.userProfileKeyUid) {
                    finalFlow = Constants.keycard.flow.stopUsingKeycardForProfile
                }
                break
            case Constants.keycard.flow.moveProfileKeyPair:
                if (finalKeyUid !== root.keycardManagementStore.userProfileKeyUid) {
                    finalFlow = Constants.keycard.flow.moveKeyPair
                }
                break
            case Constants.keycard.flow.stopUsingKeycardForProfile:
                if (finalKeyUid !== root.keycardManagementStore.userProfileKeyUid) {
                    finalFlow = Constants.keycard.flow.stopUsingKeycard
                }
                break
            }
        } else if (flow === Constants.keycard.flow.moveProfileKeyPair ||
                   flow === Constants.keycard.flow.stopUsingKeycardForProfile) {
            finalKeyUid = root.keycardManagementStore.userProfileKeyUid

        }

        if (finalFlow !== flow) {
            console.info("wrong flow for the provided keyUid: ", keyUid, " flow changed from ", flow, " to ", finalFlow)
        }

        // Without a password the saved credential is the profile's only key: it goes once the
        // flow's authentication has set one
        if (finalFlow === Constants.keycard.flow.moveProfileKeyPair && !root.privacyStore?.zeroOnboarded
                && !root.removeCredentialForKeycardMove())
            return

        console.info("openning keycard popup for flow: ", finalFlow, " keyUid: ", finalKeyUid, " keycardUid: ", keycardUid, " cardMetadataName: ", cardMetadataName, " cardMetadataWalletAccountsJson: ", cardMetadataWalletAccountsJson)

        openPopup(keycardManagementPopupComponent, {
            flow: finalFlow,
            keyUid: finalKeyUid,
            keycardUid: keycardUid,
            keycardInitialized: keycardInitialized,
            cardMetadataName: cardMetadataName,
            cardMetadataWalletAccountsJson: cardMetadataWalletAccountsJson,
            useExistingKeycardWhenMigratingProfileToKeycard: useExistingKeycardWhenMigratingProfileToKeycard
        })
    }

    function openAlignWithPairedDevicePopup(migrateToKeycard) {
        openPopup(alignWithPairedDevicePopupComponent, { migrateToKeycard })
    }

    function openCommunityProfilePopup(store, community, communitySectionModule) {
        openPopup(communityProfilePopup, { store: store, community: community, communitySectionModule: communitySectionModule})
    }

    function openCommunityRulesPopup(name, introMessage, image, color) {
        openPopup(communityRulesPopup, { name, introMessage, image, color })
    }

    function openMarkAsIDVerifiedPopup(publicKey, cb) {
        openContactAdaptivePopup(markAsIDVerifiedPopupComponent, publicKey, {}, cb)
    }

    function openRemoveIDVerificationDialog(publicKey, cb) {
        openContactAdaptivePopup(removeIDVerificationPopupComponent, publicKey, {}, cb)
    }

    function openInviteFriendsToCommunityPopup(community, communitySectionModule, cb) {
        openPopup(inviteFriendsToCommunityPopup, {
            community: community,
            membersModel: communitySectionModule.rosterModel,
            shareCommunityToUsers: (pubkeysStr, inviteMessage) => {
                communitySectionModule.shareCommunityToUsers(pubkeysStr, inviteMessage)
            }
        }, cb)
    }

    function openInviteFriendsToCommunityByIdPopup(communityId, cb) {
        const communitySectionModuleData = root.chatStore.getCommunitySectionModule(communityId)
        const communityData = root.communitiesStore.getCommunityDetails(communityId)

        openPopup(inviteFriendsToCommunityPopup, {
            community: communityData,
            membersModel: communitySectionModuleData.rosterModel,
            shareCommunityToUsers: (pubkeysStr, inviteMessage) => {
                communitySectionModuleData.shareCommunityToUsers(pubkeysStr, inviteMessage)
            }
        }, cb)
    }

    function openContactRequestPopup(publicKey, cb, defaultMessage = "", messageEditable = true) {
        openContactAdaptivePopup(sendContactRequestPopupComponent, publicKey, {
            defaultMessage: defaultMessage || "",
            messageEditable: messageEditable
        }, cb)
    }

    function openReviewContactRequestPopup(publicKey, cb) {
        try {
            const crDetails = root.contactsStore.getLatestContactRequestForContactAsJson(publicKey)
            if (crDetails.from !== publicKey) {
                console.warn("Popups.openReviewContactRequestPopup: not matching publicKey:", publicKey)
                return
            }

            openContactAdaptivePopup(reviewContactRequestPopupComponent, publicKey, { crDetails }, cb)
        } catch (e) {
            console.error("Popups.openReviewContactRequestPopup: error getting or parsing contact request data", e)
        }
    }

    function openPinnedMessagesPopup(store, messageStore, pinnedMessagesModel, messageToPin, chatId) {
        openPopup(pinnedMessagesPopup, {
            store: store,
            messageStore: messageStore,
            pinnedMessagesModel: pinnedMessagesModel,
            messageToPin: messageToPin,
            chatId: chatId
        })
    }

    function openCommunityPopup(store, community, chatCommunitySectionModule) {
        openPopup(communityProfilePopup, {store: store, community: community, chatCommunitySectionModule: chatCommunitySectionModule})
    }

    function openCreateCommunityPopup(isDiscordImport) {
        openPopup(createCommunitiesPopupComponent, {isDiscordImport: isDiscordImport})
    }

    function openImportCommunityPopup() {
        openPopup(importCommunitiesPopupComponent)
    }

    function openCommunityIntroPopup(communityId,
                                    name,
                                    introMessage,
                                    imageSrc,
                                    isInvitationPending
                                    ) {
        openPopup(communityJoinDialogPopup,
                  {communityId: communityId,
                   communityName: name,
                   introMessage: introMessage,
                   communityIcon: imageSrc,
                   isInvitationPending: isInvitationPending
                  })
    }

    function openCommunityShareAddressesPopup(communityId, name, imageSrc) {
        openPopup(communityJoinDialogPopup,
                  {communityId: communityId,
                   stackTitle: qsTr("Share addresses with %1's owner").arg(name),
                   communityName: name,
                   introMessage: qsTr("Share addresses to rejoin %1").arg(name),
                   communityIcon: imageSrc,
                   isInvitationPending: false
                  })
    }

    function openEditSharedAddressesPopup(communityId) {
        openPopup(editSharedAddressesPopupComponent, {communityId: communityId, isEditMode: true})
    }

    function openDiscordImportProgressPopup(importingSingleChannel) {
        openPopup(discordImportProgressDialog, {importingSingleChannel: importingSingleChannel})
    }

    function openRemoveContactConfirmationPopup(publicKey) {
        openContactAdaptivePopup(removeContactConfirmationDialog, publicKey, {})
    }

    function openDeleteMessagePopup(messageId, messageStore) {
        openPopup(deleteMessageConfirmationDialogComponent,
                  {
                      messageId,
                      messageStore
                  })
    }

    function notifyImageSaveResult(success, destination = "") {
        if (success) {
            Global.displayToastMessage(destination ? qsTr("Image saved to %1").arg(UrlUtils.displayPathLabel(destination))
                                                   : qsTr("Image saved to system gallery"),
                                         "",
                                         "checkmark-circle",
                                         false,
                                         Constants.ephemeralNotificationType.success,
                                         "")
        } else {
            Global.displayToastMessage(qsTr("Failed to save image"),
                                         "",
                                         "warning",
                                         false,
                                         Constants.ephemeralNotificationType.danger,
                                         "")
        }
    }

    function openDownloadImageDialog(imageSource) {
        // iOS: the app is sandboxed so FileDialog has limited system access.
        // Android: opening the folder picker sends the app to background, which
        // causes the Status Go image server to become unreachable — the download
        // fails with a connection error by the time the picker returns.
        // In both cases, save directly to the system gallery instead.
        if (SQUtils.Utils.isIOS || SQUtils.Utils.isAndroid) {
            SystemUtils.downloadImageByUrl(imageSource, "")
            return
        }

        // We don't use `openPopup`, because there's no `FileDialog::closed` signal.
        const popup = downloadImageDialogComponent.createObject(popupParent, { imageSource })
        popup.open()
    }

    function openLeaveCommunityPopup(community, communityId, outroMessage) {
        openPopup(leaveCommunityPopupComponent, {community, communityId, outroMessage})
    }

    function openTestnetPopup() {
        openPopup(testnetModal)
    }

    function openExportControlNodePopup(community) {
        openPopup(exportControlNodePopup, { community })
    }

    function openImportControlNodePopup(community) {
        openPopup(importControlNodePopup, { community })
    }

    function openTransferOwnershipPopup(communityId, communityName, communityLogo, token) {
        openPopup(transferOwnershipPopup, { communityId, communityName, communityLogo, token })
    }

    function openConfirmExternalLinkPopup(link, domain) {
        openPopup(confirmExternalLinkPopup, {link, domain})
    }

    function openFinaliseOwnershipPopup(communityId) {
        openPopup(finaliseOwnershipPopup, { communityId: communityId })
    }

    function openDeclineOwnershipPopup(communityId, communityName) {
        openPopup(declineOwnershipPopup, { communityName: communityName, communityId: communityId })
    }

    function openFirstTokenReceivedPopup(communityId, communityName, communityLogo, tokenSymbol, tokenName, tokenAmount, tokenType, tokenImage) {
        openPopup(firstTokenReceivedPopup,
                  {
                      communityId: communityId,
                      communityName: communityName,
                      communityLogo: communityLogo,
                      tokenSymbol: tokenSymbol,
                      tokenName: tokenName,
                      tokenAmount: tokenAmount,
                      tokenType: tokenType,
                      tokenImage: tokenImage
                  })
    }

    function openConfirmHideAssetPopup(assetKey, assetSymbol, assetName, assetImage, isCommunityToken) {
        openPopup(confirmHideAssetPopup, { key: assetKey, symbol: assetSymbol, name: assetName, icon: assetImage, isCommunityToken })
    }

    function openConfirmHideCollectiblePopup(collectibleSymbol, collectibleName, collectibleImage, isCommunityToken) {
        openPopup(confirmHideCollectiblePopup, { collectibleSymbol, collectibleName, collectibleImage, isCommunityToken })
    }

    function openCommunityMemberMessagesPopup(store, chatCommunitySectionModule, memberPubKey, displayName) {
        openPopup(communityMemberMessagesPopup, {
            rootStore: store,
            chatCommunitySectionModule: chatCommunitySectionModule,
            memberPubKey: memberPubKey,
            displayName: displayName
        })
    }

    function openBuyCryptoModal(parameters) {
        openPopup(buyCryptoModal, { buyCryptoInputParamsForm: parameters })
    }

    function openPaymentRequestModal(onPaymentRequested, callback) {
        const open = () => openPopup(paymentRequestModalComponent, {}, popup => {
            popup.paymentRequested.connect(onPaymentRequested)
            callback(popup)
        })
        // No password, no popup: the caller resets its own state
        Global.passwordRequiredFor(open, () => callback(null))
    }

    function openNewsMessagePopup(notification) {
        openPopup(newsMessageComponent, {notification: notification})
    }

    function openInfoPopup(title, message) {
        openPopup(infoComponent, {title, message})
    }

    function openShareProfilePopup(publicKey, qrCodeOnly = false) {
        const contactEntry = contactModelEntryComponent.createObject(root, { publicKey })
        const contactDetails = contactEntry.contactDetails
        const emojiHash = root.utilsStore.getEmojiHash(publicKey)
        const linkToProfile = root.contactsStore.getLinkToProfile(publicKey)

        openPopup(shareProfileCmp, {qrCodeOnly, isCurrentUser: contactDetails.isCurrentUser, publicKey, emojiHash, colorId: contactDetails.colorId,
                      linkToProfile, qrCode: root.profileStore.getQrCodeSource(linkToProfile), displayName: contactDetails.displayName, usesDefaultName: contactDetails.usesDefaultName, largeImage: contactDetails.largeImage})
        contactEntry.destroy()
    }

    function openInviteToStatusPopup() {
        openPopup(inviteToStatusCmp, { compressedKey: root.contactsStore.myCompressedPublicKey,
                      linkToProfile: root.contactsStore.getLinkToProfile(root.contactsStore.myPublicKey) })
    }

    function openConnectOrFindUserPopup() {
        openPopup(connectOrFindUserCmp)
    }

    function openLimitReachedPopup(warningType) {
        let title = ""
        let content = ""
        switch (warningType) {
        case Constants.LimitWarning.Accounts:
            title = Constants.walletConstants.maxNumberOfAccountsTitle
            content = Constants.walletConstants.maxNumberOfAccountsContent
            break
        case Constants.LimitWarning.Keypairs:
            title = Constants.walletConstants.maxNumberOfKeypairsTitle
            content = Constants.walletConstants.maxNumberOfKeypairsContent
            break
        case Constants.LimitWarning.WatchOnlyAccounts:
            title = Constants.walletConstants.maxNumberOfWatchOnlyAccountsTitle
            content = Constants.walletConstants.maxNumberOfSavedAddressesContent
            break
        case Constants.LimitWarning.SavedAddresses:
            title = Constants.walletConstants.maxNumberOfSavedAddressesTitle
            content = Constants.walletConstants.maxNumberOfSavedAddressesContent
            break
        default:
            console.error("openLimitReachedPopup: unsupported warning type", warningType)
            return
        }
        openPopup(limitReachedPopupComponent, { title, contentText: content })
    }

    function openPrivacyPolicyPopup() {
        openPopup(privacyPolicyPopupComponent)
    }

    function openTermsOfUsePopup() {
        openPopup(termsOfUsePopupComponent)
    }

    function openCreateOrLoginPopup() {
        openPopup(createOrLoginPopupComponent)
    }

    function openSignOutConfirmPopup() {
        openPopup(signOutConfirmPopupComponent, { keyUid: root.privacyStore?.keyUid ?? "" })
    }

    function openQRScannerPopup() {
        openPopup(qrCodeScannerDialogComponent)
    }

    function openResyncFromScannedCode(code) {
        const popup = resyncFromDevicePopupComponent.instance || openPopup(resyncFromDevicePopupComponent)
        if (popup)
            popup.startResync(code)
    }

    function openDprChangedConfirmationPopup() {
        openPopup(dprChangedConfirmationComponent)
    }

    readonly property list<Component> _components: [

        Component {
            id: deleteMessageConfirmationDialogComponent
            DeleteMessageConfirmationPopup {
                onClosed: destroy()
            }
        },

        Component {
            id: alignWithPairedDevicePopupComponent
            ConfirmationDialog {
                property bool migrateToKeycard
                property bool continueToMigrationFlow: false

                destroyOnClose: true
                headerSettings.title: qsTr("Align with paired device")
                showCancelButton: true
                btnType: ""
                cancelBtnType: ""
                confirmButtonLabel: qsTr("Continue")
                cancelButtonLabel: qsTr("Cancel")
                confirmationText: "<b>%1</b><br/><br/>%2<br/><br/>%3"
                    .arg(migrateToKeycard
                         ? qsTr("Your profile has been migrated to Keycard on paired device")
                         : qsTr("Your profile has been migrated from Keycard to Status"))
                    .arg(qsTr("In order to align on the login/signing method on this device, you need to complete the migration flow, clicking the \"Continue\" button below, or cancel this popup if you want to keep the current login/signing method."))
                    .arg(qsTr("If you don't want to see this message again, go to Settings/Wallet and toggle off \"Automatically apply key pair migrations from paired device\"."))

                onConfirmButtonClicked: {
                    continueToMigrationFlow = true
                    close()
                    root.openKeycardManagementPopup(
                                migrateToKeycard
                                ? Constants.keycard.flow.moveProfileKeyPair
                                : Constants.keycard.flow.stopUsingKeycardForProfile,
                                "",
                                "",
                                "",
                                "[]",
                                false /* keycardInitialized */,
                                true /* useExistingKeycardWhenMigratingProfileToKeycard */)
                }
                onCancelButtonClicked: close()
                onClosed: {
                    if (!continueToMigrationFlow) {
                        root.rootStore.profileMigrationFlowClosed()
                    }
                }
            }
        },

        // Components related to transfer community ownership flow:

        // End of components related to transfer community ownership flow.

        Component {
            id: confirmHideAssetPopup
            ConfirmHideAssetPopup {
                destroyOnClose: true

                required property string key
                required property bool isCommunityToken

                onConfirmButtonClicked: {
                    if (isCommunityToken)
                        root.walletAssetsStore.assetsController.showHideCommunityToken(key, false)
                    else
                        root.walletAssetsStore.assetsController.showHideRegularToken(key, false)
                    close()
                    Global.displayToastMessage(qsTr("%1 (%2) successfully hidden. You can toggle asset visibility via %3.").arg(name).arg(symbol)
                                               .arg(`<a style="text-decoration:none" href="#${Constants.appSection.profile}/${Constants.settingsSubsection.wallet}/${Constants.walletSettingsSubsection.manageHidden}">` + qsTr("Settings", "Go to Settings") + "</a>"),
                                               "",
                                               "checkmark-circle",
                                               false,
                                               Constants.ephemeralNotificationType.success,
                                               "")
                }
            }
        },
        Component {
            id: confirmHideCollectiblePopup
            ConfirmationDialog {

                property string collectibleSymbol
                property string collectibleName
                property string collectibleImage
                property bool isCommunityToken

                width: 520
                destroyOnClose: true
                confirmButtonLabel: qsTr("Hide collectible")
                cancelBtnType: ""
                showCancelButton: true
                headerSettings.title: qsTr("Hide %1").arg(collectibleName)
                headerSettings.asset.name: collectibleImage
                headerSettings.asset.bgRadius: Theme.radius
                confirmationText: qsTr("Are you sure you want to hide %1? You will no longer see or be able to interact with this collectible anywhere inside Status.").arg(collectibleName)
                onCancelButtonClicked: close()
                onConfirmButtonClicked: {
                    if (isCommunityToken)
                        root.walletCollectiblesStore.collectiblesController.showHideCommunityToken(collectibleSymbol, false)
                    else
                        root.walletCollectiblesStore.collectiblesController.showHideRegularToken(collectibleSymbol, false)
                    close()
                    Global.displayToastMessage(qsTr("%1 successfully hidden. You can toggle collectible visibility via %2.").arg(collectibleName)
                                               .arg(`<a style="text-decoration:none" href="#${Constants.appSection.profile}/${Constants.settingsSubsection.wallet}/${Constants.walletSettingsSubsection.manageHidden}">` + qsTr("Settings", "Go to Settings") + "</a>"),
                                               "",
                                               "checkmark-circle",
                                               false,
                                               Constants.ephemeralNotificationType.success,
                                               "")
                }
            }
        },
        Component {
            id: privacyPolicyPopupComponent
            StatusSimpleTextPopup {
                title: qsTr("Status Software Privacy Policy")
                content {
                    textFormat: Text.MarkdownText
                    text: SQUtils.StringUtils.readTextFile(":/imports/assets/docs/privacy.mdwn")
                    onLinkActivated: (link) => Global.requestOpenLink(link)
                }
                destroyOnClose: true
            }
        },
        Component {
            id: termsOfUsePopupComponent
            StatusSimpleTextPopup {
                title: qsTr("Status Software Terms of Use")
                content {
                    textFormat: Text.MarkdownText
                    text: SQUtils.StringUtils.readTextFile(":/imports/assets/docs/terms-of-use.mdwn")
                    onLinkActivated: (link) => Global.requestOpenLink(link)
                }
                destroyOnClose: true
            }
        },

        Component {
            id: infoComponent

            StatusDialog {
                id: infoPopup

                property string message

                StatusBaseText {
                    anchors.fill: parent
                    font.pixelSize: Theme.primaryTextFontSize
                    color: Theme.palette.directColor1
                    text: infoPopup.message
                }

                standardButtons: Dialog.Ok
            }
        },

        Component {
            id: limitReachedPopupComponent

            StatusDialog {
                id: limitDialog

                property string contentText

                width: 480

                StatusBaseText {
                    anchors.fill: parent
                    text: limitDialog.contentText
                    wrapMode: Text.WordWrap
                }

                standardButtons: Dialog.Ok

                onClosed: destroy()
            }
        },

        Component {
            id: dprChangedConfirmationComponent
            ConfirmationDialog {
                title: qsTr("Display zoom changed")
                destroyOnClose: true
                confirmButtonLabel: root.restartSupported ? qsTr("Restart") : qsTr("OK")
                cancelButtonLabel: qsTr("Not Now")
                cancelBtnType: ""
                showCancelButton: root.restartSupported
                confirmationText: root.restartSupported
                                  ? qsTr("Restart Status to apply your new display zoom")
                                  : qsTr("Close and reopen Status to apply your new display zoom")
                onCancelButtonClicked: close()
                onConfirmButtonClicked: {
                    close()
                    if (root.restartSupported)
                        root.restartRequested()
                }
            }
        }
    ]

    readonly property list<QtObject> _deferredComponents: [
        SQUtils.DeferredComponent {
            id: emojiPopupComponent

            module: "shared.status"
            typeName: "StatusEmojiPopup"
            destroyOnClose: true
            properties: ({
                objectName: "StatusEmojiPopup",
                height: 440,
                emojiModel: SQUtils.Emoji.emojiModel,
                skinColor: Qt.binding(() => root.emojiSkinColor)
            })
            onCreated: popup => popup.skinColorSelected.connect(root.emojiSkinColorSelected)
        },

        SQUtils.DeferredComponent {
            id: imagePopupComponent

            module: "shared.status"
            typeName: "StatusImageModal"
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: importCommunitiesPopupComponent

            source: Qt.resolvedUrl("ImportCommunityPopupInstance.qml")
            destroyOnClose: true
            properties: ({
                messagingRootStore: root.messagingRootStore,
                store: root.communitiesStore,
                utilsStore: root.utilsStore
            })
            onCreated: popup => popup.joinCommunityRequested.connect((communityId, communityDetails) =>
                root.openCommunityIntroPopup(communityId,
                                             communityDetails.name,
                                             communityDetails.introMessage,
                                             communityDetails.image,
                                             popup.communityAccessStore.isMyCommunityRequestPending))
        },

        SQUtils.DeferredComponent {
            id: downloadImageDialogComponent

            source: Qt.resolvedUrl("DownloadImageDialogInstance.qml")
        },

        SQUtils.DeferredComponent {
            id: leaveCommunityPopupComponent

            source: Qt.resolvedUrl("LeaveCommunityPopupInstance.qml")
            destroyOnClose: true
            properties: ({ communitiesStore: root.communitiesStore })
        },

        SQUtils.DeferredComponent {
            id: confirmExternalLinkPopup

            module: "shared.popups"
            typeName: "ConfirmExternalLinkPopup"
            destroyOnClose: true
            onCreated: popup => {
                popup.openExternalLink.connect(root.openExternalLink)
                popup.saveDomainToUnfurledWhitelist.connect(root.saveDomainToUnfurledWhitelist)
            }
        },

        SQUtils.DeferredComponent {
            id: declineOwnershipPopup

            module: "AppLayouts.Communities.popups"
            typeName: "FinaliseOwnershipDeclinePopup"
            destroyOnClose: true
            onCreated: popup => popup.declineClicked.connect(() => root.ownershipDeclined(popup.communityId, popup.communityName))
        },

        SQUtils.DeferredComponent {
            id: signOutConfirmPopupComponent

            module: "mainui"
            typeName: "SignOutConfirmationDialog"
            properties: ({
                secureStorage: root.secureStorage,
                privacyStore: root.privacyStore
            })
            onCreated: popup => popup.signOutRequested.connect(Global.signOutConfirmed)
        },

        SQUtils.DeferredComponent {
            id: createOrLoginPopupComponent

            module: "mainui"
            typeName: "CreateOrLoginConfirmationPopup"
            destroyOnClose: true
            // Signs out without removing the stored credential: the next start reopens the profile
            onCreated: popup => popup.continueRequested.connect(Global.signOutConfirmed)
        },

        SQUtils.DeferredComponent {
            id: downloadPageComponent

            module: "shared.popups"
            typeName: "DownloadPage"
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: communityProfilePopup

            module: "AppLayouts.Communities.popups"
            typeName: "CommunityProfilePopup"
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: pinnedMessagesPopup

            source: Qt.resolvedUrl("PinnedMessagesPopupInstance.qml")
            destroyOnClose: true
            properties: ({
                utilsStore: root.utilsStore,
                sharedRootStore: root.sharedRootStore
            })
        },

        SQUtils.DeferredComponent {
            id: testnetModal

            source: Qt.resolvedUrl("TestnetModePopupInstance.qml")
            properties: ({ networksStore: root.networksStore })
        },

        SQUtils.DeferredComponent {
            id: exportControlNodePopup

            module: "AppLayouts.Communities.popups"
            typeName: "ExportControlNodePopup"
            properties: ({ devicesStore: root.devicesStore })
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: importControlNodePopup

            source: Qt.resolvedUrl("ImportControlNodePopupInstance.qml")
            destroyOnClose: true
            properties: ({ rootStore: root.rootStore })
        },

        SQUtils.DeferredComponent {
            id: transferOwnershipPopup

            module: "AppLayouts.Communities.popups"
            typeName: "TransferOwnershipPopup"
            destroyOnClose: true
            onCreated: popup => popup.transferOwnershipRequested.connect(root.transferOwnershipRequested)
        },

        SQUtils.DeferredComponent {
            id: firstTokenReceivedPopup

            module: "AppLayouts.Communities.popups"
            typeName: "FirstTokenReceivedPopup"
            destroyOnClose: true
            properties: ({ communitiesStore: root.communitiesStore })
            // The toast payload carries only a symbol, but the hide popups are keyed
            // by token group key, so resolve it here.
            onCreated: popup => popup.hideClicked.connect((tokenSymbol, tokenName, tokenImage, isAsset) => {
                if (!isAsset) {
                    root.openConfirmHideCollectiblePopup(tokenSymbol, tokenName, tokenImage, true)
                    return
                }
                const token = SQUtils.ModelUtils.getByKey(
                                root.walletAssetsStore.groupedAccountAssetsModel, "symbol", tokenSymbol)
                if (!token)
                    return
                root.openConfirmHideAssetPopup(token.key, tokenSymbol, tokenName, tokenImage, true)
            })
        },

        SQUtils.DeferredComponent {
            id: communityMemberMessagesPopup

            source: Qt.resolvedUrl("CommunityMemberMessagesPopupInstance.qml")
            properties: ({
                sharedRootStore: root.sharedRootStore,
                utilsStore: root.utilsStore,
                communitiesStore: root.communitiesStore
            })
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: shareProfileCmp

            module: "shared.views.profile"
            typeName: "ShareProfileDialog"
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: inviteToStatusCmp

            module: "AppLayouts.Profile.popups"
            typeName: "InviteToStatusDialog"
            destroyOnClose: true
            onCreated: popup => popup.qrCodeRequested.connect(
                           () => root.openShareProfilePopup(root.contactsStore.myPublicKey, true))
        },

        SQUtils.DeferredComponent {
            id: connectOrFindUserCmp

            module: "AppLayouts.Profile.popups"
            typeName: "ConnectOrFindUserDialog"
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore, utilsStore: root.utilsStore,
                           parseContactUrl: link => Utils.parseContactUrl(link) })
            onCreated: popup => {
                popup.myQrCodeRequested.connect(() => root.openShareProfilePopup(root.contactsStore.myPublicKey, true))
                popup.scanQrRequested.connect(() => {
                    const scanner = root.openPopup(profileQrScannerComponent)
                    if (!scanner)
                        return
                    scanner.tagFound.connect(popup, (tagType, tag) => popup.connectTo(tag))
                    popup.closed.connect(scanner, () => scanner.close())
                })
                popup.sendContactRequestRequested.connect(publicKey => root.openContactRequestPopup(publicKey, null))
                popup.reviewContactRequestRequested.connect(publicKey => root.openReviewContactRequestPopup(publicKey, null))
            }
        },

        SQUtils.DeferredComponent {
            id: profileQrScannerComponent

            module: "shared.popups"
            typeName: "QRCodeScannerDialog"
            destroyOnClose: true
            properties: ({ profileLinksOnly: true })
        },

        SQUtils.DeferredComponent {
            id: stickersPopupComponent

            module: "shared.status"
            typeName: "StatusStickersPopup"
            destroyOnClose: true
            properties: ({
                objectName: "StatusStickersPopup",
                height: 440,
                store: root.chatStore,
                isWalletEnabled: Qt.binding(() => root.isWalletEnabled),
                thirdpartyServicesEnabled: Qt.binding(() => root.rootStore.thirdpartyServicesEnabled)
            })
            onCreated: popup => {
                popup.buyClicked.connect(root.buyStickerPackRequested)
                popup.enableThirdpartyServicesRequested.connect(root.enableThirdpartyServicesRequested)
            }
        },

        SQUtils.DeferredComponent {
            id: videoPopupComponent

            module: "shared.status"
            typeName: "StatusVideoModal"
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: discordImportProgressDialog

            module: "AppLayouts.Communities.popups"
            typeName: "DiscordImportProgressDialog"
            properties: ({ store: root.communitiesStore })
        },

        SQUtils.DeferredComponent {
            id: keycardManagementPopupComponent

            module: "shared.popups.keycard_new"
            typeName: "KeycardManagementPopup"
            destroyOnClose: true
            properties: ({
                store: root.keycardManagementStore,
                passwordStrengthScoreFunction: root.sharedRootStore.getPasswordStrengthScore
            })
            onCreated: popup => {
                popup.metadataResult.connect(Global.keycardManagementResult)
                popup.keycardFlowCompleted.connect(Global.keycardFlowDone)
                popup.signOutRequested.connect(Global.signOutConfirmed)
            }
        },

        SQUtils.DeferredComponent {
            id: createCommunitiesPopupComponent

            module: "AppLayouts.Communities.popups"
            typeName: "CreateCommunityPopup"
            properties: ({
                store: root.communitiesStore,
                advancedStore: root.advancedStore,
                isDevBuild: Qt.binding(() => root.isDevBuild)
            })
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: profilePopupComponent

            source: Qt.resolvedUrl("ProfileDialogInstance.qml")
            destroyOnClose: true
            properties: ({
                profileStore: root.profileStore,
                contactsStore: root.contactsStore,
                utilsStore: root.utilsStore,
                networksStore: root.networksStore,
                networkConnectionStore: root.networkConnectionStore,
                rootStore: root.rootStore,
                addressRevealNeedsPassword: Qt.binding(() => root.privacyStore?.zeroOnboarded ?? false)
            })
        },

        SQUtils.DeferredComponent {
            id: communityJoinDialogPopup

            source: Qt.resolvedUrl("CommunityJoinDialogInstance.qml")
            destroyOnClose: true
            properties: ({
                messagingRootStore: root.messagingRootStore,
                rootStore: root.rootStore,
                walletAssetsStore: root.walletAssetsStore,
                currencyStore: root.currencyStore
            })
        },

        SQUtils.DeferredComponent {
            id: editSharedAddressesPopupComponent

            source: Qt.resolvedUrl("EditSharedAddressesDialogInstance.qml")
            destroyOnClose: true
            properties: ({
                contactsStore: root.contactsStore,
                messagingRootStore: root.messagingRootStore,
                rootStore: root.rootStore,
                walletAssetsStore: root.walletAssetsStore,
                currencyStore: root.currencyStore
            })
        },

        SQUtils.DeferredComponent {
            id: paymentRequestModalComponent

            source: Qt.resolvedUrl("PaymentRequestModalInstance.qml")
            destroyOnClose: true
            properties: ({
                currencyStore: root.currencyStore,
                networksStore: root.networksStore
            })
        },

        SQUtils.DeferredComponent {
            id: buyCryptoModal

            source: Qt.resolvedUrl("BuyCryptoModalInstance.qml")
            destroyOnClose: true
            properties: ({
                buyCryptoStore: root.buyCryptoStore,
                currencyStore: root.currencyStore,
                rootStore: root.rootStore,
                walletAssetsStore: root.walletAssetsStore,
                networksStore: root.networksStore
            })
        },

        SQUtils.DeferredComponent {
            id: qrCodeScannerDialogComponent

            source: Qt.resolvedUrl("QRCodeScannerDialogInstance.qml")
            destroyOnClose: true
            properties: ({
                rootStore: root.rootStore,
                validatePairingCode: (code) => root.devicesStore.validateConnectionString(code) === ""
            })
            onCreated: popup => {
                popup.wcUriScanned.connect(root.wcUriScanned)
                popup.pairingCodeScanned.connect(root.openResyncFromScannedCode)
            }
        },

        SQUtils.DeferredComponent {
            id: resyncFromDevicePopupComponent

            module: "AppLayouts.Profile.popups"
            typeName: "ResyncFromDevicePopupInstance"
            destroyOnClose: true
            properties: ({ devicesStore: root.devicesStore, profileStore: root.profileStore })
        },

        SQUtils.DeferredComponent {
            id: finaliseOwnershipPopup

            source: Qt.resolvedUrl("FinaliseOwnershipPopupInstance.qml")
            single: true
            destroyOnClose: true
            properties: ({
                communityTokensStore: root.communityTokensStore,
                communitiesStore: root.communitiesStore,
                rootStore: root.rootStore
            })
        },

        SQUtils.DeferredComponent {
            id: signingPopupComponent

            source: Qt.resolvedUrl("SignPopupInstance.qml")
            destroyOnClose: true
            properties: ({
                keychain: root.keychain,
                secureStorage: root.secureStorage,
                signingStore: root.signingStore,
                privacyStore: root.privacyStore
            })
        },

        SQUtils.DeferredComponent {
            id: backupSeedModalComponent

            source: Qt.resolvedUrl("BackupSeedModalInstance.qml")
            destroyOnClose: true
            properties: ({
                privacyStore: root.privacyStore,
                profileStore: root.profileStore
            })
        },

        SQUtils.DeferredComponent {
            id: authenticationPopupComponent

            source: Qt.resolvedUrl("AuthenticationPopupInstance.qml")
            destroyOnClose: true
            properties: ({
                keychain: root.keychain,
                secureStorage: root.secureStorage,
                authenticationStore: root.authenticationStore,
                privacyStore: root.privacyStore
            })
        },

        SQUtils.DeferredComponent {
            id: newsMessageComponent

            source: Qt.resolvedUrl("NewsMessagePopupInstance.qml")
            destroyOnClose: true
        },

        SQUtils.DeferredComponent {
            id: sendContactRequestPopupComponent

            source: Qt.resolvedUrl("SendContactRequestModalInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: nicknamePopupComponent

            source: Qt.resolvedUrl("NicknamePopupInstance.qml")
            destroyOnClose: true
            properties: ({
                contactsStore: root.contactsStore,
                utilsStore: root.utilsStore
            })
        },

        SQUtils.DeferredComponent {
            id: blockContactConfirmationComponent

            source: Qt.resolvedUrl("BlockContactConfirmationDialogInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: removeIDVerificationPopupComponent

            source: Qt.resolvedUrl("RemoveIDVerificationDialogInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: removeContactConfirmationDialog

            source: Qt.resolvedUrl("RemoveContactPopupInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: markAsUntrustedComponent

            source: Qt.resolvedUrl("MarkAsUntrustedPopupInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: reviewContactRequestPopupComponent

            source: Qt.resolvedUrl("ReviewContactRequestPopupInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: unblockContactConfirmationComponent

            source: Qt.resolvedUrl("UnblockContactConfirmationDialogInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: markAsIDVerifiedPopupComponent

            source: Qt.resolvedUrl("MarkAsIDVerifiedDialogInstance.qml")
            destroyOnClose: true
            properties: ({ contactsStore: root.contactsStore })
        },

        SQUtils.DeferredComponent {
            id: communityRulesPopup

            module: "AppLayouts.Communities.popups"
            typeName: "CommunityRulesPopup"
        },

        SQUtils.DeferredComponent {
            id: changeProfilePicComponent

            source: Qt.resolvedUrl("ImageCropWorkflowInstance.qml")
        },

        SQUtils.DeferredComponent {
            id: inviteFriendsToCommunityPopup

            source: Qt.resolvedUrl("InviteFriendsToCommunityPopupInstance.qml")
            destroyOnClose: true
            properties: ({
                contactsModel: root.mutualContactsModel,
                communitiesStore: root.communitiesStore
            })
        }
    ]
}
