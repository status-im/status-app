import QtQuick

import StatusQ.Core.Theme

import utils

QtObject {
    id: root

    property var messageModule
    property var messagesModel
    property var chatSectionModule

    readonly property bool loadingHistoryMessagesInProgress: root.chatSectionModule? root.chatSectionModule.loadingHistoryMessagesInProgress : false
    readonly property int newMessagesCount: messagesModel ? messagesModel.newMessagesCount : 0
    readonly property bool messageSearchOngoing: messageModule ? messageModule.messageSearchOngoing : false
    readonly property bool loading: messageModule ? messageModule.loading : false

    readonly property bool amIChatAdmin: messageModule ? messageModule.amIChatAdmin : false
    readonly property bool isPinMessageAllowedForMembers: messageModule ? messageModule.isPinMessageAllowedForMembers : false
    readonly property string chatId: messageModule ? messageModule.getChatId() : ""
    readonly property int chatType: messageModule ? messageModule.chatType : Constants.chatType.unknown
    readonly property string chatColor: messageModule ? messageModule.chatColor : Theme.palette.primaryColor1
    readonly property string chatIcon: messageModule ? messageModule.chatIcon : ""
    readonly property bool keepUnread: messageModule ? messageModule.keepUnread : false
    readonly property string threadId: messageModule ? messageModule.threadId : ""
    readonly property string threadName: messageModule ? messageModule.threadName : ""
    readonly property string threadParentChatName: messageModule ? messageModule.threadParentChatName : ""
    readonly property bool canEditThread: messageModule ? messageModule.canEditThread : false
    readonly property bool threadEditPending: messageModule ? messageModule.threadEditPending : false

    readonly property bool threadMuted: messageModule ? messageModule.threadMuted : false
    readonly property real threadMuteTill: messageModule ? messageModule.threadMuteTill : 0

    // Where the reader was in the chat (thread "") and in its threads, kept by
    // the backend, as {read(threadId), write(threadId, record), takeJump()}
    // over the chat the store shows now; null without a chat. A record is an
    // opaque string, "" for none. takeJump() is a message to jump to that no
    // view took yet.
    function readingPositions() {
        const positions = root.messageModule ? root.messageModule.readingPositions : null
        if (!positions)
            return null
        return {
            read: threadId => positions.getRecord(threadId),
            write: (threadId, record) => positions.setRecord(threadId, record),
            takeJump: () => positions.takeJump()
        }
    }

    function setThreadMuted(interval: int) {
        if (root.messageModule)
            root.messageModule.setThreadMuted(interval)
    }

    function setThreadMutedById(threadId: string, interval: int) {
        if (root.messageModule)
            root.messageModule.setThreadMutedById(threadId, interval)
    }

    readonly property bool threadDeleted: messageModule?.threadDeleted ?? false
    readonly property bool threadFollowed: messageModule?.threadFollowed ?? false
    readonly property bool threadDeletePending: (root.messageModule?.threadDeletePending ?? false) ||
                                                root.threadDeleteRequestedById
    property bool threadDeleteRequestedById: false
    property var pendingThreadDeleteModule: null

    function canManageThreadById(threadId: string): bool {
        return root.messageModule?.canManageThreadById(threadId) ?? false
    }

    function threadDeleteErrorMessage(error: string): string {
        if (error === "thread-delete-permission-denied")
            return qsTr("Only the thread creator or an admin can delete this thread")
        return error
    }

    function setThreadFollowedById(threadId: string, followed: bool) {
        if (!root.messageModule) {
            console.error("setThreadFollowedById: message module is not set")
            return
        }
        root.messageModule.setThreadFollowedById(threadId, followed)
    }

    function setThreadFollowed(followed: bool) {
        root.setThreadFollowedById(root.threadId, followed)
    }

    function deleteThreadById(threadId: string) {
        if (!root.messageModule) {
            console.error("deleteThreadById: message module is not set")
            return
        }
        if (root.threadDeleteRequestedById || root.threadDeletePending || root.threadEditPending)
            return
        root.pendingThreadDeleteModule = root.messageModule
        root.threadDeleteRequestedById = true
        root.pendingThreadDeleteModule.deleteThreadById(threadId)
    }

    readonly property Connections threadDeletionConnections: Connections {
        target: root.pendingThreadDeleteModule
        function onThreadDeleteFinished(error: string) {
            const requestedHere = root.threadDeleteRequestedById
            root.threadDeleteRequestedById = false
            root.pendingThreadDeleteModule = null
            if (error && requestedHere && !root.threadId)
                Global.displayToastMessage(qsTr("Couldn't delete thread"), root.threadDeleteErrorMessage(error), "warning", false,
                                           Constants.ephemeralNotificationType.danger, "")
        }
    }

    function deleteThread() {
        if (root.messageModule)
            root.messageModule.deleteThread()
    }

    function editThread(name: string) {
        if (!root.messageModule) {
            console.error("editThread: message module is not set")
            return
        }
        root.messageModule.editThread(name)
    }

    onMessageModuleChanged: {
        if(!messageModule)
            return
        root.messagesModel = messageModule.model
    }

    function loadMoreMessages () {
        if(!messageModule)
            return

        if(root.loading)
            return

        messageModule.loadMoreMessages()
    }

    function setKeepUnread(flag: bool) {
        if (!messageModule) {
            return
        }

        messageModule.updateKeepUnread(flag)
    }

    function getMessageByIdAsJson (id) {
        if (!messageModule) {
            console.warn("getMessageByIdAsJson: Failed to parse message, because messageModule is not set")
            return false
        }

        const jsonObj = messageModule.getMessageByIdAsJson(id)
        if (jsonObj === "") {
            console.warn("getMessageByIdAsJson: Failed to get message, returned json is empty")
            return undefined
        }

        const obj = JSON.parse(jsonObj)
        if (obj.error) {
            // This log is available only in debug mode, if it's annoying we can remove it
            console.debug("getMessageByIdAsJson: Failed to parse message for index: ", id, " error: ", obj.error)
            return false
        }

        return obj
    }

    function getMessageByIndexAsJson (index) {
        if(!messageModule)
            return false

        let jsonObj = messageModule.getMessageByIndexAsJson(index)
        if(jsonObj === "")
            return

        let obj = JSON.parse(jsonObj)
        if (obj.error) {
            // This log is available only in debug mode, if it's annoying we can remove it
            console.debug("error parsing message for index: ", index, " error: ", obj.error)
            return false
        }

        return obj
    }

    function getSectionId () {
        if(!messageModule)
            return ""

        return messageModule.getSectionId()
    }

    function getChatId () {
        if(!messageModule)
            return ""

        return messageModule.getChatId()
    }

    function getNumberOfPinnedMessages () {
        if(!messageModule)
            return 0

        return messageModule.getNumberOfPinnedMessages()
    }

    function pinMessage (messageId) {
        if(!messageModule)
            return

        return messageModule.pinMessage(messageId)
    }

    function unpinMessage (messageId) {
        if(!messageModule)
            return

        return messageModule.unpinMessage(messageId)
    }

    function toggleReaction(messageId, hexcode) {
        if(!messageModule)
            return

        return messageModule.toggleReaction(messageId, hexcode)
    }

    function deleteMessage(messageId) {
        if(!messageModule)
            return
        messageModule.deleteMessage(messageId)
    }

    function markMessageAsUnread(messageId) {
        if (!messageModule) {
            return
        }
        messageModule.markMessageAsUnread(messageId)
    }

    function warnAndDeleteMessage(messageId) {
        if (localAccountSettings.showDeleteMessageWarning)
            Global.openDeleteMessagePopup(messageId, this)
        else
            deleteMessage(messageId)
    }

    function setEditModeOn(messageId) {
        if(!messageModule)
            return
        messageModule.setEditModeOn(messageId)
    }

    function setEditModeOnLastMessage(pubkey) {
        if(!messageModule)
            return
        messageModule.setEditModeOnAndScrollToLastMessage(pubkey)
    }

    function setEditModeOff(messageId) {
        if(!messageModule)
            return
        messageModule.setEditModeOff(messageId)
    }

    function editMessage(messageId, updatedMsg) {
        if(!messageModule)
            return
        messageModule.editMessage(messageId, updatedMsg)
    }

    function fillGaps(messageId) {
        if(!messageModule)
            return
        return messageModule.fillGaps(messageId)
    }

    function leaveChat() {
        if(!messageModule)
            return
        messageModule.leaveChat()
    }

    function addNewMessagesMarker() {
         if(!messageModule)
            return
        messageModule.addNewMessagesMarker()
    }

    readonly property bool isChatActive: {
        if (root.getSectionId() !== mainModule.activeSection.id)
            return false

        if (!root.chatSectionModule)
            return false

        if (root.getChatId() !== root.chatSectionModule.activeItem.id)
            return false

        return true
    }

    readonly property bool isOnline: mainModule.isOnline

    function resendMessage(messageId) {
        if(!messageModule)
            return
        messageModule.resendMessage(messageId)
    }

    function jumpToMessage(messageId) {
        if(!messageModule)
            return
        messageModule.jumpToMessage(messageId)
    }

    function firstUnseenMentionMessageId() {
        if(!messageModule)
            return ""
        return messageModule.firstUnseenMentionMessageId()
    }

    function createMessageLink(chatId, messageId) {
        if (!chatId || !messageId || !sharedUrlsModule) {
            return ""
        }

        return sharedUrlsModule.createMessageUrl(chatId, messageId)
    }

    function createThreadLink(chatId, threadId) {
        if (!chatId || !threadId || typeof sharedUrlsModule === "undefined" || !sharedUrlsModule)
            return ""
        return sharedUrlsModule.createThreadUrl(chatId, threadId)
    }

    readonly property QtObject profileUrlResolver: typeof sharedUrlsModule === "undefined" ? null : sharedUrlsModule

    function createThread(parentMessageId) {
        if (!messageModule)
            return
        messageModule.createThread(parentMessageId)
    }
}
