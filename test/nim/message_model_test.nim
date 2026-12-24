import std/[unittest, tables, json, times]

import nimqml
from seaqt/QtCore/gen_qabstractitemmodel import nil
from seaqt/QtCore/gen_qabstractitemmodel_types import nil

import app_service/common/types
import app_service/service/contacts/dto/contact_details
import app_service/service/message/dto/message

import app/modules/shared_models/message_model
import app/modules/shared_models/message_item
import app/modules/shared_models/message_transaction_parameters_item
from app/modules/shared_models/thread_participant_model import Participant, count

proc createTestMessageItem(id: string, clock: int64): Item =
  return message_model.createMessageItemFromDtos(
    message = MessageDto(
      id: id,
      clock: clock,
      contentType: ContentType.Unknown,
    ),
    communityId = "",
    sender = ContactDetails(),
    isCurrentUser = false,
    clearText = "",
  )

let message0_chatIdentifier = createTestMessageItem("chat-identifier", -2)
let message0_fetchMoreMessages = createTestMessageItem("fetch-more-messages", -1)
let message1 = createTestMessageItem("0xa", 1)
let message2 = createTestMessageItem("0xb", 2)
let message3 = createTestMessageItem("0xc", 3)
let message4 = createTestMessageItem("0xd", 3)
let message5 = createTestMessageItem("0xe", 4)

template checkOrder(model: message_model.Model) =
  require(model.items.len == 7)
  check(model.items[0].id == message5.id)
  check(model.items[1].id == message4.id)
  check(model.items[2].id == message3.id)
  check(model.items[3].id == message2.id)
  check(model.items[4].id == message1.id)
  check(model.items[5].id == message0_fetchMoreMessages.id)
  check(model.items[6].id == message0_chatIdentifier.id)

suite "empty model":
  let model = newModel()

  test "initial size":
    require(model.rowCount() == 0)

suite "thread root album":
  test "thread metadata identifies the root when a sibling arrived first":
    let model = newModel()
    defer: model.delete()
    let item = message_model.createMessageItemFromDtos(
      message = MessageDto(id: "sibling", albumId: "album", image: "sibling.png",
        contentType: ContentType.Image),
      communityId = "", sender = ContactDetails(), isCurrentUser = false, clearText = "Caption")
    model.insertItemBasedOnClock(item)
    check model.updateAlbumIfExists("album", "root.png", "root", startsThread = true)
    check model.findIndexForMessageId("root") == 0
    check model.items[0].startsThread

    model.setThreadSummary(0, ThreadSummary(threadId: "root", originalMessageId: "root", messagesCount: 1))
    check model.items[0].id == "root"
    check model.findIndexForMessageId("sibling") == 0
    check model.items[0].albumMessageImages == @["sibling.png", "root.png"]

suite "unread marker":
  test "marking the shared root unseen preserves the thread's unread marker":
    let model = newModel()
    defer: model.delete()
    let root = createTestMessageItem("root", 1)
    let reply = createTestMessageItem("reply", 2)
    root.seen = true
    reply.seen = true
    model.insertItemBasedOnClock(root)
    model.insertItemBasedOnClock(reply)
    model.markMessageAsUnread("reply")
    let markerIndex = model.newMessagesMarkerIndex()
    require markerIndex == 1
    check not reply.seen

    model.markMessageAsUnseen("root")
    check not root.seen
    check model.newMessagesMarkerIndex() == markerIndex
    check model.getNewMessagesCount() == 1

