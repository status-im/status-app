import
  std/[os, json, math, strformat, strutils, times],
  nimqml,
  chronicles,
  nimcrypto/keccak,
  regex

import status_go
import results
import std/atomics
import app/core/main
import constants as main_constants
import statusq_bridge
import app/core/signal_handler
import app/core/custom_urls/url_scheme_event
import app/core/intake/launch_args
import app/core/intake/pending_intake_slot
import app/core/prepared_attachments
import app/global/single_instance
import app/global/qr_camera_frames
import qtcamera/qml as qtcamera_qml
import qrscan/qml as qrscan_qml

when not defined(android):
  import app/core/connectivity_monitor

when defined(ios):
  import app/core/services_pause_bridge
  import backend/pausable_services as backend_pausable_services

import seaqt/qguiapplication
import seaqt/qsslconfiguration
import seaqt/qsslcertificate

when defined(qmldebug):
  import seaqt/qqmldebuggingenabler

import app/global/global_singleton
import app/global/app_lifecycle
import app/global/log_cleanup
import app/global/log_cleanup_tasks
import app/boot/app_controller
import app/boot/session_host
import app/core/keycard_epoch
import app/boot/session_view
import app/boot/app_sessions
import app/core/custom_urls/urls_manager

featureGuard KEYCARD_ENABLED:
  import keycard_go

when defined(macosx) and defined(arm64):
  import posix

when defined(useSimulatedKeycard):
  import app_service/service/keycardV2/test_controller
  var keycardTestControllerInstance: KeycardTestController

when defined(windows):
    {.link: "../status.o".}

when defined(ios):
  # nim-seaqt's QGuiApplication/QCoreApplication constructors call
  # commandLineParams() to synthesise Qt's argv. On a --app:staticlib build
  # (iOS) Nim's std/cmdline still compiles paramStr/paramCount, which reference
  # the runtime globals `cmdCount`/`cmdLine`. Those are normally emitted by the
  # C main() Nim generates for executables — but a staticlib has no main(), so
  # the symbols are undefined at the final Xcode link. Define them here (empty:
  # an iOS app has no meaningful argv). Android (--app:lib) doesn't hit this:
  # std/cmdline suppresses that branch for appType == "lib".
  {.emit: """/*INCLUDESECTION*/
int cmdCount = 0;
char** cmdLine = 0;
""".}

when defined(USE_QML_SERVER):
  # get the host OS and localhost IP
  # the host OS is the OS that compiles the app, not the OS that runs the app
  const USE_QML_SERVER{.strdefine.} = "8081"
  const isWindows = gorgeEx("wmic os get Caption").exitCode == 0
  const isMacOS = gorge("sw_vers -productName") == "macOS"
  const localhost = staticExec(
    when isWindows:
      "powershell -Command \"(Get-NetIPAddress -AddressFamily IPv4 -InterfaceAlias (Get-NetConnectionProfile).InterfaceAlias | Where-Object { $_.IPAddress -notlike '169.*' } | Select-Object -First 1).IPAddress\""
    elif isMacOS:
      "ipconfig getifaddr en0"
    else:
      "hostname -I | cut -d' ' -f1"
  ).strip()

  const remoteImportPath = "http://" & localhost & ":" & USE_QML_SERVER

logScope:
  topics = "status-app"

# The process-lifetime SessionHost receives the status-go and keycard callbacks and
# forwards them to the current app session.
var sessionHostQObjPointer: Atomic[pointer]

proc isExperimental(): string =
  result = if getEnv("EXPERIMENTAL") == "1": "1" else: "0" # value explicity passed to avoid trusting input

# STATUS_PPROF=1 serves net/http/pprof on 127.0.0.1:6060, any other value is the address.
# On Android it runs in the :statusgo process; status-go rejects non-loopback addresses.
proc startPprofFromEnv() =
  let value = getEnv("STATUS_PPROF")
  if value.len == 0:
    return
  let address = if value == "1": "127.0.0.1:6060" else: value
  let response = status_go.startPprof(address)
  try:
    let err = parseJson(response){"error"}.getStr
    if err.len == 0:
      info "pprof listening", address
    else:
      error "pprof failed to start", address, err
  except CatchableError as e:
    error "pprof failed to start", address, response, err = e.msg

