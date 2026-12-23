import io_interface, tables, sets
import std/[strutils, json, options], uuids

import ../../../../../../app_service/service/chat/image_batches
import ../../../../../../app_service/service/settings/service as settings_service
import ../../../../../../app_service/service/message/service as message_service
import ../../../../../../app_service/service/contacts/service as contact_service
import ../../../../../../app_service/service/community/service as community_service
import ../../../../../../app_service/service/chat/service as chat_service
import ../../../../../../app_service/service/message/dto/link_preview
import ../../../../../../app_service/service/message/dto/payment_request
import ../../../../../../app_service/service/message/dto/urls_unfurling_plan
import ../../../../../../app_service/service/settings/dto/settings
import ../../../../../core/eventemitter
import ../../../../../core/unique_event_emitter
import ../../../../../core/custom_urls/deep_link
import ../../../../../core/prepared_attachments
import ./link_preview_cache

const MESSAGE_LINK_PREVIEWS_LIMIT = 5

type
  ImageBatchPayload = object
    msg: string
    replyTo: string
    threadId: string
    preferredUsername: string
    threadRootToken: string
    newThreadName: string
    linkPreviews: seq[LinkPreview]
    paymentRequests: seq[PaymentRequest]

  # A correlated send split into several image messages: it completes once
  # all of them finished, with the first error.
  DraftImageSend = object
    remaining: int
    error: string

  Controller* = ref object of RootObj
    delegate: io_interface.AccessInterface
    sectionId: string
    events: UniqueUUIDEventEmitter
    chatId: string
    belongsToCommunity: bool
    communityService: community_service.Service
    contactService: contact_service.Service
    chatService: chat_service.Service
    messageService: message_service.Service
    settingsService: settings_service.Service
    linkPreviewCache: LinkPreviewCache
    linkPreviewPersistentSetting: UrlUnfurlingMode
    linkPreviewCurrentMessageSetting: UrlUnfurlingMode
    unfurlRequests: HashSet[string]
    unfurlingPlanActiveRequest: string
    unfurlingPlanActiveRequestUnfurlAfter: bool
    unfurlingPlan: UrlsUnfurlingPlan
    imageBatches: ImageBatchQueue
    imageBatchPayloads: Table[string, ImageBatchPayload]
    pendingImageThreadRoot: string
    composerSendTokens: HashSet[string]
    textSendTokens: HashSet[string]
    draftImageBatches: Table[string, string] # batch token -> request id
    draftImageSends: Table[string, DraftImageSend] # request id -> progress

proc newController*(
    delegate: io_interface.AccessInterface,
    events: EventEmitter,
    sectionId: string,
    chatId: string,
    belongsToCommunity: bool,
    chatService: chat_service.Service,
    communityService: community_service.Service,
    contactService: contact_service.Service,
    messageService: message_service.Service,
    settingsService: settings_service.Service
    ): Controller =
  result = Controller()
  result.delegate = delegate
  result.events = initUniqueUUIDEventEmitter(events)
  result.sectionId = chatId
  result.chatId = chatId
  result.belongsToCommunity = belongsToCommunity
  result.chatService = chatService
  result.communityService = communityService
  result.contactService = contactService
  result.messageService = messageService
  result.settingsService = settingsService
  result.linkPreviewCache = newLinkPreiewCache()
  result.linkPreviewPersistentSetting = settingsService.urlUnfurlingMode()
  result.linkPreviewCurrentMessageSetting = result.linkPreviewPersistentSetting
  result.unfurlRequests = initHashSet[string]()
  result.unfurlingPlanActiveRequest = ""
  result.unfurlingPlan = initUrlsUnfurlingPlan()
  result.imageBatchPayloads = initTable[string, ImageBatchPayload]()
  result.draftImageBatches = initTable[string, string]()
  result.draftImageSends = initTable[string, DraftImageSend]()

proc onUnfurlingModeChanged(self: Controller, value: UrlUnfurlingMode)
proc dispatchNextImageBatch(self: Controller)
proc resolveImageThreadRoot(self: Controller, args: SendingFinishedArgs)
proc onUrlsUnfurled(self: Controller, args: LinkPreviewDataArgs)
proc clearLinkPreviewCache*(self: Controller)
proc asyncUnfurlUrls(self: Controller, urls: seq[string])
proc asyncUnfurlUnknownUrls(self: Controller, urls: seq[string])
proc handleUnfurlingPlan*(self: Controller, unfurlNewUrls: bool)

