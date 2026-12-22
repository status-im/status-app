import std/[importutils, json, sets, tables, unittest]
import app/core/[eventemitter, unique_event_emitter]
import app/modules/main/chat_section/chat_content/input_area/controller as input_controller
import app/modules/main/chat_section/chat_content/input_area/io_interface as input_interface
import app/modules/main/chat_section/chat_content/input_area/view as input_view
import app/modules/main/chat_section/chat_content/input_area/link_preview_cache
import app/modules/main/chat_section/chat_content/input_area/preserved_properties
import app_service/service/chat/service as chat_service
import app_service/service/message/dto/[link_preview, payment_request]
import app/modules/shared_models/payment_request_model

privateAccess(input_controller.Controller)
privateAccess(input_view.View)

type Delegate = ref object of input_interface.AccessInterface
  sends: seq[(string, int, string)]
  paymentSends: seq[seq[PaymentRequest]]
  imageSends: seq[(string, string, string)]
  textThreadStarts: seq[(bool, string)]
  imageThreadStarts: seq[(bool, string)]
  completions: seq[(string, string)]
  composerCompletions: int

method sendChatMessage(self: Delegate, msg: string, replyTo: string, contentType: int,
    linkPreviews: seq[LinkPreview], paymentRequests: seq[PaymentRequest], startNewThread: bool,
    newThreadName: string, sendToken: string = "") =
  check replyTo == ""
  check linkPreviews.len == 0
  self.textThreadStarts.add((startNewThread, newThreadName))
  self.sends.add((msg, contentType, sendToken))
  self.paymentSends.add(paymentRequests)

method sendImages(self: Delegate, imagePathsJson: string, msg: string, replyTo: string,
    linkPreviews: seq[LinkPreview], paymentRequests: seq[PaymentRequest], sendToken: string = "",
    startNewThread = false, newThreadName = "") =
  check replyTo == ""
  check linkPreviews.len == 0
  self.imageSends.add((imagePathsJson, msg, sendToken))
  self.imageThreadStarts.add((startNewThread, newThreadName))
  self.paymentSends.add(paymentRequests)

method setText(self: Delegate, text: string, unfurlNewUrls: bool) =
  discard

method setLinkPreviewUrls(self: Delegate, urls: seq[string]) =
  discard

method setAskToEnableLinkPreview(self: Delegate, value: bool) =
  discard

method onTextMessageSent(self: Delegate, requestId, error: string) =
  self.completions.add((requestId, error))

method onComposerSendFinished(self: Delegate) =
  inc self.composerCompletions

