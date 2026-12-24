import json, std/strformat, strutils, tables
import app/global/global_singleton
import ../../../app_service/common/media_server_url
import ../../../app_service/common/types
import ../../../app_service/service/contacts/dto/contact_details
import ../../../app_service/service/message/dto/message
import ../../../app_service/service/message/dto/link_preview
import ../../../app_service/service/message/dto/payment_request
import ./link_preview_model as link_preview_model
import ./payment_request_model as payment_request_model
import ./thread_participant_model as thread_participant_model

export types.ContentType
import message_reaction_model, message_transaction_parameters_item, contacts_utils

type
  ThreadSummary* = object
    deleted*: bool
    followed*: bool
    threadId*: string
    originalMessageId*: string
    title*: string
    messagesCount*: int
    hasUnreadMessages*: bool
    notificationCount*: int
    muted*: bool
    participantsCount*: int
    participants*: seq[thread_participant_model.Participant]
    lastMessageSenderId*: string
    lastMessageSenderName*: string
    lastMessageSenderImage*: string
    lastMessageSenderColorId*: int
    lastMessageText*: string
    lastMessageTimestamp*: int64

  Item* = ref object
    id: string
    albumRootMetadataPending: bool
    communityId: string
    chatId: string
    responseToMessageWithId: string
    senderId: string
    compressedKey: string
    senderDisplayName: string
    senderOptionalName: string
    senderUsesDefaultName: bool
    amISender: bool
    senderIsAdded: bool
    senderIcon: string
    senderColorId: int
    seen: bool
    outgoingStatus: string
    unparsedText: string
    mentionedNames: Table[string, string]
    messageImage: string
    messageImageFormat: string
    sticker: string
    stickerPack: int
    gapFrom: int64
    gapTo: int64
    timestamp: int64
    clock: int64 # lamport timestamp - used for ordering
    contentType: ContentType
    messageType: int
    contactRequestState: int
    reactionsModel: MessageReactionModel
    pinned: bool
    pinnedBy: string
    editMode: bool
    isEdited: bool
    deleted: bool
    deletedBy: string
    deletedByContactDetails: ContactDetails
    deletedByContactColorId: int
    links: seq[string]
    linkPreviewModel: link_preview_model.Model
    transactionParameters: TransactionParametersItem
    senderTrustStatus: TrustStatus
    senderEnsVerified: bool
    messageAttachments: seq[string]
    resendError: string
    resentAt: int64 # ms, 0 if it was not resent
    mentioned: bool
    quotedMessageFrom: string
    quotedMessageText: string
    quotedMessageContentType: ContentType
    quotedMessageDeleted: bool
    quotedMessageAuthorDisplayName: string
    quotedMessageAuthorAvatar: string
    quotedMessageAuthorDetails: ContactDetails
    quotedMessageAuthorColorId: int
    quotedMessageAlbumMessageImages: seq[string]
    quotedMessageAlbumImagesCount: int
    albumId: string
    albumMessageImages: seq[string]
    albumMessageIds: seq[string]
    albumImagesCount: int
    bridgeName: string
    paymentRequestModel: payment_request_model.Model
    hasThread: bool
    startsThread*: bool
    threadSummary: ThreadSummary
    threadParticipantsModel: thread_participant_model.Model

# The colour id of an account's identicon: from its contact details when they
# are the account's, otherwise derived from its key. Ids that are no Status
# keys (a Discord author's) have none.
proc colorIdFor*(publicKey: string, details: ContactDetails): int =
  if publicKey.len == 0:
    return 0
  if details.dto.id == publicKey:
    return details.colorId
  if not singletonInstance.utils.isChatKey(publicKey):
    return 0
  return singletonInstance.utils.getColorId(publicKey)

