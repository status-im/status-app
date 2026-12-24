import app/modules/shared_models/model_utils
import nimqml, tables, json, sets, algorithm, sequtils, strutils, times, std/strformat, sugar

import message_item, message_transaction_parameters_item, contacts_utils

import ../../../app_service/service/message/dto/message
import ../../../app_service/service/contacts/dto/contact_details

type
  ModelRole {.pure.} = enum
    Id = UserRole + 1
    PrevMsgTimestamp
    PrevMsgIndex
    PrevMsgSenderId
    PrevMsgContentType
    PrevMsgDeleted
    NextMsgIndex
    NextMsgTimestamp
    CommunityId
    ChatId
    ResponseToMessageWithId
    SenderId
    SenderDisplayName
    UsesDefaultName
    SenderOptionalName
    SenderIcon
    SenderColorId
    AmISender
    SenderIsAdded
    Seen
    OutgoingStatus
    UnparsedText
    MessageImage
    MessageImageFormat
    Timestamp
    ContentType
    MessageType
    Sticker
    StickerPack
    GapFrom
    GapTo
    Pinned
    PinnedBy
    Reactions
    EditMode
    IsEdited
    Deleted
    DeletedBy
    DeletedByContactDisplayName
    DeletedByContactIcon
    DeletedByContactColorId
    Links
    LinkPreviewModel
    TransactionParameters
    MentionedNames
    SenderTrustStatus
    SenderEnsVerified
    MessageAttachments
    ResendError
    ResentAt
    Mentioned
    QuotedMessageFrom
    QuotedMessageText
    QuotedMessageContentType
    QuotedMessageDeleted
    QuotedMessageAuthorName
    QuotedMessageAuthorDisplayName
    QuotedMessageAuthorThumbnailImage
    QuotedMessageAuthorEnsVerified
    QuotedMessageAuthorIsContact
    QuotedMessageAuthorColorId
    QuotedMessageAlbumMessageImages
    QuotedMessageAlbumImagesCount
    QuotedMessageEdited
    QuotedMessageContent
    AlbumMessageImages
    AlbumImagesCount
    BridgeName
    PaymentRequestModel
    CompressedKey
    HasThread
    StartsThread
    ThreadId
    ThreadOriginalMessageId
    ThreadTitle
    ThreadDeleted
    ThreadFollowed
    ThreadMessagesCount
    ThreadNotificationCount
    ThreadMuted
    ThreadParticipantsModel
    ThreadParticipantsCount
    ThreadLastMessageSenderName
    ThreadLastMessageSenderImage
    ThreadLastMessageSenderColorId
    ThreadLastMessageText
    ThreadLastMessageTimestamp
    ThreadLastMessageSenderId
    ThreadHasUnreadMessages

