import uuids
include ../../common/json_utils
include ../../../app/core/tasks/common

import ../../../backend/chat as status_go_chat
import ../../../backend/linkpreview as status_go_linkpreview

import ../../../app/core/custom_urls/urls_manager

import dto/seen_unseen_messages
from ../community/dto/community import MutedType

proc getCountAndCountWithMentionsFromResponse(chatId: string, seenAndUnseenMessagesBatch: JsonNode): (int, int) =
  if seenAndUnseenMessagesBatch.len > 0:
    for seenAndUnseenMessagesRaw in seenAndUnseenMessagesBatch:
      let seenAndUnseenMessages = seenAndUnseenMessagesRaw.toSeenUnseenMessagesDto()
      if seenAndUnseenMessages.chatId == chatId:
        return (seenAndUnseenMessages.count, seenAndUnseenMessages.countWithMentions)
  return (0, 0)

#################################################
# Async load messages
#################################################
type
  AsyncFetchChatMessagesTaskArg = ref object of QObjectTaskArg
    chatId: string
    threadId: string
    parentMessageId: string
    msgCursor: string
    limit: int
    historyGeneration: int

  AsyncFetchChatThreadsForChatsTaskArg = ref object of QObjectTaskArg
    chatIds: seq[string]
    includeSummaries: bool
    chatRevisions: seq[int] # Entries follow chatIds order.

  AsyncCreateThreadTaskArg = ref object of QObjectTaskArg
    chatId: string
    parentMessageId: string

  AsyncThreadMuteTaskArg = ref object of QObjectTaskArg
    chatId: string
    threadId: string
    interval: int

  AsyncDeleteThreadTaskArg = ref object of QObjectTaskArg
    chatId: string
    threadId: string
    requestId: string

  AsyncSetThreadFollowedTaskArg = ref object of QObjectTaskArg
    chatId: string
    threadId: string
    followed: bool

  AsyncEditThreadTaskArg = ref object of QObjectTaskArg
    chatId: string
    threadId: string
    name: string
    requestId: string

proc asyncFetchChatMessagesTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncFetchChatMessagesTaskArg](argEncoded)
  try:
    var responseJson = %*{
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "historyGeneration": arg.historyGeneration,
    }

    # handle messages
    var messagesArr: JsonNode = newJArray()
    var messagesCursor: JsonNode
    let includeThreadSummaries = THREADS_ENABLED and arg.threadId.len == 0
    let msgsResponse = if includeThreadSummaries:
        status_go.fetchMessagesWithThreadSummaries(arg.chatId, arg.msgCursor, arg.limit)
      else:
        status_go.fetchMessages(arg.chatId, arg.threadId, arg.msgCursor, arg.limit)

    if not msgsResponse.error.isNil:
      raise newException(CatchableError, msgsResponse.error.message)

    discard msgsResponse.result.getProp("cursor", messagesCursor)
    discard msgsResponse.result.getProp("messages", messagesArr)
    # A thread without replies comes back with `messages: null`
    if messagesArr.isNil or messagesArr.kind != JArray:
      messagesArr = newJArray()

    # Thread pagination only returns replies. Include the parent on the first page;
    # threadId is set on this response copy so the thread view accepts the row.
    if arg.threadId.len > 0 and arg.parentMessageId.len > 0 and arg.msgCursor.len == 0:
      let parentResponse = status_go.getMessageByMessageId(arg.parentMessageId)
      if not parentResponse.error.isNil:
        raise newException(CatchableError, parentResponse.error.message)
      if parentResponse.result.kind == JObject:
        var parentMessage = parentResponse.result
        parentMessage["threadId"] = %arg.threadId
        messagesArr.add(parentMessage)

    responseJson["messages"] = messagesArr
    responseJson["messagesCursor"] = messagesCursor

    var threadsArr: JsonNode = newJArray()
    if includeThreadSummaries:
      var summariesError: string
      if msgsResponse.result.getProp("threadSummariesError", summariesError) and summariesError.len > 0:
        warn "failed to fetch thread summaries", chatId = arg.chatId, error = summariesError
      else:
        var fetchedThreads: JsonNode
        if msgsResponse.result.getProp("threads", fetchedThreads) and fetchedThreads.kind == JArray:
          threadsArr = fetchedThreads
        else:
          warn "invalid thread summaries response", chatId = arg.chatId
    responseJson["threads"] = threadsArr

    # handle reactions
    var messageIds: seq[string]
    if includeThreadSummaries:
      for message in messagesArr.getElems():
        messageIds.add(message["id"].getStr())
    let rResponse = if includeThreadSummaries:
        status_go.fetchReactionsByMessageIds(arg.chatId, messageIds)
      else:
        status_go.fetchReactions(arg.chatId, arg.threadId, arg.msgCursor, arg.limit)
    if not rResponse.error.isNil:
      raise newException(CatchableError, rResponse.error.message)
    var reactions = rResponse.result.getElems()
    if arg.threadId.len > 0 and arg.parentMessageId.len > 0 and arg.msgCursor.len == 0:
      let parentReactionsResponse = status_go.fetchReactionsForMessageWithId(arg.chatId, arg.parentMessageId)
      if not parentReactionsResponse.error.isNil:
        raise newException(CatchableError, parentReactionsResponse.error.message)
      reactions = concat(reactions, parentReactionsResponse.result.getElems())
    responseJson["reactions"] = %reactions

    arg.finish(responseJson)

  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "historyGeneration": arg.historyGeneration,
      "error": e.msg,
    })

proc asyncFetchChatThreadsForChatsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncFetchChatThreadsForChatsTaskArg](argEncoded)
  var revisions = newJObject()
  for i, chatId in arg.chatIds:
    revisions[chatId] = %(if i < arg.chatRevisions.len: arg.chatRevisions[i] else: 0)
  try:
    let response = status_go_chat.fetchChatThreadsForChats(arg.chatIds)
    if not response.error.isNil:
      raise newException(CatchableError, response.error.message)

    var responseJson = %*{
      "chatIds": arg.chatIds,
      "includeSummaries": arg.includeSummaries,
      "chatRevisions": revisions,
      "threads": %*[],
      "error": "",
    }

    var threadsArr: JsonNode
    if response.result.getProp("threads", threadsArr):
      responseJson["threads"] = threadsArr

    if arg.includeSummaries and threadsArr != nil and threadsArr.kind == JArray:
      var summaries = newJArray()
      for chatId in arg.chatIds:
        var parentIds: seq[string]
        for thread in threadsArr:
          if thread{"chatId"}.getStr() == chatId:
            parentIds.add(thread{"parentMessageId"}.getStr())
        # Bound SQLite host parameters and summary work per request.
        var offset = 0
        while offset < parentIds.len:
          let last = min(offset + 100, parentIds.len)
          let summaryResponse = status_go_chat.fetchThreadSummaries(chatId, parentIds[offset ..< last], 6)
          if not summaryResponse.error.isNil:
            raise newException(CatchableError, summaryResponse.error.message)
          let batch = summaryResponse.result{"threads"}
          if batch.isNil or batch.kind != JArray:
            raise newException(CatchableError, "invalid thread summaries response")
          for thread in batch:
            summaries.add(thread)
          offset = last
      responseJson["threads"] = summaries

    arg.finish(responseJson)
  except Exception as e:
    arg.finish(%* {
      "chatIds": arg.chatIds,
      "includeSummaries": arg.includeSummaries,
      "chatRevisions": revisions,
      "error": e.msg,
    })

proc asyncThreadMuteTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncThreadMuteTaskArg](argEncoded)
  var responseJson = %* {"chatId": arg.chatId, "threadId": arg.threadId, "error": ""}
  try:
    let muted = arg.interval != MutedType.Unmuted.int
    let response = if muted:
        status_go_chat.muteChat(arg.chatId, arg.interval, arg.threadId)
      else:
        status_go_chat.unmuteThread(arg.chatId, arg.threadId)
    if not response.error.isNil:
      raise newException(RpcException, response.error.message)
  except CatchableError as e:
    responseJson["error"] = %e.msg
  arg.finish(responseJson)

proc asyncEditThreadTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncEditThreadTaskArg](argEncoded)
  var responseJson = %* {
    "chatId": arg.chatId,
    "threadId": arg.threadId,
    "requestId": arg.requestId,
    "error": "",
  }
  try:
    let response = status_go_chat.editThread(arg.chatId, arg.threadId, arg.name)
    if not response.error.isNil:
      raise newException(RpcException, response.error.message)
    responseJson["sectionUnreadCountsChanged"] = %response.result{"sectionUnreadCountsChanged"}.getBool
    var threads: JsonNode
    if response.result.isNil or not response.result.getProp("threads", threads) or threads.kind != JArray:
      raise newException(ValueError, "edit thread response is missing thread metadata")
    responseJson["threads"] = threads
  except CatchableError as e:
    responseJson["error"] = %e.msg
  arg.finish(responseJson)

proc asyncSetThreadFollowedTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSetThreadFollowedTaskArg](argEncoded)
  var responseJson = %* {
    "chatId": arg.chatId,
    "threadId": arg.threadId,
    "followed": arg.followed,
    "error": "",
  }
  try:
    let response = if arg.followed:
        status_go_chat.followThread(arg.chatId, arg.threadId)
      else:
        status_go_chat.unfollowThread(arg.chatId, arg.threadId)
    if not response.error.isNil:
      raise newException(RpcException, response.error.message)
    responseJson["sectionUnreadCountsChanged"] = %response.result{"sectionUnreadCountsChanged"}.getBool
    var threads: JsonNode
    if response.result.isNil or not response.result.getProp("threads", threads) or threads.kind != JArray:
      raise newException(ValueError, "follow thread response is missing thread metadata")
    responseJson["threads"] = threads
  except CatchableError as e:
    responseJson["error"] = %e.msg
  arg.finish(responseJson)

proc asyncDeleteThreadTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncDeleteThreadTaskArg](argEncoded)
  var responseJson = %* {
    "chatId": arg.chatId,
    "threadId": arg.threadId,
    "requestId": arg.requestId,
    "error": "",
  }
  try:
    let response = status_go_chat.deleteThread(arg.chatId, arg.threadId)
    if not response.error.isNil:
      raise newException(RpcException, response.error.message)
    responseJson["sectionUnreadCountsChanged"] = %response.result{"sectionUnreadCountsChanged"}.getBool
    var threads: JsonNode
    if response.result.isNil or not response.result.getProp("threads", threads) or threads.kind != JArray:
      raise newException(ValueError, "delete thread response is missing thread metadata")
    responseJson["threads"] = threads
    if response.result.hasKey("chats"):
      responseJson["chats"] = response.result["chats"]
  except CatchableError as e:
    responseJson["error"] = %e.msg
  arg.finish(responseJson)

proc asyncCreateThreadTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncCreateThreadTaskArg](argEncoded)
  try:
    let response = status_go_chat.createThread(arg.chatId, arg.parentMessageId)
    if not response.error.isNil:
      raise newException(CatchableError, response.error.message)

    var responseJson = %*{
      "chatId": arg.chatId,
      "parentMessageId": arg.parentMessageId,
      "threads": %*[],
      "sectionUnreadCountsChanged": response.result{"sectionUnreadCountsChanged"}.getBool,
      "error": "",
    }

    var threadsArr: JsonNode
    if response.result.getProp("threads", threadsArr):
      responseJson["threads"] = threadsArr

    arg.finish(responseJson)
  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "parentMessageId": arg.parentMessageId,
      "error": e.msg,
    })


#################################################
# Async load pinned messages
#################################################
proc asyncFetchPinnedChatMessagesTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncFetchChatMessagesTaskArg](argEncoded)

  try:
    var responseJson = %*{
      "chatId": arg.chatId,
      "historyGeneration": arg.historyGeneration,
    }
    # handle pinned messages
    var pinnedMsgArr: JsonNode
    var msgCursor: JsonNode
    let pinnedMsgsResponse = status_go.fetchPinnedMessages(arg.chatId, arg.msgCursor, arg.limit)

    if not pinnedMsgsResponse.error.isNil:
      raise newException(CatchableError, pinnedMsgsResponse.error.message)

    discard pinnedMsgsResponse.result.getProp("cursor", msgCursor)
    discard pinnedMsgsResponse.result.getProp("pinnedMessages", pinnedMsgArr)
    responseJson["pinnedMessages"] = pinnedMsgArr
    responseJson["pinnedMessagesCursor"] = msgCursor

    # handle reactions
    var reactionsSeq: seq[JsonNode]

    let pinnedMsgsJson = pinnedMsgArr.getElems()
    var messageIds = newSeq[string]()
    for pinnedMessageJson in pinnedMsgsJson:
      var messageObj: JsonNode
      if pinnedMessageJson.getProp("message", messageObj):
        messageIds.add(messageObj["id"].getStr())

    for messageId in messageIds:
      let rResponse = status_go.fetchReactionsForMessageWithId(arg.chatId, messageId)
      if not rResponse.error.isNil:
        raise newException(CatchableError, rResponse.error.message)

      reactionsSeq = concat(reactionsSeq, rResponse.result.getElems())

    responseJson["reactions"] = %reactionsSeq

    arg.finish(responseJson)

  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "historyGeneration": arg.historyGeneration,
      "error": e.msg,
    })