proc initMessageItem*(
    id,
    communityId,
    chatId,
    responseToMessageWithId,
    senderId,
    senderDisplayName,
    senderOptionalName: string,
    senderUsesDefaultName: bool,
    senderIcon: string,
    amISender: bool,
    senderIsAdded: bool,
    outgoingStatus,
    unparsedText: string,
    image: string,
    seen: bool,
    timestamp: int64,
    clock: int64,
    contentType: ContentType,
    messageType: int,
    contactRequestState: int,
    sticker: string,
    stickerPack: int,
    links: seq[string],
    linkPreviews: seq[LinkPreview],
    transactionParameters: TransactionParametersItem,
    senderTrustStatus: TrustStatus,
    senderEnsVerified: bool,
    discordMessage: DiscordMessage,
    resendError: string,
    deleted: bool,
    deletedBy: string,
    deletedByContactDetails: ContactDetails,
    pinnedBy: string,
    mentioned: bool,
    quotedMessageFrom: string,
    quotedMessageText: string,
    quotedMessageContentType: ContentType,
    quotedMessageDeleted: bool,
    quotedMessageDiscordMessage: DiscordMessage,
    quotedMessageAuthorDetails: ContactDetails,
    quotedMessageAlbumMessageImages: seq[string],
    quotedMessageAlbumImagesCount: int,
    albumId: string,
    albumMessageImages: seq[string],
    albumMessageIds: seq[string],
    albumImagesCount: int,
    bridgeMessage: BridgeMessage,
    quotedBridgeMessage: BridgeMessage,
    paymentRequests: seq[PaymentRequest],
    hasThread: bool = false,
    senderColorId: int = 0,
    ): Item =
  result = Item()
  result.id = id
  result.communityId = communityId
  result.chatId = chatId
  result.responseToMessageWithId = responseToMessageWithId
  result.senderId = senderId
  result.senderDisplayName = senderDisplayName
  result.senderOptionalName = senderOptionalName
  result.senderUsesDefaultName = senderUsesDefaultName
  result.amISender = amISender
  result.senderIsAdded = senderIsAdded
  result.senderIcon = senderIcon
  result.senderColorId = senderColorId
  result.seen = seen
  result.outgoingStatus = outgoingStatus
  result.unparsedText = unparsedText
  result.messageImage = image
  result.timestamp = timestamp
  result.clock = clock
  result.contentType = contentType
  result.messageType = messageType
  result.contactRequestState = contactRequestState
  result.pinned = false
  result.reactionsModel = newMessageReactionModel()
  result.sticker = sticker
  result.stickerPack = stickerPack
  result.editMode = false
  result.isEdited = false
  result.deleted = deleted
  result.deletedBy = deletedBy
  result.deletedByContactDetails = deletedByContactDetails
  result.deletedByContactColorId = colorIdFor(deletedBy, deletedByContactDetails)
  result.pinnedBy = pinnedBy
  if pinnedBy != "":
    result.pinned = true
  result.links = links
  result.linkPreviewModel = newLinkPreviewModel(linkPreviews)
  result.transactionParameters = transactionParameters
  result.gapFrom = 0
  result.gapTo = 0
  result.senderTrustStatus = senderTrustStatus
  result.senderEnsVerified = senderEnsVerified
  result.messageAttachments = @[]
  result.resendError = resendError
  result.mentioned = mentioned
  result.quotedMessageFrom = quotedMessageFrom
  result.quotedMessageText = quotedMessageText
  result.quotedMessageContentType = quotedMessageContentType
  result.quotedMessageDeleted = quotedMessageDeleted
  result.quotedMessageAuthorDetails = quotedMessageAuthorDetails
  result.quotedMessageAuthorColorId = colorIdFor(quotedMessageFrom, quotedMessageAuthorDetails)
  result.quotedMessageAlbumMessageImages = quotedMessageAlbumMessageImages
  result.quotedMessageAlbumImagesCount = quotedMessageAlbumImagesCount
  result.albumId = albumId
  result.albumMessageImages = albumMessageImages
  result.albumMessageIds = albumMessageIds
  result.albumImagesCount = albumImagesCount
  result.paymentRequestModel = newPaymentRequestModel(paymentRequests)
  result.hasThread = hasThread

  if quotedMessageContentType == ContentType.DiscordMessage:
    if result.quotedMessageText == "":
      result.quotedMessageText = quotedMessageDiscordMessage.content
    result.quotedMessageAuthorDisplayName = quotedMessageDiscordMessage.author.name
    result.quotedMessageAuthorAvatar = quotedMessageDiscordMessage.author.localUrl
    if result.quotedMessageAuthorAvatar == "":
      result.quotedMessageAuthorAvatar = quotedMessageDiscordMessage.author.avatarUrl
  else:
    result.quotedMessageAuthorDisplayName = quotedMessageAuthorDetails.dto.userDefaultDisplayName()
    result.quotedMessageAuthorAvatar = quotedMessageAuthorDetails.dto.image.thumbnail

  if quotedMessageContentType == ContentType.BridgeMessage:
    result.quotedMessageAuthorDisplayName = quotedBridgeMessage.userName
    result.quotedMessageAuthorAvatar = quotedBridgeMessage.userAvatar
    result.quotedMessageText = quotedBridgeMessage.content

  if contentType == ContentType.DiscordMessage:

    if result.unparsedText == "":
      result.unparsedText = discordMessage.content
    result.senderId = discordMessage.author.id
    result.senderColorId = 0
    result.senderDisplayName = discordMessage.author.name
    result.senderIcon = discordMessage.author.localUrl
    result.senderOptionalName = ""
    result.senderUsesDefaultName = false
    result.timestamp = parseInt(discordMessage.timestamp)*1000

    if result.senderIcon == "":
      result.senderIcon = discordMessage.author.avatarUrl

    if discordMessage.timestampEdited != "":
      result.timestamp = parseInt(discordMessage.timestampEdited)*1000

    for attachment in discordMessage.attachments:
      if attachment.contentType.contains("image"):
        result.messageAttachments.add(attachment.localUrl)

  if contentType == ContentType.BridgeMessage:
    result.unparsedText = bridgeMessage.content
    result.senderDisplayName = bridgeMessage.userName
    result.senderIcon = bridgeMessage.userAvatar
    result.senderOptionalName = ""
    result.senderUsesDefaultName = false
    result.bridgeName = bridgeMessage.bridgeName

  if senderId == "":
    result.compressedKey = ""
  elif not singletonInstance.utils.isChatKey(senderId):
    result.compressedKey = senderId
  else:
    result.compressedKey = singletonInstance.utils.getCompressedPk(senderId)

