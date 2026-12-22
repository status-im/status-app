import QtQuick

// Functional stub mirroring the real MessageStore wrapper, minus the nim
// context-property dependencies. Works against a page-provided mock
// messageModule exposing at least { model, loading, getChatId() }.
QtObject {
    id: root

    property var messageModule
    property var messagesModel
    property var chatSectionModule
    property int inlineLinkRevision: 0
    function chatModelForInlineLink(communityId) { return null }
    property var inlineCommunitiesModel: null
    signal inlineLinkDataChanged(var changes)
    function parseInlineLink(url) { return null }
    function resolveInlineLink(target) { return null }

    readonly property bool loadingHistoryMessagesInProgress: chatSectionModule ?
                                                                 !!chatSectionModule.loadingHistoryMessagesInProgress : false
    readonly property int newMessagesCount: messagesModel && messagesModel.newMessagesCount !== undefined ?
                                                messagesModel.newMessagesCount : 0
    readonly property bool messageSearchOngoing: false
    readonly property bool loading: messageModule ? !!messageModule.loading : false
    readonly property bool amIChatAdmin: messageModule?.amIChatAdmin ?? false
    readonly property bool isPinMessageAllowedForMembers: messageModule?.isPinMessageAllowedForMembers ?? false
    readonly property string chatId: messageModule ? messageModule.getChatId() : ""
    readonly property int chatType: messageModule?.chatType ?? 0
    readonly property string chatColor: "#4360DF"
    readonly property string chatIcon: ""
    readonly property bool keepUnread: messageModule?.keepUnread ?? false
    readonly property bool isChatActive: true
    readonly property string threadId: messageModule?.threadId ?? ""
    readonly property string threadName: messageModule?.threadName ?? ""
    readonly property string threadParentChatName: messageModule?.threadParentChatName ?? ""
    readonly property bool canEditThread: messageModule?.canEditThread ?? false
    readonly property bool threadEditPending: messageModule?.threadEditPending ?? false
    readonly property bool threadMuted: messageModule?.threadMuted ?? false
    readonly property real threadMuteTill: messageModule?.threadMuteTill ?? 0

    // Where the reader was in the chat (thread "") and in its threads, kept by
    // the backend, as {read(threadId), write(threadId, record), takeJump()}
    // over the chat the store shows now; null without a chat. A record is an
    // opaque string, "" for none. takeJump() is a message to jump to that no
    // view took yet.
    function readingPositions() {
        const positions = root.messageModule?.readingPositions ?? null
        if (!positions)
            return null
        return {
            read: threadId => positions.getRecord(threadId),
            write: (threadId, record) => positions.setRecord(threadId, record),
            takeJump: () => positions.takeJump()
        }
    }

    function setThreadMuted(interval) {
        if (messageModule && messageModule.setThreadMuted)
            messageModule.setThreadMuted(interval)
    }

    function setThreadMutedById(threadId, interval) {
        if (root.messageModule?.setThreadMutedById)
            root.messageModule.setThreadMutedById(threadId, interval)
    }

    readonly property bool threadDeletePending: messageModule?.threadDeletePending ?? false
    readonly property bool threadDeleted: messageModule?.threadDeleted ?? false
    readonly property bool threadFollowed: messageModule?.threadFollowed ?? false

    function canManageThreadById(threadId) {
        return !!root.messageModule?.canManageThreadById && root.messageModule.canManageThreadById(threadId)
    }

    function deleteThreadById(threadId) {
        if (root.messageModule?.deleteThreadById)
            root.messageModule.deleteThreadById(threadId)
    }

    function setThreadFollowedById(threadId, followed) {
        if (root.messageModule?.setThreadFollowedById)
            root.messageModule.setThreadFollowedById(threadId, followed)
    }

    function setThreadFollowed(followed) {
        root.setThreadFollowedById(root.threadId, followed)
    }

    function deleteThread() {
        if (root.messageModule?.deleteThread)
            root.messageModule.deleteThread()
    }

    function editThread(name) {
        if (!root.messageModule || !root.messageModule.editThread) {
            console.error("editThread: mock message module is not set")
            return
        }
        root.messageModule.editThread(name)
    }

    onMessageModuleChanged: {
        ++root.inlineLinkRevision
        if (messageModule)
            messagesModel = messageModule.model
    }

    function loadMoreMessages() {
        if (messageModule && messageModule.loadMoreMessages)
            messageModule.loadMoreMessages()
    }
    function setKeepUnread(flag) {}
    function getMessageByIdAsJson(id) { return undefined }
    function getMessageByIndexAsJson(index) { return false }
    function getSectionId() { return "" }
    function getChatId() { return chatId }
    function getNumberOfPinnedMessages() { return 0 }
    function pinMessage(messageId) {}
    function unpinMessage(messageId) {}
    function toggleReaction(messageId, hexcode) {}
    function deleteMessage(messageId) {}
    function markMessageAsUnread(messageId) {}
    function warnAndDeleteMessage(messageId) {}
    function setEditModeOn(messageId) {
        if (messageModule && messageModule.setEditModeOn)
            messageModule.setEditModeOn(messageId)
    }
    function setEditModeOnLastMessage(pubkey) {}
    function setEditModeOff(messageId) {
        if (messageModule && messageModule.setEditModeOff)
            messageModule.setEditModeOff(messageId)
    }
    function editMessage(messageId, updatedMsg) {
        if (messageModule && messageModule.editMessage)
            messageModule.editMessage(messageId, updatedMsg)
    }
    function fillGaps(messageId) {}
    function leaveChat() {}
    function addNewMessagesMarker() {}
    function firstUnseenMentionMessageId() {
        return messageModule?.firstUnseenMentionMessageId?.() ?? ""
    }
    function jumpToMessage(id) {
        if (messageModule && messageModule.jumpToMessage)
            messageModule.jumpToMessage(id)
    }
    function createMessageLink(chatId, messageId) { return "" }

    function createThreadLink(chatId, threadId) {
        if (!chatId || !threadId)
            return ""
        return "https://status.app/g/?a2=" + encodeURIComponent(chatId) + "&thread-id=" + encodeURIComponent(threadId)
    }

    property QtObject profileUrlResolver: null
    function resendMessage(messageId) {}
    function createThread(parentMessageId) {
        if (messageModule && messageModule.createThread)
            messageModule.createThread(parentMessageId)
    }
}