suite "isolated text sends":
  test "preparing thread images keeps the original composer metadata":
    let delegate = Delegate()
    let view = input_view.newView(delegate)
    defer: view.delete()
    view.addPaymentRequest("0xoriginal", "1", "eth", "ETH", "")
    let request = view.captureImageSend(" Caption ", "", true, "Named thread")
    view.paymentRequestModel.clearItems()
    view.addPaymentRequest("0xnewDraft", "2", "eth", "ETH", "")

    let paths = $(%*["/a.png", "/b.png"])
    view.sendPreparedImages(request, paths)
    view.sendPreparedImages(request, paths)
    check delegate.imageSends == @[(paths, "Caption", "")]
    check delegate.imageThreadStarts == @[(true, "Named thread")]
    check delegate.paymentSends[0][0].receiver == "0xoriginal"
    check view.paymentRequestModel.getPaymentRequests()[0].receiver == "0xnewDraft"

  test "rejected thread images fall back to the caption and preserve its metadata":
    let delegate = Delegate()
    let view = input_view.newView(delegate)
    defer: view.delete()
    view.addPaymentRequest("0xoriginal", "1", "eth", "ETH", "")
    let request = view.captureImageSend("Caption", "", true, "Named thread")
    view.paymentRequestModel.clearItems()
    view.sendPreparedImages(request, "[]")
    check delegate.sends == @[("Caption", 1, "")]
    check delegate.textThreadStarts == @[(true, "Named thread")]
    check delegate.paymentSends[0][0].receiver == "0xoriginal"
    check delegate.imageSends.len == 0

    let imageOnly = view.captureImageSend(" ", "", true, "Image-only thread")
    view.sendPreparedImages(imageOnly, "[]")
    check delegate.sends.len == 1
    check delegate.imageSends == @[("[]", "", "")]
    check delegate.imageThreadStarts == @[(true, "Image-only thread")]

  test "text slot preserves the parent composer and rejects blank or uncorrelated sends":
    let delegate = Delegate()
    let view = input_view.newView(delegate)
    defer: view.delete()
    view.preservedProperties.setText("Unsent parent draft")
    check not view.sendTextMessage(" \n ", 1, "request")
    check not view.sendTextMessage("Reply", 1, "")
    check view.sendTextMessage("Reply", 1, "request")
    check delegate.sends == @[("Reply", 1, "request")]
    check view.preservedProperties.getText() == "Unsent parent draft"

  test "draft slot sends images and payment requests, never the composer's":
    let delegate = Delegate()
    let view = input_view.newView(delegate)
    defer: view.delete()
    view.addPaymentRequest("0xcomposer", "1", "eth", "ETH", "")
    let payment = $(%*[{"receiver": "0xabc", "amount": "100", "tokenKey": "usdc", "symbol": "USDC", "logoUri": "logo"}])
    check not view.sendDraftMessage("Reply", 1, "", "[]", "[]")
    check not view.sendDraftMessage(" ", 1, "empty", "[]", "[]")
    check not view.sendDraftMessage("Reply", 1, "bad-images", "not json", "[]")
    check not view.sendDraftMessage("Reply", 1, "bad-payments", "[]", "{}")
    check delegate.sends.len == 0 and delegate.imageSends.len == 0

    check view.sendDraftMessage("", 1, "payment-only", "[]", payment)
    check delegate.sends == @[("", 1, "payment-only")]
    check delegate.paymentSends[^1].len == 1
    check delegate.paymentSends[^1][0].receiver == "0xabc"
    check delegate.paymentSends[^1][0].tokenKey == "usdc"

    check view.sendDraftMessage(" Caption ", 1, "with-images", $(%*["/a.png", "/b.png"]), "[]")
    check delegate.imageSends == @[($(%*["/a.png", "/b.png"]), "Caption", "with-images")]
    check delegate.paymentSends[^1].len == 0
    check view.paymentRequestModel.getPaymentRequests().len == 1

  test "a draft split into image batches completes once, after the last batch":
    let events = createEventEmitter()
    let delegate = Delegate()
    let controller = input_controller.Controller(delegate: delegate, chatId: "chat",
      events: initUniqueUUIDEventEmitter(events))
    controller.init()
    defer: controller.delete()
    # Another batch in flight keeps these queued: only their bookkeeping is under test.
    controller.imageBatches.inFlight = "composer-batch"
    var paths: seq[string]
    for i in 0 ..< 7:
      paths.add("/image" & $i & ".png")
    controller.sendImages($(%paths), "Caption", "", "", @[], @[], "thread", sendToken = "request")
    check controller.composerSendTokens.len == 0
    check controller.draftImageBatches.len == 2
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "request-0", error: "Too large"))
    check delegate.completions.len == 0
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "request-1"))
    check delegate.completions == @[("request", "Too large")]
    check controller.draftImageSends.len == 0
    check delegate.composerCompletions == 0

  test "overflow images use the newly created thread and are dropped if creation fails":
    for succeeded in [true, false]:
      let events = createEventEmitter()
      let delegate = Delegate()
      let controller = input_controller.Controller(delegate: delegate, chatId: "chat",
        events: initUniqueUUIDEventEmitter(events), linkPreviewCache: newLinkPreiewCache())
      controller.init()
      defer: controller.delete()
      # Leave dispatch paused so the test can inspect the next payload.
      controller.imageBatches.inFlight = "paused"
      let paths = $(%*["1.png", "2.png", "3.png", "4.png", "5.png", "6.png", "7.png"])
      controller.sendImages(paths, "Caption", "", "", @[], @[], startNewThread = true,
        newThreadName = "Album")
      let root = controller.imageBatches.pending[0]
      let overflow = controller.imageBatches.pending[1]
      privateAccess(typeof(controller.imageBatchPayloads[root.token]))
      check controller.imageBatchPayloads[root.token].newThreadName == "Album"
      check controller.imageBatchPayloads[overflow.token].msg == ""

      controller.imageBatches.pending.delete(0)
      controller.pendingImageThreadRoot = root.token
      events.emit(chat_service.SIGNAL_SENDING_FINISHED, chat_service.SendingFinishedArgs(
        chatId: "chat", sendToken: root.token,
        createdThreadId: if succeeded: "created-thread" else: "",
        error: if succeeded: "" else: "Could not send"))

      if succeeded:
        check controller.imageBatchPayloads[overflow.token].threadId == "created-thread"
        check controller.imageBatches.pending.len == 1
      else:
        check controller.imageBatches.pending.len == 0
        check controller.composerSendTokens.len == 0
        check delegate.composerCompletions == 1

  test "only the matching request completes and duplicate results are ignored":
    let events = createEventEmitter()
    let delegate = Delegate()
    let controller = input_controller.Controller(delegate: delegate, chatId: "chat",
      events: initUniqueUUIDEventEmitter(events), textSendTokens: toHashSet(["request", "retry"]))
    controller.init()
    defer: controller.delete()
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "other-chat", sendToken: "request"))
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "other-request"))
    check delegate.completions.len == 0
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "request", error: "Offline"))
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "request"))
    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "retry"))
    check delegate.completions == @[("request", "Offline"), ("retry", "")]

  test "async persistence errors retain their chat and request correlation":
    let events = createEventEmitter()
    let service = chat_service.newService(events, nil, nil)
    var completions: seq[chat_service.SendingFinishedArgs]
    events.on(chat_service.SIGNAL_SENDING_FINISHED) do(args: Args):
      completions.add(chat_service.SendingFinishedArgs(args))
    service.onAsyncSendMessageDone($(%* {
      "chatId": "chat", "sendToken": "request", "error": "Persistence failed"
    }))
    check completions.len == 1
    check completions[0].chatId == "chat"
    check completions[0].sendToken == "request"
    check completions[0].error == "Persistence failed"

  test "partial thread album sends report the warning and retain the created thread":
    let events = createEventEmitter()
    let service = chat_service.newService(events, nil, nil)
    var warnings: seq[string]
    var completions: seq[chat_service.SendingFinishedArgs]
    events.on(chat_service.SIGNAL_SENDING_FAILED) do(args: Args):
      warnings.add(chat_service.MessageSendingFailure(args).error)
    events.on(chat_service.SIGNAL_SENDING_FINISHED) do(args: Args):
      completions.add(chat_service.SendingFinishedArgs(args))
    service.onAsyncSendImagesDone($(%* {
      "chatId": "chat", "sendToken": "request", "startNewThread": true,
      "response": {"result": {
        "chats": [{"id": "chat"}],
        "messages": [{"id": "root", "chatId": "chat", "contentType": 7}],
        "threads": [{"threadId": "root", "parentMessageId": "root", "chatId": "chat"}],
        "threadAlbumFailedImages": 1
      }}
    }))
    check warnings == @["Thread created, but some images could not be sent"]
    require completions.len == 1
    check completions[0].createdThreadId == "root"
    check completions[0].error == ""

  test "overlapping channel and thread sends only release their own composer":
    let events = createEventEmitter()
    let service = chat_service.newService(events, nil, nil)
    let channel = Delegate()
    let thread = Delegate()
    let channelController = input_controller.Controller(delegate: channel, chatId: "chat",
      events: initUniqueUUIDEventEmitter(events), composerSendTokens: toHashSet(["channel-send"]))
    let threadController = input_controller.Controller(delegate: thread, chatId: "chat",
      events: initUniqueUUIDEventEmitter(events), composerSendTokens: toHashSet(["thread-send"]),
      textSendTokens: toHashSet(["independent"]))
    channelController.init()
    threadController.init()
    defer:
      channelController.delete()
      threadController.delete()

    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", threadId: "thread", sendToken: "independent"))
    check thread.completions == @[("independent", "")]
    check channel.composerCompletions == 0
    check thread.composerCompletions == 0

    service.onAsyncSendMessageDone($(%* {
      "chatId": "chat", "threadId": "thread", "sendToken": "thread-send", "error": "Offline"
    }))
    check thread.composerCompletions == 1
    check channel.composerCompletions == 0

    events.emit(chat_service.SIGNAL_SENDING_FINISHED,
      chat_service.SendingFinishedArgs(chatId: "chat", sendToken: "channel-send"))
    check channel.composerCompletions == 1
    check thread.composerCompletions == 1
