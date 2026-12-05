import nimqml, os, json, chronicles, results
from seaqt/qtimer import QTimer, create, setSingleShot, onTimeout, start, stop

import backend/general as status_general
import app/core/eventemitter
import app/core/signal_epoch
import app/core/tasks/[qt, threadpool]
import ../../../constants as app_constants
import ../../common/types
import status_go
import app/global/global_singleton

from app_service/service/activity_center/service import SIGNAL_ACTIVITY_CENTER_NOTIFICATIONS_RECEIVED, ActivityCenterNotificationsArgs
from app_service/service/activity_center/dto/notification import parseActivityCenterNotifications

import ../accounts/dto/accounts
import messenger_start

include async_tasks


logScope:
  topics = "general-app-service"

include ../../common/async_tasks

# seaqt never frees a slot closure, so the retry timer's slot reaches the service only
# through this owner, and deleting the service cuts it off.
type MessengerRetryOwner = ref object
  fire: proc()

# A proc of its own: the slot's environment holds only the owner, never the service.
proc onMessengerRetryTimeout(timer: QTimer, owner: MessengerRetryOwner) =
  timer.onTimeout(proc() {.closure, raises: [].} =
    if owner.fire.isNil:
      return
    try:
      owner.fire()
    except Exception as e:
      error "messenger start retry failed", msg = e.msg)

