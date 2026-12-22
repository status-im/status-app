import nimqml, uuids

import app_service/service/message/dto/[message, reaction, pinned_message]
import app_service/service/message/dto/thread
import app_service/service/community/dto/community
import app_service/common/types

type
  AccessInterface* {.pure inheritable.} = ref object of RootObj

method getInlineThreadDetails*(self: AccessInterface, chatId, threadId, messageId: string): string {.base.} =
  raise newException(ValueError, "No implementation available")

method inlineLinkDataChanged*(self: AccessInterface, changes: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method delete*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method load*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method isLoaded*(self: AccessInterface): bool {.base.} =
  raise newException(ValueError, "No implementation available")

method getModuleAsVariant*(self: AccessInterface): QVariant {.base.} =
  raise newException(ValueError, "No implementation available")

method updateChatIdentifier*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method updateChatFetchMoreMessages*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method newMessagesLoaded*(self: AccessInterface, messages: seq[MessageDto], reactions: seq[ReactionDto]) {.base.} =
  raise newException(ValueError, "No implementation available")

method reloadMessageHistory*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method onReactionAdded*(self: AccessInterface, messageId: string, emoji: string, reactionId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onReactionRemoved*(self: AccessInterface, messageId: string, emoji: string, reactionId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onReactionActionFailed*(self: AccessInterface, messageId: string, emoji: string, reactionId: string,
  addAction: bool, error: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method toggleReactionFromOthers*(self: AccessInterface, messageId: string, emoji: string, reactionId: string,
  reactionFrom: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onPinMessage*(self: AccessInterface, messageId: string, actionInitiatedBy: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onUnpinMessage*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method markMessageAsUnread*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onMarkMessageAsUnread*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onThreadRootMarkedAsUnread*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method messagesAdded*(self: AccessInterface, messages: seq[MessageDto]) {.base.} =
  raise newException(ValueError, "No implementation available")

method onSendingMessageSuccess*(self: AccessInterface, message: MessageDto) {.base.} =
  raise newException(ValueError, "No implementation available")

method onSendingStarted*(self: AccessInterface, sendToken, text, replyTo: string, contentType: int,
    startNewThread: bool, newThreadName: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onSendingFinished*(self: AccessInterface, sendToken: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onSendingMessageError*(self: AccessInterface, error: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onEnvelopeSent*(self: AccessInterface, messagesIds: seq[string]) {.base.} =
  raise newException(ValueError, "No implementation available")

method onEnvelopeExpired*(self: AccessInterface, messagesIds: seq[string]) {.base.} =
  raise newException(ValueError, "No implementation available")

method onMessageDelivered*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method updateContactDetails*(self: AccessInterface, contactId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onMediaServerStarted*(self: AccessInterface, port: int) {.base.} =
  raise newException(ValueError, "No implementation available")

method onMessageEdited*(self: AccessInterface, message: MessageDto) {.base.} =
  raise newException(ValueError, "No implementation available")

method scrollToMessage*(self: AccessInterface, messageId: string, fromMessageLink = false) {.base.} =
  raise newException(ValueError, "No implementation available")

method onChatMemberUpdated*(self: AccessInterface, id: string, memberRole: MemberRole, joined: bool) {.base.} =
  raise newException(ValueError, "No implementation available")

method viewDidLoad*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method loadMoreMessages*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method toggleReaction*(self: AccessInterface, messageId: string, emoji: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method pinUnpinMessage*(self: AccessInterface, messageId: string, pin: bool) {.base.} =
  raise newException(ValueError, "No implementation available")

method getSectionId*(self: AccessInterface): string {.base.} =
  raise newException(ValueError, "No implementation available")

method getChatId*(self: AccessInterface): string {.base.} =
  raise newException(ValueError, "No implementation available")

method getThreadId*(self: AccessInterface): string {.base.} =
  raise newException(ValueError, "No implementation available")

method updateThreadDetails*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method updateThreadCanView*(self: AccessInterface, canView: bool) {.base.} =
  raise newException(ValueError, "No implementation available")

method setThreadMuted*(self: AccessInterface, interval: int) {.base.} =
  raise newException(ValueError, "No implementation available")

method setThreadMutedById*(self: AccessInterface, threadId: string, interval: int) {.base.} =
  raise newException(ValueError, "No implementation available")

method canManageThreadById*(self: AccessInterface, threadId: string): bool {.base.} =
  raise newException(ValueError, "No implementation available")

method setThreadFollowedById*(self: AccessInterface, threadId: string, followed: bool) {.base.} =
  raise newException(ValueError, "No implementation available")

method deleteThreadById*(self: AccessInterface, threadId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method deleteThread*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method onThreadDeleteFinished*(self: AccessInterface, requestId, error: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method editThread*(self: AccessInterface, name: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onThreadEditFinished*(self: AccessInterface, requestId, error: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method getChatType*(self: AccessInterface): int {.base.} =
  raise newException(ValueError, "No implementation available")

method getChatColor*(self: AccessInterface): string {.base.} =
  raise newException(ValueError, "No implementation available")

method getChatIcon*(self: AccessInterface): string {.base.} =
  raise newException(ValueError, "No implementation available")

method amIChatAdmin*(self: AccessInterface): bool {.base.} =
  raise newException(ValueError, "No implementation available")

method pinMessageAllowedForMembers*(self: AccessInterface): bool {.base.} =
  raise newException(ValueError, "No implementation available")

method getNumberOfPinnedMessages*(self: AccessInterface): int {.base.} =
  raise newException(ValueError, "No implementation available")

method deleteMessage*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onMessageRemoved*(self: AccessInterface, messageId, removedBy: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onMessagesDeleted*(self: AccessInterface, messageIds: seq[string]) {.base.} =
  raise newException(ValueError, "No implementation available")

method editMessage*(self: AccessInterface, messageId: string, updatedMsg: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onHistoryCleared*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method fillGaps*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method leaveChat*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method didIJoinedChat*(self: AccessInterface): bool {.base.} =
  raise newException(ValueError, "No implementation available")

method onMailserverSynced*(self: AccessInterface, syncedFrom: int64) {.base.} =
  raise newException(ValueError, "No implementation available")

method resendChatMessage*(self: AccessInterface, messageId: string): string {.base.} =
  raise newException(ValueError, "No implementation available")

method resetNewMessagesMarker*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method resetKeepUnread*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method removeNewMessagesMarker*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method resetAndScrollToNewMessagesMarker*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method markAllMessagesRead*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method markMessagesAsRead*(self: AccessInterface, messages: seq[string]) {.base.} =
  raise newException(ValueError, "No implementation available")

method updateCommunityDetails*(self: AccessInterface, community: CommunityDto) {.base.} =
  raise newException(ValueError, "No implementation available")

method onFirstUnseenMessageLoaded*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method isFirstUnseenMessageInitialized*(self: AccessInterface): bool {.base.} =
  raise newException(ValueError, "No implementation available")

method reevaluateViewLoadingState*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method onGetMessageById*(self: AccessInterface, requestId: UUID, messageId: string, message: MessageDto, error: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method forceLinkPreviewsLocalData*(self: AccessInterface, messageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method createThread*(self: AccessInterface, parentMessageId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method setThreadId*(self: AccessInterface, threadId: string) {.base.} =
  raise newException(ValueError, "No implementation available")

method onThreadCreated*(self: AccessInterface, parentMessageId: string, threads: seq[ThreadDto]) {.base.} =
  raise newException(ValueError, "No implementation available")

method onChatThreadsLoadingFailed*(self: AccessInterface, summariesRequested: bool = false) {.base.} =
  raise newException(ValueError, "No implementation available")

method onThreadCreationFailed*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")

method onChatThreadsLoaded*(self: AccessInterface, threads: seq[ThreadDto], listLoaded: bool = false) {.base.} =
  raise newException(ValueError, "No implementation available")

method loadChatThreads*(self: AccessInterface) {.base.} =
  raise newException(ValueError, "No implementation available")