proc determineResourcePath(): string =
  result = if defined(windows) and defined(production): "/../resources/resources.rcc" else: "/../resources.rcc"

proc determineLaunchUris(launchDir: string): seq[string] =
  launchUris(OPENURI, LAUNCH_ARGS, launchDir)

proc determineStatusAppIconPath(): string =
  if main_constants.IS_MACOS or defined(windows):
    return "" # not used in macOS and Windows

  # update the linux icon
  if defined(production):
    return "/../status.png"

  return "/../status-dev.png"

proc prepareLogging() =
  for output in defaultChroniclesStream.outputs.fields():
    when output is FileOutput:
      let formattedDate = now().format("yyyyMMdd'_'HHmmss")
      let logFile = fmt"app_{formattedDate}.log"
      discard output.open(LOGDIR & logFile, fmAppend)

  setLogLevel(main_constants.defaultLogLevel())

proc setupRemoteSignalsHandling() =
  # Please note that this must use the `cdecl` calling convention because
  # it will be passed as a regular C function to statusgo_backend. This means that
  # we cannot capture any local variables here (we must rely on globals)
  var callbackStatusGo: status_go.SignalCallback = proc(p0: cstring) {.cdecl.} =
    if isShuttingDown(): return
    let host = sessionHostQObjPointer.load()
    if host != nil:
      signal_handler(host, p0, "receiveSignal")
  status_go.setSignalEventCallback(callbackStatusGo)

  featureGuard KEYCARD_ENABLED:
    var callbackKeycardGo: keycard_go.KeycardSignalCallback = proc(p0: cstring) {.cdecl.} =
      if isShuttingDown():
        return
      when defined(useSimulatedKeycard):
        if test_controller.shouldIgnoreKeycardLibSignals():
          return

      let host = sessionHostQObjPointer.load()
      if host != nil:
        deliverKeycardSignal(host, p0)

    keycard_go.setSignalEventCallback(callbackKeycardGo)

proc ensureDirectories*(dataDir, tmpDir, logDir: string) =
  createDir(dataDir)
  createDir(tmpDir)
  createDir(logDir)

proc logHandlerCallback(messageType: cint, message: cstring, category: cstring, file: cstring, function: cstring, line: cint) {.cdecl, exportc.} =
  # Initialize Nim GC stack bottom for foreign threads
  # https://status-im.github.io/nim-style-guide/interop.html#calling-nim-code-from-other-languages
  when declared(setupForeignThreadGc):
    setupForeignThreadGc()
  when declared(nimGC_setStackBottom):
    var locals {.volatile, noinit.}: pointer
    locals = addr(locals)
    nimGC_setStackBottom(locals)

  var text = $message
  let fileString = $file

  if fileString != "" and text.startsWith(fileString):
    text = text[fileString.len..^1]              # Remove filepath
    text = text.replace(re2"[:0-9]+:\s*", "")  # Remove line, column, colons and space separator

  logScope:
    chroniclesLineNumbers = false
    topics = "qt"
    category = $category
    file = fileString & ":" & $line
    text

  case int(messageType):
    of 0: # QtDebugMsg
      debug "qt message"
    of 1: # QtWarningMsg
      warn "qt warning"
    of 2: # QtCriticalMsg
      error "qt error"
    of 3: # QtFatalMsg
      fatal "qt fatal error"
    of 4: # QtInfoMsg
      info "qt message"
    else:
      warn "qt message of unknown type", messageType = int(messageType)