suite "thread summary":
  test "notifies only the unread role without replacing the participants model":
    let model = newModel()
    let item = createTestMessageItem("thread-parent", 1)
    var summary = ThreadSummary(
      threadId: "thread-id",
      participants: @[Participant(id: "alice", name: "Alice")],
    )
    item.threadSummary = summary
    model.insertItemBasedOnClock(item)
    let participantsModel = item.threadParticipantsModel
    var participantResets = 0
    let qtParticipantsModel = gen_qabstractitemmodel_types.QAbstractItemModel(
      h: participantsModel.vptr, owned: false)
    gen_qabstractitemmodel.onModelReset(qtParticipantsModel, proc() = inc participantResets)
    var changedRoles: seq[seq[cint]]
    let qtModel = gen_qabstractitemmodel_types.QAbstractItemModel(h: model.vptr, owned: false)
    gen_qabstractitemmodel.onDataChanged(qtModel,
      proc(topLeft, bottomRight: gen_qabstractitemmodel_types.QModelIndex, roles: openArray[cint]) =
        changedRoles.add(@roles))

    summary.notificationCount = 1
    model.setThreadSummary("thread-parent", summary)

    require(changedRoles.len == 1)
    var notificationRole = -1
    for role, name in model.roleNames():
      if name == "threadNotificationCount":
        notificationRole = role
    require(notificationRole != -1)
    check(changedRoles[0] == @[notificationRole.cint])
    check(item.threadParticipantsModel == participantsModel)
    check(participantResets == 0)
    model.setThreadSummary("thread-parent", summary)
    check(changedRoles.len == 1)
    summary.muted = true
    model.setThreadSummary("thread-parent", summary)
    var muteRole, unreadRole = -1
    for role, name in model.roleNames():
      if name == "threadMuted": muteRole = role
      if name == "threadHasUnreadMessages": unreadRole = role
    require(muteRole != -1)
    check(changedRoles[^1] == @[muteRole.cint])
    require(unreadRole != -1)
    summary.hasUnreadMessages = true
    model.setThreadSummary("thread-parent", summary)
    check(changedRoles[^1] == @[unreadRole.cint])
    let index = model.createIndex(0, 0, nil)
    let unread = model.data(index, unreadRole)
    check(unread.boolVal)
    unread.delete()
    let muted = model.data(index, muteRole)
    check(muted.boolVal)
    muted.delete()

    summary.lastMessageSenderId = "alice"
    model.setThreadSummary("thread-parent", summary)
    var senderIdRole = -1
    for role, name in model.roleNames():
      if name == "threadLastMessageSenderId": senderIdRole = role
    require(senderIdRole != -1)
    check(changedRoles[^1] == @[senderIdRole.cint])
    let senderId = model.data(index, senderIdRole)
    check(senderId.stringVal == "alice")
    senderId.delete()
    index.delete()

  test "renames a zero-reply thread card without editing the root message":
    let model = newModel()
    let item = createTestMessageItem("thread-parent", 1)
    let originalText = item.unparsedText
    model.insertItemBasedOnClock(item)
    model.setThreadSummary("thread-parent", ThreadSummary(
      threadId: "thread-id", originalMessageId: "thread-parent", title: "Renamed",
      messagesCount: 0,
    ))
    check item.threadSummary.title == "Renamed"
    check item.threadSummary.messagesCount == 0
    check item.unparsedText == originalText

  test "keeps typed data and updates the participants model":
    let item = createTestMessageItem("thread-parent", 1)
    item.threadSummary = ThreadSummary(
      threadId: "thread-id",
      originalMessageId: "thread-parent",
      title: "Thread title",
      messagesCount: 2,
      notificationCount: 1,
      participantsCount: 8,
      participants: @[
        Participant(id: "alice", name: "Alice", colorId: 1),
        Participant(id: "bob", name: "Bob", colorId: 2),
      ],
      lastMessageSenderName: "Bob",
      lastMessageText: "Latest reply",
      lastMessageTimestamp: 42,
    )

    check(item.threadSummary.threadId == "thread-id")
    check(item.threadSummary.lastMessageText == "Latest reply")
    check(item.threadParticipantsModel.count() == 2)
    check(item.threadSummary.participantsCount == 8)

  test "populates participants after a late summary update":
    let model = newModel()
    let item = createTestMessageItem("thread-parent", 1)
    item.threadSummary = ThreadSummary(
      threadId: "thread-id",
      originalMessageId: "thread-parent",
      messagesCount: 2,
      participantsCount: 2,
    )
    model.insertItemBasedOnClock(item)

    model.setThreadSummary("thread-parent", ThreadSummary(
      threadId: "thread-id",
      originalMessageId: "thread-parent",
      messagesCount: 2,
      participantsCount: 2,
      participants: @[
        Participant(id: "alice", name: "Alice", colorId: 1),
        Participant(id: "bob", name: "Bob", colorId: 2),
      ],
    ))

    check(item.threadParticipantsModel.count() == 2)

suite "outgoing status ordering":
  test "applies an early sent signal when the message is inserted":
    let model = newModel()
    model.itemSent(message1.id)
    model.insertItemBasedOnClock(message1)
    check(model.getItemWithMessageId(message1.id).outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_SENT)

  test "keeps the highest early outgoing status":
    let model = newModel()
    model.itemSent(message1.id)
    model.itemDelivered(message1.id)
    model.insertItemBasedOnClock(message1)
    check(model.getItemWithMessageId(message1.id).outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_DELIVERED)

  test "a failed message recovers when it is resent or a retry goes out":
    let model = newModel()
    model.insertItemBasedOnClock(message1)
    message1.outgoingStatus = PARSED_TEXT_OUTGOING_STATUS_SENDING
    proc status(): string = model.getItemWithMessageId(message1.id).outgoingStatus
    for recover in [
        (proc () = model.itemSending(message1.id)),
        (proc () = model.itemSent(message1.id)),
        (proc () = model.itemDelivered(message1.id))]:
      model.itemExpired(message1.id)
      check(status() == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)
      recover()
      check(status() != PARSED_TEXT_OUTGOING_STATUS_EXPIRED)

  test "an album is failed while one of its images is":
    proc album(): Item =
      message_model.createMessageItemFromDtos(
        message = MessageDto(id: "img1", albumId: "album", contentType: ContentType.Image, outgoingStatus: PARSED_TEXT_OUTGOING_STATUS_SENDING),
        communityId = "",
        sender = ContactDetails(),
        isCurrentUser = true,
        clearText = "",
        albumImages = @["1.png", "2.png", "3.png"],
        albumMessageIds = @["img1", "img2", "img3"],
        deletedByContactDetails = ContactDetails(),
        quotedMessageAuthorDetails = ContactDetails(),
        transactionContract = "",
        transactionValue = "",
      )
    let model = newModel()
    model.insertItemBasedOnClock(album())
    proc status(): string = model.items[0].outgoingStatus
    check(model.messagesToResend("img1") == @["img1"])

    model.itemExpired("img2")
    model.itemExpired("img3")
    model.itemSent("img1")
    check(status() == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)
    check(model.messagesToResend("img1") == @["img2", "img3"])

    model.itemSending("img2")
    check(status() == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)
    model.itemSending("img3")
    check(status() == PARSED_TEXT_OUTGOING_STATUS_SENDING)

    # The statuses are known before the row is built.
    let reopened = newModel()
    reopened.itemExpired("img2")
    reopened.itemSent("img3")
    reopened.insertItemBasedOnClock(album())
    check(reopened.items[0].outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)
    check(reopened.messagesToResend("img1") == @["img2"])

    let firstFailed = newModel()
    firstFailed.itemExpired("img1")
    firstFailed.itemSent("img2")
    firstFailed.insertItemBasedOnClock(album())
    check(firstFailed.items[0].outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)
    check(firstFailed.messagesToResend("img1") == @["img1"])

    # An album can span two history pages.
    let paged = newModel()
    paged.insertItemBasedOnClock(album())
    paged.itemSent("img1")
    paged.itemExpired("img4")
    check(paged.updateAlbumIfExists("album", "4.png", "img4"))
    check(paged.items[0].outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)
    check(paged.messagesToResend("img1") == @["img4"])

  test "a message remembers when it was resent":
    let model = newModel()
    model.insertItemBasedOnClock(message1)
    let before = int64(epochTime() * 1000)
    model.itemSending(message1.id)
    check(message1.resentAt >= before)

  test "a new status clears the error of an earlier resend":
    let model = newModel()
    model.insertItemBasedOnClock(message1)
    message1.outgoingStatus = PARSED_TEXT_OUTGOING_STATUS_EXPIRED
    model.itemFailedResending(message1.id, "failed")
    check(message1.resendError == "failed")
    model.itemSent(message1.id)
    check(message1.resendError == "")

  test "a delivered message only changes when its edit fails":
    let model = newModel()
    model.insertItemBasedOnClock(message1)
    message1.outgoingStatus = PARSED_TEXT_OUTGOING_STATUS_SENDING
    model.itemDelivered(message1.id)
    model.itemSent(message1.id)
    check(model.getItemWithMessageId(message1.id).outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_DELIVERED)
    model.itemExpired(message1.id)
    check(model.getItemWithMessageId(message1.id).outgoingStatus == PARSED_TEXT_OUTGOING_STATUS_EXPIRED)