proc delete*(self: Controller) =
  self.events.disconnect()

proc init*(self: Controller) =
  self.events.on(SIGNAL_URLS_UNFURLED) do(e:Args):
    let args = LinkPreviewDataArgs(e)
    if not self.unfurlRequests.contains(args.requestUuid):
      return
    self.unfurlRequests.excl(args.requestUuid)
    self.onUrlsUnfurled(args)

  self.events.on(SIGNAL_URL_UNFURLING_MODE_UPDATED) do(e:Args):
    let args = UrlUnfurlingModeArgs(e)
    self.onUnfurlingModeChanged(args.value)

  self.events.on(SIGNAL_URLS_UNFURLING_PLAN_READY) do(e: Args):
    let args = UrlsUnfurlingPlanDataArgs(e)
    if self.unfurlingPlanActiveRequest != args.requestUuid:
      return
    self.unfurlingPlan = args.plan
    self.unfurlingPlanActiveRequest = ""
    self.handleUnfurlingPlan(self.unfurlingPlanActiveRequestUnfurlAfter)

  self.events.on(SIGNAL_SENDING_FINISHED) do(e: Args):
    let args = SendingFinishedArgs(e)
    if self.chatId != args.chatId:
      return
    if args.sendToken.len > 0 and args.sendToken == self.pendingImageThreadRoot:
      self.resolveImageThreadRoot(args)
    if args.sendToken in self.textSendTokens:
      self.textSendTokens.excl(args.sendToken)
      self.delegate.onTextMessageSent(args.sendToken, args.error)
    var requestId: string
    if self.draftImageBatches.pop(args.sendToken, requestId) and self.draftImageSends.hasKey(requestId):
      self.draftImageSends[requestId].remaining.dec
      if self.draftImageSends[requestId].error.len == 0:
        self.draftImageSends[requestId].error = args.error
      if self.draftImageSends[requestId].remaining <= 0:
        var send: DraftImageSend
        discard self.draftImageSends.pop(requestId, send)
        self.delegate.onTextMessageSent(requestId, send.error)
    if args.sendToken in self.composerSendTokens:
      self.composerSendTokens.excl(args.sendToken)
      if self.composerSendTokens.len == 0:
        self.delegate.onComposerSendFinished()
    if finishBatch(self.imageBatches, args.sendToken):
      self.dispatchNextImageBatch()

proc getChatId*(self: Controller): string =
  return self.chatId

proc belongsToCommunity*(self: Controller): bool =
  return self.belongsToCommunity

proc setLinkPreviewEnabledForThisMessage*(self: Controller, enabled: bool) =
  self.linkPreviewCurrentMessageSetting = if enabled: UrlUnfurlingMode.Enabled else: UrlUnfurlingMode.Disabled
  self.delegate.setAskToEnableLinkPreview(false)

proc resetLinkPreviews(self: Controller) =
  self.delegate.setLinkPreviewUrls(@[])
  self.linkPreviewCache.clear()
  self.linkPreviewCurrentMessageSetting = self.linkPreviewPersistentSetting
  self.delegate.setAskToEnableLinkPreview(false)

proc dispatchNextImageBatch(self: Controller) =
  let next = takeNextBatch(self.imageBatches)
  if next.isNone:
    return
  let batch = next.get()
  var payload: ImageBatchPayload
  discard self.imageBatchPayloads.pop(batch.token, payload)
  let startsThread = batch.token == payload.threadRootToken
  if startsThread:
    self.pendingImageThreadRoot = batch.token
  self.chatService.asyncSendImages(self.chatId, $(%batch.imagePaths), payload.msg, payload.replyTo,
    payload.preferredUsername, payload.linkPreviews, payload.paymentRequests,
    threadId = payload.threadId, sendToken = batch.token, startNewThread = startsThread,
    newThreadName = payload.newThreadName,
    reportFailureInParentChat = payload.threadRootToken.len > 0 and not startsThread)

proc resolveImageThreadRoot(self: Controller, args: SendingFinishedArgs) =
  self.pendingImageThreadRoot = ""
  var pending: seq[ImageBatch]
  for batch in self.imageBatches.pending:
    if self.imageBatchPayloads[batch.token].threadRootToken == args.sendToken:
      if args.error.len > 0 or args.createdThreadId.len == 0:
        self.imageBatchPayloads.del(batch.token)
        self.composerSendTokens.excl(batch.token)
        releasePreparedAttachments(batch.imagePaths, getPreparedAttachmentsDir())
        continue
      self.imageBatchPayloads[batch.token].threadId = args.createdThreadId
    pending.add(batch)
  self.imageBatches.pending = pending