proc enableHDPI(uiScaleFilePath: string) =
  const scaleEnvVar = "QT_SCALE_FACTOR"
  # Mirrors the QT_SCALE_FACTOR value we set ourselves. SystemUtils.restartApplication()
  # relaunches the app with the current process environment, so without this marker the
  # relaunched instance would mistake our previous value for a user-provided override and
  # ignore the freshly saved 'ui-scale' file (#23052)
  const appliedScaleEnvVar = "STATUS_APPLIED_QT_SCALE_FACTOR"

  let inheritedScale = getEnv(appliedScaleEnvVar)
  if inheritedScale != "":
    delEnv(appliedScaleEnvVar)
    if getEnv(scaleEnvVar) == inheritedScale:
      delEnv(scaleEnvVar)

  # Equivalent to qEnvironmentVariableIsSet
  if getEnv(scaleEnvVar) != "":
    echo "[Warning] ", scaleEnvVar, " already set, will NOT enable custom Status scaling"
    return

  if fileExists(uiScaleFilePath):
    # Reads the file and strips any trailing/leading whitespace (like newlines)
    let scaleStr = readFile(uiScaleFilePath).strip()

    if scaleStr.len == 0:
      echo "[Debug] Resetting UI scale factor back to OS defaults"
      return

    try:
      var scale = parseFloat(scaleStr)
      scale = clamp(scale, 0.75, 1.5)
      echo "[Debug] Setting custom UI scale to ", scale
      let scaleValue = formatFloat(scale, ffDecimal, precision = 2)
      putEnv(scaleEnvVar, scaleValue)
      putEnv(appliedScaleEnvVar, scaleValue)

    except ValueError:
      warn "Error parsing 'ui-scale' file contents, not a float"
      discard