proc initNewMessagesMarkerItem*(clock, timestamp: int64): Item =
  return initMessageItem(
    id = "",
    communityId = "",
    chatId = "",
    responseToMessageWithId = "",
    senderId = "",
    senderDisplayName = "",
    senderOptionalName = "",
    senderUsesDefaultName = false,
    senderIcon = "",
    amISender = false,
    senderIsAdded = false,
    outgoingStatus = "",
    unparsedText = "",
    image = "",
    seen = true,
    timestamp = timestamp,
    clock = clock,
    ContentType.NewMessagesMarker,
    messageType = -1,
    contactRequestState = 0,
    sticker = "",
    stickerPack = -1,
    links = @[],
    linkPreviews = @[],
    transactionParameters = newTransactionParametersItem("","","","","","",-1,""),
    senderTrustStatus = TrustStatus.Unknown,
    senderEnsVerified = false,
    discordMessage = DiscordMessage(),
    resendError = "",
    deleted = false,
    deletedBy = "",
    deletedByContactDetails = ContactDetails(),
    pinnedBy = "",
    mentioned = false,
    quotedMessageFrom = "",
    quotedMessageText = "",
    quotedMessageContentType = ContentType.Unknown,
    quotedMessageDeleted = false,
    quotedMessageDiscordMessage = DiscordMessage(),
    quotedMessageAuthorDetails = ContactDetails(),
    quotedMessageAlbumMessageImages = @[],
    quotedMessageAlbumImagesCount = 0,
    albumId = "",
    albumMessageImages = @[],
    albumMessageIds = @[],
    albumImagesCount = 0,
    bridgeMessage = BridgeMessage(),
    quotedBridgeMessage = BridgeMessage(),
    paymentRequests = @[],
  )

