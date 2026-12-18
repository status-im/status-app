import QtQuick

import utils

QtObject {
    id: root


    // Wired from ChatStoresConfig so pages can inject mocks even when this
    // store is created internally by a component under test (section loaders)
    property var chatCommunitySectionModule: ChatStoresConfig.chatSectionModule
    property var contactsStore
    property bool isChatSectionModule
    property var communityId

    // Properties assigned by the section loaders
    property var currencyStore
    property var communityTokensStore
    property var networkConnectionStore
    property bool openCreateChat: false
    property bool loadingHistoryMessagesInProgress: false
    readonly property string openThreadId: chatCommunitySectionModule?.openThreadId ?? ""
    readonly property string openThreadName: chatCommunitySectionModule?.openThreadName ?? ""
    readonly property string openThreadParentChatId: chatCommunitySectionModule?.openThreadParentChatId ?? ""
    readonly property int shownPanel: chatCommunitySectionModule?.viewState?.shownPanel ?? 0

    function setShownPanel(panel) {
        if (chatCommunitySectionModule?.viewState)
            chatCommunitySectionModule.viewState.shownPanel = panel
    }

    // Surface read by the chat views. Derived like the real store so the
    // injected content module's permissions (canPost, admin role) gate the
    // input area instead of being hardcoded no-ops.
    property bool isDebugEnabled: false
    property bool joined: true
    property bool oneToOneContactDetailsPending: false
    readonly property bool isUserAllowedToSendMessage: {
        if (activeChatType === Constants.chatType.oneToOne && oneToOneChatContact)
            return oneToOneChatContact.contactRequestState === Constants.ContactRequestState.Mutual
        if (activeChatType === Constants.chatType.privateGroupChat)
            return chatCommunitySectionModule?.amIMember ?? false
        if (activeChatType === Constants.chatType.communityChat)
            return !!(currentChatContentModule()?.chatDetails?.canPost ?? false)
        return true
    }
    readonly property string chatInputPlaceHolderText: qsTr("Type something")
    readonly property int activeChatType: chatCommunitySectionModule?.activeItem?.type ?? -1
    property var assetsModel: ChatStoresConfig.assetsModel
    property var collectiblesModel: ChatStoresConfig.collectiblesModel
    property var communityItemsModel: chatCommunitySectionModule ? chatCommunitySectionModule.model : null
    property var communitiesModuleInst: null

    readonly property var sectionDetails: ChatStoresConfig.sectionDetails ?? defaultSectionDetails

    readonly property var defaultSectionDetails: QtObject {
        property bool joined: true
        property bool amIBanned: false
    }

    // The local user's name and every known contact, as the mention names read them
    property string name
    property string ownPublicKey
    property var contactsModel: null
    property var oneToOneChatContact: null

    property UsersStore usersStore: UsersStore {}
    property StickersStore stickersStore: StickersStore {}
    property var stickersModuleInst: null

    function formatTokenAmount(amount, key) {
        return amount
    }

    function currentChatContentModule() {
        return ChatStoresConfig.currentChatContentModule
    }

    function amIChatAdmin() {
        return currentChatContentModule()?.amIChatAdmin() ?? false
    }

    function myPublicKey() {
        return root.ownPublicKey
    }

    function isCurrentUser(publicKey) {
        return !!root.ownPublicKey && publicKey === root.ownPublicKey
    }

    function generateAlias(publicKey) {
        return ""
    }

    function requestContactInfo(publicKey) {}

    function cleanMessageText(text) {
        return text
    }

    property var sendMessageHandler: null
    function sendMessage(chatId, text, replyId, files, startNewThread, name) {
        return sendMessageHandler ? sendMessageHandler(chatId, text, replyId, files, startNewThread, name) : false
    }

    // Images are sent from their sources as they are; tests can set `rejectedImages`, and
    // `deferImagePreparation` to finish preparations later with `completeImagePreparation`.
    property var rejectedImages: []
    property bool deferImagePreparation: false
    property var pendingImagePreparations: []
    function prepareImages(fileUrlsAndSources, callback) {
        const finish = () => callback(fileUrlsAndSources.map(file => file.toString())
                                                        .filter(file => !rejectedImages.includes(file)))
        if (deferImagePreparation)
            pendingImagePreparations = pendingImagePreparations.concat(finish)
        else
            finish()
    }
    function completeImagePreparation(index) {
        const finish = pendingImagePreparations[index]
        pendingImagePreparations = pendingImagePreparations.filter((_, i) => i !== index)
        finish()
    }

    property var sentStickers: []
    function sendSticker(chatId, hash, replyTo, pack, url, threadId = "") {
        sentStickers = sentStickers.concat({chatId, hash, replyTo, pack, url, threadId})
    }
    function removeMemberFromGroupChat() {}

    // Community mutators proxied to the section module, like the real store
    function openThreadPanel(threadId, threadName, parentChatId) {
        chatCommunitySectionModule.openThreadPanel(threadId, threadName, parentChatId)
    }
    function closeThreadPanel() {
        chatCommunitySectionModule.closeThreadPanel()
    }
    function toggleCollapsedCommunityCategory(categoryId, collapsed) {
        chatCommunitySectionModule?.toggleCollapsedCommunityCategory(categoryId, collapsed)
    }
    function reorderCommunityChat(categoryId, chatId, to) {
        chatCommunitySectionModule?.reorderCommunityChat(categoryId, chatId, to)
    }
    function isCommunityChannelNameTaken(name, excludedChannelId) {
        return chatCommunitySectionModule.isCommunityChannelNameTaken(name, excludedChannelId)
    }

    function createCommunityChannel(name, description, emoji, color, categoryId, viewersCanPostReactions, hideIfPermissionsNotMet) {
        return JSON.parse(chatCommunitySectionModule.createCommunityChannel(name, description, emoji.trim(),
                                                                           color, categoryId, viewersCanPostReactions, hideIfPermissionsNotMet))
    }

    function editCommunityChannel(chatId, name, description, emoji, color, categoryId, position, viewersCanPostReactions, hideIfPermissionsNotMet) {
        return JSON.parse(chatCommunitySectionModule.editCommunityChannel(chatId, name, description, emoji,
                                                                         color, categoryId, position, viewersCanPostReactions, hideIfPermissionsNotMet))
    }

    function reorderCommunityCategories(categoryId, to) {
        chatCommunitySectionModule?.reorderCommunityCategories(categoryId, to)
    }
    function removeCommunityChat(chatId) {}
    function deleteCommunityCategory(categoryId) {}
    function prepareEditCategoryModel(categoryId) {}
    function leaveCommunity() {}

    function loadMembersForSectionId(sectionId) {}
    function loadAdminMembersForSectionId(sectionId) {}
    function releaseAdminMembersForSectionId(sectionId) {}
    function collectCommunityMetricsMessagesCount(intervals) {}
}
