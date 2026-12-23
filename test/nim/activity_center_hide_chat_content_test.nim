import std/[tables, unittest]

import nimqml

import app/modules/main/activity_center/[item, model, token_data_item]
import app/modules/shared_models/message_model
import app/modules/shared_models/message_item_qobject as msg_qobj
import app_service/common/types
import app_service/service/activity_center/dto/notification
import app_service/service/chat/dto/chat
import app_service/service/contacts/dto/contact_details
import app_service/service/message/dto/message

proc roleForName(m: model.Model, name: string): int =
  for role, roleName in m.roleNames().pairs:
    if roleName == name:
      return role
  return -1

proc dataAt(m: model.Model, row: int, roleName: string): QVariant =
  let idx = m.createIndex(row, 0, nil)
  defer: idx.delete
  return m.data(idx, roleForName(m, roleName))

proc makeNotification(id, chatId: string): item.Item =
  let dto = MessageDto(id: "msg-" & id, chatId: chatId, text: "preview", contentType: ContentType.Message)
  let msg = message_model.createMessageItemFromDtos(
    dto, "community", ContactDetails(), false, clearText = "preview")
  item.initItem(
    id = id,
    chatId = chatId,
    communityId = "community",
    membershipStatus = ActivityCenterMembershipStatus.Idle,
    sectionId = "section",
    name = "Channel",
    newsTitle = "",
    newsDescription = "",
    newsContent = "",
    newsImageUrl = "",
    newsLink = "",
    newsLinkLabel = "",
    author = "",
    notificationType = ActivityCenterNotificationType.Mention,
    timestamp = 1'i64,
    read = false,
    dismissed = false,
    accepted = false,
    messageItem = msg_qobj.newMessageItem(msg),
    repliedMessageItem = nil,
    chatType = ChatType.CommunityChat,
    tokenDataItem = token_data_item.newTokenDataItem(0, "", "", false, "", "", "", "", "", 0),
    installationId = "",
    threadId = "thread-1",
    threadName = "Planning",
  )

suite "activity center hide chat content":
  test "updateChannelReadAccess hides and restores notification previews":
    let acModel = model.newModel()
    defer: acModel.delete()
    let channelChat = "0x02channel"
    acModel.setNewData(@[makeNotification("notif-1", channelChat), makeNotification("notif-2", "other-chat")])

    check dataAt(acModel, 0, "threadId").stringVal == "thread-1"
    check dataAt(acModel, 0, "threadName").stringVal == "Planning"
    check not dataAt(acModel, 0, "message").isNull

    acModel.updateChannelReadAccess(channelChat, canView = false)

    check dataAt(acModel, 0, "threadId").stringVal == ""
    check dataAt(acModel, 0, "threadName").stringVal == ""
    check dataAt(acModel, 0, "message").isNull
    check dataAt(acModel, 1, "threadId").stringVal == "thread-1"

    acModel.updateChannelReadAccess(channelChat, canView = true)

    check dataAt(acModel, 0, "threadId").stringVal == "thread-1"
    check dataAt(acModel, 0, "threadName").stringVal == "Planning"
    check not dataAt(acModel, 0, "message").isNull
