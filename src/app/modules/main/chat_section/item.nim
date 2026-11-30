import std/strformat, json

import ../../../../app_service/common/types
import ../../../../app_service/service/contacts/dto/contacts

const CATEGORY_TYPE* = -1

type
  ChatItem* = ref object
    id: string
    name: string
    usesDefaultName: bool
    `type`: int
    memberRole: MemberRole
    icon: string
    color: string
    colorId: int # only for oneToOne sections
    emoji: string
    description: string
    lastMessageTimestamp: int
    sortTimestamp: int
    hasUnreadMessages: bool
    lastMessageUnparsedText: string
    notificationsCount: int
    muted: bool
    blocked: bool
    active: bool
    position: int
    categoryId: string
    categoryPosition: int
    categoryOpened: bool
    highlight: bool
    trustStatus: TrustStatus
    onlineStatus: OnlineStatus
    locked: bool
    requiresPermissions: bool
    canPostReactions: bool
    canPost: bool
    canView: bool
    viewersCanPostReactions: bool
    hideIfPermissionsNotMet: bool
    missingEncryptionKey: bool
    permissionsCheckOngoing: bool
    hidden: bool # cached category visibility (see recomputeHidden)
    hiddenByCollapsedThreads: bool
    isThread: bool
    parentChatId: string
    archived: bool
    followed: bool
    hasFollowedThreads: bool
    threadsCollapsed: bool

# Cached on every dependent-field write; data() must never compute.
proc recomputeHidden(self: ChatItem) =
  let canHide = not self.active and self.notificationsCount == 0 and
    (self.muted or not self.hasUnreadMessages)
  self.hidden = self.`type` != CATEGORY_TYPE and not self.categoryOpened and canHide
  self.hiddenByCollapsedThreads = self.isThread and self.followed and self.threadsCollapsed and canHide

proc initChatItem*(
    id,
    name: string,
    usesDefaultName: bool,
    icon,
    color,
    emoji,
    description: string,
    `type`: int,
    memberRole: MemberRole,
    lastMessageTimestamp: int,
    lastMessageUnparsedText: string,
    hasUnreadMessages: bool,
    notificationsCount: int,
    muted,
    blocked,
    active: bool,
    position: int,
    categoryId: string = "",
    categoryPosition: int = -1,
    colorId: int = 0,
    highlight: bool = false,
    categoryOpened: bool = true,
    trustStatus: TrustStatus = TrustStatus.Unknown,
    onlineStatus = OnlineStatus.Inactive,
    locked = false,
    requiresPermissions = false,
    canPost = true,
    canView = true,
    canPostReactions = true,
    viewersCanPostReactions = true,
    hideIfPermissionsNotMet: bool = false,
    missingEncryptionKey: bool = false,
    permissionsCheckOngoing: bool = false,
    isThread: bool = false,
    parentChatId: string = "",
    sortTimestamp: int = -1,
    archived: bool = false,
    followed: bool = false,
    ): ChatItem =
  result = ChatItem()
  result.id = id
  result.name = name
  result.usesDefaultName = usesDefaultName
  result.memberRole = memberRole
  result.icon = icon
  result.color = color
  result.colorId = colorId
  result.emoji = emoji
  result.description = description
  result.`type` = `type`
  result.lastMessageTimestamp = lastMessageTimestamp
  result.sortTimestamp = if sortTimestamp == -1: lastMessageTimestamp else: sortTimestamp
  result.lastMessageUnparsedText = lastMessageUnparsedText
  result.hasUnreadMessages = hasUnreadMessages
  result.notificationsCount = notificationsCount
  result.muted = muted
  result.blocked = blocked
  result.active = active
  result.position = position
  result.categoryId = categoryId
  result.categoryPosition = categoryPosition
  result.highlight = highlight
  result.categoryOpened = categoryOpened
  result.trustStatus = trustStatus
  result.onlineStatus = onlineStatus
  result.locked = locked
  result.requiresPermissions = requiresPermissions
  result.canPost = canPost
  result.canView = canView
  result.canPostReactions = canPostReactions
  result.viewersCanPostReactions = viewersCanPostReactions
  result.hideIfPermissionsNotMet = hideIfPermissionsNotMet
  result.missingEncryptionKey = missingEncryptionKey
  result.permissionsCheckOngoing = permissionsCheckOngoing
  result.isThread = isThread
  result.parentChatId = parentChatId
  result.archived = archived
  result.followed = followed
  result.recomputeHidden()

