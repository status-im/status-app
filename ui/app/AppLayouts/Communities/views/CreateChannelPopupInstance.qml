import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Communities.popups

CreateChannelPopup {
    id: root

    required property ChatStores.RootStore store

    assetsModel: root.store.assetsModel
    assetsLoading: root.store.tokenListLoading
    acquireTokenList: root.store.acquireTokenList
    releaseTokenList: root.store.releaseTokenList
    collectiblesModel: root.store.collectiblesModel
    channelsModel: root.store.chatCommunitySectionModule.model

    isChannelNameTaken: root.store.isCommunityChannelNameTaken

    saveChannel: function (name, description, emoji, color, categoryId, viewOnlyCanAddReaction, hideIfPermissionsNotMet) {
        if (root.isEdit) {
            return root.store.editCommunityChannel(root.chatId, name, description, emoji, color, categoryId,
                                                   root.channelPosition, viewOnlyCanAddReaction, hideIfPermissionsNotMet)
        }
        return root.store.createCommunityChannel(name, description, emoji, color, categoryId,
                                                 viewOnlyCanAddReaction, hideIfPermissionsNotMet)
    }
}
