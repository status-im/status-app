#################################################
# Async get chats
#################################################

type
  AsyncGetActiveChatsTaskArg = ref object of QObjectTaskArg
    selfChatId: string

proc ensureSelfChat(chats: JsonNode, selfChatId: string): JsonNode =
  if selfChatId.len == 0:
    return chats
  if chats.kind == JArray:
    for chat in chats:
      if chat{"id"}.getStr == selfChatId:
        return chats

  let response = status_group_chat.createOneToOneChat("", selfChatId, "")
  let chat = response.result{"chat"}
  if chat{"id"}.getStr != selfChatId or not chat{"active"}.getBool:
    raise newException(ValueError, "missing active self-chat in creation response")

  result = if chats.kind == JNull: newJArray() else: chats
  result.add(chat)

proc asyncGetActiveChatsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncGetActiveChatsTaskArg](argEncoded)
  try:
    let response = status_chat.getActiveChats()
    var chats = response.result
    try:
      chats = ensureSelfChat(chats, arg.selfChatId)
    except CatchableError as e:
      # The rest of the chat list is still usable if provisioning fails.
      error "failed to provision self-chat", msg = e.msg

    arg.finish(%*{
      "chats": chats,
      "error": response.error,
    })
  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
    })

type
  AsyncSaveThreadsCollapsedTaskArg = ref object of QObjectTaskArg
    chatId: string
    collapsed: bool

  ThreadsCollapseSaveResult = ref object of RootObj
    chatId: string
    collapsed: bool
    error: string

proc asyncSaveThreadsCollapsedTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSaveThreadsCollapsedTaskArg](argEncoded)
  let response = ThreadsCollapseSaveResult(chatId: arg.chatId, collapsed: arg.collapsed)
  try:
    discard status_chat.toggleCollapsedChatThreads(arg.chatId, arg.collapsed)
  except RpcException as e:
    response.error = e.msg
  arg.finishTyped(response)

type
  AsyncSectionUnreadCountsTaskArg = ref object of QObjectTaskArg
    includeThreads: bool

proc asyncSectionUnreadCountsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSectionUnreadCountsTaskArg](argEncoded)
  try:
    let response = status_chat.sectionUnreadCounts(arg.includeThreads)
    arg.finish(%* {"response": response.result, "error": ""})
  except Exception as e:
    arg.finish(%* {"error": e.msg})

type
  AsyncCheckChannelPermissionsTaskArg = ref object of QObjectTaskArg
    communityId: string
    chatId: string

proc asyncCheckChannelPermissionsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncCheckChannelPermissionsTaskArg](argEncoded)
  try:
    let response = status_communities.checkCommunityChannelPermissions(arg.communityId, arg.chatId).result

    arg.finish(%* {
      "response": response,
      "communityId": arg.communityId,
      "chatId": arg.chatId,
      "error": "",
    })
  except Exception as e:
    arg.finish(%* {
      "communityId": arg.communityId,
      "chatId": arg.chatId,
      "error": e.msg,
    })

type
  AsyncCheckAllChannelsPermissionsTaskArg = ref object of QObjectTaskArg
    communityId: string
    addresses: seq[string]

proc asyncCheckAllChannelsPermissionsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncCheckAllChannelsPermissionsTaskArg](argEncoded)
  try:
    let result = status_communities.checkAllCommunityChannelsPermissions(arg.communityId, arg.addresses).result
    let allChannelsPermissions = result.toCheckAllChannelsPermissionsResponseDto()
    arg.finish(%* {
      "response": allChannelsPermissions,
      "communityId": arg.communityId,
      "error": "",
    })
  except Exception as e:
    arg.finish(%* {
      "communityId": arg.communityId,
      "error": e.msg,
    })

type
  AsyncSendMessageTaskArg = ref object of QObjectTaskArg
    chatId: string
    processedMsg: string
    replyTo: string
    threadId: string
    startNewThread: bool
    newThreadName: string
    contentType: int
    preferredUsername: string
    communityId: string
    standardLinkPreviews: JsonNode
    statusLinkPreviews: JsonNode
    paymentRequests: JsonNode
    sendToken: string