proc `$`*(self: ChatItem): string =
  result = fmt"""chat_section/ChatItem(
    id: {self.id},
    name: {$self.name},
    usesDefaultName: {$self.usesDefaultName},
    memberRole: {$self.memberRole},
    icon: {$self.icon},
    color: {$self.color},
    colorId: {$self.colorId},
    emoji: {$self.emoji},
    description: {$self.description},
    type: {$self.`type`},
    lastMessageTimestamp: {$self.lastMessageTimestamp},
    lastMessageUnparsedText: {$self.lastMessageUnparsedText},
    hasUnreadMessages: {$self.hasUnreadMessages},
    notificationsCount: {$self.notificationsCount},
    muted: {$self.muted},
    blocked: {$self.blocked},
    active: {$self.active},
    position: {$self.position},
    categoryId: {$self.categoryId},
    categoryPosition: {$self.categoryPosition},
    highlight: {$self.highlight},
    categoryOpened: {$self.categoryOpened},
    trustStatus: {$self.trustStatus},
    onlineStatus: {$self.onlineStatus},
    locked: {$self.locked},
    requiresPermissions: {$self.requiresPermissions},
    canPost: {$self.canPost},
    canView: {$self.canView},
    canPostReactions: {$self.canPostReactions},
    viewersCanPostReactions: {$self.viewersCanPostReactions},
    hideIfPermissionsNotMet: {$self.hideIfPermissionsNotMet},
    permissionsCheckOngoing: {$self.permissionsCheckOngoing},
    ]"""

proc toJsonNode*(self: ChatItem): JsonNode =
  result = %* {
    "itemId": self.id,
    "name": self.name,
    "usesDefaultName": self.usesDefaultName,
    "memberRole": self.memberRole,
    "icon": self.icon,
    "color": self.color,
    "colorId": self.colorId,
    "emoji": self.emoji,
    "description": self.description,
    "type": self.`type`,
    "lastMessageTimestamp": self.lastMessageTimestamp,
    "hasUnreadMessages": self.hasUnreadMessages,
    "notificationsCount": self.notificationsCount,
    "muted": self.muted,
    "blocked": self.blocked,
    "active": self.active,
    "position": self.position,
    "categoryId": self.categoryId,
    "categoryPosition": self.categoryPosition,
    "highlight": self.highlight,
    "categoryOpened": self.categoryOpened,
    "trustStatus": self.trustStatus,
    "onlineStatus": self.onlineStatus,
    "locked": self.locked,
    "requiresPermissions": self.requiresPermissions,
    "canPost": self.canPost,
    "canView": self.canView,
    "canPostReactions": self.canPostReactions,
    "viewersCanPostReactions": self.viewersCanPostReactions,
    "hideIfPermissionsNotMet": self.hideIfPermissionsNotMet,
    "permissionsCheckOngoing": self.permissionsCheckOngoing,
    "isThread": self.isThread,
    "parentChatId": self.parentChatId,
    "archived": self.archived,
    "followed": self.followed,
  }

proc delete*(self: ChatItem) =
  discard

proc id*(self: ChatItem): string =
  self.id

proc archived*(self: ChatItem): bool =
  self.archived

proc `archived=`*(self: var ChatItem, value: bool) =
  self.archived = value

proc followed*(self: ChatItem): bool =
  self.followed

proc `followed=`*(self: var ChatItem, value: bool) =
  self.followed = value
  self.recomputeHidden()

proc name*(self: ChatItem): string =
  self.name

proc `name=`*(self: var ChatItem, value: string) =
  self.name = value

proc usesDefaultName*(self: ChatItem): bool =
  self.usesDefaultName

proc `usesDefaultName=`*(self: var ChatItem, value: bool) =
  self.usesDefaultName = value

proc memberRole*(self: ChatItem): MemberRole =
  self.memberRole

proc icon*(self: ChatItem): string =
  self.icon

proc `icon=`*(self: var ChatItem, value: string) =
  self.icon = value

proc color*(self: ChatItem): string =
  self.color

proc `color=`*(self: var ChatItem, value: string) =
  self.color = value

proc colorId*(self: ChatItem): int =
  self.colorId

proc emoji*(self: ChatItem): string =
  self.emoji

proc `emoji=`*(self: var ChatItem, value: string) =
  self.emoji = value

proc description*(self: ChatItem): string =
  self.description

proc `description=`*(self: var ChatItem, value: string) =
  self.description = value

proc type*(self: ChatItem): int =
  self.`type`

proc hasUnreadMessages*(self: ChatItem): bool =
  self.hasUnreadMessages

proc `hasUnreadMessages=`*(self: var ChatItem, value: bool) =
  self.hasUnreadMessages = value
  self.recomputeHidden()

proc lastMessageTimestamp*(self: ChatItem): int =
  self.lastMessageTimestamp

proc `lastMessageTimestamp=`*(self: var ChatItem, value: int) =
  self.lastMessageTimestamp = value

proc sortTimestamp*(self: ChatItem): int =
  self.sortTimestamp

proc `sortTimestamp=`*(self: var ChatItem, value: int) =
  self.sortTimestamp = value

proc lastMessageUnparsedText*(self: ChatItem): string =
  self.lastMessageUnparsedText