# newest messages should be first, break ties by message id
suite "inserting new messages":
  setup:
    let model = newModel()
    model.insertItemsBasedOnClock(@[message0_fetchMoreMessages, message0_chatIdentifier])

  test "insert same message twice":
    model.insertItemBasedOnClock(message1)
    check(model.rowCount() == 3)
    model.insertItemBasedOnClock(message1)
    check(model.rowCount() == 3)

  test "insert in order":
    model.insertItemBasedOnClock(message1)
    check(model.rowCount() == 3)
    model.insertItemBasedOnClock(message2)
    check(model.rowCount() == 4)
    model.insertItemBasedOnClock(message3)
    check(model.rowCount() == 5)
    model.insertItemBasedOnClock(message4)
    check(model.rowCount() == 6)
    model.insertItemBasedOnClock(message5)
    check(model.rowCount() == 7)
    checkOrder(model)

  test "insert out of order":
    model.insertItemBasedOnClock(message5)
    check(model.rowCount() == 3)
    model.insertItemBasedOnClock(message4)
    check(model.rowCount() == 4)
    model.insertItemBasedOnClock(message3)
    check(model.rowCount() == 5)
    model.insertItemBasedOnClock(message2)
    check(model.rowCount() == 6)
    model.insertItemBasedOnClock(message1)
    check(model.rowCount() == 7)
    checkOrder(model)

  test "insert out of order (randomly)":
    model.insertItemBasedOnClock(message3)
    check(model.rowCount() == 3)
    model.insertItemBasedOnClock(message1)
    check(model.rowCount() == 4)
    model.insertItemBasedOnClock(message4)
    check(model.rowCount() == 5)
    model.insertItemBasedOnClock(message2)
    check(model.rowCount() == 6)
    model.insertItemBasedOnClock(message5)
    check(model.rowCount() == 7)
    checkOrder(model)

suite "inserting multiple new messages":
  setup:
    let model = newModel()
    model.insertItemsBasedOnClock(@[message0_fetchMoreMessages, message0_chatIdentifier])

  test "insert to empty model":
    model.insertItemsBasedOnClock(@[message5,
                                    message4,
                                    message3,
                                    message2,
                                    message1])
    checkOrder(model)

  test "insert to model with only newer messages":
    model.insertItemBasedOnClock(message5)
    model.insertItemBasedOnClock(message4)
    model.insertItemsBasedOnClock(@[message3,
                                    message2,
                                    message1])
    checkOrder(model)

  test "insert to model with only older messages":
    model.insertItemBasedOnClock(message2)
    model.insertItemBasedOnClock(message1)
    model.insertItemsBasedOnClock(@[message5,
                                    message4,
                                    message3])
    checkOrder(model)

  test "insert to model with newer and older messages":
    model.insertItemBasedOnClock(message5)
    model.insertItemBasedOnClock(message1)
    model.insertItemsBasedOnClock(@[message4,
                                    message3,
                                    message2])
    checkOrder(model)

  test "insert to model with newer and older messages and some in between":
    model.insertItemBasedOnClock(message5)
    model.insertItemBasedOnClock(message1)
    model.insertItemBasedOnClock(message3) # in between
    model.insertItemsBasedOnClock(@[message4,
                                    message2])
    checkOrder(model)

