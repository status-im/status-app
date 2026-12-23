import AppLayouts.Chat.popups

import shared.stores as SharedStores
import utils

PinnedMessagesPopup {
    id: root

    required property SharedStores.RootStore sharedRootStore

    isPinActionAvailable: {
        if (root.messageStore?.chatType === Constants.chatType.privateGroupChat)
            return root.store?.isUserAllowedToSendMessage ?? false
        if (root.messageStore?.chatType === Constants.chatType.communityChat)
            return root.messageStore.amIChatAdmin || root.messageStore.isPinMessageAllowedForMembers
        return root.store?.oneToOneChatContact?.isContact ?? true
    }

    // Unfurling related data:
    gifUnfurlingEnabled: root.sharedRootStore.gifUnfurlingEnabled
    neverAskAboutUnfurlingAgain: root.sharedRootStore.neverAskAboutUnfurlingAgain

    // Unfurling related requests:
    onSetNeverAskAboutUnfurlingAgain: neverAskAgain => root.sharedRootStore.setNeverAskAboutUnfurlingAgain(neverAskAgain)
    onPinMessageRequested: messageId => root.messageStore.pinMessage(messageId)
    onUnpinMessageRequested: messageId => root.messageStore.unpinMessage(messageId)
    onJumpToMessageRequested: messageId => root.messageStore.messageModule.jumpToMessage(messageId)
}