proc `lastMessageUnparsedText=`*(self: var ChatItem, value: string) =
  self.lastMessageUnparsedText = value

proc notificationsCount*(self: ChatItem): int =
  self.notificationsCount

proc `notificationsCount=`*(self: var ChatItem, value: int) =
  self.notificationsCount = value
  self.recomputeHidden()

proc muted*(self: ChatItem): bool =
  self.muted

proc `muted=`*(self: ChatItem, value: bool) =
  self.muted = value
  self.recomputeHidden()

proc blocked*(self: ChatItem): bool =
  self.blocked

proc `blocked=`*(self: var ChatItem, value: bool) =
  self.blocked = value

proc active*(self: ChatItem): bool =
  self.active

proc `active=`*(self: var ChatItem, value: bool) =
  self.active = value
  self.recomputeHidden()

proc position*(self: ChatItem): int =
  self.position

proc `position=`*(self: var ChatItem, value: int) =
  self.position = value

proc categoryId*(self: ChatItem): string =
  self.categoryId

proc `categoryId=`*(self: var ChatItem, value: string) =
  self.categoryId = value

proc hideIfPermissionsNotMet*(self: ChatItem): bool =
  self.hideIfPermissionsNotMet

proc `hideIfPermissionsNotMet=`*(self: var ChatItem, value: bool) =
  self.hideIfPermissionsNotMet = value

proc categoryPosition*(self: ChatItem): int =
  self.categoryPosition

proc `categoryPosition=`*(self: var ChatItem, value: int) =
  self.categoryPosition = value

proc highlight*(self: ChatItem): bool =
  self.highlight

proc `highlight=`*(self: var ChatItem, value: bool) =
  self.highlight = value

proc categoryOpened*(self: ChatItem): bool =
  self.categoryOpened

proc `categoryOpened=`*(self: var ChatItem, value: bool) =
  self.categoryOpened = value
  self.recomputeHidden()

proc trustStatus*(self: ChatItem): TrustStatus =
  self.trustStatus

proc `trustStatus=`*(self: var ChatItem, value: TrustStatus) =
  self.trustStatus = value

proc onlineStatus*(self: ChatItem): OnlineStatus =
  self.onlineStatus

proc `onlineStatus=`*(self: var ChatItem, value: OnlineStatus) =
  self.onlineStatus = value

proc setHasUnreadMessages*(self: ChatItem, value: bool) =
  self.hasUnreadMessages = value

proc isCategory*(self: ChatItem): bool =
  self.`type` == CATEGORY_TYPE

proc hidden*(self: ChatItem): bool =
  self.hidden

proc hiddenByCollapsedThreads*(self: ChatItem): bool =
  self.hiddenByCollapsedThreads

proc hasFollowedThreads*(self: ChatItem): bool =
  self.hasFollowedThreads

proc `hasFollowedThreads=`*(self: var ChatItem, value: bool) =
  self.hasFollowedThreads = value

proc threadsCollapsed*(self: ChatItem): bool =
  self.threadsCollapsed

proc `threadsCollapsed=`*(self: var ChatItem, value: bool) =
  self.threadsCollapsed = value
  self.recomputeHidden()

proc locked*(self: ChatItem): bool =
  self.locked

proc `locked=`*(self: ChatItem, value: bool) =
  self.locked = value

proc requiresPermissions*(self: ChatItem): bool =
  self.requiresPermissions

proc `requiresPermissions=`*(self: ChatItem, value: bool) =
  self.requiresPermissions = value

proc canPost*(self: ChatItem): bool =
  self.canPost

proc `canPost=`*(self: ChatItem, value: bool) =
  self.canPost = value

proc canView*(self: ChatItem): bool =
  self.canView

proc `canView=`*(self: ChatItem, value: bool) =
  self.canView = value

proc canPostReactions*(self: ChatItem): bool =
  self.canPostReactions

proc `canPostReactions=`*(self: ChatItem, value: bool) =
  self.canPostReactions = value

proc viewersCanPostReactions*(self: ChatItem): bool =
  self.viewersCanPostReactions

proc `viewersCanPostReactions=`*(self: ChatItem, value: bool) =
  self.viewersCanPostReactions = value

proc hideBecausePermissionsAreNotMet*(self: ChatItem): bool =
  self.hideIfPermissionsNotMet and not self.canPost and not self.canView

proc missingEncryptionKey*(self: ChatItem): bool =
  self.missingEncryptionKey

proc `missingEncryptionKey=`*(self: var ChatItem, value: bool) =
  self.missingEncryptionKey = value

proc permissionsCheckOngoing*(self: ChatItem): bool =
  self.permissionsCheckOngoing

proc `permissionsCheckOngoing=`*(self: var ChatItem, value: bool) =
  self.permissionsCheckOngoing = value

proc isThread*(self: ChatItem): bool =
  self.isThread

proc parentChatId*(self: ChatItem): string =
  self.parentChatId
