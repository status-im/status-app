import nimqml, strutils
import app/global/global_singleton
import app/modules/shared_models/section_model
import app/modules/shared_models/section_item
import app/modules/shared_models/section_details
import app/modules/shared_models/payment_request_model as payment_request_model
import app/core/custom_urls/navigation_links
import io_interface
import ephemeral_notification_model
from app_service/common/conversion import intToEnum
from app_service/common/types import StatusType

QtObject:
  type
    View* = ref object of QObject
      delegate: io_interface.AccessInterface
      model: section_model.SectionModel
      modelVariant: QVariant
      online: bool
      sectionsLoaded: bool
      notificationAvailable: bool
      activeSection: SectionDetails
      activeSectionVariant: QVariant
      ephemeralNotificationModel: ephemeralNotification_model.Model
      ephemeralNotificationModelVariant: QVariant
      sharePaymentRequestModel: payment_request_model.Model
      sharePaymentRequestModelVariant: QVariant
      tmpCommunityId: string # shouldn't be used anywhere except in prepareCommunitySectionModuleForCommunityId/getCommunitySectionModule procs
      mainLoaded: bool
      startsInMessenger: bool
      shareFlowPending: bool
      messengerChatVisible: bool

  proc delete*(self: View)

  proc newView*(delegate: io_interface.AccessInterface): View =
    new(result, delete)
    result.QObject.setup
    result.delegate = delegate
    result.model = section_model.newModel()
    result.online = false
    result.sectionsLoaded = false
    result.notificationAvailable = false
    result.modelVariant = newQVariant(result.model)
    result.activeSection = newActiveSection()
    result.activeSectionVariant = newQVariant(result.activeSection)
    result.ephemeralNotificationModel = ephemeralNotification_model.newModel()
    result.ephemeralNotificationModelVariant = newQVariant(result.ephemeralNotificationModel)
    result.sharePaymentRequestModel = newPaymentRequestModel()
    result.sharePaymentRequestModelVariant = newQVariant(result.sharePaymentRequestModel)
    result.mainLoaded = false

  proc load*(self: View) =
    # In some point, here, we will setup some exposed main module related things.
    self.delegate.viewDidLoad()

  proc mainLoadedChanged*(self: View) {.signal.}
  proc getMainLoaded(self: View): bool {.slot.} =
    return self.mainLoaded
  proc setMainLoaded*(self: View, mainLoaded: bool) =
    if self.mainLoaded == mainLoaded:
      return
    self.mainLoaded = mainLoaded
    self.mainLoadedChanged()

  QtProperty[bool] mainLoaded:
    read = getMainLoaded
    notify = mainLoadedChanged

  proc startsInMessengerChanged*(self: View) {.signal.}
  proc getStartsInMessenger(self: View): bool {.slot.} =
    return self.startsInMessenger
  proc setStartsInMessenger*(self: View, startsInMessenger: bool) =
    if self.startsInMessenger == startsInMessenger:
      return
    self.startsInMessenger = startsInMessenger
    self.startsInMessengerChanged()

  ## True when this start ends in the messenger: known before its section exists
  QtProperty[bool] startsInMessenger:
    read = getStartsInMessenger
    notify = startsInMessengerChanged

  proc shareFlowPendingChanged*(self: View) {.signal.}
  proc getShareFlowPending(self: View): bool {.slot.} =
    return self.shareFlowPending
  proc setShareFlowPending*(self: View, pending: bool) =
    if self.shareFlowPending == pending:
      return
    self.shareFlowPending = pending
    self.shareFlowPendingChanged()

  ## True while an external share is buffered until the chats load
  QtProperty[bool] shareFlowPending:
    read = getShareFlowPending
    notify = shareFlowPendingChanged

  proc appNetworkChanged*(self: View) {.signal.}
  proc getAppNetworkId*(self: View): int {.slot.} =
    return self.delegate.getAppNetwork().chainId
  QtProperty[int] appNetworkId:
    read = getAppNetworkId
    notify = appNetworkChanged

  proc emitAppNetworkChangedSignal*(self: View) =
    self.appNetworkChanged()

  proc editItem*(self: View, item: SectionItem) =
    self.model.editItem(item)
    if self.activeSection.getId() == item.id:
      self.activeSection.setActiveSectionData(item)

  proc model*(self: View): SectionModel =
    return self.model

  proc modelChanged*(self: View) {.signal.}

  proc getModel(self: View): QVariant {.slot.} =
    return self.modelVariant

  QtProperty[QVariant] sectionsModel:
    read = getModel
    notify = modelChanged

  proc ephemeralNotificationModel*(self: View): ephemeralNotification_model.Model =
    return self.ephemeralNotificationModel

  proc ephemeralNotificationModelChanged*(self: View) {.signal.}
  proc getEphemeralNotificationModel(self: View): QVariant {.slot.} =
    return self.ephemeralNotificationModelVariant
  QtProperty[QVariant] ephemeralNotificationModel:
    read = getEphemeralNotificationModel
    notify = ephemeralNotificationModelChanged

  proc setEphemeralNotificationLimit*(self: View, limit: int) {.slot.} =
    if limit > 0:
      self.ephemeralNotificationModel.setMaxItems(limit)

  proc displayEphemeralNotification*(self: View,
      title: string,
      subTitle: string,
      image: string,
      icon: string,
      iconColor: string,
      loading: bool,
      ephNotifType: int,
      actionType: int,
      actionData: string,
      url: string
    ) {.slot.} =
    self.delegate.displayEphemeralNotification(
      title,
      subTitle,
      image,
      icon,
      iconColor,
      loading,
      ephNotifType,
      actionType,
      actionData,
      url,
    )

  proc removeEphemeralNotification*(self: View, id: string) {.slot.} =
    self.delegate.removeEphemeralNotification(id.parseInt)

  proc ephemeralNotificationClicked*(self: View, id: string) {.slot.} =
    self.delegate.ephemeralNotificationClicked(id.parseInt)

  proc closePopupsRequested*(self: View) {.signal.}

  proc playNotificationSound*(self: View) {.signal.}

  proc openStoreToKeychainPopup*(self: View) {.signal.}

  proc messagingNetworkConnected*(self: View) {.signal.}

  proc messagingNetworkDisconnected*(self: View) {.signal.}

  proc displayWindowsOsNotification*(self:View, title: string, message: string) {.signal.}

  proc emitMessagingNetworkConnected*(self: View) =
    self.messagingNetworkConnected()

  proc emitMessagingNetworkDisconnected*(self: View) =
    self.messagingNetworkDisconnected()

  proc isMessagingNetworkConnected*(self: View): bool {.slot.} =
    return self.delegate.isMessagingNetworkConnected()

  QtProperty[bool] isMessagingNetworkConnected:
    read = isMessagingNetworkConnected

  proc activeSection*(self: View): SectionDetails =
    return self.activeSection

  proc activeSectionChanged*(self:View) {.signal.}

  proc getActiveSection(self: View): QVariant {.slot.} =
    return self.activeSectionVariant

  QtProperty[QVariant] activeSection:
    read = getActiveSection
    notify = activeSectionChanged

  proc activeSectionSet*(self: View, item: SectionItem) =
    let changed = self.activeSection.getId() != item.id
    self.activeSection.setActiveSectionData(item)
    if changed:
      self.activeSectionChanged()

  proc setNthEnabledSectionActive*(self: View, nth: int) {.slot.} =
    let item = self.model.getNthEnabledItem(nth)
    self.delegate.setActiveSection(item)

  proc setActiveSectionById*(self: View, sectionId: string) {.slot.} =
    self.delegate.setActiveSectionById(sectionId)

  proc sectionTransitionSettled*(self: View) {.slot.} =
    self.delegate.sectionTransitionSettled()

  proc setMessengerChatVisible*(self: View, visible: bool) {.slot.} =
    self.messengerChatVisible = visible

  proc isMessengerChatVisible*(self: View): bool =
    return self.messengerChatVisible

  proc setActiveSectionBySectionType*(self: View, sectionType: int) {.slot.} =
    ## This will try to set a section with passed sectionType to active one, in case of communities the first community
    ## will be set as active one.
    let item = self.model.getItemBySectionType(sectionType.SectionType)
    self.delegate.setActiveSection(item)

  proc switchToThread*(self: View, sectionId: string, chatId: string, threadId: string) {.slot.} =
    self.delegate.switchToThread(sectionId, chatId, threadId)

  proc switchTo*(self: View, sectionId: string, chatId: string) {.slot.} =
    self.delegate.switchTo(sectionId, chatId)

  proc setCurrentUserStatus*(self: View, status: int) {.slot.} =
    self.delegate.setCurrentUserStatus(intToEnum(status, StatusType.Unknown))

  proc sectionsLoadedChanged(self: View) {.signal.}

  proc sectionsLoaded*(self: View) =
    self.sectionsLoaded = true
    self.sectionsLoadedChanged()

  proc getSectionsLoaded(self: View): bool {.slot.} =
    return self.sectionsLoaded
  QtProperty[bool] sectionsLoaded:
    read = getSectionsLoaded
    notify = sectionsLoadedChanged

  # Since we cannot return QVariant from the proc which has arguments, so cannot have proc like this:
  # prepareCommunitySectionModuleForCommunityId(self: View, communityId: string): QVariant {.slot.}
  # we're using combination of
  # prepareCommunitySectionModuleForCommunityId/getCommunitySectionModule procs
  proc prepareCommunitySectionModuleForCommunityId*(self: View, communityId: string) {.slot.} =
    self.tmpCommunityId = communityId

  proc getCommunitySectionModule*(self: View): QVariant {.slot.} =
    var communityVariant = self.delegate.getCommunitySectionModule(self.tmpCommunityId)
    self.tmpCommunityId = ""
    if(communityVariant.isNil):
      return newQVariant()

    return communityVariant

  proc getChatSectionModule*(self: View): QVariant {.slot.} =
    return self.delegate.getChatSectionModuleAsVariant()

  proc getAppSearchModule(self: View): QVariant {.slot.} =
    return self.delegate.getAppSearchModule()

  QtProperty[QVariant] appSearchModule:
    read = getAppSearchModule

  proc getOwnerTokenAsJson(self: View, communityId: string): string {.slot.} =
    return self.delegate.getOwnerTokenAsJson(communityId)

  proc isEnsVerified(self:View, publicKey: string): bool {.slot.} =
    return self.delegate.isEnsVerified(publicKey)

  proc resolveENS*(self: View, ensName: string, uuid: string) {.slot.} =
    self.delegate.resolveENS(ensName, uuid)

  proc resolvedENS*(self: View, resolvedPubKey: string, resolvedAddress: string, uuid: string) {.signal.}
  proc emitResolvedENSSignal*(self: View, resolvedPubKey: string, resolvedAddress: string, uuid: string) =
    self.resolvedENS(resolvedPubKey, resolvedAddress, uuid)

  proc openActivityCenter*(self: View, group: int) {.signal.}

  proc openCommunityMembershipRequestsView*(self: View, sectionId: string) {.signal.}
  proc emitOpenCommunityMembershipRequestsViewSignal*(self: View, sectionId: string) =
    self.openCommunityMembershipRequestsView(sectionId)

  proc onlineStatusChanged(self: View, connected: bool) {.signal.}

  proc isConnected*(self: View): bool {.slot.} =
    result = self.online

  proc setConnected*(self: View, connected: bool) = # Not a slot
    if self.online == connected:
      return
    self.online = connected
    self.onlineStatusChanged(connected)

  QtProperty[bool] isOnline:
    read = isConnected
    notify = onlineStatusChanged

  proc notificationAvailableChanged(self: View) {.signal.}

  proc notificationAvailable*(self: View): bool {.slot.} =
    result = self.notificationAvailable

  proc setNotificationAvailable*(self: View, value: bool) =
    if self.notificationAvailable == value:
      return
    self.notificationAvailable = value
    self.notificationAvailableChanged()

  QtProperty[bool] notificationAvailable:
    read = notificationAvailable
    notify = notificationAvailableChanged

  proc displayUserProfile*(self:View, publicKey: string) {.signal.}
  proc emitDisplayUserProfileSignal*(self: View, publicKey: string) =
    self.displayUserProfile(publicKey)

  proc authenticationModuleChanged*(self: View) {.signal.}

  proc prepareAuthenticationModule*(self: View) {.slot.} =
    self.delegate.prepareAuthenticationModule()
    self.authenticationModuleChanged()

  proc destroyAuthenticationModule*(self: View) {.slot.} =
    self.delegate.destroyAuthenticationModule()
    self.authenticationModuleChanged()

  proc getAuthenticationModule(self: View): QVariant {.slot.} =
    let module = self.delegate.getAuthenticationModule()
    if not module.isNil:
      return module
    return newQVariant()
  QtProperty[QVariant] authenticationModule:
    read = getAuthenticationModule
    notify = authenticationModuleChanged

  proc signingModuleChanged*(self: View) {.signal.}

  proc prepareSigningModule*(self: View) {.slot.} =
    self.delegate.prepareSigningModule()
    self.signingModuleChanged()

  proc destroySigningModule*(self: View) {.slot.} =
    self.delegate.destroySigningModule()
    self.signingModuleChanged()

  proc getSigningModule(self: View): QVariant {.slot.} =
    let module = self.delegate.getSigningModule()
    if not module.isNil:
      return module
    return newQVariant()
  QtProperty[QVariant] signingModule:
    read = getSigningModule
    notify = signingModuleChanged

  proc keycardManagementModuleChanged*(self: View) {.signal.}

  proc prepareKeycardManagementModule*(self: View) {.slot.} =
    self.delegate.prepareKeycardManagementModule()
    self.keycardManagementModuleChanged()

  proc destroyKeycardManagementModule*(self: View) {.slot.} =
    self.delegate.destroyKeycardManagementModule()
    self.keycardManagementModuleChanged()

  proc getKeycardManagementModule(self: View): QVariant {.slot.} =
    let module = self.delegate.getKeycardManagementModule()
    if not module.isNil:
      return module
    return newQVariant()
  QtProperty[QVariant] keycardManagementModule:
    read = getKeycardManagementModule
    notify = keycardManagementModuleChanged

  proc linkHandlersReady*(self: View) {.slot.} =
    self.delegate.onLinkHandlersReady()

  proc activateStatusDeepLink*(self: View, statusDeepLink: string) {.slot.} =
    self.delegate.activateStatusDeepLink(statusDeepLink, activatedInApp = true)

  proc navigationLinks*(self: View): string {.slot.} =
    navigationLinksJson()

  proc windowActivated*(self: View) {.slot.} =
    self.delegate.windowActivated()

  proc windowDeactivated*(self: View) {.slot.} =
    self.delegate.windowDeactivated()

  proc connectionChange*(self: View, isOnline: bool) {.slot.} =
    self.delegate.connectionChange(isOnline)

  proc setCommunityIdToSpectate*(self: View, communityId: string) {.slot.} =
    self.delegate.setCommunityIdToSpectate(communityId)

  ## Signals for in app (ephemeral) notifications
  proc showToastAccountAdded*(self: View, name: string) {.signal.}
  proc showToastMessageLinkFailed*(self: View) {.signal.}
  proc showToastThreadLinkFailed*(self: View) {.signal.}
  proc showToastLinkFailed*(self: View) {.signal.}
  proc navigationActionRequested*(self: View, action: string) {.signal.}
  proc settingsLinkActivated*(self: View, linkKey: string) {.signal.}
  proc showToastAccountRemoved*(self: View, name: string) {.signal.}
  proc showToastKeypairRenamed*(self: View, oldName: string, newName: string) {.signal.}
  proc showNetworkEndpointUpdated*(self: View, name: string, isTest: bool) {.signal.}
  proc showToastKeypairRemoved*(self: View, keypairName: string) {.signal.}
  proc showToastKeypairsImported*(self: View, keypairName: string, keypairsCount: int, error: string) {.signal.}
  proc showToastPairingFallbackCompleted*(self: View) {.signal.}
  proc requestGetCredentialFromKeychain*(self: View, key: string) {.signal.}
  proc requestStoreCredentialToKeychain*(self: View, key: string, password: string) {.signal.}

  proc showTransactionToast*(self: View,
    uuid: string,
    txType: int,
    fromChainId: int,
    toChainId: int,
    fromAddr: string,
    fromName: string,
    toAddr: string,
    toName: string,
    txToAddr: string,
    txToName: string,
    txHash: string,
    approvalTx: bool,
    fromAmount: string,
    toAmount: string,
    fromAsset: string,
    toAsset: string,
    username: string,
    publicKey: string,
    packId: string,
    communityId: string,
    communityName: string,
    communityInvolvedTokens: int,
    communityTotalAmount: string,
    communityAmount1: string,
    communityAmountInfinite1: bool,
    communityAssetName1: string,
    communityAssetDecimals1: int,
    communityAmount2: string,
    communityAmountInfinite2: bool,
    communityAssetName2: string,
    communityAssetDecimals2: int,
    communityInvolvedAddress: string,
    communityNubmerOfInvolvedAddresses: int,
    communityOwnerTokenName: string,
    communityMasterTokenName: string,
    communityDeployedTokenName: string,
    status: string,
    error: string) {.signal.}


  ## Address was shown is added here because it will be used from many different parts of the app
  ## and "mainModule" is accessible from everywhere
  proc addressWasShown*(self: View, address: string) {.slot.} =
    self.delegate.addressWasShown(address)

  proc newsFeedEphemeralNotification*(self: View, newsTitle: string, newsArticleJson: string) {.signal.}

  proc communityMemberStatusEphemeralNotification*(self:View, communityName: string, memberName: string, membershipState: int) {.signal.}

  proc emitCommunityMemberStatusEphemeralNotification*(self:View, communityName: string, memberName: string,
    membershipState: int) =
    self.communityMemberStatusEphemeralNotification(communityName, memberName, membershipState)

  proc startTokenHoldersManagement*(self: View, communityId: string, chainId: int, contractAddress: string) {.slot.} =
    self.delegate.startTokenHoldersManagement(communityId, chainId, contractAddress)

  proc stopTokenHoldersManagement*(self: View) {.slot.} =
    self.delegate.stopTokenHoldersManagement()

  proc openUrl*(self: View, url: string) {.signal.}
  proc emitOpenUrlSignal*(self: View, url: string) =
    self.openUrl(url)

  proc openUrlInNewBrowserTab*(self: View, url: string) {.signal.}
  proc emitOpenUrlInNewBrowserTabSignal*(self: View, url: string) =
    self.openUrlInNewBrowserTab(url)

  proc openFileInBrowserTab*(self: View, fileUrl: string, refused: bool) {.signal.}
  proc emitOpenFileInBrowserTabSignal*(self: View, fileUrl: string, refused: bool) =
    self.openFileInBrowserTab(fileUrl, refused)

  proc launchShareFlow*(self: View, text: string, imagePathsJson: string) {.signal.}
  proc emitLaunchShareFlowSignal*(self: View, text: string, imagePathsJson: string) =
    self.launchShareFlow(text, imagePathsJson)

  proc releaseShareIntakeFiles*(self: View, imagePathsJson: string) {.slot.} =
    ## Share-flow cancel path: releases the cached copies of shared images
    ## (JSON array of absolute paths, as delivered by launchShareFlow).
    self.delegate.releaseShareIntakeFiles(imagePathsJson)

  proc getSharePaymentRequestModel(self: View): QVariant {.slot.} =
    return self.sharePaymentRequestModelVariant

  QtProperty[QVariant] sharePaymentRequestModel:
    read = getSharePaymentRequestModel

  proc addSharePaymentRequest*(self: View, receiver: string, amount: string, tokenKey: string, symbol: string, logoUri: string) {.slot.} =
    self.sharePaymentRequestModel.addPaymentRequest(receiver, amount, tokenKey, symbol, logoUri)

  proc removeSharePaymentRequest*(self: View, index: int) {.slot.} =
    self.sharePaymentRequestModel.removeItemWithIndex(index)

  proc clearSharePaymentRequests*(self: View) {.slot.} =
    self.sharePaymentRequestModel.clearItems()

  proc sendSharedContent*(self: View, destinationsJson: string, text: string, imagePathsJson: string, contentType: int) {.slot.} =
    ## Share-flow send: fans the shared content and the share's payment
    ## requests out to every destination (JSON array of {sectionId, chatId})
    ## through the chat service.
    let paymentRequests = self.sharePaymentRequestModel.getPaymentRequests()
    self.sharePaymentRequestModel.clearItems()
    self.delegate.sendSharedContent(destinationsJson, text, imagePathsJson, contentType, paymentRequests)

  proc navigateToMessageDetails*(self: View) {.signal.}
  proc emitNavigateToMessageDetailsSignal*(self: View) =
    self.navigateToMessageDetails()

  proc navigateToMessageList*(self: View) {.signal.}

  proc wcLinkActivated*(self: View, url: string) {.signal.}

  proc profileMigrationFlowRequested*(self: View, migrateToKeycard: bool) {.signal.}

  proc profileMigrationFlowOpened*(self: View) {.slot.} =
    self.delegate.onProfileMigrationFlowOpened()

  proc profileMigrationFlowClosed*(self: View) {.slot.} =
    self.delegate.onProfileMigrationFlowClosed()

  proc checkProfileMigrationNeeded*(self: View) {.slot.} =
    self.delegate.checkAndPerformProfileMigrationIfNeeded()

  proc loadMembersForSectionId*(self: View, communityId: string) {.slot.} =
    self.delegate.loadMembersForSectionId(communityId)

  proc loadAdminMembersForSectionId*(self: View, communityId: string) {.slot.} =
    self.delegate.loadAdminMembersForSectionId(communityId)

  proc releaseAdminMembersForSectionId*(self: View, communityId: string) {.slot.} =
    self.delegate.releaseAdminMembersForSectionId(communityId)

  # Community roster holders (RosterHolder.qml): each acquire is paired with one
  # release, keyed by community so a release never needs a QML-held object.
  proc acquireCommunityRoster*(self: View, communityId: string) {.slot.} =
    self.delegate.acquireCommunityRoster(communityId)

  proc releaseCommunityRoster*(self: View, communityId: string) {.slot.} =
    self.delegate.releaseCommunityRoster(communityId)

  proc delete*(self: View) =
    self.QObject.delete

  proc requestGetCredentialFromKeychainResult*(self: View, success: bool, secret: string) {.slot.} =
    self.delegate.requestGetCredentialFromKeychainResult(success, secret)

  proc credentialStoredToKeychainResult*(self: View, success: bool) {.slot.} =
    self.delegate.credentialStoredToKeychainResult(success)