QtObject:
  type
    Model* = ref object of QAbstractListModel
      items*: seq[Item]
      firstUnseenMessageId: string
      pendingOutgoingStatuses: Table[string, string]
      failedAlbumMessages: HashSet[string]

  proc delete(self: Model)
  proc setup(self: Model)

  proc newModel*(): Model =
    new(result, delete)
    result.setup
    result.firstUnseenMessageId = ""
    result.pendingOutgoingStatuses = initTable[string, string]()

  proc delete(self: Model) =
    self.QAbstractListModel.delete

  proc setup(self: Model) =
    self.QAbstractListModel.setup

  proc `$`*(self: Model): string =
    result = "MessageModel:\n"
    for i in 0 ..< self.items.len:
      result &= fmt"""
      [{i}]:({$self.items[i]})
      """

  proc resetNewMessagesMarker*(self: Model)

  proc countChanged(self: Model) {.signal.}
  proc getCount(self: Model): int {.slot.} =
    self.items.len
  QtProperty[int]count:
    read = getCount
    notify = countChanged

  method rowCount*(self: Model, index: QModelIndex = nil): int =
    return self.items.len

  method roleNames(self: Model): Table[int, string] =
    {
      ModelRole.Id.int:"id",
      ModelRole.PrevMsgTimestamp.int: "prevMsgTimestamp",
      ModelRole.PrevMsgIndex.int:"prevMsgIndex",
      ModelRole.PrevMsgSenderId.int:"prevMsgSenderId",
      ModelRole.PrevMsgContentType.int:"prevMsgContentType",
      ModelRole.PrevMsgDeleted.int:"prevMsgDeleted",
      ModelRole.NextMsgIndex.int:"nextMsgIndex",
      ModelRole.NextMsgTimestamp.int:"nextMsgTimestamp",
      ModelRole.CommunityId.int:"communityId",
      ModelRole.ChatId.int:"chatId",
      ModelRole.ResponseToMessageWithId.int:"responseToMessageWithId",
      ModelRole.SenderId.int:"senderId",
      ModelRole.SenderDisplayName.int:"senderDisplayName",
      ModelRole.UsesDefaultName.int:"usesDefaultName",
      ModelRole.SenderOptionalName.int:"senderOptionalName",
      ModelRole.SenderIcon.int:"senderIcon",
      ModelRole.SenderColorId.int: "senderColorId",
      ModelRole.AmISender.int:"amISender",
      ModelRole.SenderIsAdded.int:"senderIsAdded",
      ModelRole.Seen.int:"seen",
      ModelRole.OutgoingStatus.int:"outgoingStatus",
      ModelRole.ResendError.int:"resendError",
      ModelRole.ResentAt.int:"resentAt",
      ModelRole.Mentioned.int:"mentioned",
      ModelRole.UnparsedText.int:"unparsedText",
      ModelRole.MessageImage.int:"messageImage",
      ModelRole.MessageImageFormat.int:"messageImageFormat",
      ModelRole.Timestamp.int:"timestamp",
      ModelRole.ContentType.int:"contentType",
      ModelRole.MessageType.int:"messageType",
      ModelRole.Sticker.int:"sticker",
      ModelRole.StickerPack.int:"stickerPack",
      ModelRole.GapFrom.int:"gapFrom",
      ModelRole.GapTo.int:"gapTo",
      ModelRole.Pinned.int:"pinned",
      ModelRole.PinnedBy.int:"pinnedBy",
      ModelRole.Reactions.int:"reactions",
      ModelRole.EditMode.int: "editMode",
      ModelRole.IsEdited.int: "isEdited",
      ModelRole.Deleted.int: "deleted",
      ModelRole.DeletedBy.int: "deletedBy",
      ModelRole.DeletedByContactDisplayName.int: "deletedByContactDisplayName",
      ModelRole.DeletedByContactIcon.int: "deletedByContactIcon",
      ModelRole.DeletedByContactColorId.int: "deletedByContactColorId",
      ModelRole.Links.int: "links",
      ModelRole.LinkPreviewModel.int: "linkPreviewModel",
      ModelRole.TransactionParameters.int: "transactionParameters",
      ModelRole.MentionedNames.int: "mentionedNames",
      ModelRole.SenderTrustStatus.int: "senderTrustStatus",
      ModelRole.SenderEnsVerified.int: "senderEnsVerified",
      ModelRole.MessageAttachments.int: "messageAttachments",
      ModelRole.QuotedMessageFrom.int: "quotedMessageFrom",
      ModelRole.QuotedMessageText.int: "quotedMessageText",
      ModelRole.QuotedMessageContentType.int: "quotedMessageContentType",
      ModelRole.QuotedMessageDeleted.int: "quotedMessageDeleted",
      ModelRole.QuotedMessageAuthorName.int: "quotedMessageAuthorName",
      ModelRole.QuotedMessageAuthorDisplayName.int: "quotedMessageAuthorDisplayName",
      ModelRole.QuotedMessageAuthorThumbnailImage.int: "quotedMessageAuthorThumbnailImage",
      ModelRole.QuotedMessageAuthorEnsVerified.int: "quotedMessageAuthorEnsVerified",
      ModelRole.QuotedMessageAuthorIsContact.int: "quotedMessageAuthorIsContact",
      ModelRole.QuotedMessageAuthorColorId.int: "quotedMessageAuthorColorId",
      ModelRole.QuotedMessageAlbumMessageImages.int: "quotedMessageAlbumMessageImages",
      ModelRole.QuotedMessageAlbumImagesCount.int: "quotedMessageAlbumImagesCount",
      ModelRole.QuotedMessageEdited.int: "quotedMessageEdited",
      ModelRole.QuotedMessageContent.int: "quotedMessageContent",
      ModelRole.AlbumMessageImages.int: "albumMessageImages",
      ModelRole.AlbumImagesCount.int: "albumImagesCount",
      ModelRole.BridgeName.int: "bridgeName",
      ModelRole.PaymentRequestModel.int: "paymentRequestModel",
      ModelRole.CompressedKey.int: "compressedKey",
      ModelRole.HasThread.int: "hasThread",
      ModelRole.StartsThread.int: "startsThread",
      ModelRole.ThreadId.int: "threadId",
      ModelRole.ThreadOriginalMessageId.int: "threadOriginalMessageId",
      ModelRole.ThreadTitle.int: "threadTitle",
      ModelRole.ThreadDeleted.int: "threadDeleted",
      ModelRole.ThreadFollowed.int: "threadFollowed",
      ModelRole.ThreadMessagesCount.int: "threadMessagesCount",
      ModelRole.ThreadMuted.int: "threadMuted",
      ModelRole.ThreadNotificationCount.int: "threadNotificationCount",
      ModelRole.ThreadHasUnreadMessages.int: "threadHasUnreadMessages",
      ModelRole.ThreadParticipantsModel.int: "threadParticipantsModel",
      ModelRole.ThreadParticipantsCount.int: "threadParticipantsCount",
      ModelRole.ThreadLastMessageSenderName.int: "threadLastMessageSenderName",
      ModelRole.ThreadLastMessageSenderImage.int: "threadLastMessageSenderImage",
      ModelRole.ThreadLastMessageSenderColorId.int: "threadLastMessageSenderColorId",
      ModelRole.ThreadLastMessageText.int: "threadLastMessageText",
      ModelRole.ThreadLastMessageTimestamp.int: "threadLastMessageTimestamp",
      ModelRole.ThreadLastMessageSenderId.int: "threadLastMessageSenderId",
    }.toTable

  # The message a reply responds to, when this model has it loaded: the
  # quotedMessage payload lacks its edited state and its sticker and image
  # content. Nil otherwise.
  proc quotedOriginal(self: Model, item: Item): Item =
    let messageId = item.responseToMessageWithId
    if messageId.len == 0:
      return
    for it in self.items:
      if it.id == messageId:
        return it

  # Its album is taken from the original as well, for an image reply.
  proc quotedImageOriginal(self: Model, item: Item): Item =
    if item.quotedMessageContentType == ContentType.Image:
      result = self.quotedOriginal(item)

  # The roles a reply reads from its original (see quotedOriginal) change
  # whenever the original does - also when it is loaded or removed - while
  # nothing changes in the reply's own item.
  proc notifyRepliesTo(self: Model, messageIds: HashSet[string]) =
    if messageIds.len == 0:
      return
    for i in 0 ..< self.items.len:
      if self.items[i].responseToMessageWithId in messageIds:
        notifyRangeRolesChanged(i, i, @[
          ModelRole.QuotedMessageEdited.int,
          ModelRole.QuotedMessageContent.int,
          ModelRole.QuotedMessageAlbumMessageImages.int,
          ModelRole.QuotedMessageAlbumImagesCount.int,
        ])

  method data(self: Model, index: QModelIndex, role: int): QVariant =
    guardModelData(index, self.items.len, role, ModelRole)

    let item = self.items[index.row]

    let enumRole = role.ModelRole

    case enumRole:
    of ModelRole.Id:
      result = newQVariant(item.id)
    of ModelRole.PrevMsgTimestamp:
      if (index.row + 1 < self.items.len):
        let prevItem = self.items[index.row + 1]
        result = newQVariant(prevItem.timestamp)
      else:
        result = newQVariant(0)
    of ModelRole.PrevMsgSenderId:
      if (index.row + 1 < self.items.len):
        let prevItem = self.items[index.row + 1]
        result = newQVariant(prevItem.senderId)
      else:
        result = newQVariant("")
    of ModelRole.PrevMsgContentType:
      if (index.row + 1 < self.items.len):
        let prevItem = self.items[index.row + 1]
        result = newQVariant(prevItem.contentType.int)
      else:
        result = newQVariant(ContentType.Unknown.int)
    of ModelRole.PrevMsgDeleted:
      if (index.row + 1 < self.items.len):
        let prevItem = self.items[index.row + 1]
        result = newQVariant(prevItem.deleted)
      else:
        result = newQVariant(false)
    of ModelRole.PrevMsgIndex:
      result = newQVariant(index.row + 1)
    of ModelRole.NextMsgIndex:
      result = newQVariant(index.row - 1)
    of ModelRole.NextMsgTimestamp:
      if (index.row - 1 >= 0 and index.row - 1 < self.items.len):
        let nextItem = self.items[index.row - 1]
        result = newQVariant(nextItem.timestamp)
      else:
        result = newQVariant(0)
    of ModelRole.CommunityId:
      result = newQVariant(item.communityId)
    of ModelRole.ChatId:
      result = newQVariant(item.chatId)
    of ModelRole.ResponseToMessageWithId:
      result = newQVariant(item.responseToMessageWithId)
    of ModelRole.SenderId:
      result = newQVariant(item.senderId)
    of ModelRole.SenderDisplayName:
      result = newQVariant(item.senderDisplayName)
    of ModelRole.UsesDefaultName:
      result = newQVariant(item.senderUsesDefaultName)
    of ModelRole.SenderTrustStatus:
      result = newQVariant(item.senderTrustStatus.int)
    of ModelRole.SenderOptionalName:
      result = newQVariant(item.senderOptionalName)
    of ModelRole.SenderIcon:
      result = newQVariant(item.senderIcon)
    of ModelRole.SenderColorId:
      result = newQVariant(item.senderColorId)
    of ModelRole.AmISender:
      result = newQVariant(item.amISender)
    of ModelRole.SenderIsAdded:
      result = newQVariant(item.senderIsAdded)
    of ModelRole.Seen:
      result = newQVariant(item.seen)
    of ModelRole.OutgoingStatus:
      result = newQVariant(item.outgoingStatus)
    of ModelRole.ResendError:
      result = newQVariant(item.resendError)
    of ModelRole.ResentAt:
      result = newQVariant(item.resentAt)
    of ModelRole.Mentioned:
      result = newQVariant(item.mentioned)
    of ModelRole.QuotedMessageFrom:
      result = newQVariant(item.quotedMessageFrom)
    of ModelRole.QuotedMessageText:
      result = newQVariant(item.quotedMessageText)
    of ModelRole.QuotedMessageContentType:
      result = newQVariant(item.quotedMessageContentType.int)
    of ModelRole.QuotedMessageDeleted:
      result = newQVariant(item.quotedMessageDeleted)
    of ModelRole.QuotedMessageAuthorName:
      result = newQVariant(item.quotedMessageAuthorDetails.dto.name)
    of ModelRole.QuotedMessageAuthorDisplayName:
      result = newQVariant(item.quotedMessageAuthorDisplayName)
    of ModelRole.QuotedMessageAuthorThumbnailImage:
      result = newQVariant(item.quotedMessageAuthorAvatar)
    of ModelRole.QuotedMessageAuthorEnsVerified:
      result = newQVariant(item.quotedMessageAuthorDetails.dto.ensVerified)
    of ModelRole.QuotedMessageAuthorIsContact:
      result = newQVariant(item.quotedMessageAuthorDetails.dto.isContact())
    of ModelRole.QuotedMessageAuthorColorId:
      result = newQVariant(item.quotedMessageAuthorColorId)
    of ModelRole.QuotedMessageAlbumMessageImages:
      let original = self.quotedImageOriginal(item)
      if original != nil:
        result = newQVariant(original.albumMessageImages.join(" "))
      else:
        result = newQVariant(item.quotedMessageAlbumMessageImages.join(" "))
    of ModelRole.QuotedMessageAlbumImagesCount:
      let original = self.quotedImageOriginal(item)
      if original != nil:
        result = newQVariant(original.albumImagesCount)
      else:
        result = newQVariant(item.quotedMessageAlbumImagesCount)
    of ModelRole.QuotedMessageEdited:
      let original = self.quotedOriginal(item)
      result = newQVariant(original != nil and original.isEdited)
    of ModelRole.QuotedMessageContent:
      result = newQVariant("")
      case item.quotedMessageContentType:
      of ContentType.Sticker:
        let original = self.quotedOriginal(item)
        if original != nil:
          result = newQVariant(original.sticker)
      of ContentType.Image:
        let original = self.quotedImageOriginal(item)
        if original != nil:
          result = newQVariant(original.messageImage)
      else:
        discard
    of ModelRole.UnparsedText:
      result = newQVariant(item.unparsedText)
    of ModelRole.MessageImage:
      result = newQVariant(item.messageImage)
    of ModelRole.MessageImageFormat:
      result = newQVariant(item.messageImageFormat)
    of ModelRole.Timestamp:
      result = newQVariant(item.timestamp)
    of ModelRole.ContentType:
      result = newQVariant(item.contentType.int)
    of ModelRole.MessageType:
      result = newQVariant(item.messageType)
    of ModelRole.Sticker:
      result = newQVariant(item.sticker)
    of ModelRole.StickerPack:
      result = newQVariant(item.stickerPack)
    of ModelRole.GapFrom:
      result = newQVariant(item.gapFrom)
    of ModelRole.GapTo:
      result = newQVariant(item.gapTo)
    of ModelRole.Pinned:
      result = newQVariant(item.pinned)
    of ModelRole.PinnedBy:
      result = newQVariant(item.pinnedBy)
    of ModelRole.Reactions:
      result = newQVariant(item.reactionsModel)
    of ModelRole.EditMode:
      result = newQVariant(item.editMode)
    of ModelRole.IsEdited:
      result = newQVariant(item.isEdited)
    of ModelRole.Deleted:
      result = newQVariant(item.deleted)
    of ModelRole.DeletedBy:
      result = newQVariant(item.deletedBy)
    of ModelRole.DeletedByContactDisplayName:
      result = newQVariant(item.deletedByContactDetails.dto.userDefaultDisplayName())
    of ModelRole.DeletedByContactIcon:
      result = newQVariant(item.deletedByContactDetails.dto.image.thumbnail)
    of ModelRole.DeletedByContactColorId:
      result = newQVariant(item.deletedByContactColorId)
    of ModelRole.Links:
      result = newQVariant(item.links.join(" "))
    of ModelRole.LinkPreviewModel:
      result = newQVariant(item.linkPreviewModel)
    of ModelRole.TransactionParameters:
      result = newQVariant($(%*{
        "id": item.transactionParameters.id,
        "fromAddress": item.transactionParameters.fromAddress,
        "address": item.transactionParameters.address,
        "contract": item.transactionParameters.contract,
        "value": item.transactionParameters.value,
        "transactionHash": item.transactionParameters.transactionHash,
        "commandState": item.transactionParameters.commandState,
        "signature": item.transactionParameters.signature
      }))
    of ModelRole.MentionedNames:
      # JSON { pubKey: name }; parsed by MentionResolver only for keys it cannot name
      result = newQVariant(if item.mentionedNames.len == 0: "" else: $(%item.mentionedNames))
    of ModelRole.SenderEnsVerified:
      result = newQVariant(item.senderEnsVerified)
    of ModelRole.MessageAttachments:
      result = newQVariant(item.messageAttachments.join(" "))
    of ModelRole.AlbumMessageImages:
      result = newQVariant(item.albumMessageImages.join(" "))
    of ModelRole.AlbumImagesCount:
      result = newQVariant(item.albumImagesCount)
    of ModelRole.BridgeName:
      result = newQVariant(item.bridgeName)
    of ModelRole.PaymentRequestModel:
      result = newQVariant(item.paymentRequestModel)
    of ModelRole.CompressedKey:
      result = newQVariant(item.compressedKey)
    of ModelRole.HasThread:
      result = newQVariant(item.hasThread)
    of ModelRole.StartsThread:
      result = newQVariant(item.startsThread)
    of ModelRole.ThreadId:
      result = newQVariant(item.threadSummary.threadId)
    of ModelRole.ThreadOriginalMessageId:
      result = newQVariant(item.threadSummary.originalMessageId)
    of ModelRole.ThreadDeleted:
      result = newQVariant(item.threadSummary.deleted)
    of ModelRole.ThreadFollowed:
      result = newQVariant(item.threadSummary.followed)
    of ModelRole.ThreadTitle:
      result = newQVariant(item.threadSummary.title)
    of ModelRole.ThreadMessagesCount:
      result = newQVariant(item.threadSummary.messagesCount)
    of ModelRole.ThreadMuted:
      result = newQVariant(item.threadSummary.muted)
    of ModelRole.ThreadNotificationCount:
      result = newQVariant(item.threadSummary.notificationCount)
    of ModelRole.ThreadHasUnreadMessages:
      result = newQVariant(item.threadSummary.hasUnreadMessages)
    of ModelRole.ThreadParticipantsModel:
      if item.threadParticipantsModel.isNil:
        result = newQVariant()
      else:
        result = newQVariant(item.threadParticipantsModel)
    of ModelRole.ThreadParticipantsCount:
      result = newQVariant(item.threadSummary.participantsCount)
    of ModelRole.ThreadLastMessageSenderName:
      result = newQVariant(item.threadSummary.lastMessageSenderName)
    of ModelRole.ThreadLastMessageSenderImage:
      result = newQVariant(item.threadSummary.lastMessageSenderImage)
    of ModelRole.ThreadLastMessageSenderColorId:
      result = newQVariant(item.threadSummary.lastMessageSenderColorId)
    of ModelRole.ThreadLastMessageText:
      result = newQVariant(item.threadSummary.lastMessageText)
    of ModelRole.ThreadLastMessageTimestamp:
      result = newQVariant(item.threadSummary.lastMessageTimestamp)
    of ModelRole.ThreadLastMessageSenderId:
      result = newQVariant(item.threadSummary.lastMessageSenderId)

  proc updateAdjacentMessageRolesAtIndex(self: Model, row: int) =
    if row < 0 or row >= self.items.len:
      return

    notifyRangeRolesChanged(row, row, @[
      ModelRole.PrevMsgTimestamp.int,
      ModelRole.PrevMsgIndex.int,
      ModelRole.PrevMsgSenderId.int,
      ModelRole.PrevMsgContentType.int,
      ModelRole.PrevMsgDeleted.int,
      ModelRole.NextMsgIndex.int,
      ModelRole.NextMsgTimestamp.int,
    ])

  proc findIndexForMessageId*(self: Model, messageId: string): int =
    result = -1
    if messageId.len == 0:
      return
    for i in 0 ..< self.items.len:
      let item = self.items[i]
      if(item.id == messageId):
        result = i
        return
      elif item.albumId != "":
        for j in 0 ..< item.albumMessageIds.len:
          if(item.albumMessageIds[j] == messageId):
            result = i
            return

  proc findIdsOfTheMessagesWhichRespondedToMessageWithId*(self: Model, messageId: string): seq[string] =
    for i in 0 ..< self.items.len:
      if(self.items[i].responseToMessageWithId == messageId):
        result.add(self.items[i].id)

  # sort predicate - most recent clocks first, break ties by message id
  proc isGreaterThan(lhsItem, rhsItem: Item): bool =
    return lhsItem.clock > rhsItem.clock or
           (lhsItem.clock == rhsItem.clock and lhsItem.id > rhsItem.id)

  proc insertItems(self: Model, position: int, items: seq[Item]) =
    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    proc updateQuotedItem(ind: int, targetQuotedMessageFrom, targetQuotedMessageAuthorDisplayName,
        targetQuotedMessageAuthorAvatar, targetQuotedMessageText: string,
        targetQuotedMessageContentType: ContentType, targetQuotedMessageAuthorColorId: int) =
      updateRolesAndNotify:
        updateRoleWithValue(quotedMessageFrom, targetQuotedMessageFrom)
        updateRoleWithValue(quotedMessageAuthorColorId, targetQuotedMessageAuthorColorId)
        updateRoleWithValue(quotedMessageAuthorDisplayName, targetQuotedMessageAuthorDisplayName)
        updateRoleWithValue(quotedMessageAuthorAvatar, targetQuotedMessageAuthorAvatar, QuotedMessageAuthorThumbnailImage)
        updateRoleWithValue(quotedMessageText, targetQuotedMessageText)
        updateRoleWithValue(quotedMessageContentType, targetQuotedMessageContentType)

    # Update replied to messages if there are
    # We update replies before adding, since we do not need to update the new items, they should already be up to date
    for i in 0 ..< self.items.len:
      var oldItem = self.items[i]
      if oldItem.responseToMessageWithId == "" or oldItem.quotedMessageFrom != "":
        continue
      for newItem in items:
        if oldItem.responseToMessageWithId == newItem.id:
          updateQuotedItem(i, newItem.senderId, newItem.senderDisplayName, newItem.senderIcon,
            newItem.unparsedText, newItem.contentType, newItem.senderColorId)


    self.beginInsertRows(parentModelIndex, position, position + items.len - 1)
    self.items.insert(items, position)
    self.endInsertRows()

    self.notifyRepliesTo(items.mapIt(it.id).toHashSet)

    self.updateAdjacentMessageRolesAtIndex(position - 1)
    self.updateAdjacentMessageRolesAtIndex(position + items.len)
    self.countChanged()

  proc filterExistingItems(self: Model, items: seq[Item]): seq[Item] =
    let existingItems = toHashSet(self.items.map(x => x.id))
    return items.filter(item => not existingItems.contains(item.id))

  proc shouldUpdateOutgoingStatus(currentStatus, nextStatus: string): bool =
    # The edit of a delivered message can fail. A failed message is still
    # retried, so it can leave that state in any way.
    if currentStatus == PARSED_TEXT_OUTGOING_STATUS_DELIVERED:
      return nextStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED
    if currentStatus == PARSED_TEXT_OUTGOING_STATUS_SENT:
      return nextStatus == PARSED_TEXT_OUTGOING_STATUS_DELIVERED or
        nextStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED
    return currentStatus != nextStatus

  proc trackAlbumFailure(self: Model, messageId, status: string) =
    if status == PARSED_TEXT_OUTGOING_STATUS_EXPIRED:
      self.failedAlbumMessages.incl(messageId)
    else:
      self.failedAlbumMessages.excl(messageId)

  proc failedInAlbum(self: Model, item: Item): seq[string] =
    item.albumMessageIds.filterIt(it in self.failedAlbumMessages)

  proc messagesToResend*(self: Model, messageId: string): seq[string] =
    ## An album is one row, but only its failed images are sent again.
    let ind = self.findIndexForMessageId(messageId)
    if ind != -1:
      result = self.failedInAlbum(self.items[ind])
    if result.len == 0:
      result = @[messageId]

  proc applyPendingOutgoingStatuses(self: Model, items: var seq[Item]) =
    for item in items.mitems:
      var bestPending = ""
      if item.albumId == "":
        discard self.pendingOutgoingStatuses.pop(item.id, bestPending)
      else:
        for mid in item.albumMessageIds:
          if self.pendingOutgoingStatuses.hasKey(mid):
            let pending = self.pendingOutgoingStatuses[mid]
            self.trackAlbumFailure(mid, pending)
            if shouldUpdateOutgoingStatus(bestPending, pending):
              bestPending = pending
            self.pendingOutgoingStatuses.del(mid)
        if self.failedInAlbum(item).len > 0:
          bestPending = PARSED_TEXT_OUTGOING_STATUS_EXPIRED
      if bestPending.len > 0 and shouldUpdateOutgoingStatus(item.outgoingStatus, bestPending):
        item.outgoingStatus = bestPending

  proc insertItemsBasedOnClock*(self: Model, items: seq[Item]) =
    # remove existing items and sort by most recent
    let sortCmp = proc(lhs, rhs: Item): int =
      return if isGreaterThan(lhs, rhs): -1 else: 1
    var newItems = sorted(self.filterExistingItems(items), sortCmp)
    self.applyPendingOutgoingStatuses(newItems)

    # bulk insert algorithm, "two-pointer" technique
    var currentIdx = 0
    var newIdx = 0
    var numRows = 0

    while currentIdx < self.items.len and newIdx < newItems.len:
      let newItem = newItems[newIdx]
      let currentItem = self.items[currentIdx]
      if isGreaterThan(newItem, currentItem):
        newIdx += 1
        numRows += 1
      else:
        if numRows > 0:
          self.insertItems(currentIdx, newItems[newIdx-numRows..newIdx-1])
          numRows = 0
        currentIdx += 1

    if numRows > 0:
      self.insertItems(currentIdx, newItems[newIdx-numRows..newIdx-1])
    if newIdx < newItems.len:
      self.insertItems(currentIdx, newItems[newIdx..newItems.len-1])

  proc insertItemBasedOnClock*(self: Model, item: Item) =
    self.insertItemsBasedOnClock(@[item])

  # Replied message was deleted
  proc replaceAlbumRepresentative*(self: Model, index: int, item: Item) =
    let oldId = self.items[index].id
    let parent = newQModelIndex()
    defer: parent.delete()
    self.beginRemoveRows(parent, index, index)
    self.items.delete(index)
    self.endRemoveRows()
    self.updateAdjacentMessageRolesAtIndex(index - 1)
    self.updateAdjacentMessageRolesAtIndex(index)
    self.insertItemBasedOnClock(item)
    self.notifyRepliesTo([oldId, item.id].toHashSet)

  proc updateMessagesWhenQuotedMessageDeleted(self: Model, messageId: string) =
    for ind in 0 ..< self.items.len:
      if(self.items[ind].responseToMessageWithId == messageId):
        updateRolesAndNotify:
          updateRoleWithValue(quotedMessageText, "")
          updateRoleWithValue(quotedMessageDeleted, true)

  proc removeItem*(self: Model, messageId: string) =
    let ind = self.findIndexForMessageId(messageId)
    if(ind == -1):
      return

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    self.beginRemoveRows(parentModelIndex, ind, ind)
    self.items.delete(ind)
    self.endRemoveRows()

    self.resetNewMessagesMarker()

    self.updateAdjacentMessageRolesAtIndex(ind - 1)
    self.updateAdjacentMessageRolesAtIndex(ind + 1)

    self.countChanged()
    self.updateMessagesWhenQuotedMessageDeleted(messageId)
    self.notifyRepliesTo([messageId].toHashSet)

  proc messageRemoved*(self: Model, messageId: string, deletedBy: string, deletedByContactDetails: ContactDetails) =
    let ind = self.findIndexForMessageId(messageId)
    if(ind == -1):
      return

    let targetDeletedBy = deletedBy
    let targetDeletedByContactDetails = deletedByContactDetails
    updateRolesAndNotify:
      updateRoleWithValue(unparsedText, "")
      updateRoleWithValue(deleted, true)
      updateRoleWithValue(deletedBy, targetDeletedBy)
      if self.items[ind].deletedByContactDetails != targetDeletedByContactDetails:
        self.items[ind].deletedByContactDetails = targetDeletedByContactDetails
        roles.add(ModelRole.DeletedByContactDisplayName.int)
        roles.add(ModelRole.DeletedByContactIcon.int)
      let targetDeletedByContactColorId = colorIdFor(targetDeletedBy, targetDeletedByContactDetails)
      updateRoleWithValue(deletedByContactColorId, targetDeletedByContactColorId)

    self.updateMessagesWhenQuotedMessageDeleted(messageId)

  proc getLastItemFrom*(self: Model, pubkey: string): Item =
    # last item == first time since we process messages in reverse order
    for i in 0 ..< self.items.len:
      if self.items[i].senderId == pubkey:
        return self.items[i]


  proc getItemWithMessageId*(self: Model, messageId: string): Item =
    let ind = self.findIndexForMessageId(messageId)
    if(ind == -1):
      return

    return self.items[ind]

  proc setOutgoingStatus(self: Model, messageId: string, status: string) =
    let ind = self.findIndexForMessageId(messageId)
    if(ind == -1):
      let pendingStatus = self.pendingOutgoingStatuses.getOrDefault(messageId)
      if shouldUpdateOutgoingStatus(pendingStatus, status):
        self.pendingOutgoingStatuses[messageId] = status
      return
    if self.items[ind].albumId != "":
      self.trackAlbumFailure(messageId, status)
      # The album stays failed until none of its images is.
      if status != PARSED_TEXT_OUTGOING_STATUS_EXPIRED and self.failedInAlbum(self.items[ind]).len > 0:
        return
    if not shouldUpdateOutgoingStatus(self.items[ind].outgoingStatus, status):
      return
    # A failed resend is over once the message gets a new status.
    updateRolesAndNotify:
      updateRoleWithValue(outgoingStatus, status)
      updateRoleWithValue(resendError, "")

  proc itemSending*(self: Model, messageId: string) =
    # Resending restarts the time a message may take to be sent.
    let ind = self.findIndexForMessageId(messageId)
    if ind != -1:
      let now = int64(epochTime() * 1000)
      updateRolesAndNotify:
        updateRoleWithValue(resentAt, now)
    self.setOutgoingStatus(messageId, PARSED_TEXT_OUTGOING_STATUS_SENDING)

  proc itemSent*(self: Model, messageId: string) =
    self.setOutgoingStatus(messageId, PARSED_TEXT_OUTGOING_STATUS_SENT)

  proc itemDelivered*(self: Model, messageId: string) =
    self.setOutgoingStatus(messageId, PARSED_TEXT_OUTGOING_STATUS_DELIVERED)

  proc itemExpired*(self: Model, messageId: string) =
    self.setOutgoingStatus(messageId, PARSED_TEXT_OUTGOING_STATUS_EXPIRED)

  proc itemFailedResending*(self: Model, messageId: string, error: string) =
    updateItemRolesAndNotify self.findIndexForMessageId(messageId):
      updateRoleWithValue(resendError, error)

  proc updateChatIdentifier*(self: Model, item: Item): bool =
    var itemFound = false

    proc updateExistingItem() =
      updateItemRolesAndNotify self.findIndexForMessageId(item.id):
        itemFound = true
        updateRoleWithValue(senderDisplayName, item.senderDisplayName)
        updateRoleWithValue(senderIcon, item.senderIcon)
        updateRoleWithValue(senderIsAdded, item.senderIsAdded)
        updateRoleWithValue(senderUsesDefaultName, item.senderUsesDefaultName, UsesDefaultName)

    updateExistingItem()
    return itemFound

  proc addReaction*(self: Model, messageId: string, emoji: string, didIReactWithThisEmoji: bool,
    userPublicKey: string, userDisplayName: string, reactionId: string) =
    let ind = self.findIndexForMessageId(messageId)
    if(ind == -1):
      return

    self.items[ind].addReaction(emoji, didIReactWithThisEmoji, userPublicKey, userDisplayName, reactionId)

  proc updateReactionId*(self: Model, messageId: string, emoji: string, userPublicKey: string, reactionId: string): bool =
    let ind = self.findIndexForMessageId(messageId)
    if ind == -1:
      return false

    return self.items[ind].updateReactionId(emoji, userPublicKey, reactionId)

  proc removeReaction*(self: Model, messageId: string, emoji: string, reactionId: string, didIRemoveThisReaction: bool) =
    let ind = self.findIndexForMessageId(messageId)
    if(ind == -1):
      return

    self.items[ind].removeReaction(emoji, reactionId, didIRemoveThisReaction)

  proc pinUnpinMessage*(self: Model, messageId: string, pinned: bool, pinnedBy: string) =
    let targetPinnedBy = pinnedBy
    updateItemRolesAndNotify self.findIndexForMessageId(messageId):
      if self.items[ind].pinned == pinned:
        return
      updateRole(pinned)
      updateRoleWithValue(pinnedBy, targetPinnedBy)

  proc setHasThread*(self: Model, ind: int, hasThread: bool) =
    if ind < 0 or ind >= self.items.len:
      return

    if self.items[ind].hasThread == hasThread:
      return

    self.items[ind].hasThread = hasThread

    let index = self.createIndex(ind, 0, nil)
    defer: index.delete
    self.dataChanged(index, index, @[ModelRole.HasThread.int])

  proc setHasThread*(self: Model, messageId: string, hasThread: bool) =
    self.setHasThread(self.findIndexForMessageId(messageId), hasThread)

  proc setThreadSummary*(self: Model, messageIndex: int, summary: ThreadSummary) =
    updateItemRolesAndNotify messageIndex:
      # An album can be assembled before its thread root or metadata arrives.
      # Use the root's ID for lookups and actions on that row.
      if self.items[ind].setAlbumThreadRoot(summary.originalMessageId):
        roles.add(ModelRole.Id.int)
      let previous = self.items[ind].threadSummary
      if previous == summary and roles.len == 0:
        return

      let previousParticipantsModel = self.items[ind].threadParticipantsModel
      self.items[ind].threadSummary = summary

      addChangedRole(roles, previous.threadId, summary.threadId, ModelRole.ThreadId.int):
        discard
      addChangedRole(roles, previous.originalMessageId, summary.originalMessageId,
        ModelRole.ThreadOriginalMessageId.int): discard
      addChangedRole(roles, previous.deleted, summary.deleted, ModelRole.ThreadDeleted.int): discard
      addChangedRole(roles, previous.followed, summary.followed, ModelRole.ThreadFollowed.int): discard
      addChangedRole(roles, previous.title, summary.title, ModelRole.ThreadTitle.int):
        discard
      addChangedRole(roles, previous.messagesCount, summary.messagesCount,
        ModelRole.ThreadMessagesCount.int): discard
      addChangedRole(roles, previous.muted, summary.muted, ModelRole.ThreadMuted.int): discard
      addChangedRole(roles, previous.notificationCount, summary.notificationCount,
        ModelRole.ThreadNotificationCount.int): discard
      addChangedRole(roles, previous.hasUnreadMessages, summary.hasUnreadMessages,
        ModelRole.ThreadHasUnreadMessages.int): discard
      # Existing participant models notify their own row changes.
      addChangedRole(roles, previousParticipantsModel, self.items[ind].threadParticipantsModel,
        ModelRole.ThreadParticipantsModel.int): discard
      addChangedRole(roles, previous.participantsCount, summary.participantsCount,
        ModelRole.ThreadParticipantsCount.int): discard
      addChangedRole(roles, previous.lastMessageSenderName, summary.lastMessageSenderName,
        ModelRole.ThreadLastMessageSenderName.int): discard
      addChangedRole(roles, previous.lastMessageSenderImage, summary.lastMessageSenderImage,
        ModelRole.ThreadLastMessageSenderImage.int): discard
      addChangedRole(roles, previous.lastMessageSenderColorId, summary.lastMessageSenderColorId,
        ModelRole.ThreadLastMessageSenderColorId.int): discard
      addChangedRole(roles, previous.lastMessageText, summary.lastMessageText,
        ModelRole.ThreadLastMessageText.int): discard
      addChangedRole(roles, previous.lastMessageTimestamp, summary.lastMessageTimestamp,
        ModelRole.ThreadLastMessageTimestamp.int): discard
      addChangedRole(roles, previous.lastMessageSenderId, summary.lastMessageSenderId,
        ModelRole.ThreadLastMessageSenderId.int): discard

  proc setThreadSummary*(self: Model, messageId: string, summary: ThreadSummary) =
    self.setThreadSummary(self.findIndexForMessageId(messageId), summary)

  proc getMessageByIdAsJson*(self: Model, messageId: string): JsonNode =
    for it in self.items:
      if(it.id == messageId):
        return it.toJsonNode()

  proc getMessageByIndexAsJson*(self: Model, index: int): JsonNode =
    if(index < 0 or index >= self.items.len):
      return
    self.items[index].toJsonNode()

  iterator items*(self: Model): Item =
    for i in 0 ..< self.items.len:
      yield self.items[i]

  proc updateMediaServerPort*(self: Model, port: int) =
    ## Re-points every cached media-server URL at the freshly bound port
    ## after a media-server restart (mobile suspend/resume). Rows whose
    ## URLs changed re-emit their image-carrying roles so delegates reload.
    var changedIds = initHashSet[string]()
    for i in 0 ..< self.items.len:
      if not self.items[i].updateMediaServerPort(port):
        continue
      changedIds.incl(self.items[i].id)
      let index = self.createIndex(i, 0, nil)
      defer: index.delete
      self.dataChanged(index, index, @[
        ModelRole.SenderIcon.int,
        ModelRole.MessageImage.int,
        ModelRole.Sticker.int,
        ModelRole.DeletedByContactIcon.int,
        ModelRole.QuotedMessageAuthorThumbnailImage.int,
        ModelRole.QuotedMessageAlbumMessageImages.int,
        ModelRole.AlbumMessageImages.int,
        ModelRole.MessageAttachments.int,
      ])
    self.notifyRepliesTo(changedIds)

  iterator modelContactUpdateIterator*(self: Model, contactId: string): Item =
    for i in 0 ..< self.items.len:
      let senderMatches = self.items[i].senderId == contactId
      let oldSenderDisplayName = self.items[i].senderDisplayName
      let oldSenderOptionalName = self.items[i].senderOptionalName
      let oldSenderUsesDefaultName = self.items[i].senderUsesDefaultName
      let oldSenderIcon = self.items[i].senderIcon
      let oldSenderIsAdded = self.items[i].senderIsAdded
      let oldSenderTrustStatus = self.items[i].senderTrustStatus
      let oldSenderEnsVerified = self.items[i].senderEnsVerified

      let pinnedByMatches = self.items[i].pinnedBy == contactId
      let oldPinnedBy = self.items[i].pinnedBy


      let quotedAuthorMatches = self.items[i].quotedMessageAuthorDetails.dto.id == contactId
      let oldQuotedMessageAuthorName = self.items[i].quotedMessageAuthorDetails.dto.name
      let oldQuotedMessageAuthorDisplayName = self.items[i].quotedMessageAuthorDisplayName
      let oldQuotedMessageAuthorAvatar = self.items[i].quotedMessageAuthorAvatar
      let oldQuotedMessageAuthorEnsVerified = self.items[i].quotedMessageAuthorDetails.dto.ensVerified
      let oldQuotedMessageAuthorIsContact = self.items[i].quotedMessageAuthorDetails.dto.isContact()

      yield self.items[i]

      var changedRoles: seq[int] = @[]

      if senderMatches:
        addChangedRole(changedRoles, oldSenderDisplayName, self.items[i].senderDisplayName, ModelRole.SenderDisplayName.int): discard
        addChangedRole(changedRoles, oldSenderOptionalName, self.items[i].senderOptionalName, ModelRole.SenderOptionalName.int): discard
        addChangedRole(changedRoles, oldSenderUsesDefaultName, self.items[i].senderUsesDefaultName, ModelRole.UsesDefaultName.int): discard
        addChangedRole(changedRoles, oldSenderIcon, self.items[i].senderIcon, ModelRole.SenderIcon.int): discard
        addChangedRole(changedRoles, oldSenderIsAdded, self.items[i].senderIsAdded, ModelRole.SenderIsAdded.int): discard
        addChangedRole(changedRoles, oldSenderTrustStatus, self.items[i].senderTrustStatus, ModelRole.SenderTrustStatus.int): discard
        addChangedRole(changedRoles, oldSenderEnsVerified, self.items[i].senderEnsVerified, ModelRole.SenderEnsVerified.int): discard

      if pinnedByMatches:
        addChangedRole(changedRoles, oldPinnedBy, self.items[i].pinnedBy, ModelRole.PinnedBy.int): discard

      if quotedAuthorMatches:
        addChangedRole(changedRoles, oldQuotedMessageAuthorName, self.items[i].quotedMessageAuthorDetails.dto.name, ModelRole.QuotedMessageAuthorName.int): discard
        addChangedRole(changedRoles, oldQuotedMessageAuthorDisplayName, self.items[i].quotedMessageAuthorDisplayName, ModelRole.QuotedMessageAuthorDisplayName.int): discard
        addChangedRole(changedRoles, oldQuotedMessageAuthorAvatar, self.items[i].quotedMessageAuthorAvatar, ModelRole.QuotedMessageAuthorThumbnailImage.int): discard
        addChangedRole(changedRoles, oldQuotedMessageAuthorEnsVerified, self.items[i].quotedMessageAuthorDetails.dto.ensVerified, ModelRole.QuotedMessageAuthorEnsVerified.int): discard
        addChangedRole(changedRoles, oldQuotedMessageAuthorIsContact, self.items[i].quotedMessageAuthorDetails.dto.isContact(), ModelRole.QuotedMessageAuthorIsContact.int): discard

      if(changedRoles.len > 0):
        notifyRangeRolesChanged(i, i, changedRoles)

  proc setEditModeOn*(self: Model, messageId: string)  =
    updateItemRolesAndNotify self.findIndexForMessageId(messageId):
      updateRoleWithValue(editMode, true)

  proc setEditModeOff*(self: Model, messageId: string)  =
    updateItemRolesAndNotify self.findIndexForMessageId(messageId):
      updateRoleWithValue(editMode, false)

  proc updateEditedMsg*(
      self: Model,
      messageId: string,
      updatedRawMsg: string,
      contentType: ContentType,
      mentioned: bool,
      links: seq[string],
      mentionedNames: Table[string, string],
      ) =
    let ind = self.findIndexForMessageId(messageId)
    if ind == -1:
      return

    updateRolesAndNotify:
      updateRoleWithValue(unparsedText, updatedRawMsg)
      updateRoleWithValue(mentioned, mentioned)
      updateRoleWithValue(isEdited, true)
      updateRoleWithValue(links, links)
      updateRoleWithValue(mentionedNames, mentionedNames)

    # Update replied to messages if there are
    let targetQuotedMessageText = updatedRawMsg
    let targetQuotedMessageContentType = contentType
    for ind in 0 ..< self.items.len:
      if self.items[ind].responseToMessageWithId == messageId:
        updateRolesAndNotify:
          updateRoleWithValue(quotedMessageText, targetQuotedMessageText)
          updateRoleWithValue(quotedMessageContentType, targetQuotedMessageContentType)
          roles.add(ModelRole.QuotedMessageEdited.int)

  proc clear*(self: Model) =
    self.beginResetModel()
    self.items = @[]
    self.endResetModel()
    self.countChanged()

  proc setFirstUnseenMessageId*(self: Model, messageId: string) =
    self.firstUnseenMessageId = messageId

  proc getFirstUnseenMessageId*(self: Model): string =
    self.firstUnseenMessageId

  proc newMessagesMarkerIndex*(self: Model): int =
    result = -1
    for i in countdown(self.items.len - 1, 0):
      if self.items[i].contentType == ContentType.NewMessagesMarker:
        return i

  proc removeNewMessagesMarker(self: Model) =
    let index = self.newMessagesMarkerIndex()
    if index == -1:
      return

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    self.beginRemoveRows(parentModelIndex, index, index)
    self.items.delete(index)
    self.endRemoveRows()
    self.countChanged()

  proc resetNewMessagesMarker*(self: Model) =
    self.removeNewMessagesMarker()
    let messageId = self.firstUnseenMessageId
    if messageId == "":
      return

    let index = self.findIndexForMessageId(messageId)
    if index == -1:
      return

    let position = index + 1

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    self.beginInsertRows(parentModelIndex, position, position)
    self.items.insert(initNewMessagesMarkerItem(self.items[index].clock, self.items[index].timestamp), position)
    self.endInsertRows()
    self.countChanged()

  proc getNewMessagesCount*(self: Model): int {.slot.} =
    max(0, self.newMessagesMarkerIndex())
  QtProperty[int]newMessagesCount:
    read = getNewMessagesCount
    notify = countChanged

  proc emitSeenDataChangedRange(self: Model, startIdx, endIdx: int) =
    if startIdx < 0 or endIdx < startIdx:
      return

    notifyRangeRolesChanged(startIdx, endIdx, @[ModelRole.Seen.int])

  proc markAllAsSeen*(self: Model) =
    var rangeStart = -1
    for i in 0 ..< self.items.len:
      if not self.items[i].seen:
        self.items[i].seen = true
        if rangeStart == -1:
          rangeStart = i
      elif rangeStart != -1:
        self.emitSeenDataChangedRange(rangeStart, i - 1)
        rangeStart = -1

    if rangeStart != -1:
      self.emitSeenDataChangedRange(rangeStart, self.items.len - 1)

  proc setMessageMarker*(self: Model, messageId: string) =
    self.firstUnseenMessageId = messageId
    self.resetNewMessagesMarker()

  proc markMessageAsUnseen*(self: Model, messageId: string) =
    for ind in 0 ..< self.items.len:
      let item = self.items[ind]

      if item.id == messageId and item.seen:
        updateRolesAndNotify:
          updateRoleWithValue(seen, false)
        break

  proc markMessageAsUnread*(self: Model, messageId: string) =
    self.setMessageMarker(messageId)
    self.markMessageAsUnseen(messageId)

  proc markAsSeen*(self: Model, messages: seq[string]) =
    if messages.len == 0:
      return

    var messagesSet = toHashSet(messages)
    var rangeStart = -1

    for i in 0 ..< self.items.len:
      let currentItemID = self.items[i].id

      if messagesSet.contains(currentItemID):
        if not self.items[i].seen:
          self.items[i].seen = true
          if rangeStart == -1:
            rangeStart = i
        elif rangeStart != -1:
          self.emitSeenDataChangedRange(rangeStart, i - 1)
          rangeStart = -1
        messagesSet.excl(currentItemID)
      elif rangeStart != -1:
        self.emitSeenDataChangedRange(rangeStart, i - 1)
        rangeStart = -1

      if messagesSet.len == 0:
        if rangeStart != -1:
          self.emitSeenDataChangedRange(rangeStart, i)
        return

    if rangeStart != -1:
      self.emitSeenDataChangedRange(rangeStart, self.items.len - 1)

  proc getFirstUnseenMentionMessageId*(self: Model): string =
    result = ""
    for i in countdown(self.items.len - 1, 0):
      if not self.items[i].seen and self.items[i].mentioned:
        return self.items[i].id

  proc findIndexForAlbumId*(self: Model, albumId: string): int =
    for index, item in self.items:
      if item.albumId == albumId:
        return index
    return -1

  proc updateAlbumIfExists*(self: Model, albumId: string, messageImage: string, messageId: string,
      startsThread = false): bool =
    for ind in 0 ..< self.items.len:
      let item = self.items[ind]
      if item.albumId == albumId:
        let isNewImage = messageId notin item.albumMessageIds
        updateRolesAndNotify:
          if isNewImage:
            updateRoleWithValue(albumMessageImages, item.albumMessageImages & @[messageImage])
            self.items[ind].albumMessageIds = item.albumMessageIds & @[messageId]
          if startsThread:
            updateRoleWithValue(startsThread, true)
            if item.setAlbumThreadRoot(messageId):
              roles.add(ModelRole.Id.int)
        var pending = ""
        if isNewImage and self.pendingOutgoingStatuses.pop(messageId, pending):
          self.setOutgoingStatus(messageId, pending)
        self.notifyRepliesTo([item.id].toHashSet)
        return true
    return false

  proc createMessageItemFromDtos*(
      message: MessageDto,
      communityId: string,
      sender: ContactDetails,
      isCurrentUser: bool,
      clearText: string,
      albumImages: seq[string] = @[],
      albumMessageIds: seq[string] = @[],
      deletedByContactDetails: ContactDetails = ContactDetails(),
      quotedMessageAuthorDetails: ContactDetails = ContactDetails(),
      transactionContract: string = "",
      transactionValue: string = "",
    ): Item =
    var albumImagesFinal = albumImages
    if albumImagesFinal.len == 0:
      albumImagesFinal = if (len(message.albumId) == 0): @[] else: @[message.image]

    var albumMessageIdsFinal = albumMessageIds
    if albumMessageIdsFinal.len == 0:
      albumMessageIdsFinal = if (len(message.albumId) == 0): @[] else: @[message.id]

    result = message_item.initMessageItem(
      message.id,
      communityId,
      message.chatId,
      message.responseTo,
      message.`from`,
      sender.defaultDisplayName,
      sender.optionalName,
      senderUsesDefaultName = resolveUsesDefaultName(sender.dto.localNickname, sender.dto.name, sender.dto.displayName),
      sender.icon,
      (isCurrentUser and message.contentType != ContentType.DiscordMessage),
      sender.dto.added,
      message.outgoingStatus,
      clearText,
      message.image,
      message.seen,
      timestamp = message.timestamp,
      clock = message.clock,
      message.contentType,
      message.messageType,
      message.contactRequestState,
      sticker = message.sticker.url,
      message.sticker.pack,
      message.links,
      message.linkPreviews,
      newTransactionParametersItem(message.transactionParameters.id,
        message.transactionParameters.fromAddress,
        message.transactionParameters.address,
        transactionContract,
        transactionValue,
        message.transactionParameters.transactionHash,
        message.transactionParameters.commandState,
        message.transactionParameters.signature),
      sender.dto.trustStatus,
      sender.dto.ensVerified,
      message.discordMessage,
      resendError = "",
      message.deleted,
      message.deletedBy,
      deletedByContactDetails,
      message.pinnedBy,
      message.mentioned,
      message.quotedMessage.`from`,
      message.quotedMessage.text,
      message.quotedMessage.contentType,
      message.quotedMessage.deleted,
      message.quotedMessage.discordMessage,
      quotedMessageAuthorDetails,
      message.quotedMessage.albumImages,
      message.quotedMessage.albumImagesCount,
      message.albumId,
      albumImagesFinal,
      albumMessageIdsFinal,
      message.albumImagesCount,
      message.bridgeMessage,
      message.quotedMessage.bridgeMessage,
      message.paymentRequests,
      hasThread = false,
      senderColorId = colorIdFor(message.`from`, sender),
    )
    result.mentionedNames = message.mentionedNames
    result.messageImageFormat = message.imageFormat
    result.startsThread = message.startsThread