proc `$`*(self: Item): string =
  result = fmt"""Item(
    id: {$self.id},
    communityId: {$self.communityId},
    chatId: {$self.chatId},
    responseToMessageWithId: {self.responseToMessageWithId},
    senderId: {self.senderId},
    compressedKey: {self.compressedKey},
    senderDisplayName: {$self.senderDisplayName},
    senderOptionalName: {self.senderOptionalName},
    senderUsesDefaultName: {self.senderUsesDefaultName},
    amISender: {$self.amISender},
    senderIsAdded: {$self.senderIsAdded},
    seen: {$self.seen},
    outgoingStatus:{$self.outgoingStatus},
    resendError:{$self.resendError},
    unparsedText:{self.unparsedText},
    timestamp:{$self.timestamp},
    contentType:{$self.contentType},
    messageType:{$self.messageType},
    contactRequestState:{$self.contactRequestState},
    pinned:{$self.pinned},
    pinnedBy:{$self.pinnedBy},
    messageReactions: [{$self.reactionsModel}],
    editMode:{$self.editMode},
    isEdited:{$self.isEdited},
    deleted:{self.deleted},
    deletedBy:{$self.deletedBy},
    links:{$self.links},
    transactionParameters:{$self.transactionParameters},
    senderTrustStatus:{$self.senderTrustStatus},
    senderEnsVerified: {self.senderEnsVerified},
    )"""

proc id*(self: Item): string {.inline.} =
  self.id

proc setAlbumThreadRoot*(self: Item, rootId: string): bool =
  if self.id == rootId or rootId notin self.albumMessageIds:
    return false
  self.id = rootId
  self.albumRootMetadataPending = true
  self.reactionsModel.clear()
  return true

proc hasMessageMetadata*(self: Item, messageId: string): bool =
  self.id == messageId and not self.albumRootMetadataPending

proc inheritAlbumReactions*(self: Item, previous: Item) =
  # If metadata rekeyed the old row first, it may already have root reactions.
  if self.id == previous.id:
    self.reactionsModel = previous.reactionsModel

proc communityId*(self: Item): string {.inline.} =
  self.communityId

proc chatId*(self: Item): string {.inline.} =
  self.chatId

proc responseToMessageWithId*(self: Item): string {.inline.} =
  self.responseToMessageWithId

proc senderId*(self: Item): string {.inline.} =
  self.senderId

proc compressedKey*(self: Item): string {.inline.} =
  self.compressedKey

proc senderDisplayName*(self: Item): string {.inline.} =
  self.senderDisplayName

proc `senderDisplayName=`*(self: Item, value: string) {.inline.} =
  self.senderDisplayName = value

proc senderOptionalName*(self: Item): string {.inline.} =
  self.senderOptionalName

proc `senderOptionalName=`*(self: Item, value: string) {.inline.} =
  self.senderOptionalName = value

proc senderUsesDefaultName*(self: Item): bool {.inline.} =
  self.senderUsesDefaultName

proc `senderUsesDefaultName=`*(self: Item, value: bool) {.inline.} =
  self.senderUsesDefaultName = value

proc senderIcon*(self: Item): string {.inline.} =
  self.senderIcon

proc senderColorId*(self: Item): int {.inline.} =
  self.senderColorId

proc `senderIcon=`*(self: Item, value: string) {.inline.} =
  self.senderIcon = value

proc amISender*(self: Item): bool {.inline.} =
  self.amISender

proc senderIsAdded*(self: Item): bool {.inline.} =
  self.senderIsAdded

proc `senderIsAdded=`*(self: Item, value: bool) {.inline.} =
  self.senderIsAdded = value

proc senderTrustStatus*(self: Item): TrustStatus {.inline.} =
  self.senderTrustStatus

proc `senderTrustStatus=`*(self: Item, value: TrustStatus) {.inline.} =
  self.senderTrustStatus = value