proc mainProc() =

  when defined(macosx) and defined(arm64):
    var signalStack: cstring = cast[cstring](allocShared(SIGSTKSZ))
    var ss: ptr Stack = cast[ptr Stack](allocShared0(sizeof(Stack)))
    var ss2: ptr Stack = nil
    ss.ss_sp = signalStack
    ss.ss_flags = 0
    ss.ss_size = SIGSTKSZ
    if sigaltstack(ss[], ss2[]) < 0:
        echo("sigaltstack error!")
        quit()

    var sa: ptr Sigaction = cast[ptr Sigaction](allocShared0(sizeof(Sigaction)))
    var sa2: Sigaction

    sa.sa_handler = SIG_DFL
    sa.sa_flags = SA_ONSTACK

    if sigaction(SIGURG, sa[], addr sa2) < 0:
        echo("sigaction error!")
        quit()

  # A relative path on the command line is relative to where Status was started.
  let launchDir = getCurrentDir()
  if main_constants.IS_MACOS and defined(production):
    setCurrentDir(getAppDir())

  ensureDirectories(DATADIR, TMPDIR, LOGDIR)

  let logCleanupProcessStartedAt = getTime()
  initializeLogCleanup(logCleanupProcessStartedAt)

  # Move log files from the status-go data dir to the logs dir, before status-go opens any of
  # them. On Android status-go runs in a separate long-lived process that may still be writing
  # its live (canonical-named) log files, so those are left in place there (handled by the
  # StatusGoRunsOutOfProcess-based default).
  discard migrateLegacyLogFiles(STATUSGODIR, LOGDIR, logCleanupProcessStartedAt)

  # Open the log file and set the log level before any subsystem starts logging.
  # On iOS the stdout sink is disabled (no valid stdout FILE*), so logs go to the
  # file sink only; opening it here guarantees every startup log has a valid sink
  # instead of lazily opening a default path mid-init.
  prepareLogging()

  let isExperimental = isExperimental()
  let resourcesPath = determineResourcePath()
  let launchUris = determineLaunchUris(launchDir)
  let statusAppIconPath = determineStatusAppIconPath()

  # setup (a smaller) QSG atlas size on mobile
  when defined(ios) or defined(android):
    const MobileQsgAtlasSize = "1024"
    if not existsEnv("QSG_ATLAS_WIDTH"):
      putEnv("QSG_ATLAS_WIDTH", MobileQsgAtlasSize)
    if not existsEnv("QSG_ATLAS_HEIGHT"):
      putEnv("QSG_ATLAS_HEIGHT", MobileQsgAtlasSize)

  # Qt 6.12 replays a held finger as a mouse hover every 100 ms, raising hover-only UI on
  # long-press (https://github.com/alexjba/qtbug-touch-frame-sync-hover). Without a mouse the
  # frame-synchronous hover is not needed; with one, 0 keeps the Qt 6.11 behaviour of
  # replaying only when the scene changed, so content scrolled under the cursor still hovers.
  if not existsEnv("QT_QUICK_FRAME_SYNCHRONOUS_HOVER_INTERVAL"):
    when defined(ios) or defined(android):
      putEnv("QT_QUICK_FRAME_SYNCHRONOUS_HOVER_INTERVAL", "-1")
    else:
      putEnv("QT_QUICK_FRAME_SYNCHRONOUS_HOVER_INTERVAL", "0")

  # The QtQuick Controls style is left to the platform on purpose (pinning one blocks the
  # native context menu on iOS), so on macOS/Windows/iOS a native style is active. StatusQ
  # controls customize background/contentItem and set their own paddings, which native
  # styles warn about on every instance even though the customization is applied.
  if not existsEnv("QT_QUICK_CONTROLS_IGNORE_CUSTOMIZATION_WARNINGS"):
    putEnv("QT_QUICK_CONTROLS_IGNORE_CUSTOMIZATION_WARNINGS", "1")

  # Required by the WalletConnectSDK view right after creating the QGuiApplication instance
  statusq_initializeWebEngine()

  # Enable HDPI (replaces dos_qguiapplication_enable_hdpi)
  let uiScaleFilePath = joinPath(DATADIR, "ui-scale")
  enableHDPI(uiScaleFilePath)

  # Enable threaded renderer (replaces dos_qguiapplication_try_enable_threaded_renderer)
  if not existsEnv("QSG_RENDER_LOOP"):
    putEnv("QSG_RENDER_LOOP", "threaded")

  # Install self-signed certificate (replaces dos_add_self_signed_certificate)
  let imageCert = imageServerTLSCert()
  block:
    var defaultConfig = QSslConfiguration.defaultConfiguration()
    var certList = defaultConfig.caCertificates()
    # fromData with no format arg defaults to QSsl::Pem (same as the original dos_add_self_signed_certificate)
    var newCerts = QSslCertificate.fromData(
      imageCert.toOpenArrayByte(0, imageCert.len - 1))
    for c in newCerts.mitems:
      certList.add(move(c))
    # On Android the default CA list already holds the system CAs (no on-demand loading)
    when not defined(android):
      var sysCerts = QSslConfiguration.systemCaCertificates()
      for c in sysCerts.mitems:
        certList.add(move(c))
    defaultConfig.setCaCertificates(certList)
    QSslConfiguration.setDefaultConfiguration(defaultConfig)

  # static qApp setup
  QCoreApplication.setApplicationName("Status Desktop")
  QCoreApplication.setOrganizationName("Status")
  QCoreApplication.setOrganizationDomain("status.app")
  QCoreApplication.setApplicationVersion(APP_VERSION)
  # The .desktop entry this window belongs to: Flatpak's app id, else the
  # entry the AppImage installs.
  QGuiApplication.setDesktopFileName(getEnv("FLATPAK_ID", "nim-status"))

  let app = newQGuiApplication()
  singletonInstance.setApplication(app)

  # The only hook every exit path reaches
  QCoreApplication.instance().onAboutToQuit(proc() =
    markShuttingDown()

    when defined(ios) or defined(android):
      # Returning from exec() would unwind main() into the ORC teardown that mobile
      # otherwise refuses. Reached by QML's Qt.exit(), and on iOS also by
      # UIApplicationWillTerminateNotification, which Qt answers with qApp->exit().
      # Qt for Android finishes the activity only after main() returns, so a teardown
      # waiting for a background task leaves an empty screen, its window already gone.
      info "termination requested, leaving without teardown"
      tryTerminateWithoutCascade()
  )

  when defined(qmldebug):
    const qmlDebugPort {.intdefine: "qmlDebugPort".} = 49152
    discard QQmlDebuggingEnabler.startTcpDebugServer(qmlDebugPort.cint,
      QQmlDebuggingEnablerStartModeEnum.WaitForClient)

  let singleInstance = newSingleInstance(($keccak256.digest(DATADIR))[0..31], launchUris)
  let urlSchemeEvent = newUrlSchemeEvent()
  urlSchemeEvent.setInstance()
  # App Group hand-off slot written by the iOS share extension; the dir is
  # empty (slot inactive) on platforms without an App Group container.
  let pendingIntakeSlot = newPendingIntakeSlot($statusq_shareintake_pending_dir())
  # init url manager before app controller; the manager also sweeps stale
  # extension-made image copies from the App Group share-intake cache (keeping
  # the copies the still-pending slot payload references).
  # Process lifetime: an intake that arrives while no session is ready (signed out)
  # waits for the next one.
  let urlsManager = newUrlsManager(nil, urlSchemeEvent, singleInstance, launchUris,
    pendingIntakeSlot, $statusq_shareintake_cache_dir())
  # The image send deletes the prepared Attachments it carried once sent.
  setPreparedAttachmentsDir($statusq_prepared_attachments_dir())

  when defined(ios):
    # iOS runs status-go in-process, so the app lifecycle must drive the
    # pausable services itself: backgrounding pauses them, foregrounding
    # resumes them — which rebinds the media server iOS kills during
    # suspension and re-emits mediaserver.started (the media-URL refresh).
    # Android's service process drives this from binder visibility instead;
    # desktop apps are never suspended.
    let servicesPauseBridge = newServicesPauseBridge(urlSchemeEvent,
      PausableServicesCalls(
        pausableServiceNames: backend_pausable_services.pausableServiceNames,
        pauseServices: backend_pausable_services.pauseServices,
        resumeServices: backend_pausable_services.resumeServices))

  let sessionHost = newSessionHost()
  let signalEpochRead = sessionHost.readBackendSignalEpoch()
  if signalEpochRead.isErr:
    # SessionHost then adopts the epoch of the first stamped signal.
    error "reading the backend signal epoch failed", error = signalEpochRead.error
  let sessions = newAppSessions(sessionHost, urlsManager)
  sessions.startFirstSession()
  scheduleStartupLogCleanup(sessions.current.foundation.threadpool, LOGDIR, STATUSGODIR,
    logCleanupProcessStartedAt)

  let isProductionQVariant = newQVariant(if defined(production): true else: false)
  let isExperimentalQVariant = newQVariant(isExperimental)
  let sessionViewQVariant = newQVariant(sessions.view)
  # Process-lifetime: the window uses them also while no session is loaded.
  let localAppSettingsQVariant = newQVariant(singletonInstance.localAppSettings)
  let globalUtilsQVariant = newQVariant(singletonInstance.utils)

  QResource.registerResource(app.applicationDirPath & resourcesPath)

  if not main_constants.IS_MACOS:
    app.icon(app.applicationDirPath & statusAppIconPath)

  statusq_installMessageHandler(logHandlerCallback)

  when defined(USE_QML_SERVER):
    echo "Setting remote import path: ", remoteImportPath
    singletonInstance.engine.addImportPath(remoteImportPath);
  else:
    singletonInstance.engine.addImportPath("qrc:/")
    singletonInstance.engine.addImportPath("qrc:/./imports")
    singletonInstance.engine.addImportPath("qrc:/./app");

  statusq_setupNetworkAccessManagerFactory(singletonInstance.engine.vptr, (TMPDIR & "netcache").cstring, NETWORK_DISK_CACHE_SIZE)
  # Async section loads (Loader asynchronous:true) finish several times faster
  # than with the render-loop-driven default incubation budget. Each event-loop
  # tick incubates for up to a 12ms budget with a 2ms pause between ticks, so
  # input stays under ~12ms of added latency and the render loop gets sync
  # windows. The first 300ms of every burst — and any window bracketed by the
  # chrome's panel-switch signals (StatusQ.IncubationHints) — incubate gently
  # so slide animations stay fluid.
  statusq_installBoostedIncubationController(singletonInstance.engine.vptr, 12, 300, 2)
  when defined(android):
    # A backgrounded Android window stays visible, so Qt would keep its scene
    # graph and GL context (and the driver's pools) for as long as it lives.
    statusq_installBackgroundGraphicsRelease()
  singletonInstance.engine.setRootContextProperty("uiScaleFilePath", newQVariant(uiScaleFilePath))
  singletonInstance.engine.setRootContextProperty("singleInstance", newQVariant(singleInstance))
  singletonInstance.engine.setRootContextProperty("isExperimental", isExperimentalQVariant)
  singletonInstance.engine.setRootContextProperty("fleetSelectionEnabled", newQVariant(FLEET_SELECTION_ENABLED))
  singletonInstance.engine.setRootContextProperty("sessionView", sessionViewQVariant)
  singletonInstance.engine.setRootContextProperty("localAppSettings", localAppSettingsQVariant)
  singletonInstance.engine.setRootContextProperty("globalUtils", globalUtilsQVariant)
  singletonInstance.engine.setRootContextProperty("production", isProductionQVariant)

  # Ensure we have the featureFlags instance available from the start
  singletonInstance.engine.setRootContextProperty("featureFlagsRootContextProperty", newQVariant(singletonInstance.featureFlags()))

  when defined(useSimulatedKeycard):
    keycardTestControllerInstance = newKeycardTestController()
    singletonInstance.engine.setRootContextProperty("keycardTestController", newQVariant(keycardTestControllerInstance))

  statusq_registerQmlTypes()
  # Camera access/frames (NimQtCamera) and QR decoding (NimQrScan) QML modules.
  qtcamera_qml.installOnEngine(singletonInstance.engine.vptr)
  qrscan_qml.installOnEngine(singletonInstance.engine.vptr, cameraFrames())

  when defined(monitoring):
    statusq_registerMonitoringType()
    statusq_initializeMonitoring(singletonInstance.engine.vptr)

  app.installEventFilter(urlSchemeEvent)

  defer:
    info "shutting down..."
    sessionHostQObjPointer.store(nil)
    sessionHost.detachSession()
    isProductionQVariant.delete()
    isExperimentalQVariant.delete()
    sessionViewQVariant.delete()
    localAppSettingsQVariant.delete()
    globalUtilsQVariant.delete()

    # The QML engine (and the process singletons) go first, then the session's objects
    # it showed: the session drains its work, then logs the backend out unless an ended
    # session already did.
    singletonInstance.delete
    sessions.delete()
    urlsManager.delete()
    when defined(ios):
      servicesPauseBridge.delete()
    sessionHost.delete()
    singleInstance.delete()
    app.delete()

  featureGuard SINGLE_STATUS_INSTANCE_ENABLED:
    # Checks below must be always after "defer", in case anything fails destructors will freed a memory.
    if singleInstance.secondInstance():
      info "Terminating the app as the second instance"
      quit()

  # We need this global variable in order to be able to access the application
  # from the non-closure callbacks passed to `setSignalEventCallback`
  sessionHostQObjPointer.store(cast[pointer](sessionHost.vptr))

  setupRemoteSignalsHandling()

  when not defined(android):
    # Process lifetime; status-go keeps the state for the node it starts later.
    discard startConnectivityMonitor()

  startPprofFromEnv()

  info "app info", version=APP_VERSION, commit=GIT_COMMIT, currentDateTime=now()

  info "starting application controller..."
  sessions.runFirstSession()

  info "starting application..."
  app.exec()

when isMainModule:
  mainProc()