proc enqueueImageBatches(self: Controller, imagePathsJson, msg, replyTo, preferredUsername: string,
    linkPreviews: seq[LinkPreview], paymentRequests: seq[PaymentRequest], threadId: string,
    requestId: string, startNewThread: bool, newThreadName: string): bool =
  ## Splits the send into messages of IMAGES_PER_MESSAGE images; the text,
  ## reply and previews ride on the first one. The batches go out one at a
  ## time. False when there is nothing to split. With a `requestId` the
  ## batches belong to that draft instead of this composer.
  var imagePaths: seq[string] = @[]
  try:
    imagePaths = parseJson(imagePathsJson).to(seq[string])
  except CatchableError:
    return false
  let batches = imageBatches(imagePaths, if requestId.len > 0: requestId else: $genUUID())
  if batches.len == 0:
    return false
  let threadRootToken = if startNewThread: batches[0].token else: ""
  if requestId.len > 0:
    self.draftImageSends[requestId] = DraftImageSend(remaining: batches.len)
  for batch in batches:
    if requestId.len > 0:
      self.draftImageBatches[batch.token] = requestId
    else:
      self.composerSendTokens.incl(batch.token)
    var payload = ImageBatchPayload(preferredUsername: preferredUsername, threadId: threadId,
      threadRootToken: threadRootToken)
    if batch.withText:
      payload.msg = msg
      payload.replyTo = replyTo
      payload.linkPreviews = linkPreviews
      payload.paymentRequests = paymentRequests
      payload.newThreadName = newThreadName
    self.imageBatchPayloads[batch.token] = payload
  enqueueBatches(self.imageBatches, batches)
  self.dispatchNextImageBatch()
  result = true

proc sendImages*(self: Controller,
                 imagePathsJson: string,
                 msg: string,
                 replyTo: string,
                 preferredUsername: string = "",
                 linkPreviews: seq[LinkPreview],
                 paymentRequests: seq[PaymentRequest],
                 threadId: string = "",
                 sendToken: string = "",
                 startNewThread = false,
                 newThreadName = "") =
  # A correlated send (sendToken) is a separate draft; it leaves this composer alone.
  if sendToken.len == 0:
    self.resetLinkPreviews()
  if self.enqueueImageBatches(imagePathsJson, msg, replyTo, preferredUsername, linkPreviews, paymentRequests,
      threadId, sendToken, startNewThread, newThreadName):
    return
  let token = if sendToken.len == 0: $genUUID() else: sendToken
  if sendToken.len == 0:
    self.composerSendTokens.incl(token)
  else:
    self.textSendTokens.incl(token)
  self.chatService.asyncSendImages(
    self.chatId,
    imagePathsJson,
    msg,
    replyTo,
    preferredUsername,
    linkPreviews,
    paymentRequests,
    threadId = threadId,
    sendToken = token,
    startNewThread = startNewThread,
    newThreadName = newThreadName
  )

proc sendChatMessage*(self: Controller,
                      msg: string,
                      replyTo: string,
                      contentType: int,
                      preferredUsername: string = "",
                      linkPreviews: seq[LinkPreview],
                      paymentRequests: seq[PaymentRequest],
                      threadId: string,
                      startNewThread: bool,
                      newThreadName: string,
                      sendToken: string = "") =
  let token = if sendToken.len == 0: $genUUID() else: sendToken
  if sendToken.len == 0:
    self.resetLinkPreviews()
    self.composerSendTokens.incl(token)
  else:
    # Correlated text sends belong to a separate draft, not this composer.
    self.textSendTokens.incl(token)
  self.chatService.asyncSendChatMessage(self.chatId,
    msg,
    replyTo,
    contentType,
    preferredUsername,
    linkPreviews,
    paymentRequests,
    threadId = threadId,
    startNewThread = startNewThread,
    newThreadName = newThreadName,
    sendToken = token
  )

proc getLinkPreviewEnabled*(self: Controller): bool =
  return self.linkPreviewPersistentSetting == UrlUnfurlingMode.Enabled or self.linkPreviewCurrentMessageSetting == UrlUnfurlingMode.Enabled