proc senderEnsVerified*(self: Item): bool {.inline.} =
  self.senderEnsVerified

proc `senderEnsVerified=`*(self: Item, value: bool) {.inline.} =
  self.senderEnsVerified = value

proc isBridged*(self: Item): bool {.inline.} =
  self.contentType == ContentType.BridgeMessage or self.contentType == ContentType.DiscordMessage

proc isQuotedMessageBridged*(self: Item): bool {.inline.} =
  self.quotedMessageContentType == ContentType.BridgeMessage or
    self.quotedMessageContentType == ContentType.DiscordMessage

# Applies a contact update to the message sender. A bridged message was authored
# outside Status, so the identity its header renders -- display name, secondary
# name and avatar -- is the external author's and survives the update. The
# remaining fields describe the Status account that relayed the message and are
# kept in sync.
proc updateSenderDetails*(self: Item, contact: ContactDetails) =
  if not self.isBridged:
    self.senderDisplayName = contact.defaultDisplayName
    self.senderOptionalName = contact.optionalName
    self.senderUsesDefaultName = resolveUsesDefaultName(contact.dto.localNickname, contact.dto.name, contact.dto.displayName)
    self.senderIcon = contact.icon
  self.senderIsAdded = contact.dto.added
  self.senderTrustStatus = contact.dto.trustStatus
  self.senderEnsVerified = contact.dto.ensVerified

# Keeps the external author's name and avatar when the quoted message is bridged.
proc updateQuotedAuthorDetails*(self: Item, contact: ContactDetails) =
  self.quotedMessageAuthorDetails = contact
  if not self.isQuotedMessageBridged:
    self.quotedMessageAuthorDisplayName = contact.defaultDisplayName
    self.quotedMessageAuthorAvatar = contact.icon

proc outgoingStatus*(self: Item): string {.inline.} =
  self.outgoingStatus

proc `outgoingStatus=`*(self: Item, value: string) {.inline.} =
  self.outgoingStatus = value

proc resendError*(self: Item): string {.inline.} =
  self.resendError

proc `resendError=`*(self: Item, value: string) {.inline.} =
  self.resendError = value

proc resentAt*(self: Item): int64 {.inline.} =
  self.resentAt

proc `resentAt=`*(self: Item, value: int64) {.inline.} =
  self.resentAt = value

proc unparsedText*(self: Item): string {.inline.} =
  self.unparsedText

proc `unparsedText=`*(self: Item, value: string) {.inline.} =
  self.unparsedText = value

proc mentionedNames*(self: Item): Table[string, string] {.inline.} =
  self.mentionedNames

proc `mentionedNames=`*(self: Item, value: Table[string, string]) {.inline.} =
  self.mentionedNames = value

proc messageImage*(self: Item): string {.inline.} =
  self.messageImage

proc messageImageFormat*(self: Item): string {.inline.} =
  self.messageImageFormat

proc `messageImageFormat=`*(self: Item, value: string) {.inline.} =
  self.messageImageFormat = value

proc albumId*(self: Item): string {.inline.} =
  self.albumId

proc albumMessageImages*(self: Item): seq[string] {.inline.} =
  self.albumMessageImages

proc `albumMessageImages=`*(self: Item, value: seq[string]) {.inline.} =
  self.albumMessageImages = value

proc albumMessageIds*(self: Item): seq[string] {.inline.} =
  self.albumMessageIds

proc `albumMessageIds=`*(self: Item, value: seq[string]) {.inline.} =
  self.albumMessageIds = value

proc albumImagesCount*(self: Item): int {.inline.} =
  self.albumImagesCount

proc bridgeName*(self: Item): string {.inline.} =
  self.bridgeName

proc stickerPack*(self: Item): int {.inline.} =
  self.stickerPack

proc sticker*(self: Item): string {.inline.} =
  self.sticker

proc seen*(self: Item): bool {.inline.} =
  self.seen

proc `seen=`*(self: Item, value: bool) {.inline.} =
  self.seen = value

proc timestamp*(self: Item): int64 {.inline.} =
  self.timestamp