#################################################
# Async load reactions for a message
#################################################
type
  AsyncFetchReactionsForMessageTaskArg = ref object of QObjectTaskArg
    chatId: string
    messageId: string

proc asyncFetchReactionsForMessageTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncFetchReactionsForMessageTaskArg](argEncoded)

  try:
    var responseJson = %*{
      "chatId": arg.chatId,
      "messageId": arg.messageId
    }

    # handle reactions
    let rResponse = status_go.fetchReactionsForMessageWithId(arg.chatId, arg.messageId)
    if not rResponse.error.isNil:
      raise newException(CatchableError, rResponse.error.message)

    responseJson["reactions"] = rResponse.result

    arg.finish(responseJson)

  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "error": e.msg,
    })


#################################################
# Async add reaction
#################################################
type
  AsyncAddReactionTaskArg = ref object of QObjectTaskArg
    chatId: string
    messageId: string
    emoji: string

proc asyncAddReactionTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncAddReactionTaskArg](argEncoded)

  try:
    var responseJson = %*{
      "chatId": arg.chatId,
      "messageId": arg.messageId,
      "emoji": arg.emoji,
      "error": "",
    }

    let response = status_go.addReaction(arg.chatId, arg.messageId, arg.emoji)
    if not response.error.isNil:
      raise newException(CatchableError, response.error.message)

    let errorString = response.result{"error"}.getStr()
    if errorString != "":
      raise newException(CatchableError, errorString)

    var reactionsArr: JsonNode
    if response.result.getProp("emojiReactions", reactionsArr):
      responseJson["emojiReactions"] = reactionsArr

    arg.finish(responseJson)

  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "messageId": arg.messageId,
      "emoji": arg.emoji,
      "error": e.msg,
    })


#################################################
# Async remove reaction
#################################################
type
  AsyncRemoveReactionTaskArg = ref object of QObjectTaskArg
    reactionId: string
    chatId: string
    messageId: string
    emoji: string

proc asyncRemoveReactionTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncRemoveReactionTaskArg](argEncoded)

  try:
    var responseJson = %*{
      "reactionId": arg.reactionId,
      "chatId": arg.chatId,
      "messageId": arg.messageId,
      "emoji": arg.emoji,
      "error": "",
    }

    let response = status_go.removeReaction(arg.reactionId)
    if not response.error.isNil:
      raise newException(CatchableError, response.error.message)

    let errorString = response.result{"error"}.getStr()
    if errorString != "":
      raise newException(CatchableError, errorString)

    arg.finish(responseJson)

  except Exception as e:
    arg.finish(%* {
      "reactionId": arg.reactionId,
      "chatId": arg.chatId,
      "messageId": arg.messageId,
      "emoji": arg.emoji,
      "error": e.msg,
    })


#################################################
# Async search messages
#################################################

type
  AsyncSearchMessagesTaskArg = ref object of QObjectTaskArg
    searchTerm: string
    caseSensitive: bool

#################################################
# Async search messages in chat with chatId by term
#################################################
type
  AsyncSearchMessagesInChatTaskArg = ref object of AsyncSearchMessagesTaskArg
    chatId: string

proc asyncSearchMessagesInChatTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSearchMessagesInChatTaskArg](argEncoded)
  try:
    let response = status_go.fetchAllMessagesFromChatWhichMatchTerm(arg.chatId, arg.searchTerm, arg.caseSensitive)

    let responseJson = %*{
      "chatId": arg.chatId,
      "messages": response.result,
      "error": response.error,
    }
    arg.finish(responseJson)
  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "error": e.msg,
    })

#################################################
# Async search messages in chats/channels and communities by term
#################################################
type
  AsyncSearchMessagesInChatsAndCommunitiesTaskArg = ref object of AsyncSearchMessagesTaskArg
    requestId: string
    communityIds: seq[string]
    chatIds: seq[string]
    threadId: string

proc asyncSearchMessagesInChatsAndCommunitiesTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSearchMessagesInChatsAndCommunitiesTaskArg](argEncoded)

  try:
    let rpcResponse =
      if arg.threadId.len > 0:
        status_go.fetchAllMessagesFromThreadWhichMatchTerm(arg.chatIds[0], arg.threadId,
          arg.searchTerm, arg.caseSensitive)
      else:
        status_go.fetchAllMessagesFromChatsAndCommunitiesWhichMatchTerm(arg.communityIds, arg.chatIds,
          arg.searchTerm, arg.caseSensitive)
    arg.finish(%*{
      "requestId": arg.requestId,
      "communityIds": arg.communityIds,
      "chatIds": arg.chatIds,
      "messages": rpcResponse.result,
      "error": rpcResponse.error,
    })
  except Exception as e:
    arg.finish(%* {
      "requestId": arg.requestId,
      "communityIds": arg.communityIds,
      "chatIds": arg.chatIds,
      "error": e.msg,
    })