suite "new messages marker":
  setup:
    let model = newModel()
    model.insertItemsBasedOnClock(@[message0_fetchMoreMessages, message0_chatIdentifier])

  test "set new messages marker":
    model.insertItemsBasedOnClock(@[message1,
                                    message2])
    require(model.items.len == 4)

    # add new messages marker
    model.setFirstUnseenMessageId(message2.id)
    model.resetNewMessagesMarker()

    require(model.items.len == 5)
    check(model.items[0].id == message2.id)
    check(model.items[1].contentType == ContentType.NewMessagesMarker)
    check(model.items[2].id == message1.id)
    check(model.items[3].id == message0_fetchMoreMessages.id)
    check(model.items[4].id == message0_chatIdentifier.id)

  test "remove new messages marker":
    model.insertItemsBasedOnClock(@[message1,
                                    message2])
    require(model.items.len == 4)

    # add new messages marker
    model.setFirstUnseenMessageId(message2.id)
    model.resetNewMessagesMarker()
    require(model.items.len == 5)

    # remove new messages marker
    model.setFirstUnseenMessageId("")
    model.resetNewMessagesMarker()
    require(model.items.len == 4)
    check(model.items[0].id == message2.id)
    check(model.items[1].id == message1.id)
    check(model.items[2].id == message0_fetchMoreMessages.id)
    check(model.items[3].id == message0_chatIdentifier.id)

suite "simulations":
  setup:
    let model = newModel()
    model.insertItemsBasedOnClock(@[message0_fetchMoreMessages, message0_chatIdentifier])

  test "simulate messages loading":
    # load first two messages
    var loadedMessages: seq[Item]
    loadedMessages.add(message5)
    loadedMessages.add(message4)
    model.removeItem(message0_fetchMoreMessages.id)
    model.removeItem(message0_chatIdentifier.id)
    loadedMessages.add(message0_fetchMoreMessages)
    loadedMessages.add(message0_chatIdentifier)
    model.insertItemsBasedOnClock(loadedMessages)

    require(model.items.len == 4)
    check(model.items[0].id == message5.id)
    check(model.items[1].id == message4.id)
    check(model.items[2].id == message0_fetchMoreMessages.id)
    check(model.items[3].id == message0_chatIdentifier.id)

    # set new messages marker
    model.setFirstUnseenMessageId(message5.id)
    model.resetNewMessagesMarker()

    require(model.items.len == 5)
    check(model.items[0].id == message5.id)
    check(model.items[1].contentType == ContentType.NewMessagesMarker)
    check(model.items[2].id == message4.id)
    check(model.items[3].id == message0_fetchMoreMessages.id)
    check(model.items[4].id == message0_chatIdentifier.id)

    # load next two messages
    loadedMessages = @[]
    loadedMessages.add(message3)
    loadedMessages.add(message2)
    model.removeItem(message0_fetchMoreMessages.id)
    model.removeItem(message0_chatIdentifier.id)
    loadedMessages.add(message0_fetchMoreMessages)
    loadedMessages.add(message0_chatIdentifier)
    model.insertItemsBasedOnClock(loadedMessages)

    require(model.items.len == 7)
    check(model.items[0].id == message5.id)
    check(model.items[1].contentType == ContentType.NewMessagesMarker)
    check(model.items[2].id == message4.id)
    check(model.items[3].id == message3.id)
    check(model.items[4].id == message2.id)
    check(model.items[5].id == message0_fetchMoreMessages.id)
    check(model.items[6].id == message0_chatIdentifier.id)

    # load last message
    loadedMessages = @[]
    loadedMessages.add(message1)
    model.removeItem(message0_fetchMoreMessages.id)
    model.removeItem(message0_chatIdentifier.id)
    loadedMessages.add(message0_fetchMoreMessages)
    loadedMessages.add(message0_chatIdentifier)
    model.insertItemsBasedOnClock(loadedMessages)

    require(model.items.len == 8)
    check(model.items[0].id == message5.id)
    check(model.items[1].contentType == ContentType.NewMessagesMarker)
    check(model.items[2].id == message4.id)
    check(model.items[3].id == message3.id)
    check(model.items[4].id == message2.id)
    check(model.items[5].id == message1.id)
    check(model.items[6].id == message0_fetchMoreMessages.id)
    check(model.items[7].id == message0_chatIdentifier.id)

  test "simulate chat identifier update":
    model.insertItemsBasedOnClock(@[message5,
                                    message4,
                                    message3,
                                    message2,
                                    message1])
    checkOrder(model)

    # set new messages marker
    model.setFirstUnseenMessageId(message4.id)
    model.resetNewMessagesMarker()

    # update chat identifier
    model.removeItem(message0_chatIdentifier.id)
    model.insertItemBasedOnClock(message0_chatIdentifier)

    require(model.items.len == 8)
    check(model.items[0].id == message5.id)
    check(model.items[1].id == message4.id)
    check(model.items[2].contentType == ContentType.NewMessagesMarker)
    check(model.items[3].id == message3.id)
    check(model.items[4].id == message2.id)
    check(model.items[5].id == message1.id)
    check(model.items[6].id == message0_fetchMoreMessages.id)
    check(model.items[7].id == message0_chatIdentifier.id)


