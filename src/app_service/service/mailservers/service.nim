import nimqml, tables, json, sequtils, strutils, system, chronicles

import ../../../app/core/signals/types
import ../../../app/core/[main]
import ../../../app/core/tasks/[qt, threadpool]
import ../../../backend/mailservers as status_mailservers

logScope:
  topics = "mailservers-service"

type
  MailserverSyncedArgs* = ref object of Args
    chatId*: string
    syncedFrom*: int64

  FillGapsTaskArg* = ref object of QObjectTaskArg
    chatId*: string
    messageIds*: seq[string]

# Signals which may be emitted by this service:
const SIGNAL_MAILSERVER_SYNCED* = "mailserverSynced"
const SIGNAL_MAILSERVER_HISTORY_REQUEST_STARTED* = "historyRequestStarted"
const SIGNAL_MAILSERVER_HISTORY_REQUEST_COMPLETED* = "historyRequestCompleted"

proc fillGapsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[FillGapsTaskArg](argEncoded)
  try:
    info "Requesting fill gaps", chatId=arg.chatId, messageIds=arg.messageIds
    discard status_mailservers.fillGaps(arg.chatId, arg.messageIds)
  except Exception as e:
    warn "Could not fill gaps due to error", errDescription=e.msg

QtObject:
  type Service* = ref object of QObject
    events: EventEmitter
    threadpool: ThreadPool

  # Forward declaration:
  proc doConnect(self: Service)

  proc delete*(self: Service)
  proc newService*(events: EventEmitter, threadpool: ThreadPool): Service =
    new(result, delete)
    result.QObject.setup
    result.events = events
    result.threadpool = threadpool

  proc init*(self: Service) =
    self.doConnect()

  proc fillGaps*(self: Service, chatId: string, messageId: string) =
    let arg = FillGapsTaskArg(
      tptr: fillGapsTask,
      vptr: cast[uint](self.vptr),
      chatId: chatId,
      messageIds: @[messageId]
    )
    self.threadpool.start(arg)

  proc doConnect(self: Service) =
    self.events.on(SignalType.HistoryRequestStarted.event) do(e: Args):
      let h = HistoryRequestStartedSignal(e)
      info "history request started", numBatches=h.numBatches
      self.events.emit(SIGNAL_MAILSERVER_HISTORY_REQUEST_STARTED, Args())

    self.events.on(SignalType.HistoryRequestCompleted.event) do(e: Args):
      let h = HistoryRequestCompletedSignal(e)
      info "history request completed"
      self.events.emit(SIGNAL_MAILSERVER_HISTORY_REQUEST_COMPLETED, Args())

  proc delete*(self: Service) =
    self.QObject.delete