#################################################
# Async mark all messages read
#################################################
type
  AsyncMarkAllMessagesReadTaskArg = ref object of QObjectTaskArg
    chatId: string
    threadId: string

proc asyncMarkAllMessagesReadTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncMarkAllMessagesReadTaskArg](argEncoded)

  try:
    let rpcResponse =
      if arg.threadId.len > 0:
        status_go.markAllMessagesFromThreadWithIdAsRead(arg.chatId, arg.threadId)
      else:
        status_go.markAllMessagesFromChatWithIdAsRead(arg.chatId)

    if not rpcResponse.error.isNil:
      raise newException(CatchableError, rpcResponse.error.message)

    var activityCenterNotifications: JsonNode = newJObject()
    discard rpcResponse.result.getProp("activityCenterNotifications", activityCenterNotifications)

    var threads: JsonNode = newJArray()
    discard rpcResponse.result.getProp("threads", threads)

    arg.finish(%*{
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "threads": threads,
      "activityCenterNotifications": activityCenterNotifications,
    })

  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "error": e.msg,
    })

#################################################
# Async mark certain messages read
#################################################
type
  AsyncMarkCertainMessagesReadTaskArg = ref object of QObjectTaskArg
    chatId: string
    messagesIds: seq[string]

proc asyncMarkCertainMessagesReadTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncMarkCertainMessagesReadTaskArg](argEncoded)

  try:
    let rpcResponse = status_go.markCertainMessagesFromChatWithIdAsRead(arg.chatId, arg.messagesIds)

    if not rpcResponse.error.isNil:
      raise newException(CatchableError, rpcResponse.error.message)

    var seenAndUnseenMessagesBatch: JsonNode = newJObject()
    discard rpcResponse.result.getProp("seenAndUnseenMessages", seenAndUnseenMessagesBatch)
    let (count, countWithMentions) = getCountAndCountWithMentionsFromResponse(arg.chatId, seenAndUnseenMessagesBatch)

    var activityCenterNotifications: JsonNode = newJObject()
    discard rpcResponse.result.getProp("activityCenterNotifications", activityCenterNotifications)

    var error = ""
    if(count == 0):
      error = "no message has updated"

    let responseJson = %*{
      "chatId": arg.chatId,
      "messagesIds": arg.messagesIds,
      "count": count,
      "countWithMentions": countWithMentions,
      "activityCenterNotifications": activityCenterNotifications,
      "error": error
    }
    arg.finish(responseJson)

  except Exception as e:
    arg.finish(%* {
      "chatId": arg.chatId,
      "messagesIds": arg.messagesIds,
      "error": e.msg,
    })


#################################################
# Async get first unseen message id
#################################################
type
  AsyncGetFirstUnseenMessageIdForTaskArg = ref object of QObjectTaskArg
    chatId: string

proc asyncGetFirstUnseenMessageIdForTaskArg(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncGetFirstUnseenMessageIdForTaskArg](argEncoded)

  let responseJson = %*{
    "messageId": "",
    "chatId": arg.chatId,
    "error": ""
  }

  try:
    let response = status_go.firstUnseenMessageID(arg.chatId)

    if(not response.error.isNil):
      error "error getFirstUnseenMessageIdFor: ", errDescription = response.error.message
      responseJson["error"] = %response.error.message
    else:
      responseJson["messageId"] = %response.result.getStr()

  except Exception as e:
    error "error: ", procName = "getFirstUnseenMessageIdFor", errName = e.name,
        errDesription = e.msg, chatId=arg.chatId
    responseJson["error"] = %e.msg

  arg.finish(responseJson)

#################################################
# Async get text URLs to unfurl
#################################################

type
  AsyncGetTextURLsToUnfurlTaskArg = ref object of QObjectTaskArg
    text*: string
    requestUuid*: string

proc asyncGetTextURLsToUnfurlTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncGetTextURLsToUnfurlTaskArg](argEncoded)
  var output = %*{
    "error": "",
    "response": "",
    "requestUuid": arg.requestUuid
  }
  try:
    let response = status_go_linkpreview.getTextURLsToUnfurl(arg.text)
    if response.error != nil:
      output["error"] = %*response.error.message
    output["response"] = %*response.result
  except Exception as e:
    error "asyncGetTextURLsToUnfurlTask failed:", msg = e.msg
    output["error"] = %*e.msg
  arg.finish(output)