suite "mark as seen":
  setup:
    let model = newModel()

    var msg1 = createTestMessageItem("0xa", 1)
    msg1.seen=false
    let msg2 = createTestMessageItem("0xb", 2)
    msg2.seen=false
    let msg3 = createTestMessageItem("0xc", 3)
    msg3.seen=true

    model.insertItemsBasedOnClock(@[msg1, msg2, msg3])
    require(model.items.len == 3)
    check(model.items[0].seen == true)
    check(model.items[1].seen == false)
    check(model.items[2].seen == false)

  test "mark all as seen":
    model.markAllAsSeen()
    check(model.items[0].seen == true)
    check(model.items[1].seen == true)
    check(model.items[2].seen == true)

  test "mark some as seen":
    model.markAsSeen(@["0xa"])
    check(model.items[0].seen == true)
    check(model.items[1].seen == false)
    check(model.items[2].seen == true)

    model.markAsSeen(@["0xb"])
    check(model.items[0].seen == true)
    check(model.items[1].seen == true)
    check(model.items[2].seen == true)

suite "mark message as unread":
  setup:
    let model = newModel()

    var msg1 = createTestMessageItem("0xa", 1)
    msg1.seen = true
    var msg2 = createTestMessageItem("0xb", 2)
    msg2.seen = true
    var msg3 = createTestMessageItem("0xc", 3)
    msg3.seen = true

    model.insertItemsBasedOnClock(@[msg1, msg2, msg3])
    require(model.items.len == 3)
    check(model.items[0].seen == true)
    check(model.items[1].seen == true)
    check(model.items[2].seen == true)

  test "mark message as unread":
    model.markMessageAsUnread("0xa")
    check(model.items[2].seen == false)

    model.markMessageAsUnread("0xb")
    check(model.items[1].seen == false)

    model.markMessageAsUnread("0xc")
    check(model.items[0].seen == false)

  test "mark an already unread message as unread":
    model.markMessageAsUnread("0xa")
    check(model.items[2].seen == false)
    model.markMessageAsUnread("0xa")
    check(model.items[2].seen == false)

    model.markMessageAsUnread("0xb")
    check(model.items[1].seen == false)
    model.markMessageAsUnread("0xb")
    check(model.items[1].seen == false)

    model.markMessageAsUnread("0xc")
    check(model.items[0].seen == false)
    model.markMessageAsUnread("0xc")
    check(model.items[0].seen == false)

  test "mark all messages as unread":
    require(model.items.len == 3)

    model.markMessageAsUnread("0xa")
    model.markMessageAsUnread("0xc")
    model.markMessageAsUnread("0xb")


    # Because new row is inserted for message marker
    require(model.items.len == 4)

    check(model.items[0].seen == false)
    check(model.items[1].seen == false)

    # message marker is inserted on top of the last inserted element
    # last inserted element is `0xc` which is at position 0
    # and marker is insert last at position : position('0xb') - 1 equals to position 2 here
    check(model.items[2].seen == true)
    check(model.items[3].seen == false)

# The status-go media server restarts on a new ephemeral port when iOS
# suspends/resumes the app; cached absolute media URLs must be re-pointed
# at the new port while every other URL stays untouched (issue #47).
suite "media server port refresh":
  const oldBase = "https://localhost:34567"
  const newBase = "https://localhost:40000"
  const remoteAvatar = "https://cdn.example.com/avatar.png"

  proc createImageMessageItem(id: string, clock: int64): Item =
    return message_model.createMessageItemFromDtos(
      message = MessageDto(
        id: id,
        clock: clock,
        contentType: ContentType.Image,
        image: oldBase & "/messages/images?messageId=" & id,
        albumId: "album-1",
        sticker: Sticker(url: oldBase & "/ipfs?hash=0xdeadbeef"),
      ),
      communityId = "",
      sender = ContactDetails(
        icon: oldBase & "/contactImages?publicKey=0xsender&imageName=thumbnail",
      ),
      isCurrentUser = false,
      clearText = "",
      albumImages = @[oldBase & "/messages/images?messageId=" & id],
      albumMessageIds = @[id],
      quotedMessageAuthorDetails = ContactDetails(
        icon: remoteAvatar,
        dto: ContactsDto(image: Images(thumbnail: remoteAvatar)),
      ),
    )

  test "updateMediaServerPort re-points cached local media URLs":
    let model = newModel()
    model.insertItemsBasedOnClock(@[createImageMessageItem("0x1", 1)])

    model.updateMediaServerPort(40000)

    let item = model.items[0]
    check(item.messageImage == newBase & "/messages/images?messageId=0x1")
    check(item.senderIcon == newBase & "/contactImages?publicKey=0xsender&imageName=thumbnail")
    check(item.albumMessageImages == @[newBase & "/messages/images?messageId=0x1"])
    check(item.sticker == newBase & "/ipfs?hash=0xdeadbeef")

  test "updateMediaServerPort leaves remote URLs untouched":
    let model = newModel()
    model.insertItemsBasedOnClock(@[createImageMessageItem("0x1", 1)])

    model.updateMediaServerPort(40000)

    check(model.items[0].quotedMessageAuthorAvatar == remoteAvatar)

  test "updateMediaServerPort is idempotent":
    let model = newModel()
    model.insertItemsBasedOnClock(@[createImageMessageItem("0x1", 1)])

    model.updateMediaServerPort(40000)
    model.updateMediaServerPort(40000)

    check(model.items[0].messageImage == newBase & "/messages/images?messageId=0x1")