const asyncSendMessageTask: Task = proc(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSendMessageTaskArg](argEncoded)
  try:
    let response = if arg.startNewThread:
      status_chat.startThreadFromNewMessage(
        arg.chatId,
        arg.processedMsg,
        arg.contentType,
        arg.preferredUsername,
        arg.standardLinkPreviews,
        arg.statusLinkPreviews,
        arg.paymentRequests,
        arg.newThreadName)
    else:
      status_chat.sendChatMessage(
        arg.chatId,
        arg.processedMsg,
        arg.replyTo,
        arg.contentType,
        arg.threadId,
        arg.preferredUsername,
        arg.standardLinkPreviews,
        arg.statusLinkPreviews,
        arg.paymentRequests,
        arg.communityId)

    arg.finish(%* {
      "response": response,
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "sendToken": arg.sendToken,
      "error": "",
    })
  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "sendToken": arg.sendToken,
    })

type
  AsyncSendImagesTaskArg = ref object of QObjectTaskArg
    chatId: string
    imagePathsJson: string
    msg: string
    replyTo: string
    threadId: string
    preferredUsername: string
    standardLinkPreviews: JsonNode
    statusLinkPreviews: JsonNode
    paymentRequests: JsonNode
    releaseCachedFiles: bool
    sendToken: string
    releasePathsJson: string
    preparedAttachmentsDir: string
    startNewThread: bool
    newThreadName: string
    failureThreadId: string

const asyncSendImagesTask: Task = proc(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncSendImagesTaskArg](argEncoded)
  var inputPaths: seq[string]
  var imagePaths: seq[string]
  try:
    inputPaths = Json.decode(arg.imagePathsJson, seq[string])
    var temporaryImagePaths: seq[string] = @[]
    defer:
      for imagePath in temporaryImagePaths:
        if not tryRemoveFile(imagePath) and fileExists(imagePath):
          warn "asyncSendImagesTask: failed to remove temporary image", imagePath = imagePath

    for imagePathOrSource in inputPaths:
      if utils.isBase64DataUrl(imagePathOrSource):
        let imagePath = common_utils.save_byte_image_to_file(imagePathOrSource)
        if imagePath != "":
          imagePaths.add(imagePath)
          temporaryImagePaths.add(imagePath)
        elif arg.startNewThread:
          raise newException(ValueError, "Could not prepare a thread image")
      else:
        imagePaths.add(imagePathOrSource)

    if arg.startNewThread and imagePaths.len == 0:
      raise newException(ValueError, "No thread images could be prepared")
    let response = if arg.startNewThread:
      status_chat.startThreadFromNewMessage(arg.chatId, arg.msg, ContentType.Image.int,
        arg.preferredUsername, arg.standardLinkPreviews, arg.statusLinkPreviews,
        arg.paymentRequests, arg.newThreadName, imagePaths)
    else:
      status_chat.sendImages(arg.chatId, imagePaths, arg.msg, arg.replyTo,
        arg.preferredUsername, arg.threadId, arg.standardLinkPreviews,
        arg.statusLinkPreviews, arg.paymentRequests)

    arg.finish(%* {
      "response": response,
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "sendToken": arg.sendToken,
      "startNewThread": arg.startNewThread,
      "failureThreadId": arg.failureThreadId,
      "error": "",
    })
  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
      "chatId": arg.chatId,
      "threadId": arg.threadId,
      "sendToken": arg.sendToken,
      "failureThreadId": arg.failureThreadId,
    })
  finally:
    # Release the app-owned copies now the images have been consumed (or the
    # send failed for good). A chunked share releases every copy from its
    # last chunk.
    if arg.releaseCachedFiles:
      var toRelease = inputPaths
      try:
        toRelease.add(Json.decode(arg.releasePathsJson, seq[string]))
      except CatchableError:
        discard
      # Prepared Attachments: guarded to the exact AttachmentPreparer directory.
      releasePreparedAttachments(toRelease, arg.preparedAttachmentsDir)
      # Share-intake copies, mobile only: this list is whatever the user
      # picked, and the guard inside only matches on the parent directory
      # name — on desktop, where there is no share-intake cache at all, a
      # match could only ever be a user-owned file.
      when defined(android) or defined(ios):
        releaseCachedShareFiles(toRelease)
