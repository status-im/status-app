import QtQuick
import QtQml

import QtModelsToolkit
import SortFilterProxyModel

import StatusQ
import StatusQ.Core.Utils as StatusQUtils
import StatusQ.Core.Theme

import AppLayouts.Profile.helpers
import AppLayouts.Profile.stores
import AppLayouts.Wallet.stores as WalletStore
import shared.stores
import AppLayouts.stores as AppLayoutStores

import utils

QtObject {
    id: root

    // Backend Entry Point:
    // Important:
    // Each `ChatLayout` has its own chatCommunitySectionModule
    // (on the backend chat and community sections share the same module since they are actually the same)
    readonly property var chatCommunitySectionModule: {
        if(root.isChatSectionModule) {
            return root.mainModuleInst.getChatSectionModule()
        } else {
            return getCommunitySectionModule(root.communityId)
        }
    }

    readonly property Connections chatCommunitySectionModuleConnections: Connections {
        target: root.chatCommunitySectionModule

        function onOpenNoPermissionsToJoinPopup(communityName: string,
                                                userName: string, communityId:
                                                string, requestId: string) {
            const properties = {
                communityName: communityName,
                userName: userName,
                communityId: communityId,
                requestId: requestId
            }

            Global.openPopup(noPermissionsPopupCmp, properties)
        }

        function onPermissionSavedSuccessfully() {
            root.permissionSavedSuccessfully()
        }
    }

    readonly property var chatSectionModuleModel: root.mainModuleInst.getChatSectionModule().model

    // Meanwhile cleanup and refactor of this store is not done, use the following
    // property to distinguish if store is currently related to chat or to community
    property bool isChatSectionModule: false
    property string communityId

    function getCommunitySectionModule(communityId) {
        root.mainModuleInst.prepareCommunitySectionModuleForCommunityId(communityId)
        return root.mainModuleInst.getCommunitySectionModule()
    }

    readonly property var activeChatContentModule: root.currentChatContentModule()
    readonly property int activeChatType: d.activeChatType

    property AppLayoutStores.ContactsStore contactsStore
    property CommunityTokensStore communityTokensStore
    property WalletStore.RootStore walletStore
    property CurrenciesStore currencyStore
    property NetworkConnectionStore networkConnectionStore

    property var contactsModel: contactsStore?.contactsModel ?? null

    // Unique instance for all the chat / channel related low-level UI components
    readonly property UsersStore usersStore: UsersStore {
        usersModule: !!root.activeChatContentModule ? root.activeChatContentModule.usersModule : null
        chatCommunitySectionModule: root.chatCommunitySectionModule
    }

    property bool openCreateChat: false

    readonly property var sectionDetails: d.sectionDetailsInstantiator.count ? d.sectionDetailsInstantiator.objectAt(0) : null

    // TODO: Review if `mainModuleInst.activeSection` is indeed the same as `sectionDetails` here. If yes, this is redundant
    readonly property bool joined: root.mainModuleInst.activeSection.joined

    property var communityItemsModel: chatCommunitySectionModule.model

    readonly property bool tokenListLoading: !!communitiesModuleInst ? communitiesModuleInst.tokenListLoading : false

    // the wallet tokens of assetsModel are loaded only while held; every acquire needs one release
    function acquireTokenList() {
        if (communitiesModuleInst)
            communitiesModuleInst.acquireTokenList()
    }

    function releaseTokenList() {
        if (communitiesModuleInst)
            communitiesModuleInst.releaseTokenList()
    }

    property var assetsModel: SortFilterProxyModel {
        sourceModel: communitiesModuleInst.tokenList

        proxyRoles: FastExpressionRole {
            function tokenIcon(symbol) {
                return Constants.tokenIcon(symbol)
            }
            name: "iconSource"
            expression: !!model.icon ? model.icon : tokenIcon(model.symbol)
            expectedRoles: ["icon", "symbol"]
        }
    }

    readonly property var communityCollectiblesModelWithCollectionRoles: SortFilterProxyModel {
        sourceModel: communitiesModuleInst.collectiblesModel

        proxyRoles: [
            FastExpressionRole {
                function collectibleIcon(icon) {
                    return !!icon ? icon : Assets.png(Constants.defaultTokenIcon)
                }
                name: "iconSource"
                expression: collectibleIcon(model.icon)
                expectedRoles: ["icon"]
            },
            FastExpressionRole {
                name: "collectionUid"
                expression: model.key
                expectedRoles: ["key"]
            },
            FastExpressionRole {
                function collectibleIcon(icon) {
                    return !!icon ? icon : Assets.png(Constants.defaultTokenIcon)
                }
                name: "collectionImageUrl"
                expression: collectibleIcon(model.icon)
                expectedRoles: ["icon"]
            }
        ]
    }

    readonly property var walletCollectiblesModel: ObjectProxyModel {

        sourceModel: WalletStore.RootStore.collectiblesStore.allCollectiblesModel

        delegate: QtObject {
            readonly property string key: model.collectionUid
            readonly property string shortName: model.collectionName ? model.collectionName : model.collectionUid ? model.collectionUid : ""
            readonly property string symbol: shortName
            readonly property string name: shortName
            readonly property int category: 1 // Own
        }

        exposedRoles: ["key", "symbol", "shortName", "name", "category"]
        expectedRoles: ["collectionName", "collectionUid"]
    }

    readonly property var walletCollectiblesGroupingModel: GroupingModel {
        sourceModel: walletCollectiblesModel

        groupingRoleName: "collectionUid"
        submodelRoleName: "subnames"
    }

    readonly property var walletNonCommunityCollectiblesModel: SortFilterProxyModel {
        sourceModel: walletCollectiblesGroupingModel

        filters: ValueFilter {
            roleName: "communityId"
            value: ""
        }
    }

    property var walletCollectiblesWithIconSourceModel: RolesRenamingModel {
        sourceModel: walletNonCommunityCollectiblesModel

        mapping: RoleRename {
            from: "mediaUrl"
            to: "iconSource"
        }
    }

    property var collectiblesModel: ConcatModel {
        sources: [
            SourceModel {
                model: communityCollectiblesModelWithCollectionRoles
            },
            SourceModel {
                model: walletCollectiblesWithIconSourceModel
            }
        ]
    }

    readonly property string overviewChartData: chatCommunitySectionModule.overviewChartData

    readonly property bool isSelfChat: d.activeChatType === Constants.chatType.oneToOne
                                       && !!d.activeContactId && isCurrentUser(d.activeContactId)
    readonly property bool isUserAllowedToSendMessage: d.isUserAllowedToSendMessage
    readonly property bool oneToOneContactDetailsPending: d.oneToOneContactModelEntryLoader.active &&
                                                         !d.oneToOneContactModelEntryLoader.item?.available
    readonly property string chatInputPlaceHolderText: d.chatInputPlaceHolderText
    readonly property var oneToOneChatContact: d.oneToOneChatContact
    // Since qml component doesn't follow encaptulation from the backend side, we're introducing
    // a method which will return appropriate chat content module for selected chat/channel
    function currentChatContentModule() {
        // When we decide to have the same struct as it's on the backend we will remove this function.
        // So far this is a way to deal with refactored backend from the current qml structure.
        const activeItem = chatCommunitySectionModule.activeItem
        if (!activeItem || !activeItem.id)
            return null

        chatCommunitySectionModule.prepareChatContentModuleForChatId(activeItem.id)
        return chatCommunitySectionModule.getChatContentModule()
    }

    // Contact requests related part
    property var contactRequestsModel: chatCommunitySectionModule.contactRequestsModel

    property bool loadingHistoryMessagesInProgress: chatCommunitySectionModule.loadingHistoryMessagesInProgress
    readonly property string openThreadId: chatCommunitySectionModule?.openThreadId ?? ""
    readonly property string openThreadName: chatCommunitySectionModule?.openThreadName ?? ""
    readonly property string openThreadParentChatId: chatCommunitySectionModule?.openThreadParentChatId ?? ""

    property var advancedModule: profileSectionModule.advancedModule

    property var privacyModule: profileSectionModule.privacyModule

    signal importingCommunityStateChanged(string communityId, int state, string errorMsg)

    signal communityAdded(string communityId)

    signal permissionSavedSuccessfully()

    function setActiveCommunity(communityId) {
        mainModule.setActiveSectionById(communityId);
    }

    // The portrait panel shown, kept by the backend so it outlives the
    // section's UI
    readonly property int shownPanel: chatCommunitySectionModule?.viewState.shownPanel ?? 0

    function setShownPanel(panel: int) {
        chatCommunitySectionModule.viewState.shownPanel = panel
    }

    function openThreadPanel(threadId, threadName, parentChatId) {
        chatCommunitySectionModule.openThreadPanel(threadId, threadName, parentChatId)
    }

    function closeThreadPanel() {
        chatCommunitySectionModule.closeThreadPanel()
    }

    function activateStatusDeepLink(link) {
        mainModuleInst.activateStatusDeepLink(link)
    }

    function setObservedCommunity(communityId) {
        communitiesModuleInst.setObservedCommunity(communityId);
    }

    function getMySectionId() {
        return chatCommunitySectionModule.getMySectionId()
    }

    function amIChatAdmin() {
        return currentChatContentModule()?.amIChatAdmin() || false
    }

    function loadMembersForSectionId(sectionId) {
        root.mainModuleInst.loadMembersForSectionId(sectionId)
    }

    // Admin settings data (requests to join, bans), held while settings show
    function loadAdminMembersForSectionId(sectionId) {
        root.mainModuleInst.loadAdminMembersForSectionId(sectionId)
    }

    function releaseAdminMembersForSectionId(sectionId) {
        root.mainModuleInst.releaseAdminMembersForSectionId(sectionId)
    }

    function acceptContactRequest(pubKey, contactRequestId) {
        chatCommunitySectionModule.acceptContactRequest(pubKey, contactRequestId)
    }

    function acceptAllContactRequests() {
        chatCommunitySectionModule.acceptAllContactRequests()
    }

    function dismissContactRequest(pubKey, contactRequestId) {
        chatCommunitySectionModule.dismissContactRequest(pubKey, contactRequestId)
    }

    function dismissAllContactRequests() {
        chatCommunitySectionModule.dismissAllContactRequests()
    }

    function blockContact(pubKey) {
        chatCommunitySectionModule.blockContact(pubKey)
    }

    function cleanMessageText(text) {
        // The chat input (ChatTextArea) already provides plain text with literal newlines and
        // unicode emojis. The legacy HTML round-trip (StringUtils.plainText =
        // fromHtml().toPlainText()) collapsed those newlines to spaces, and the <img> ->
        // unicode conversion that went with it is gone. Keep only the slash-command handling.
        return StatusQUtils.StringUtils.expandAsciiEmoticonShortcuts(text)
    }

    // Calls `callback` with the paths to send for the attached images, once their
    // background preparation is done (rejected ones are dropped). The send owns
    // the prepared files from then on and deletes them once sent.
    function prepareImages(fileUrlsAndSources, callback) {
        const sources = fileUrlsAndSources.map(file => file.toString())
        const waitStart = Date.now()
        // Attachments are prepared in the background since they were attached; usually
        // that's done by now, otherwise wait for it (the input is cleared meanwhile).
        AttachmentPreparer.whenPrepared(sources, () => {
            const waited = Date.now() - waitStart
            if (waited > 0)
                console.debug("perf: waited", waited, "ms for attachments to be prepared")

            const imagePaths = sources.filter(file => !AttachmentPreparer.isRejected(file))
                                      .map(file => AttachmentPreparer.resolve(file,
                // No need to convert base64 data URLs, they are already in the correct format
                isBase64DataUrl(file) ? file : UrlUtils.convertUrlToLocalPath(file)))
            // The send owns the prepared files now and deletes them once sent; the rejected
            // ones aren't needed anymore either
            sources.forEach(file => AttachmentPreparer.release(file))
            callback(imagePaths)
        })
    }

    function sendMessage(chatId, text, replyMessageId, fileUrlsAndSources, startNewThread, newThreadName = "") {
        chatCommunitySectionModule.prepareChatContentModuleForChatId(chatId)
        const chatContentModule = chatCommunitySectionModule.getChatContentModule()
        var result = false

        const textMsg = cleanMessageText(text)

        if (fileUrlsAndSources.length > 0) {
            const inputAreaModule = chatContentModule.inputAreaModule
            const requestId = inputAreaModule.captureImageSend(textMsg, replyMessageId, !!startNewThread, newThreadName)
            prepareImages(fileUrlsAndSources, imagePaths =>
                inputAreaModule.sendPreparedImages(requestId, JSON.stringify(imagePaths)))
            result = true
        } else {
            result = chatContentModule.inputAreaModule.sendMessage(
                        textMsg,
                        replyMessageId,
                        Utils.isOnlyEmoji(textMsg) ? Constants.messageContentType.emojiType : Constants.messageContentType.messageType,
                        startNewThread,
                        newThreadName)
        }

        return result
    }

    function getSymbolAndDecimalsForTokenFomModel(model, key) {
        let decimals = 0
        let symbol = ""
        const tokenGroup = StatusQUtils.ModelUtils.getByKey(model, "key", key)
        if (!!tokenGroup) {
            return [tokenGroup.symbol, tokenGroup.decimals]
        } else {
            for (let i = 0; i < model.ModelCount.count; i++) {
                let tG = StatusQUtils.ModelUtils.get(model, i)
                const token = StatusQUtils.ModelUtils.getByKey(tG.tokens, "key", key)
                if (!!token) {
                    return [token.symbol, token.decimals]
                }
            }
        }
        return ["", 0]
    }

    // key can be either a group key or token key
    function formatTokenAmount(amount, key) {
        // try to find it in token groups
        let [symbol, decimals] = getSymbolAndDecimalsForTokenFomModel(WalletStore.RootStore.tokensStore.tokenGroupsModel, key);
        if (!symbol) {
            // fallback and try to find it in search result model (in case of lazy loading the token is not displayed from the start
            // but is displayed cause it matched the search criteria)
            [symbol, decimals] = getSymbolAndDecimalsForTokenFomModel(WalletStore.RootStore.tokensStore.searchResultModel, key);
            if (!symbol) {
                // fallback and fetch details from the backend, this call fetch all tokens from statusgo and
                // searchs for the token that matches the key (this is definitely the last resort)
                const token = WalletStore.RootStore.tokensStore.getTokenByKeyOrGroupKeyFromAllTokens(key)
                symbol = token.symbol
                decimals = token.decimals
            }
        }

        if (!symbol) {
            return "0"
        }

        const num = StatusQUtils.AmountsArithmetic.toNumber(amount, decimals)
        return root.currencyStore.formatCurrencyAmount(num, symbol, {noSymbol: true})
    }

    // The share flow's payment requests, sent with the share to every destination
    readonly property var sharePaymentRequestModel: root.mainModuleInst.sharePaymentRequestModel

    function addSharePaymentRequest(receiver, amount, tokenKey, symbol, logoUri) {
        root.mainModuleInst.addSharePaymentRequest(receiver, amount, tokenKey, symbol, logoUri)
    }

    function removeSharePaymentRequest(index) {
        root.mainModuleInst.removeSharePaymentRequest(index)
    }

    function clearSharePaymentRequests() {
        root.mainModuleInst.clearSharePaymentRequests()
    }

    // Share-flow send: one payload, many destinations. The Nim side fans it
    // out through the chat service (no section activation needed).
    function sendSharedContent(destinations, text, imagePaths = []) {
        const textMsg = cleanMessageText(text)
        if (destinations.length === 0)
            return false
        const hasPaymentRequests = !!root.sharePaymentRequestModel
                && root.sharePaymentRequestModel.ModelCount.count > 0
        if (imagePaths.length === 0 && textMsg.trim() === "" && !hasPaymentRequests)
            return false
        const contentType = Utils.isOnlyEmoji(textMsg) ? Constants.messageContentType.emojiType
                                                       : Constants.messageContentType.messageType
        root.mainModuleInst.sendSharedContent(JSON.stringify(destinations), textMsg.trim(),
                                              JSON.stringify(imagePaths), contentType)
        return true
    }

    function openCloseCreateChatView() {
        if (root.openCreateChat) {
            Global.closeCreateChatView()
        } else {
            Global.openCreateChatView()
        }
    }

    property MessageStore messageStore: MessageStore { }

    property var globalUtilsInst: globalUtils

    property var mainModuleInst: mainModule

    readonly property string appNetworkId: mainModuleInst.appNetworkId

    property var communitiesModuleInst: communitiesModule
    property var communitiesList: communitiesModuleInst.model

    property string channelEmoji: chatCommunitySectionModule && chatCommunitySectionModule.emoji ? chatCommunitySectionModule.emoji : ""

    property ListModel addToGroupContacts: ListModel {}

    property var walletSectionSendInst: walletSectionSend

    property string communityTags: communitiesModule.tags

    property var stickersModuleInst: stickersModule

    property bool isDebugEnabled: advancedModule ? advancedModule.isDebugEnabled : false


    property string name: d.userProfileInst.name

    property StickersStore stickersStore: StickersStore {
        stickersModule: stickersModuleInst
    }

    function sendSticker(channelId, hash, replyTo, pack, url, threadId = "") {
        stickersModuleInst.send(channelId, hash, replyTo, pack, url, threadId || "")
    }

    function isCurrentUser(pubkey) {
        return d.userProfileInst.pubKey === pubkey
    }

    function displayName(name, pubkey) {
        return isCurrentUser(pubkey) ? qsTr("You") : name
    }

    function myPublicKey() {
        return d.userProfileInst.pubKey
    }

    function createCommunity(args = {
                                name: "",
                                description: "",
                                introMessage: "",
                                outroMessage: "",
                                color: "",
                                tags: "",
                                image: {
                                    src: "",
                                    AX: 0,
                                    AY: 0,
                                    BX: 0,
                                    BY: 0,
                                },
                                options: {
                                    historyArchiveSupportEnabled: false,
                                    checkedMembership: false,
                                    pinMessagesAllowedForMembers: false,
                                    encrypted: false
                                },
                                bannerJsonStr: ""
                             }) {
        return communitiesModuleInst.createCommunity(
                    args.name, args.description, args.introMessage, args.outroMessage,
                    args.options.checkedMembership, args.color, args.tags,
                    args.image.src, args.image.AX, args.image.AY, args.image.BX, args.image.BY,
                    args.options.historyArchiveSupportEnabled, args.options.pinMessagesAllowedForMembers,
                    args.bannerJsonStr, args.options.encrypted);
    }

    function createCommunityCategory(categoryName, channels) {
        chatCommunitySectionModule.createCommunityCategory(categoryName, channels)
    }

    function editCommunityCategory(categoryId, categoryName, channels) {
        chatCommunitySectionModule.editCommunityCategory(categoryId, categoryName, channels);
    }

    function deleteCommunityCategory(categoryId) {
        chatCommunitySectionModule.deleteCommunityCategory(categoryId);
    }

    function prepareEditCategoryModel(categoryId) {
        chatCommunitySectionModule.prepareEditCategoryModel(categoryId);
    }

    function leaveCommunity() {
        chatCommunitySectionModule.leaveCommunity();
    }

    function removeUserFromCommunity(pubKey) {
        chatCommunitySectionModule.removeUserFromCommunity(pubKey);
    }

    function loadCommunityMemberMessages(communityId, pubKey) {
        chatCommunitySectionModule.loadCommunityMemberMessages(communityId, pubKey);
    }

    function banUserFromCommunity(pubKey, deleteAllMessages) {
        chatCommunitySectionModule.banUserFromCommunity(pubKey, deleteAllMessages);
    }

    function unbanUserFromCommunity(pubKey) {
        chatCommunitySectionModule.unbanUserFromCommunity(pubKey);
    }

    function isCommunityChannelNameTaken(name, excludedChannelId) {
        return chatCommunitySectionModule.isCommunityChannelNameTaken(name, excludedChannelId)
    }

    function parseCommunityChannelSaveResult(response) {
        try {
            const result = JSON.parse(response)
            if (typeof result?.chatId === "string" && typeof result.duplicateName === "boolean")
                return result
            console.warn("Unexpected community channel save response")
        } catch (error) {
            console.warn("Could not parse community channel save response:", error.message)
        }
        return { chatId: "", duplicateName: false }
    }

    function createCommunityChannel(channelName, channelDescription, channelEmoji, channelColor,
            categoryId, viewersCanPostReactions, hideIfPermissionsNotMet) {
        return parseCommunityChannelSaveResult(chatCommunitySectionModule.createCommunityChannel(channelName, channelDescription,
            channelEmoji.trim(), channelColor, categoryId, viewersCanPostReactions, hideIfPermissionsNotMet))
    }

    function editCommunityChannel(chatId, newName, newDescription, newEmoji, newColor,
            newCategory, channelPosition, viewOnlyCanAddReaction, hideIfPermissionsNotMet) {
        return parseCommunityChannelSaveResult(chatCommunitySectionModule.editCommunityChannel(
                    chatId,
                    newName,
                    newDescription,
                    newEmoji,
                    newColor,
                    newCategory,
                    channelPosition,
                    viewOnlyCanAddReaction,
                    hideIfPermissionsNotMet
                ))
    }

    function removeCommunityChat(chatId) {
        chatCommunitySectionModule.removeCommunityChat(chatId)
    }

    function reorderCommunityCategories(categoryId, to) {
        chatCommunitySectionModule.reorderCommunityCategories(categoryId, to)
    }

    function toggleCollapsedCommunityCategory(categoryId, collapsed) {
        chatCommunitySectionModule.toggleCollapsedCommunityCategory(categoryId, collapsed)
    }

    function reorderCommunityChat(categoryId, chatId, to) {
        chatCommunitySectionModule.reorderCommunityChat(categoryId, chatId, to)
    }

    function getSectionNameById(id) {
        return communitiesList.getSectionNameById(id)
    }

    function getSectionByIdJson(id) {
        return communitiesList.getSectionByIdJson(id)
    }

    // intervals is a string containing json array [{startTimestamp: 1690548852, startTimestamp: 1690547684}, {...}]
    function collectCommunityMetricsMessagesTimestamps(intervals) {
        chatCommunitySectionModule.collectCommunityMetricsMessagesTimestamps(intervals)
    }

    function collectCommunityMetricsMessagesCount(intervals) {
        chatCommunitySectionModule.collectCommunityMetricsMessagesCount(intervals)
    }

    function requestCommunityInfo(id, importing = false) {
        communitiesModuleInst.requestCommunityInfo(id, importing)
    }

    function getCommunityDetailsAsJson(id) {
        const jsonObj = communitiesModuleInst.getCommunityDetails(id)
        try {
            return JSON.parse(jsonObj)
        }
        catch (e) {
            console.warn("error parsing community by id: ", id, " error: ", e.message)
            return {}
        }
    }

    function getChatDetails(id) {
        const jsonObj = activityCenterModule.getChatDetailsAsJson(id)
        try {
            return JSON.parse(jsonObj)
        }
        catch (e) {
            console.warn("error parsing chat by id: ", id, " error: ", e.message)
            return {}
        }
    }

    function getPubkey() {
        return userProfile.getPubKey()
    }

    // Needed for TX in chat for stickers and via contact
    readonly property var accounts: walletSectionAccounts.accounts
    property string currentCurrency: walletSection.currentCurrency
    property var savedAddressesModel: walletSectionSavedAddresses.model

    property var disabledChainIdsFromList: []
    property var disabledChainIdsToList: []

    function addRemoveDisabledFromChain(chainID, isDisabled) {
        if(isDisabled) {
            disabledChainIdsFromList.push(chainID)
        }
        else {
            for(var i = 0; i < disabledChainIdsFromList.length;i++) {
                if(disabledChainIdsFromList[i] === chainID) {
                    disabledChainIdsFromList.splice(i, 1)
                }
            }
        }
    }

    function addRemoveDisabledToChain(chainID, isDisabled) {
        if(isDisabled) {
            disabledChainIdsToList.push(chainID)
        }
        else {
            for(var i = 0; i < disabledChainIdsToList.length;i++) {
                if(disabledChainIdsToList[i] === chainID) {
                    disabledChainIdsToList.splice(i, 1)
                }
            }
        }
    }

    function resolveENS(value) {
        mainModuleInst.resolveENS(value, "")
    }

    function getWei2Eth(wei) {
        return globalUtilsInst.wei2Eth(wei,18)
    }

    function isBase64DataUrl(str) {
        return globalUtilsInst.isBase64DataUrl(str)
    }

    // The generated 3-word name for a pub key. Deterministic, and defined for any key,
    // so it is what names a mention of somebody no local model knows about.
    function generateAlias(publicKey) {
        return globalUtilsInst.generateAlias(publicKey)
    }

    function getEtherscanTxLink() {
        return profileSectionModule.ensUsernamesModule.getEtherscanTxLink()
    }


    readonly property Connections communitiesModuleConnections: Connections {
      target: communitiesModuleInst
      function onImportingCommunityStateChanged(communityId, state, errorMsg) {
          root.importingCommunityStateChanged(communityId, state, errorMsg)
      }

      function onCommunityAdded(communityId) {
          root.communityAdded(communityId)
      }
    }

    readonly property QtObject _d: StatusQUtils.QObject {
        id: d

        readonly property var userProfileInst: userProfile

        readonly property var sectionDetailsInstantiator: Instantiator {
            model: SortFilterProxyModel {
                sourceModel: mainModuleInst.sectionsModel
                filters: ValueFilter {
                    roleName: "id"
                    value: chatCommunitySectionModule.getMySectionId()
                }
            }
            delegate: QtObject {
                readonly property string id: model.id
                readonly property int sectionType: model.sectionType
                readonly property string name: model.name
                readonly property string image: model.image
                readonly property bool joined: model.joined
                readonly property bool amIBanned: model.amIBanned
                readonly property string introMessage: model.introMessage
                // add others when needed..
            }
        }

        property var oneToOneContactModelEntryLoader: Loader {
            active: d.activeContactId && d.activeChatType === Constants.chatType.oneToOne && !root.isSelfChat

            sourceComponent: ContactModelEntry {
                publicKey: d.activeContactId
                contactsModel: root.contactsModel
                onPopulateContactDetailsRequested: {
                    root.populateContactDetailsRequested(d.activeContactId)
                }
            }
        }

        readonly property string activeChatId: chatCommunitySectionModule && chatCommunitySectionModule.activeItem ? chatCommunitySectionModule.activeItem.id : ""
        readonly property int activeChatType: chatCommunitySectionModule && chatCommunitySectionModule.activeItem ? chatCommunitySectionModule.activeItem.type : -1
        readonly property bool activeIsThread: chatCommunitySectionModule && chatCommunitySectionModule.activeItem ? chatCommunitySectionModule.activeItem.isThread : false
        readonly property string activeContactId: chatCommunitySectionModule && chatCommunitySectionModule.activeItem ?
                                                     (d.activeIsThread ? chatCommunitySectionModule.activeItem.parentChatId : d.activeChatId) : ""
        readonly property bool amIMember: chatCommunitySectionModule ? chatCommunitySectionModule.amIMember : false

        property var oneToOneChatContact: oneToOneContactModelEntryLoader.active ? d.oneToOneContactModelEntryLoader.item.contactDetails : undefined
        readonly property string oneToOneChatContactName: !!d.oneToOneChatContact ? ProfileUtils.displayName(d.oneToOneChatContact.localNickname,
                                                                                                    d.oneToOneChatContact.name,
                                                                                                    d.oneToOneChatContact.displayName,
                                                                                                    d.oneToOneChatContact.alias) : ""

        readonly property bool isUserAllowedToSendMessage: {
            if (d.activeChatType === Constants.chatType.oneToOne && d.oneToOneChatContact) {
                return d.oneToOneChatContact.contactRequestState === Constants.ContactRequestState.Mutual
            } else if (d.activeChatType === Constants.chatType.privateGroupChat) {
                return d.amIMember
            } else if (d.activeChatType === Constants.chatType.communityChat) {
                return currentChatContentModule()?.chatDetails?.canPost || false
            }

            return true
        }

        readonly property string chatInputPlaceHolderText: {
            if(!d.isUserAllowedToSendMessage && d.activeChatType === Constants.chatType.privateGroupChat) {
                return qsTr("You need to be a member of this group to send messages")
            } else if(!d.isUserAllowedToSendMessage && d.activeChatType === Constants.chatType.oneToOne) {
                return qsTr("Add %1 as a contact to send a message").arg(d.oneToOneChatContactName)
            }
            return ""
        }
    }

    function removeMemberFromGroupChat(publicKey) {
        const chatId = chatCommunitySectionModule.activeItem.id
        chatCommunitySectionModule.removeMemberFromGroupChat("", chatId, publicKey)
    }

    function populateContactDetailsRequested(publicKey) {
        root.contactsStore.populateContactDetails(publicKey)
    }

    // Asks the mailserver for a profile we have never seen. Answers arrive out of band:
    // on success the contact lands in contactsModel, so anything bound to it picks up the
    // real display name by itself.
    function requestContactInfo(publicKey) {
        root.contactsStore.requestContactInfo(publicKey)
    }
}