# A bridged message (contentType 18) is authored outside Status: the name and
# the avatar on it belong to the external author, not to the Status account
# that relayed it. A contact update for that account refreshes the account's
# own attributes but must leave the presented identity alone, otherwise every
# bridged message in the chat is renamed to the relaying account (#22355).
suite "contact updates on bridged messages":
  const bridgeAuthorName = "thedatabro"
  const bridgeAuthorAvatar = "https://cdn.example.com/thedatabro.png"

  let relayingAccount = ContactDetails(
    defaultDisplayName: "Sam Hyde",
    optionalName: "samhyde.eth",
    icon: "https://localhost:34567/contactImages?publicKey=0xsender",
    dto: ContactsDto(
      id: "0xsender",
      displayName: "Sam Hyde",
      localNickname: "Sam",
      added: true,
      trustStatus: TrustStatus.Trusted,
      ensVerified: true,
    ),
  )

  proc createItem(contentType: ContentType, sender: ContactDetails): Item =
    return message_model.createMessageItemFromDtos(
      message = MessageDto(
        id: "0x1",
        clock: 1,
        contentType: contentType,
        bridgeMessage: BridgeMessage(
          bridgeName: "discord",
          userName: bridgeAuthorName,
          userAvatar: bridgeAuthorAvatar,
          content: "gm",
        ),
        discordMessage: DiscordMessage(
          timestamp: "1700000000",
          content: "gm",
          author: DiscordMessageAuthor(
            id: "42",
            name: bridgeAuthorName,
            avatarUrl: bridgeAuthorAvatar,
          ),
        ),
      ),
      communityId = "",
      sender = sender,
      isCurrentUser = false,
      clearText = "",
    )

  test "a bridge message keeps the bridge author's name and avatar":
    let item = createItem(ContentType.BridgeMessage, ContactDetails())
    require(item.senderDisplayName == bridgeAuthorName)

    item.updateSenderDetails(relayingAccount)

    check(item.senderDisplayName == bridgeAuthorName)
    check(item.senderIcon == bridgeAuthorAvatar)

  test "a discord message keeps the discord author's name and avatar":
    let item = createItem(ContentType.DiscordMessage, ContactDetails())
    require(item.senderDisplayName == bridgeAuthorName)

    item.updateSenderDetails(relayingAccount)

    check(item.senderDisplayName == bridgeAuthorName)
    check(item.senderIcon == bridgeAuthorAvatar)

  test "a bridge message keeps the bridge author's secondary name":
    # senderOptionalName renders in parentheses right next to the display name,
    # so the relaying account's nickname would read as the bridge author's.
    # usesDefaultName picks the generic contact glyph over initials, and a
    # bridge author always has a real name, so it stays false.
    let item = createItem(ContentType.BridgeMessage, ContactDetails())

    item.updateSenderDetails(relayingAccount)

    check(item.senderOptionalName == "")
    check(item.senderUsesDefaultName == false)

  test "a bridged message is built without the relaying account's secondary name":
    # The relaying account is already known when the item is built, so its
    # nickname has to be kept out at construction too, not only on updates.
    for contentType in [ContentType.BridgeMessage, ContentType.DiscordMessage]:
      let item = createItem(contentType, relayingAccount)

      check(item.senderDisplayName == bridgeAuthorName)
      check(item.senderIcon == bridgeAuthorAvatar)
      check(item.senderOptionalName == "")
      check(item.senderUsesDefaultName == false)

  test "an ordinary message is built with the contact's secondary name":
    let item = createItem(ContentType.Message, relayingAccount)

    check(item.senderOptionalName == relayingAccount.optionalName)

  proc createReplyItem(quotedContentType: ContentType): Item =
    return message_model.createMessageItemFromDtos(
      message = MessageDto(
        id: "0x2",
        clock: 2,
        contentType: ContentType.Message,
        quotedMessage: QuotedMessage(
          `from`: "0xsender",
          contentType: quotedContentType,
          bridgeMessage: BridgeMessage(
            bridgeName: "forum",
            userName: bridgeAuthorName,
            userAvatar: bridgeAuthorAvatar,
            content: "gm",
          ),
          discordMessage: DiscordMessage(
            content: "gm",
            author: DiscordMessageAuthor(
              id: "42",
              name: bridgeAuthorName,
              avatarUrl: bridgeAuthorAvatar,
            ),
          ),
        ),
      ),
      communityId = "",
      sender = ContactDetails(),
      isCurrentUser = false,
      clearText = "",
      quotedMessageAuthorDetails = ContactDetails(),
    )

  test "a reply to a bridged message keeps the quoted author's name and avatar":
    for quotedContentType in [ContentType.BridgeMessage, ContentType.DiscordMessage]:
      let item = createReplyItem(quotedContentType)
      require(item.quotedMessageAuthorDisplayName == bridgeAuthorName)

      item.updateQuotedAuthorDetails(relayingAccount)

      check(item.quotedMessageAuthorDisplayName == bridgeAuthorName)
      check(item.quotedMessageAuthorAvatar == bridgeAuthorAvatar)
      check(item.quotedMessageAuthorDetails.dto.id == relayingAccount.dto.id)

  test "a reply to an ordinary message takes the quoted author's contact details":
    let item = createReplyItem(ContentType.Message)

    item.updateQuotedAuthorDetails(relayingAccount)

    check(item.quotedMessageAuthorDisplayName == relayingAccount.defaultDisplayName)
    check(item.quotedMessageAuthorAvatar == relayingAccount.icon)

  test "a bridge message still tracks the relaying account's attributes":
    let item = createItem(ContentType.BridgeMessage, ContactDetails())

    item.updateSenderDetails(relayingAccount)

    check(item.senderIsAdded)
    check(item.senderTrustStatus == TrustStatus.Trusted)
    check(item.senderEnsVerified)

  test "an ordinary message takes the contact's name and avatar":
    let item = createItem(ContentType.Message, ContactDetails())
    require(item.senderDisplayName == "")

    item.updateSenderDetails(relayingAccount)

    check(item.senderDisplayName == relayingAccount.defaultDisplayName)
    check(item.senderIcon == relayingAccount.icon)
    check(item.senderOptionalName == relayingAccount.optionalName)
    check(item.senderUsesDefaultName == false)
    check(item.senderIsAdded)
    check(item.senderTrustStatus == TrustStatus.Trusted)
    check(item.senderEnsVerified)