proc shouldAskToEnableLinkPreview(self: Controller): bool =
  return self.linkPreviewPersistentSetting == UrlUnfurlingMode.AlwaysAsk and self.linkPreviewCurrentMessageSetting == UrlUnfurlingMode.AlwaysAsk

proc setText*(self: Controller, text: string, unfurlNewUrls: bool) =
  if text == "":
    self.resetLinkPreviews()
    self.delegate.setUrls(@[])
    return

  self.unfurlingPlanActiveRequestUnfurlAfter = unfurlNewUrls
  self.unfurlingPlanActiveRequest = self.messageService.asyncGetTextURLsToUnfurl(text)

proc handleUnfurlingPlan*(self: Controller, unfurlNewUrls: bool) =
  var allUrls = newSeq[string]() # Used for URLs syntax highlighting only
  var allAllowedUrls = newSeq[string]() # Used for LinkPreviewsModel to keep the urls order
  var statusAllowedUrls = newSeq[string]()
  var otherAllowedUrls = newSeq[string]()
  var askToEnableLinkPreview = false

  for metadata in self.unfurlingPlan.urls:
    allUrls.add(metadata.url)

    # Navigational links have no preview payload: keep them highlighted, don't unfurl.
    if isNavigationalLink(metadata.url):
      continue

    if metadata.permission == UrlUnfurlingForbiddenBySettings or
       metadata.permission == UrlUnfurlingNotSupported:
        continue

    if metadata.permission == UrlUnfurlingAskUser:
      if self.linkPreviewCurrentMessageSetting == UrlUnfurlingMode.AlwaysAsk:
        askToEnableLinkPreview = true
      else:
        otherAllowedUrls.add(metadata.url)
        allAllowedUrls.add(metadata.url)
      continue

    if allAllowedUrls.len == MESSAGE_LINK_PREVIEWS_LIMIT:
      continue

    # Split unfurling into 2 packs, which will be different RPCs.
    # In most cases we expect status links to ufurl immediately.
    # In future we could unfurl each link in a separate RPC,
    # this would give better UX, but might result in worse performance.
    if metadata.isStatusSharedUrl:
      statusAllowedUrls.add(metadata.url)
    else:
      otherAllowedUrls.add(metadata.url)

    allAllowedUrls.add(metadata.url)

  # Update UI
  self.delegate.setUrls(allUrls)
  self.delegate.setLinkPreviewUrls(allAllowedUrls)
  self.delegate.setAskToEnableLinkPreview(askToEnableLinkPreview)

  if not unfurlNewUrls:
    return

  self.asyncUnfurlUnknownUrls(statusAllowedUrls)
  self.asyncUnfurlUnknownUrls(otherAllowedUrls)

proc reloadUnfurlingPlan*(self: Controller) =
  self.setText(self.delegate.getPlainText(), true)

proc asyncUnfurlUrls(self: Controller, urls: seq[string]) =
  let requestUuid = self.messageService.asyncUnfurlUrls(urls)
  self.unfurlRequests.incl(requestUuid)
  self.linkPreviewCache.markAsRequested(urls)

proc asyncUnfurlUnknownUrls(self: Controller, urls: seq[string]) =
  let newUrls = self.linkPreviewCache.unknownUrls(urls)
  self.asyncUnfurlUrls(newUrls)

proc linkPreviewsFromCache*(self: Controller, urls: seq[string]): Table[string, LinkPreview] =
  return self.linkPreviewCache.linkPreviews(urls)

proc clearLinkPreviewCache*(self: Controller) =
  self.linkPreviewCache.clear()

proc onUrlsUnfurled(self: Controller, args: LinkPreviewDataArgs) =
  let urls = self.linkPreviewCache.add(args.linkPreviews)
  self.delegate.updateLinkPreviewsFromCache(urls)

proc loadLinkPreviews*(self: Controller, urls: seq[string]) =
  if self.getLinkPreviewEnabled():
    self.asyncUnfurlUrls(urls)

proc setLinkPreviewEnabled*(self: Controller, enabled: bool) =
  let mode = if enabled: UrlUnfurlingMode.Enabled else: UrlUnfurlingMode.Disabled
  discard self.settingsService.saveUrlUnfurlingMode(mode)

proc onUnfurlingModeChanged(self: Controller, value: UrlUnfurlingMode) =
  self.linkPreviewPersistentSetting = value
  self.reloadUnfurlingPlan()

proc getContactDetails*(self: Controller, contactId: string): ContactDetails =
  return self.contactService.getContactDetails(contactId)
