type
  ChatSearchItem* = ref object
    chatId: string
    name: string
    color: string
    colorId: int
    icon: string
    sectionId: string
    sectionName: string
    emoji: string
    chatType: int
    lastMessageUnparsedText: string
    lastMessageTimestamp: int
    lastOwnMessageTimestamp: int
    canPost: bool
    membersCount: int
    onlineStatus: int
    threadId*: string
    archived*: bool
    parentChatName*: string
    communityThumbnail*: string

proc initItem*(chatId, name, color: string, colorId: int, icon, sectionId, sectionName, emoji: string, chatType: int, lastMessageUnparsedText: string, lastMessageTimestamp: int, lastOwnMessageTimestamp: int, canPost: bool, membersCount: int, onlineStatus: int): ChatSearchItem =
  result = ChatSearchItem()
  result.chatId = chatId
  result.name = name
  result.color = color
  result.colorId = colorId
  result.icon = icon
  result.sectionId = sectionId
  result.sectionName = sectionName
  result.emoji = emoji
  result.chatType = chatType
  result.lastMessageUnparsedText = lastMessageUnparsedText
  result.lastMessageTimestamp = lastMessageTimestamp
  result.lastOwnMessageTimestamp = lastOwnMessageTimestamp
  result.canPost = canPost
  result.membersCount = membersCount
  result.onlineStatus = onlineStatus

proc initThreadItem*(parent: ChatSearchItem, threadId, name: string, archived: bool): ChatSearchItem =
  ChatSearchItem(chatId: parent.chatId, name: name, color: parent.color, colorId: parent.colorId,
    icon: "thread", sectionId: parent.sectionId, sectionName: parent.sectionName,
    threadId: threadId, archived: archived, parentChatName: parent.name)

proc chatId*(self: ChatSearchItem): string =
  self.chatId

proc name*(self: ChatSearchItem): string =
  self.name

proc `name=`*(self: ChatSearchItem, value: string) =
  self.name = value

proc color*(self: ChatSearchItem): string =
  self.color

proc `color=`*(self: ChatSearchItem, value: string) =
  self.color = value

proc colorId*(self: ChatSearchItem): int =
  self.colorId

proc icon*(self: ChatSearchItem): string =
  self.icon

proc `icon=`*(self: ChatSearchItem, value: string) =
  self.icon = value

proc sectionId*(self: ChatSearchItem): string =
  self.sectionId

proc sectionName*(self: ChatSearchItem): string =
  self.sectionName

proc `sectionName=`*(self: ChatSearchItem, value: string) =
  self.sectionName = value

proc emoji*(self: ChatSearchItem): string =
  self.emoji

proc `emoji=`*(self: ChatSearchItem, value: string) =
  self.emoji = value

proc lastMessageUnparsedText*(self: ChatSearchItem): string =
  self.lastMessageUnparsedText

proc `lastMessageUnparsedText=`*(self: ChatSearchItem, value: string) =
  self.lastMessageUnparsedText = value

proc lastMessageTimestamp*(self: ChatSearchItem): int =
  self.lastMessageTimestamp

proc `lastMessageTimestamp=`*(self: ChatSearchItem, value: int) =
  self.lastMessageTimestamp = value

proc lastOwnMessageTimestamp*(self: ChatSearchItem): int =
  self.lastOwnMessageTimestamp

proc `lastOwnMessageTimestamp=`*(self: ChatSearchItem, value: int) =
  self.lastOwnMessageTimestamp = value

proc canPost*(self: ChatSearchItem): bool =
  self.canPost

proc `canPost=`*(self: ChatSearchItem, value: bool) =
  self.canPost = value

proc chatType*(self: ChatSearchItem): int =
  self.chatType

proc membersCount*(self: ChatSearchItem): int =
  self.membersCount

proc `membersCount=`*(self: ChatSearchItem, value: int) =
  self.membersCount = value

proc onlineStatus*(self: ChatSearchItem): int =
  self.onlineStatus

proc `onlineStatus=`*(self: ChatSearchItem, value: int) =
  self.onlineStatus = value