proc mentionedNamesOf(model: Model, row: int): JsonNode =
  var role = -1
  for r, name in model.roleNames().pairs:
    if name == "mentionedNames":
      role = r
  require(role >= 0)
  let raw = model.data(model.createIndex(row, 0, nil), role).stringVal
  if raw.len == 0: newJObject() else: parseJson(raw)

suite "mentioned names":
  const alice = "0x04aa"

  test "the role carries the names status-go sent with the message":
    let model = newModel()
    let item = createTestMessageItem("0xf", 5)
    item.mentionedNames = {alice: "alice"}.toTable
    model.insertItemBasedOnClock(item)
    check(model.mentionedNamesOf(0) == %*{alice: "alice"})

  test "a message without mentions has none":
    let model = newModel()
    model.insertItemBasedOnClock(createTestMessageItem("0x10", 6))
    check(model.mentionedNamesOf(0) == newJObject())

  test "an edit replaces them":
    let model = newModel()
    let item = createTestMessageItem("0x11", 7)
    item.mentionedNames = {alice: "alice"}.toTable
    model.insertItemBasedOnClock(item)
    model.updateEditedMsg("0x11", "", ContentType.Unknown, mentioned = false, links = @[],
      mentionedNames = {alice: "alicia"}.toTable)
    check(model.mentionedNamesOf(0) == %*{alice: "alicia"})

suite "message text":
  proc createItem(message: MessageDto): Item =
    return message_model.createMessageItemFromDtos(
      message = message,
      communityId = "",
      sender = ContactDetails(),
      isCurrentUser = false,
      clearText = message.text,
    )

  test "a discord message takes its text from the discord payload":
    let item = createItem(MessageDto(
      id: "0x1",
      clock: 1,
      contentType: ContentType.DiscordMessage,
      discordMessage: DiscordMessage(timestamp: "1700000000", content: "gm from discord"),
    ))

    check(item.unparsedText == "gm from discord")

  test "a reply to a discord message takes the quoted text from the discord payload":
    let item = createItem(MessageDto(
      id: "0x2",
      clock: 2,
      contentType: ContentType.Message,
      text: "reply",
      responseTo: "0x1",
      quotedMessage: QuotedMessage(
        `from`: "0xdiscord",
        contentType: ContentType.DiscordMessage,
        discordMessage: DiscordMessage(content: "gm from discord"),
      ),
    ))

    check(item.quotedMessageText == "gm from discord")

  test "an edit updates the text and the quotes of the replies":
    let model = newModel()
    model.insertItemsBasedOnClock(@[
      createItem(MessageDto(id: "0x1", clock: 1, contentType: ContentType.Message, text: "first")),
      createItem(MessageDto(id: "0x2", clock: 2, contentType: ContentType.Message, text: "reply",
        responseTo: "0x1",
        quotedMessage: QuotedMessage(`from`: "0xsender", contentType: ContentType.Message, text: "first"))),
    ])

    model.updateEditedMsg("0x1", "first, edited", ContentType.Message, mentioned = false, links = @[],
      mentionedNames = initTable[string, string]())

    check(model.getItemWithMessageId("0x1").unparsedText == "first, edited")
    check(model.getItemWithMessageId("0x1").isEdited)
    check(model.getItemWithMessageId("0x2").quotedMessageText == "first, edited")