QtObject:
  type Service* = ref object of QObject
    events: EventEmitter
    threadpool: ThreadPool
    timeoutInMilliseconds: int
    messengerStart: MessengerStart
    messengerRetryTimer: QTimer
    messengerRetryOwner: MessengerRetryOwner

  proc delete*(self: Service)
  proc newService*(events: EventEmitter, threadpool: ThreadPool): Service =
    new(result, delete)
    result.QObject.setup
    result.events = events
    result.threadpool = threadpool

  proc init*(self: Service) =
    if not dirExists(app_constants.ROOTKEYSTOREDIR):
      createDir(app_constants.ROOTKEYSTOREDIR)

  proc stopMessengerRetry(self: Service) =
    if not self.messengerRetryTimer.h.isNil:
      self.messengerRetryTimer.stop()

  proc runMessengerStart(self: Service)

  # The session ended (its logout, also a failed one, or its activity stopped before the
  # logout): no retry of its messenger start runs.
  proc endMessengerStart*(self: Service) =
    self.messengerStart.loggedOut()
    self.stopMessengerRetry()

  proc scheduleMessengerRetry(self: Service, delayMs: int) =
    if self.messengerRetryTimer.h.isNil:
      self.messengerRetryTimer = QTimer.create()
      self.messengerRetryTimer.setSingleShot(true)
      let service = self
      let owner = MessengerRetryOwner(fire: proc() =
        if service.messengerStart.startRetry():
          service.runMessengerStart())
      self.messengerRetryOwner = owner
      self.messengerRetryTimer.onMessengerRetryTimeout(owner)
    info "retrying the messenger start", delayMs
    self.messengerRetryTimer.start(delayMs.cint)

  proc runMessengerStart(self: Service) =
    self.stopMessengerRetry()
    let arg = AsyncStartMessengerTaskArg(
      tptr: asyncStartMessengerTask,
      vptr: cast[uint](self.vptr),
      slot: "onAsyncStartMessengerDone",
      generation: self.messengerStart.generation,
    )
    try:
      self.threadpool.start(arg)
    except Exception as e:
      let retryDelayMs = self.messengerStart.startNotRun()
      if retryDelayMs > 0:
        self.scheduleMessengerRetry(retryDelayMs)
      raise e

  proc startMessenger*(self: Service) =
    if self.messengerStart.schedule():
      self.runMessengerStart()

  proc onAsyncStartMessengerDone(self: Service, response: string) {.slot.} =
    var startError = ""
    var generation = self.messengerStart.generation
    try:
      let rpcResponseObj = response.parseJson
      generation = rpcResponseObj{"generation"}.getInt(generation)
      if not self.messengerStart.isCurrent(generation):
        info "ignoring the messenger start of a session logged out since"
        return

      if rpcResponseObj{"error"}.kind != JNull and rpcResponseObj{"error"}.getStr != "":
        raise newException(CatchableError, rpcResponseObj{"error"}.getStr)

      let responseResult = rpcResponseObj{"response"}
      if not responseResult.isNil and responseResult.kind == JObject and
          responseResult.contains("activityCenterNotifications"):
        let notifications = JsonNode(%{"notifications": responseResult["activityCenterNotifications"]})
        let activityCenterNotificationsTuple = parseActivityCenterNotifications(notifications)
        self.events.emit(SIGNAL_ACTIVITY_CENTER_NOTIFICATIONS_RECEIVED,
          ActivityCenterNotificationsArgs(activityCenterNotifications: activityCenterNotificationsTuple[1]))
    except Exception as e:
      startError = e.msg
      error "error:", procName="startMessenger", errName = e.name, errDesription = startError
    let retry = self.messengerStart.startedByRetry()
    let retryDelayMs = self.messengerStart.done(generation, startError)
    if retryDelayMs > 0:
      self.scheduleMessengerRetry(retryDelayMs)
    self.events.emit(SIGNAL_MESSENGER_STARTED, MessengerStartedArgs(error: startError, retry: retry))

  proc logout*(self: Service): Result[void, string] =
    ## Logs the backend out, and accepts the signals of the backend session that starts
    ## with it (also when the logout failed after the backend had started it).
    let response = status_general.logout()
    if response.signalEpoch != NoEpoch:
      acceptSignalEpoch(response.signalEpoch)
    self.endMessengerStart()
    if response.error.len > 0:
      error "logout failed", errDescription=response.error
      return err(response.error)
    debug "logout succeeded", signalEpoch=response.signalEpoch
    ok()

  proc getWakuPeerCount*(self: Service): int =
    try:
      let response = status_general.wakuPeerCount()
      if response.result.kind != JObject:
        raise newException(RpcException, "unexpected wakuext_peers response")
      return response.result.len
    except Exception as e:
      error "error: ", procName="getWakuPeerCount", errName = e.name, errDesription = e.msg
      return -1

  proc getPasswordStrengthScore*(self: Service, password, userName: string): int =
    try:
      let response = status_general.getPasswordStrengthScore(password, @[userName])
      if(response.result.contains("error")):
        let errMsg = response.result["error"].getStr()
        error "error: ", methodName="getPasswordStrengthScore", errDesription = errMsg
        return

      return response.result["score"].getInt()
    except Exception as e:
      error "error: ", methodName="getPasswordStrengthScore", errName = e.name, errDesription = e.msg

  proc asyncImportLocalBackupFile*(self: Service, filePath: string) =
    let formattedFilePath = singletonInstance.utils.fromPathUri(filePath)
    let arg = AsyncImportLocalBackupFileTaskArg(
      tptr: asyncImportLocalBackupFileTask,
      vptr: cast[uint](self.vptr),
      slot: "onImportLocalBackupFileDone",
      filePath: formattedFilePath
    )
    self.threadpool.start(arg)

  proc onImportLocalBackupFileDone(self: Service, response: string) {.slot.} =
    try:
      let rpcResponseObj = response.parseJson

      if rpcResponseObj{"error"}.kind != JNull and rpcResponseObj{"error"}.getStr != "":
        raise newException(CatchableError, rpcResponseObj{"error"}.getStr)

      let responseObj = rpcResponseObj["response"].getStr.parseJson

      if (responseObj{"error"}.kind != JNull and responseObj{"error"}.getStr != ""):
        raise newException(CatchableError, responseObj["error"].getStr)

      self.events.emit(SIGNAL_LOCAL_BACKUP_IMPORT_COMPLETED, LocalBackupImportArg(error: ""))
    except Exception as e:
      error "error:", procName="asyncImportLocalBackupFile", errName = e.name, errDesription = e.msg
      self.events.emit(SIGNAL_LOCAL_BACKUP_IMPORT_COMPLETED, LocalBackupImportArg(error: e.msg))

  proc connectionChange*(self: Service, connectionType: string, isExpensive: bool) =
    when defined(android):
      # Connectivity is driven natively by StatusGoService on Android — see
      # mobile/android/qt6/.../ipc/StatusGoService.java. This QML path is a no-op.
      return
    try:
      let response = status_go.connectionChange($(%* {"type": connectionType, "expensive": isExpensive}))
      let rpcResponseObj = response.parseJson
      if rpcResponseObj{"error"}.kind != JNull and rpcResponseObj{"error"}.getStr != "":
          raise newException(CatchableError, rpcResponseObj{"error"}.getStr)
    except Exception as e:
      error "error:", procName="connectionChange", errName = e.name, errDesription = e.msg

  proc delete*(self: Service) =
    self.stopMessengerRetry()
    if not self.messengerRetryOwner.isNil:
      self.messengerRetryOwner.fire = nil
      self.messengerRetryOwner = nil
    self.messengerRetryTimer = QTimer()
    self.QObject.delete