proc clock*(self: Item): int64 {.inline.} =
  self.clock

proc contentType*(self: Item): ContentType {.inline.} =
  self.contentType

proc messageType*(self: Item): int {.inline.} =
  self.messageType

proc contactRequestState*(self: Item): int {.inline.} =
  self.contactRequestState

proc pinned*(self: Item): bool {.inline.} =
  self.pinned

proc `pinned=`*(self: Item, value: bool) {.inline.} =
  self.pinned = value

proc pinnedBy*(self: Item): string {.inline.} =
  self.pinnedBy

proc `pinnedBy=`*(self: Item, value: string) {.inline.} =
  self.pinnedBy = value

proc reactionsModel*(self: Item): MessageReactionModel {.inline.} =
  self.reactionsModel

proc shouldAddReaction*(self: Item, emoji: string, userPublicKey: string): bool =
  return self.reactionsModel.shouldAddReaction(emoji, userPublicKey)

proc getReactionId*(self: Item, emoji: string, userPublicKey: string): string =
  return self.reactionsModel.getReactionId(emoji, userPublicKey)

proc updateReactionId*(self: Item, emoji: string, userPublicKey: string, reactionId: string): bool =
  return self.reactionsModel.updateReactionId(emoji, userPublicKey, reactionId)

proc addReaction*(self: Item, emoji: string, didIReactWithThisEmoji: bool, userPublicKey: string,
  userDisplayName: string, reactionId: string) =
  self.reactionsModel.addReaction(emoji, didIReactWithThisEmoji, userPublicKey, userDisplayName, reactionId)

proc removeReaction*(self: Item, emoji: string, reactionId: string, didIRemoveThisReaction: bool) =
  self.reactionsModel.removeReaction(emoji, reactionId, didIRemoveThisReaction)

proc messageAttachments*(self: Item): seq[string] {.inline.} =
  self.messageAttachments

proc links*(self: Item): seq[string] {.inline.} =
  self.links

proc `links=`*(self: Item, links: seq[string]) {.inline.} =
  self.links = links

proc linkPreviewModel*(self: Item): link_preview_model.Model {.inline.} =
  return self.linkPreviewModel

proc paymentRequestModel*(self: Item): payment_request_model.Model {.inline.} =
  return self.paymentRequestModel

proc transactionParameters*(self: Item): TransactionParametersItem {.inline.} =
  self.transactionParameters

proc toJsonNode*(self: Item): JsonNode =
  result = %* {
    "id": self.id,
    "communityId": self.communityId,
    "chatId": self.chatId,
    "responseToMessageWithId": self.responseToMessageWithId,
    "senderId": self.senderId,
    "senderDisplayName": self.senderDisplayName,
    "senderOptionalName": self.senderOptionalName,
    "senderUsesDefaultName": self.senderUsesDefaultName,
    "amISender": self.amISender,
    "senderIsAdded": self.senderIsAdded,
    "senderIcon": self.senderIcon,
    "seen": self.seen,
    "outgoingStatus": self.outgoingStatus,
    "unparsedText": self.unparsedText,
    "messageImage": self.messageImage,
    "sticker": self.sticker,
    "stickerPack": self.stickerPack,
    "gapFrom": self.gapFrom,
    "gapTo": self.gapTo,
    "timestamp": self.timestamp,
    "clock": self.clock,
    "contentType": self.contentType.int,
    "messageType": self.messageType,
    "contactRequestState": self.contactRequestState,
    "pinned": self.pinned,
    "pinnedBy": self.pinnedBy,
    "editMode": self.editMode,
    "isEdited": self.isEdited,
    "deleted": self.deleted,
    "deletedBy": self.deletedBy,
    "links": self.links,
    "senderEnsVerified": self.senderEnsVerified,
    "resendError": self.resendError,
    "mentioned": self.mentioned,
    "quotedMessageFrom": self.quotedMessageFrom,
    "quotedMessageText": self.quotedMessageText,
    "quotedMessageContentType": self.quotedMessageContentType.int,
    "quotedMessageDeleted": self.quotedMessageDeleted,
    "quotedMessageAuthorDisplayName": self.quotedMessageAuthorDisplayName,
    "quotedMessageAuthorAvatar": self.quotedMessageAuthorAvatar,
    "quotedMessageAlbumMessageImages": self.quotedMessageAlbumMessageImages,
    "quotedMessageAlbumImagesCount": self.quotedMessageAlbumImagesCount,
    "albumId": self.albumId,
    "albumMessageImages": self.albumMessageImages,
    "albumMessageIds": self.albumMessageIds,
    "albumImagesCount": self.albumImagesCount,
    "bridgeName": self.bridgeName,
    "hasThread": self.hasThread,
    "threadId": self.threadSummary.threadId,
    "threadOriginalMessageId": self.threadSummary.originalMessageId,
    "threadTitle": self.threadSummary.title,
    "threadDeleted": self.threadSummary.deleted,
    "threadFollowed": self.threadSummary.followed,
    "threadMessagesCount": self.threadSummary.messagesCount,
    "threadMuted": self.threadSummary.muted,
    "threadNotificationCount": self.threadSummary.notificationCount,
    "threadParticipantsCount": self.threadSummary.participantsCount,
    "threadLastMessageText": self.threadSummary.lastMessageText,
    "threadLastMessageTimestamp": self.threadSummary.lastMessageTimestamp
  }