# A reply's edited state, sticker or image and album come from its original
# while the original is loaded, so the reply's row changes whenever the
# original does, although nothing changes in the reply's own item.
suite "replies to a loaded message":
  const stickerUrl = "https://localhost:34567/ipfs?hash=0xdeadbeef"

  proc createItem(message: MessageDto): Item =
    return message_model.createMessageItemFromDtos(
      message = message,
      communityId = "",
      sender = ContactDetails(),
      isCurrentUser = false,
      clearText = "",
    )

  proc original(): Item =
    createItem(MessageDto(id: "0x1", clock: 1, contentType: ContentType.Sticker,
      sticker: Sticker(url: stickerUrl)))

  proc reply(): Item =
    createItem(MessageDto(id: "0x2", clock: 2, contentType: ContentType.Message, text: "nice",
      responseTo: "0x1",
      quotedMessage: QuotedMessage(`from`: "0xsender", contentType: ContentType.Sticker)))

  proc roleOf(model: Model, name: string): cint =
    for role, roleName in model.roleNames().pairs:
      if roleName == name:
        return role.cint
    return -1

  proc dataOf(model: Model, messageId: string, roleName: string): QVariant =
    let row = model.findIndexForMessageId(messageId)
    require(row != -1)
    model.data(model.createIndex(row, 0, nil), model.roleOf(roleName))

  # All roles notified by dataChanged, from any row
  proc spyChangedRoles(model: Model): ref seq[cint] =
    let changed = new(seq[cint])
    let qtModel = gen_qabstractitemmodel_types.QAbstractItemModel(h: model.vptr, owned: false)
    gen_qabstractitemmodel.onDataChanged(qtModel,
      proc(topLeft, bottomRight: gen_qabstractitemmodel_types.QModelIndex, roles: openArray[cint]) =
        changed[].add(@roles))
    return changed

  test "reads the sticker and the edited state from the original":
    let model = newModel()
    model.insertItemsBasedOnClock(@[original(), reply()])

    check(model.dataOf("0x2", "quotedMessageContent").stringVal == stickerUrl)
    check(not model.dataOf("0x2", "quotedMessageEdited").boolVal)

  test "notifies the reply when its original is loaded later":
    let model = newModel()
    model.insertItemsBasedOnClock(@[reply()])
    check(model.dataOf("0x2", "quotedMessageContent").stringVal == "")
    let changed = model.spyChangedRoles()

    model.insertItemsBasedOnClock(@[original()])

    check(model.roleOf("quotedMessageContent") in changed[])
    check(model.dataOf("0x2", "quotedMessageContent").stringVal == stickerUrl)

  test "notifies the reply when its original is edited":
    let model = newModel()
    model.insertItemsBasedOnClock(@[original(), reply()])
    let changed = model.spyChangedRoles()

    model.updateEditedMsg("0x1", "edited", ContentType.Sticker, mentioned = false, links = @[],
      mentionedNames = initTable[string, string]())

    check(model.roleOf("quotedMessageEdited") in changed[])
    check(model.dataOf("0x2", "quotedMessageEdited").boolVal)

  test "notifies the reply when its original is removed":
    let model = newModel()
    model.insertItemsBasedOnClock(@[original(), reply()])
    let changed = model.spyChangedRoles()

    model.removeItem("0x1")

    check(model.roleOf("quotedMessageContent") in changed[])
    check(model.dataOf("0x2", "quotedMessageContent").stringVal == "")

  test "notifies the reply when its original's media URLs move to a new port":
    let model = newModel()
    model.insertItemsBasedOnClock(@[original(), reply()])
    let changed = model.spyChangedRoles()

    model.updateMediaServerPort(40000)

    check(model.roleOf("quotedMessageContent") in changed[])
    check(model.dataOf("0x2", "quotedMessageContent").stringVal == "https://localhost:40000/ipfs?hash=0xdeadbeef")

# The identicon colours are resolved once, from the contact details the item
# is built from, instead of asking status-go from every binding showing them.
suite "colour ids":
  proc createItem(message: MessageDto, sender = ContactDetails(),
                  quotedMessageAuthorDetails = ContactDetails()): Item =
    return message_model.createMessageItemFromDtos(
      message = message,
      communityId = "",
      sender = sender,
      isCurrentUser = false,
      clearText = "",
      quotedMessageAuthorDetails = quotedMessageAuthorDetails,
    )

  proc contact(id: string, colorId: int): ContactDetails =
    ContactDetails(colorId: colorId, dto: ContactsDto(id: id))

  proc roleOf(model: Model, name: string): cint =
    for role, roleName in model.roleNames().pairs:
      if roleName == name:
        return role.cint
    return -1

  proc intOf(model: Model, messageId: string, roleName: string): int =
    let row = model.findIndexForMessageId(messageId)
    require(row != -1)
    model.data(model.createIndex(row, 0, nil), model.roleOf(roleName)).intVal

  test "takes the sender's and the quoted author's colour from their contact details":
    let model = newModel()
    model.insertItemsBasedOnClock(@[
      createItem(MessageDto(id: "0x2", clock: 2, `from`: "0xalice", responseTo: "0x1",
                            quotedMessage: QuotedMessage(`from`: "0xbob")),
                 sender = contact("0xalice", 3), quotedMessageAuthorDetails = contact("0xbob", 7)),
    ])

    check(model.intOf("0x2", "senderColorId") == 3)
    check(model.intOf("0x2", "quotedMessageAuthorColorId") == 7)

  test "has no colour for a Discord author":
    let model = newModel()
    model.insertItemsBasedOnClock(@[
      createItem(MessageDto(id: "0x1", clock: 1, `from`: "0xalice", contentType: ContentType.DiscordMessage,
                            discordMessage: DiscordMessage(timestamp: "1",
                                                          author: DiscordMessageAuthor(id: "discord-user"))),
                 sender = contact("0xalice", 3)),
    ])

    check(model.intOf("0x1", "senderColorId") == 0)

  test "takes the quoted author's colour from the original when it arrives later":
    let model = newModel()
    model.insertItemsBasedOnClock(@[
      createItem(MessageDto(id: "0x2", clock: 2, `from`: "0xalice", responseTo: "0x1"),
                 sender = contact("0xalice", 3)),
    ])
    check(model.intOf("0x2", "quotedMessageAuthorColorId") == 0)

    model.insertItemsBasedOnClock(@[
      createItem(MessageDto(id: "0x1", clock: 1, `from`: "0xbob", contentType: ContentType.Message),
                 sender = contact("0xbob", 7)),
    ])

    check(model.intOf("0x2", "quotedMessageAuthorColorId") == 7)

  test "takes the colour of who deleted a message":
    let model = newModel()
    model.insertItemsBasedOnClock(@[
      createItem(MessageDto(id: "0x1", clock: 1, `from`: "0xalice"), sender = contact("0xalice", 3)),
    ])

    model.messageRemoved("0x1", "0xcarol", contact("0xcarol", 9))

    check(model.intOf("0x1", "deletedByContactColorId") == 9)