#################################################
# Async unfurl urls
#################################################

type
  AsyncUnfurlUrlsTaskArg = ref object of QObjectTaskArg
    urls*: seq[string]
    requestUuid*: string

proc asyncUnfurlUrlsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncUnfurlUrlsTaskArg](argEncoded)
  try:
    let response = status_go_linkpreview.unfurlUrls(arg.urls)
    let output = %*{
      "error": (if response.error != nil: response.error.message else: ""),
      "response": response.result,
      "requestedUrls": %*arg.urls,
      "requestUuid": arg.requestUuid
    }
    arg.finish(output)
  except Exception as e:
    error "unfurlUrlsTask failed", message = e.msg
    let output = %*{
      "error": e.msg,
      "response": "",
      "requestedUrls": %*arg.urls,
      "requestUuid": arg.requestUuid
    }
    arg.finish(output)


#################################################
# Async get message by id
#################################################

type
  AsyncGetMessageByMessageIdTaskArg = ref object of QObjectTaskArg
    requestId*: string
    messageId*: string

proc asyncGetMessageByMessageIdTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncGetMessageByMessageIdTaskArg](argEncoded)
  try:
    let response = status_go.getMessageByMessageId(arg.messageId)
    let output = %*{
      "error": (if response.error != nil: response.error.message else: ""),
      "message": response.result,
      "requestId": arg.requestId,
      "messageId": arg.messageId,
    }
    arg.finish(output)
  except Exception as e:
    error "asyncGetMessageByMessageIdTask failed", message = e.msg
    let output = %*{
      "error": e.msg,
      "message": "",
      "requestId": arg.requestId,
      "messageId": arg.messageId,
    }
    arg.finish(output)

#################################################
# Async mark message as unread
#################################################

type
    AsyncMarkMessageAsUnreadTaskArg = ref object of QObjectTaskArg
      messageId*: string
      chatId*: string

proc asyncMarkMessageAsUnreadTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncMarkMessageAsUnreadTaskArg](argEncoded)

  var responseJson = %*{
    "chatId": arg.chatId,
    "messageId": arg.messageId,
    "messagesCount": 0,
    "messagesWithMentionsCount": 0,
    "error": ""
  }

  try:
    let response = status_go.markMessageAsUnread(arg.chatId, arg.messageId)

    var activityCenterNotifications: JsonNode = newJObject()
    discard response.result.getProp("activityCenterNotifications", activityCenterNotifications)
    responseJson["activityCenterNotifications"] = activityCenterNotifications

    var threads: JsonNode = newJArray()
    discard response.result.getProp("threads", threads)
    responseJson["threads"] = threads

    var seenAndUnseenMessagesBatch: JsonNode = newJObject()
    discard response.result.getProp("seenAndUnseenMessages", seenAndUnseenMessagesBatch)
    let (count, countWithMentions) = getCountAndCountWithMentionsFromResponse(arg.chatId, seenAndUnseenMessagesBatch)
    responseJson["messagesCount"] = %count
    responseJson["messagesWithMentionsCount"] = %countWithMentions

    if response.error != nil:
      responseJson["error"] = %response.error

  except Exception as e:
    error "asyncMarkMessageAsUnreadTask failed", message = e.msg
    responseJson["error"] = %e.msg

  arg.finish(responseJson)

#################################################
# Async load community member messages
#################################################
type
  AsyncLoadCommunityMemberAllMessagesTaskArg = ref object of QObjectTaskArg
    communityId*: string
    memberPubKey*: string

proc asyncLoadCommunityMemberAllMessagesTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncLoadCommunityMemberAllMessagesTaskArg](argEncoded)

  var responseJson = %*{
    "communityId": arg.communityId,
    "error": ""
  }

  try:
    let response = status_go.getCommunityMemberAllMessages(arg.communityId, arg.memberPubKey)

    if not response.error.isNil:
     raise newException(CatchableError, "response error: " & response.error.message)

    responseJson["messages"] = response.result

  except Exception as e:
    error "error: ", procName = "asyncLoadCommunityMemberAllMessagesTask", errName = e.name,
        errDesription = e.msg, communityId=arg.communityId, memberPubKey=arg.memberPubKey
    responseJson["error"] = %e.msg

  arg.finish(responseJson)