proc hasThread*(self: Item): bool {.inline.} =
  self.hasThread

proc `hasThread=`*(self: Item, value: bool) {.inline.} =
  self.hasThread = value

proc threadSummary*(self: Item): ThreadSummary {.inline.} =
  self.threadSummary

proc `threadSummary=`*(self: Item, value: ThreadSummary) =
  self.threadSummary = value
  if self.threadParticipantsModel.isNil:
    self.threadParticipantsModel = thread_participant_model.newModel(value.participants)
  else:
    self.threadParticipantsModel.setParticipants(value.participants)

proc threadParticipantsModel*(self: Item): thread_participant_model.Model {.inline.} =
  self.threadParticipantsModel

proc editMode*(self: Item): bool {.inline.} =
  self.editMode

proc `editMode=`*(self: Item, value: bool) {.inline.} =
  self.editMode = value

proc isEdited*(self: Item): bool {.inline.} =
  self.isEdited

proc `isEdited=`*(self: Item, value: bool) {.inline.} =
  self.isEdited = value

proc deleted*(self: Item): bool {.inline.} =
  self.deleted

proc `deleted=`*(self: Item, value: bool) {.inline.} =
  self.deleted = value

proc deletedBy*(self: Item): string {.inline.} =
  self.deletedBy

proc deletedByContactDetails*(self: Item): ContactDetails {.inline.} =
  self.deletedByContactDetails
proc `deletedByContactDetails=`*(self: Item, value: ContactDetails) {.inline.} =
  self.deletedByContactDetails = value

proc deletedByContactColorId*(self: Item): int {.inline.} =
  self.deletedByContactColorId
proc `deletedByContactColorId=`*(self: Item, value: int) {.inline.} =
  self.deletedByContactColorId = value

proc `deletedBy=`*(self: Item, value: string) {.inline.} =
  self.deletedBy = value

proc gapFrom*(self: Item): int64 {.inline.} =
  self.gapFrom

proc `gapFrom=`*(self: Item, value: int64) {.inline.} =
  self.gapFrom = value

proc gapTo*(self: Item): int64 {.inline.} =
  self.gapTo

proc `gapTo=`*(self: Item, value: int64) {.inline.} =
  self.gapTo = value

proc mentioned*(self: Item): bool {.inline.} =
  self.mentioned

proc `mentioned=`*(self: Item, value: bool) {.inline.} =
  self.mentioned = value

proc quotedMessageFrom*(self: Item): string {.inline.} =
  self.quotedMessageFrom
proc `quotedMessageFrom=`*(self: Item, value: string) {.inline.} =
  self.quotedMessageFrom = value

proc quotedMessageText*(self: Item): string {.inline.} =
  self.quotedMessageText
proc `quotedMessageText=`*(self: Item, value: string) {.inline.} =
  self.quotedMessageText = value

proc quotedMessageContentType*(self: Item): ContentType {.inline.} =
  self.quotedMessageContentType
proc `quotedMessageContentType=`*(self: Item, value: ContentType) {.inline.} =
  self.quotedMessageContentType = value

proc quotedMessageDeleted*(self: Item): bool {.inline.} =
  self.quotedMessageDeleted
proc `quotedMessageDeleted=`*(self: Item, value: bool) {.inline.} =
  self.quotedMessageDeleted = value

proc quotedMessageAuthorDisplayName*(self: Item): string {.inline.} =
  self.quotedMessageAuthorDisplayName

proc `quotedMessageAuthorDisplayName=`*(self: Item, value: string) {.inline.} =
  self.quotedMessageAuthorDisplayName = value

proc quotedMessageAuthorAvatar*(self: Item): string {.inline.} =
  self.quotedMessageAuthorAvatar

proc `quotedMessageAuthorAvatar=`*(self: Item, value: string) {.inline.} =
  self.quotedMessageAuthorAvatar = value

proc quotedMessageAuthorDetails*(self: Item): ContactDetails {.inline.} =
  self.quotedMessageAuthorDetails
proc `quotedMessageAuthorDetails=`*(self: Item, value: ContactDetails) {.inline.} =
  self.quotedMessageAuthorDetails = value

proc quotedMessageAuthorColorId*(self: Item): int {.inline.} =
  self.quotedMessageAuthorColorId
proc `quotedMessageAuthorColorId=`*(self: Item, value: int) {.inline.} =
  self.quotedMessageAuthorColorId = value

proc quotedMessageAlbumMessageImages*(self: Item): seq[string] {.inline.} =
  self.quotedMessageAlbumMessageImages

proc `quotedMessageAlbumMessageImages=`*(self: Item, value: seq[string]) {.inline.} =
  self.quotedMessageAlbumMessageImages = value

proc quotedMessageAlbumImagesCount*(self: Item): int {.inline.} =
  self.quotedMessageAlbumImagesCount

proc `quotedMessageAlbumImagesCount=`*(self: Item, value: int) {.inline.} =
  self.quotedMessageAlbumImagesCount = value

proc updateMediaServerPort*(self: Item, port: int): bool =
  ## Re-points every cached media-server URL of this message at the freshly
  ## bound port (the media server restarts on a new ephemeral port when the
  ## mobile OS suspends and resumes the app). Non-media URLs are untouched.
  ## Returns true when at least one field changed; link-preview thumbnails
  ## notify QML directly and do not affect the return value.
  refreshMediaServerUrl(self.senderIcon, port, result)
  refreshMediaServerUrl(self.messageImage, port, result)
  refreshMediaServerUrl(self.sticker, port, result)
  refreshMediaServerUrl(self.quotedMessageAuthorAvatar, port, result)
  refreshMediaServerUrl(self.quotedMessageAuthorDetails.dto.image.thumbnail, port, result)
  refreshMediaServerUrl(self.quotedMessageAuthorDetails.dto.image.large, port, result)
  refreshMediaServerUrl(self.deletedByContactDetails.dto.image.thumbnail, port, result)
  refreshMediaServerUrl(self.deletedByContactDetails.dto.image.large, port, result)
  for i in 0 ..< self.albumMessageImages.len:
    refreshMediaServerUrl(self.albumMessageImages[i], port, result)
  for i in 0 ..< self.quotedMessageAlbumMessageImages.len:
    refreshMediaServerUrl(self.quotedMessageAlbumMessageImages[i], port, result)
  for i in 0 ..< self.messageAttachments.len:
    refreshMediaServerUrl(self.messageAttachments[i], port, result)
  if self.linkPreviewModel != nil:
    self.linkPreviewModel.updateMediaServerPort(port)
