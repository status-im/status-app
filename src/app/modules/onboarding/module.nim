import nimqml, chronicles, json, strutils, sequtils, sets, options, results
import std/sysrand, stew/byteutils
from seaqt/qtimer import QTimer, create, setInterval, setSingleShot, start, stop, isActive
from seaqt/qobject as seaqt_qobject import nil

import io_interface, states, startup_login
import view, controller
import app/modules/shared_modules/keycard_management/module as keycard_management_module

import app/global/feature_flags
import app/global/global_singleton
import app/core/eventemitter
import app/core/session_timer
import app_service/common/account_constants
import app_service/service/general/service as general_service
import app_service/service/accounts/service as accounts_service
from app_service/service/accounts/dto/accounts import LoginStateDto
import app_service/service/wallet_account/service as wallet_account_service
import app_service/service/devices/service as devices_service
import app_service/service/keycardV2/service as keycard_serviceV2
from app_service/service/settings/dto/settings import SettingsDto
from app_service/service/accounts/dto/accounts import AccountDto
from app_service/service/keycardV2/dto import KeycardEventDto, KeycardExportedKeysDto, KeycardState, toKeycardExportedKeysDto
import app/modules/onboarding/post_onboarding/[keycard_replacement_task, keycard_convert_account, save_biometrics_task, save_stay_logged_in_task, local_backup_task]

import models/login_account_item as login_acc_item
import zero_onboarded_accounts

export io_interface, states

logScope:
  topics = "onboarding-module"

const IS_MOBILE = defined(ios) or defined(android)
const LOGIN_RECHECK_INTERVAL_MS = 10_000
const LOGIN_SHORT_RECHECK_MS = 1_000

type
  IgnoredNodeLogin = tuple[loginSeq: uint64, err: string, account: AccountDto, settings: SettingsDto]

  Module*[T: io_interface.DelegateInterface] = ref object of io_interface.AccessInterface
    delegate: T
    view: View
    viewVariant: QVariant
    controller: Controller
    localPairingStatus: LocalPairingStatus
    loginFlow: LoginMethod
    sessionFlow: SessionFlow
    exportedKeys: KeycardExportedKeysDto
    postOnboardingTasks: seq[PostOnboardingTask]
    postLoginTasks: PostLoginTasks
    accountsService: accounts_service.Service
    generalService: general_service.Service
    startupLogin: StartupLogin
    # The last node.login that wasn't the UI's: a login adopted after it arrived replays it.
    ignoredNodeLogin: Option[IgnoredNodeLogin]
    # While a login the UI didn't start is waited for: re-reads the login state.
    loginRecheckTimer: QTimer
    # A gate wait began: one re-check shortly (no node.stopped comes if no node ran).
    shortRecheckTimer: QTimer
    # The last login request, re-sent once if it was refused while a logged-out login
    # still tore down.
    heldLoginRequest: proc() {.closure.}
    # The profile of the completed local pairing whose login request is being made.
    pairingLoginKeyUid: string
    # Profiles on the login screen; any other one logging in is new on this device.
    listedKeyUids: Option[HashSet[string]]
    zeroOnboardedKeyUid: string
    zeroOnboardingAllowed: bool
    # Seen at load: nothing is fetched once logged in, which would re-initialise status-go
    zeroOnboardedAtLoad: seq[string]
    tmpKeyUid: string # TODO: remove this, once we switch fully to new keycard approach
    keycardModule: keycard_management_module.Module[Module[T]]
    events: EventEmitter
    keycardServiceV2: keycard_serviceV2.Service

# The flow of the latest request
template onboardingFlow[T](self: Module[T]): OnboardingFlow =
  self.sessionFlow.requested

proc newModule*[T](
    delegate: T,
    events: EventEmitter,
    generalService: general_service.Service,
    accountsService: accounts_service.Service,
    walletAccountService: wallet_account_service.Service,
    devicesService: devices_service.Service,
    keycardServiceV2: keycard_serviceV2.Service,
  ): Module[T] =
  result = Module[T]()
  result.delegate = delegate
  result.view = view.newView(result)
  result.viewVariant = newQVariant(result.view)
  result.onboardingFlow = OnboardingFlow.Unknown
  result.loginFlow = LoginMethod.Unknown
  result.postOnboardingTasks = newSeq[PostOnboardingTask]()
  result.postLoginTasks = newPostLoginTasks()
  result.accountsService = accountsService
  result.generalService = generalService
  result.events = events
  result.keycardServiceV2 = keycardServiceV2
  result.controller = controller.newController(
    result,
    events,
    generalService,
    accountsService,
    walletAccountService,
    devicesService,
    keycardServiceV2,
  )

{.push warning[Deprecated]: off.}

# Forward declarations (needed because some methods call procs defined later).
proc finishAppLoading2*[T](self: Module[T])
proc recheckWaitingLogin[T](self: Module[T])
proc handleLoginRequestFailed[T](self: Module[T], error: string): LoginAdoption
proc sendLoginRequest[T](self: Module[T], keyUid: string, loginFlow: int, dataJson: string,
  continued: bool)

# Deleted, not only stopped: its slot closure holds the module. Later: it may be the
# timer's own timeout running.
proc deleteTimer(timerField: var QTimer) =
  if timerField.h.isNil:
    return
  var timer = move(timerField)
  timer.stop()
  timer.owned = false
  seaqt_qobject.deleteLater(seaqt_qobject.QObject(h: timer.h))

proc stopLoginRecheck[T](self: Module[T]) =
  deleteTimer(self.loginRecheckTimer)
  deleteTimer(self.shortRecheckTimer)

# The held request may hold a secret: dropped as soon as it settled.
proc releaseHeldRequest[T](self: Module[T]) =
  if not self.startupLogin.holdsRequest:
    self.heldLoginRequest = nil

proc loginRequestFailedEarly[T](self: Module[T]) =
  self.startupLogin.requestFailed()
  self.releaseHeldRequest()

proc updateLoginRecheck[T](self: Module[T]) =
  if not self.startupLogin.needsRecheck:
    self.stopLoginRecheck()
    return
  if self.loginRecheckTimer.h.isNil:
    self.loginRecheckTimer = QTimer.create()
    self.loginRecheckTimer.setInterval(cint(LOGIN_RECHECK_INTERVAL_MS))
    let module = self
    self.loginRecheckTimer.onSessionTimeout("login state recheck",
      proc() = module.recheckWaitingLogin())
  if not self.loginRecheckTimer.isActive():
    self.loginRecheckTimer.start()
  if self.startupLogin.takeShortRecheck():
    deleteTimer(self.shortRecheckTimer)
    self.shortRecheckTimer = QTimer.create()
    self.shortRecheckTimer.setSingleShot(true)
    self.shortRecheckTimer.setInterval(cint(LOGIN_SHORT_RECHECK_MS))
    let module = self
    self.shortRecheckTimer.onSessionTimeout("login state short recheck",
      proc() = module.recheckWaitingLogin())
    self.shortRecheckTimer.start()

method prepareKeycardModule*[T](self: Module[T]) =
  if not self.keycardModule.isNil:
    return
  self.keycardModule = keycard_management_module.newModule[Module[T]](self, self.events, self.keycardServiceV2,
    self.accountsService, walletAccountService = nil, privacyService = nil)
  self.view.setKeycardModule(self.keycardModule.getModuleAsVariant())

method destroyKeycardModule*[T](self: Module[T]) =
  if self.keycardModule.isNil:
    return
  self.keycardModule.delete
  self.keycardModule = nil
  self.view.setKeycardModule(newQVariant())

method delete*[T](self: Module[T]) =
  self.stopLoginRecheck()
  self.heldLoginRequest = nil
  if not self.keycardModule.isNil:
    self.keycardModule.delete
    self.keycardModule = nil
  self.view.delete
  self.viewVariant.delete
  self.controller.delete

method onAppLoaded*[T](self: Module[T], keyUid: string) =
  if self.sessionFlow.marksProfileFresh():
    singletonInstance.localAccountSettings.markProfileFresh()

method onMainLoaded*[T](self: Module[T]) =
  if self.view.isNil:
    return

  self.view.appLoaded()

method cleanupAfterMainTransition*[T](self: Module[T]) =
  if self.view.isNil:
    return

  singletonInstance.setSessionContextProperty("onboardingModule", newQVariant())
  self.stopLoginRecheck()
  self.heldLoginRequest = nil
  if not self.keycardModule.isNil:
    self.keycardModule.delete
    self.keycardModule = nil
  self.view.delete
  self.view = nil
  self.viewVariant.delete
  self.viewVariant = nil
  self.controller.delete
  self.controller = nil

method onMainFailedToLoad*[T](self: Module[T]) =
  self.view.accountLoginError("Failed to load main module, please restart the app and try again.", wrongPassword = false)

proc autoLoginSuppressed(keyUid: string): bool =
  singletonInstance.localAppSettings.isAutoLoginSuppressed(keyUid)

# The logout of a declined session: its error, "" on success.
proc logoutForDecline[T](self: Module[T]): proc(): string =
  let generalService = self.generalService
  result = proc(): string =
    let logout = generalService.logout()
    if logout.isErr: logout.error else: ""

proc setZeroOnboardedKeyUid[T](self: Module[T], keyUid: string) =
  self.zeroOnboardedKeyUid = keyUid
  self.view.setZeroOnboardedKeyUid(keyUid)

proc resetFlowTasks[T](self: Module[T]) =
  self.postOnboardingTasks = newSeq[PostOnboardingTask]()
  self.postLoginTasks.startFlow()

proc openedAccounts[T](self: Module[T]): Result[seq[AccountDto], string] =
  try:
    return ok(self.controller.getOpenedAccounts())
  except Exception as e:
    error "failed to load opened accounts", msg = e.msg
    return err(e.msg)

proc buildLoginAccountsModel[T](self: Module[T]): Result[void, string] =
  let openedAccounts = ?self.openedAccounts()

  let listed = openedAccounts.listedOnLoginScreen()
  if listed.len > 0:
    var items: seq[login_acc_item.Item]
    for i in 0..<listed.len:
      let acc = listed[i]
      items.add(login_acc_item.initItem(
        order = i,
        acc.name,
        icon = "",
        acc.images.thumbnail,
        acc.images.large,
        acc.keyUid,
        acc.colorId,
        acc.keycardPairing
      ))

    self.view.setLoginAccountsModelItems(items)
  # The zero-onboarded profile counts too: it is not new on this device.
  self.listedKeyUids = some(openedAccounts.mapIt(it.keyUid).toHashSet())
  self.setZeroOnboardedKeyUid(openedAccounts.zeroOnboardedKeyUid())
  self.zeroOnboardedAtLoad = openedAccounts.zeroOnboardedKeyUids()
  ok()

proc forgetDeletedAccount[T](self: Module[T], keyUid: string) =
  if self.listedKeyUids.isSome:
    self.listedKeyUids.get.excl(keyUid)
  self.zeroOnboardedAtLoad.keepItIf(it != keyUid)
  self.view.removeLoginAccountItem(keyUid)
  if keyUid == self.zeroOnboardedKeyUid:
    self.setZeroOnboardedKeyUid("")

proc setCredentialsToRemove[T](self: Module[T], keyUids: seq[string]) =
  singletonInstance.localAppSettings.setZeroOnboardedCredentialsToRemove(keyUids)
  self.view.setZeroOnboardedCredentialsToRemove(keyUids)

proc removeZeroOnboarded[T](self: Module[T], keyUids: seq[string]) =
  if keyUids.len == 0:
    return
  var pending = singletonInstance.localAppSettings.getZeroOnboardedCredentialsToRemove()
  for keyUid in keyUids:
    let err = self.controller.deleteMultiaccount(keyUid)
    if err.len > 0:
      # The record may already be gone with files left behind; a surviving record is retried
      # at the next start
      error "failed to remove a zero-onboarded profile", keyUid, err
      self.controller.removeLocalProfileData(keyUid)
    else:
      info "zero-onboarded profile removed", keyUid
    self.forgetDeletedAccount(keyUid)
    if keyUid notin pending:
      pending.add(keyUid)
  self.setCredentialsToRemove(pending)

method confirmZeroOnboardedCredentialRemoved*[T](self: Module[T], keyUid: string) =
  self.setCredentialsToRemove(
    singletonInstance.localAppSettings.getZeroOnboardedCredentialsToRemove().filterIt(it != keyUid))

proc setZeroOnboardingAllowed[T](self: Module[T], value: bool) =
  self.zeroOnboardingAllowed = value
  self.view.setZeroOnboardingAllowed(value)

proc decideZeroOnboarding[T](self: Module[T], coldStart: bool) =
  let blockedBy = zeroOnboardingBlockedBy(
    flagEnabled = singletonInstance.featureFlags().getZeroOnboardingEnabled(),
    testEnvironment = singletonInstance.localAppSettings.getTestEnvironment(),
    coldStart,
    profileCount = self.listedKeyUids.map(proc(keyUids: HashSet[string]): int = keyUids.len))
  if blockedBy.len > 0:
    info "zero-onboarding disabled", reason = blockedBy
  self.setZeroOnboardingAllowed(blockedBy.len == 0)

method load*[T](self: Module[T], coldStart: bool, startupDeclinedKeyUid = ""): Result[void, string] =
  singletonInstance.setSessionContextProperty("onboardingModule", self.viewVariant)
  self.controller.init()

  # Read after controller.init subscribed to node.login: a login in progress now
  # can't finish unseen.
  let accountsService = self.accountsService
  let loginState = declineStartupSession(accountsService.fetchLoginState(), autoLoginSuppressed,
    self.logoutForDecline(), proc(): LoginStateDto = accountsService.fetchLoginState(),
    declinedBefore = startupDeclinedKeyUid)
  self.startupLogin = initStartupLogin(loginState.state, loginState.seq)
  if self.startupLogin.action == StartupAction.AdoptSession:
    # The login in progress when the app controller read the state finished since:
    # take the resume path, main.qml opens straight on the session.
    self.controller.setLoggedInAccount(loginState.account)
    self.delegate.onboardingDidAdoptSession()
    self.finishAppLoading2()
    return ok()
  self.view.setStartupLoginState(loginState.state)
  self.updateLoginRecheck()

  # Credentials left from earlier runs are retried too
  self.view.setZeroOnboardedCredentialsToRemove(
    singletonInstance.localAppSettings.getZeroOnboardedCredentialsToRemove())
  let dueForRemoval = zeroOnboardedToRemoveAtStart(self.openedAccounts().get(@[]),
    singletonInstance.localAppSettings.getMainAppProfileKeyUid())
  self.removeZeroOnboarded(dueForRemoval)
  let accountsLoaded = self.buildLoginAccountsModel()
  # A failed removal must not reopen the profile: the login screen shows, the next start retries
  if self.zeroOnboardedKeyUid in dueForRemoval:
    self.setZeroOnboardedKeyUid("")
  self.decideZeroOnboarding(coldStart)

  self.delegate.onboardingDidLoad()
  if accountsLoaded.isErr:
    self.view.accountLoginError("Failed to load accounts. Please restart the app and try again.",
      wrongPassword = false)
  accountsLoaded

method loginKeycard*[T](self: Module[T], keyUid: string, pin: string, pairingPassword: string) =
  self.controller.loginKeycard(keyUid, pin, pairingPassword)

method getPasswordStrengthScore*[T](self: Module[T], password, userName: string): int =
  self.controller.getPasswordStrengthScore(password, userName)

method isProfileMigratedToDEKEncryption*[T](self: Module[T], keyUid: string): bool =
  self.controller.isProfileMigratedToDEKEncryption(keyUid)

method validMnemonic*[T](self: Module[T], mnemonic: string): bool =
  self.controller.validMnemonic(mnemonic)

method isMnemonicDuplicate*[T](self: Module[T], mnemonic: string): bool =
  self.controller.isMnemonicDuplicate(mnemonic)

method validateLocalPairingConnectionString*[T](self: Module[T], connectionString: string): bool =
  self.controller.validateLocalPairingConnectionString(connectionString)

method inputConnectionStringForBootstrapping*[T](self: Module[T], connectionString: string) =
  self.controller.inputConnectionStringForBootstrapping(connectionString)

method finishOnboardingFlow*[T](self: Module[T], flowInt: int, dataJson: string): string =
  self.resetFlowTasks()
  self.startupLogin.requestSent(silent = false)
  let module = self
  let resendFlow = proc() =
    let reported = resentRequestError(module.finishOnboardingFlow(flowInt, dataJson))
    if reported.len > 0:
      module.onAccountLoginError(reported)
  self.heldLoginRequest = resendFlow

  try:
    self.onboardingFlow = OnboardingFlow(flowInt)

    let data = parseJson(dataJson)
    let password = data["password"].str
    let mnemonic = data["seedphrase"].str
    let pin = data["keycardPin"].str
    let keyUid = data["keyUid"].str
    let saveBiometrics = data["enableBiometrics"].getBool
    let backupImportFileUrl = data["backupImportFileUrl"].getStr
    let thirdpartyServicesEnabled = data["thirdpartyServicesEnabled"].getBool

    var err = ""

    case self.onboardingFlow:
      # CREATE PROFILE FLOWS
      of OnboardingFlow.CreateProfileWithPassword:
        err = self.controller.createAccountAndLogin(password, thirdpartyServicesEnabled)
      of OnboardingFlow.CreateProfileWithSeedphrase:
        err = self.controller.restoreAccountAndLogin(
          password,
          mnemonic,
          keycardInstanceUID = "",
          keycardSecureChannelV2 = false,
          thirdpartyServicesEnabled,
        )
      of OnboardingFlow.CreateProfileWithKeycardNewSeedphrase:
        discard # not in use anymore
      of OnboardingFlow.CreateProfileWithKeycardExistingSeedphrase:
        discard # not in use anymore

      # LOGIN FLOWS
      of OnboardingFlow.LoginWithSeedphrase:
        err = self.controller.restoreAccountAndLogin(
          password,
          mnemonic,
          keycardInstanceUID = "",
          keycardSecureChannelV2 = false,
          thirdpartyServicesEnabled,
        )
      of OnboardingFlow.LoginWithSyncing:
        # The pairing was already done directly through inputConnectionStringForBootstrapping, we can login.
        # The pairing receive most likely logged in already: the rejected request adopts that session.
        self.pairingLoginKeyUid = self.localPairingStatus.account.keyUid
        self.sessionFlow.pairingBegan(self.pairingLoginKeyUid)
        self.controller.loginLocalPairingAccount(
          self.localPairingStatus.account,
          self.localPairingStatus.password,
          self.localPairingStatus.chatKey,
        )
        self.pairingLoginKeyUid = ""
      of OnboardingFlow.LoginWithKeycard:
        discard # not in use anymore
      of OnboardingFlow.LoginWithLostKeycardSeedphrase:
        # 1. Schedule `convertToRegularAccount` for post-onboarding
        self.postLoginTasks.add(newKeycardConvertAccountTask(
          keyUid,
          mnemonic,
          password,
        ))
        # 2. Set InProgress state
        self.view.setConvertKeycardAccountState(ProgressState.InProgress)
        # 3. Call LoginAccount with `mnemonic` set, as this flow's request
        self.sendLoginRequest(
          keyUid = keyUid,
          LoginMethod.Mnemonic.int,
          $ %*{ "mnemonic": mnemonic },
          continued = true,
        )
        # Re-sent, the whole flow runs again: a re-sent loginRequested drops the
        # biometrics and "stay logged in" tasks queued below.
        if not self.heldLoginRequest.isNil:
          self.heldLoginRequest = resendFlow
      of OnboardingFlow.LoginWithRestoredKeycard:
        discard # not in use anymore

      # #########################################################
      # New Onboarding Keycard flows
      # #########################################################
      of OnboardingFlow.OnboardingLoginWithKeycard:
        let payload = data{"keycardPayload"}
        if payload.isNil or payload.kind != JObject:
          raise newException(ValueError, "OnboardingLoginWithKeycard: missing keycardPayload")
        let payloadKeyUid = payload{"keyUid"}.getStr
        let payloadKeycardUid = payload{"keycardUid"}.getStr
        let exportedKeys = toKeycardExportedKeysDto(payload{"exportedKeys"})
        self.tmpKeyUid = payloadKeyUid
        err = self.controller.restoreKeycardAccountAndLogin(
          payloadKeyUid,
          payloadKeycardUid,
          keycardSecureChannelV2 = payload{"keycardSecureChannelV2"}.getBool,
          exportedKeys,
          thirdpartyServicesEnabled,
        )
      of OnboardingFlow.OnboardingImportNewKeyPair, OnboardingFlow.OnboardingImportSeedPhrase:
        let selectedProfileKeyUid = data{"selectedProfileKeyUid"}.getStr
        let payload = data{"keycardPayload"}
        if payload.isNil or payload.kind != JObject:
          raise newException(ValueError, "Onboarding import flow: missing keycardPayload")
        let payloadSeedPhrase = payload{"seedPhrase"}.getStr
        let payloadKeyUid = payload{"keyUid"}.getStr
        let payloadKeycardUid = payload{"keycardUid"}.getStr
        self.tmpKeyUid = payloadKeyUid
        if selectedProfileKeyUid.len > 0 and selectedProfileKeyUid == payloadKeyUid:
          # Importing a new key pair for an existing profile
          let derivations = self.controller.createAccountFromMnemonic(payloadSeedPhrase, @[PATH_ENCRYPTION, PATH_WHISPER])
          if derivations.derivedAccounts.encryption.publicKey.len == 0 or derivations.derivedAccounts.whisper.privateKey.len == 0:
            err = "failed to derive encryption public key or whisper private key from seed phrase"
          else:
            let accountDto = self.controller.getAccountByKeyUid(self.tmpKeyUid)
            self.controller.login(
              accountDto,
              password = "",
              keycard = true,
              publicEncryptionKey = derivations.derivedAccounts.encryption.publicKey,
              privateWhisperKey = derivations.derivedAccounts.whisper.privateKey,
            )
        else:
          err = self.controller.restoreAccountAndLogin(
            password = "",
            mnemonic = payloadSeedPhrase,
            keycardInstanceUID = payloadKeycardUid,
            keycardSecureChannelV2 = payload{"keycardSecureChannelV2"}.getBool,
            thirdpartyServicesEnabled,
          )
      else:
        raise newException(ValueError, "Unknown onboarding flow: " & $self.onboardingFlow)

    # SaveBiometrics task should be scheduled after any other tasks
    if saveBiometrics:
      let credential = if pin.len > 0: pin else: password
      self.postLoginTasks.add(newSaveBiometricsTask(credential, isPin = pin.len > 0))
    # "Stay logged in" opt-in from the onboarding password screen (password profiles
    # only; the task additionally skips keycard profiles as a safety net)
    if data{"stayLoggedIn"}.getBool(false) and pin.len == 0 and password.len > 0:
      self.postLoginTasks.add(newSaveStayLoggedInPasswordTask(password, action = StayLoggedInAction.Enable))
    if backupImportFileUrl != "":
      self.postLoginTasks.add(newLocalBackupTask(backupImportFileUrl))

    # Rejected because another login runs: adopt it or report the error, as for a login
    # request. The error is still returned, the flow doesn't go on. Held until a
    # logged-out login's teardown ended: no error, the loading screen shows meanwhile.
    let busyError = loginRequestBusyError(err)
    if busyError.len > 0 and self.handleLoginRequestFailed(busyError) == LoginAdoption.WaitForGate:
      return ""
    if busyError.len == 0 and err.len > 0:
      self.loginRequestFailedEarly()
    return err
  except Exception as e:
    error "Error finishing Onboarding Flow", msg = e.msg
    self.loginRequestFailedEarly()
    return e.msg

proc createZeroOnboardedProfile[T](self: Module[T]): string =
  self.resetFlowTasks()
  self.startupLogin.zeroOnboardingRequestSent()
  let module = self
  self.heldLoginRequest = proc() =
    let reported = resentRequestError(module.createZeroOnboardedProfile())
    if reported.len > 0:
      module.onAccountLoginError(reported)
  # Marked fresh by its accepted creation's seq, never for a session this request adopts
  self.onboardingFlow = OnboardingFlow.Unknown
  self.controller.selectLoginAccount("")

  # Never stored or shown: the stored DEK reopens the profile until the user sets a password.
  var password: string
  try:
    password = urandom(32).toHex()
  except OSError as e:
    error "failed to generate the zero-onboarded profile password", msg = e.msg
    self.loginRequestFailedEarly()
    return e.msg

  info "creating a zero-onboarded profile"
  # The silent user never sees the third-party services toggle
  let err = self.controller.createAccountAndLogin(password, thirdpartyServicesEnabled = true,
    zeroOnboarded = true)
  # Rejected because another login runs: adopted or waited for like a login request
  let busyError = loginRequestBusyError(err)
  if busyError.len > 0 and self.handleLoginRequestFailed(busyError) == LoginAdoption.WaitForGate:
    return ""
  if err.len > 0:
    if busyError.len == 0:
      self.loginRequestFailedEarly()
    return err
  # Preference ON: with it OFF, the next DEK login would delete the credential.
  self.postLoginTasks.addZeroOnboardedCredential(
    newSaveStayLoggedInPasswordTask(password, action = StayLoggedInAction.Enable))
  ""

method startZeroOnboarding*[T](self: Module[T]): string =
  if not self.zeroOnboardingAllowed:
    return "zero-onboarding is not allowed"
  self.setZeroOnboardingAllowed(false)
  self.createZeroOnboardedProfile()

method setSelectedLoginAccount*[T](self: Module[T], keyUid: string) =
  self.controller.selectLoginAccount(keyUid)

method loginRequested*[T](self: Module[T], keyUid: string, loginFlow: int, dataJson: string) =
  self.sendLoginRequest(keyUid, loginFlow, dataJson, continued = false)

proc sendLoginRequest[T](self: Module[T], keyUid: string, loginFlow: int, dataJson: string,
    continued: bool) =
  try:
    self.tmpKeyUid = keyUid
    self.loginFlow = LoginMethod(loginFlow)
    self.sessionFlow.loginRequested()

    self.postLoginTasks.retryLogin()

    let data = parseJson(dataJson)
    let account = self.controller.getAccountByKeyUid(keyUid)
    self.startupLogin.loginRequestSent(self.loginFlow, data, continued)
    let module = self
    # A keycard request is never held: its PIN isn't kept.
    self.heldLoginRequest = nil
    if self.startupLogin.holdsRequest:
      self.heldLoginRequest = proc() = module.loginRequested(keyUid, loginFlow, dataJson)

    case self.loginFlow:
      of LoginMethod.Password:
        # After a successful password-method login the task follows the stored preference
        # (re-stores the credential when it is ON, removes a leftover one when it is OFF) —
        # that is what makes the preference survive logout. The login screen sends
        # "stayLoggedIn" only when the user changed the toggle; then that choice is applied.
        let action = stayLoggedInActionFromLoginData(data)
        let dek = data{"dek"}.getStr
        if dek.len > 0:
          self.postLoginTasks.add(newSaveStayLoggedInDekTask(dek, keyUid = keyUid, action = action))
          self.controller.loginWithDEK(account, dek)
        else:
          if data{"updateBiometrics"}.getBool(false):
            self.postLoginTasks.add(newSaveBiometricsTask(data["password"].str, isPin = false, keyUid = keyUid))
          self.postLoginTasks.add(newSaveStayLoggedInPasswordTask(data["password"].str, keyUid = keyUid, action = action))
          self.controller.login(account, data["password"].str)
      of LoginMethod.Keycard:
        # Removes a leftover "save password" credential, e.g. one a
        # profile->keycard conversion could not remove because the OS store was
        # unreachable at the time.
        self.postLoginTasks.add(newSaveStayLoggedInPasswordTask("", keyUid = keyUid))
        self.loginKeycard(keyUid, data["pin"].str, data{"pairingPassword"}.getStr)
      of LoginMethod.Mnemonic:
        self.controller.login(account, password = "", mnemonic = data["mnemonic"].str)
      else:
        raise newException(ValueError, "Unknown login flow: " & $self.loginFlow)

  except Exception as e:
    error "Error finishing Login Flow", msg = e.msg
    self.loginRequestFailedEarly()
    self.view.accountLoginError(e.msg, wrongPassword = false)

proc finishAppLoading2[T](self: Module[T]) =
  self.delegate.finishAppLoading()
  self.view.appShellReady()
  self.delegate.appReady()

method onAccountLoginError*[T](self: Module[T], error: string) =
  # SQLITE_NOTADB: "file is not a database"
  var wrongPassword = false
  if error.contains("file is not a database") or
      error.contains("incorrect password provided") or
      error.contains("envelope: invalid key-encryption key"):
    wrongPassword = true
  warn "failed to login", wrongPassword, error
  self.view.accountLoginError(error, wrongPassword)

method onLoginRequestAccepted*[T](self: Module[T], loginSeq: uint64) =
  self.startupLogin.requestAccepted(loginSeq)
  self.postLoginTasks.requestAccepted()
  self.sessionFlow.requestAccepted(loginSeq,
    zeroOnboarded = self.startupLogin.isZeroOnboardedLogin(loginSeq))
  self.releaseHeldRequest()
  self.updateLoginRecheck()

# The rejected request never logs in: none of its post-login work runs.
proc abandonRequest[T](self: Module[T]) =
  self.postLoginTasks.abandon()

# Lifted as soon as the explicit login logged in, not only after its messenger start: a
# UI dying in between would decline the session the user just logged in to.
proc liftAutoLoginSuppressionOfExplicitLogin[T](self: Module[T], keyUid: string) =
  if not self.startupLogin.explicitLogin:
    return
  discard liftAutoLoginSuppression(loginAdopted = false, keyUid, autoLoginSuppressed,
    proc(keyUid: string, value: bool): bool =
      singletonInstance.localAppSettings.setAutoLoginSuppressed(keyUid, value))

# Logged in, the session's node.login (if any) is not to come for the UI: adopt it
# directly. The messenger start that follows is the onboarding flow's.
# own: the flow's own login's session.
proc adoptSessionDirectly[T](self: Module[T], account: AccountDto, own: bool) =
  info "adopting the logged-in session", keyUid = account.keyUid
  self.sessionFlow.sessionAdopted(self.startupLogin.lastLoginState.seq, account.keyUid, own)
  # Never opened without its generated password saved, whichever flow's request was rejected
  if self.startupLogin.adoptsZeroOnboardedSession:
    self.postLoginTasks.resumeZeroOnboardedSession()
  self.liftAutoLoginSuppressionOfExplicitLogin(account.keyUid)
  let newOnDevice = self.listedKeyUids.isSome and account.keyUid notin self.listedKeyUids.get
  self.controller.setLoggedInAccount(account, newOnDevice)
  discard self.delegate.userLoggedIn()

proc replayIgnoredNodeLogin[T](self: Module[T], loginSeq: uint64): bool =
  if self.ignoredNodeLogin.isNone or self.ignoredNodeLogin.get.loginSeq != loginSeq:
    return false
  let ignored = self.ignoredNodeLogin.get
  self.ignoredNodeLogin = none(IgnoredNodeLogin)
  self.onNodeLogin(ignored.loginSeq, ignored.err, ignored.account, ignored.settings)
  true

# A declined session: logged out, never adopted. Back to the login screen, with an error
# when it dropped the user's login request or its login state was never read.
proc declineSession[T](self: Module[T], keyUid: string, seq: uint64) =
  let accountsService = self.accountsService
  var stateUnread = false
  let loggedOut = logOutDeclinedSession(keyUid, seq, self.logoutForDecline(),
    proc(): LoginStateDto = accountsService.fetchLoginState(), stateUnread)
  let retryError = self.startupLogin.declinedLoginError(loggedOut, stateUnread)
  # Not the user's request: back to the login screen as for a failed adopted login (a silent
  # attempt's credential is kept), then the error, if any.
  if not self.startupLogin.declinedUserRequest:
    self.view.adoptedLoginFailed("")
  if retryError.len > 0:
    self.view.accountLoginError(retryError, wrongPassword = false)

# Rejected because another login (most likely the boot login) runs or just ran: adopt it
# instead of reporting a login error.
proc handleLoginRequestFailed[T](self: Module[T], error: string): LoginAdoption =
  let accountsService = self.accountsService
  let adoption = self.startupLogin.loginRequestFailed(error,
    proc(): LoginStateDto = accountsService.fetchLoginState(), self.pairingLoginKeyUid,
    autoLoginSuppressed)
  result = adoption
  if credentialUnverified(error, adoption):
    self.view.loginCredentialUnverified()
  case adoption
  of LoginAdoption.NotAdopted:
    self.onAccountLoginError(error)
  of LoginAdoption.WaitForGate:
    info "login request rejected while a logged-out login tears down, re-sent once it ended", error
  of LoginAdoption.TryAgain:
    warn "the re-sent login request was rejected again", error
    self.onAccountLoginError(LOGIN_BUSY_TRY_AGAIN_ERROR)
  of LoginAdoption.ReadFailed:
    self.onAccountLoginError(self.startupLogin.lastLoginState.error)
  of LoginAdoption.OwnLoginRunning:
    info "login request rejected while the UI's own login runs, waiting for it", error
    self.postLoginTasks.resumeOwnLogin()
  of LoginAdoption.OwnSession:
    info "login request rejected, the flow's own login is logged in", error
    self.postLoginTasks.resumeOwnLogin()
    self.view.loginAdopted()
    self.adoptSessionDirectly(self.startupLogin.lastLoginState.account, own = true)
  of LoginAdoption.DeclinedSession:
    warn "login request rejected by a signed-out profile's session, dropped without a retry", error
    self.postLoginTasks.abandon()
    self.declineSession(self.startupLogin.lastLoginState.account.keyUid,
      self.startupLogin.lastLoginState.seq)
  of LoginAdoption.AdoptedSession:
    info "login request rejected, adopting the logged-in session", error
    # The rejected request's flow (e.g. a password typed during the boot login) never
    # logs in: none of its post-login work runs, also what it queues after this rejection.
    self.abandonRequest()
    self.view.loginAdopted()
    self.adoptSessionDirectly(self.startupLogin.lastLoginState.account, own = false)
  of LoginAdoption.Adopted, LoginAdoption.AdoptedReplay:
    info "login request rejected, adopting the running login", error, adoption = $adoption
    # Not the flow's login, also for a pairing (its own login finished before the request).
    self.abandonRequest()
    self.view.loginAdopted()
    if adoption == LoginAdoption.AdoptedReplay:
      discard self.replayIgnoredNodeLogin(self.startupLogin.lastLoginState.seq)
  self.releaseHeldRequest()
  self.updateLoginRecheck()

method onLoginRequestFailed*[T](self: Module[T], error: string) =
  discard self.handleLoginRequestFailed(error)

proc recheckWaitingLogin[T](self: Module[T]) =
  let atGate = self.startupLogin.waitingForGate
  let recheck = self.startupLogin.recheckWaitingLogin(self.accountsService.fetchLoginState(),
    autoLoginSuppressed)
  if atGate and recheck in {LoginRecheck.AdoptedLogin, LoginRecheck.AdoptedSession}:
    # Not the held request's login: none of its post-login work runs.
    self.abandonRequest()
    self.view.loginAdopted()
  case recheck
  of LoginRecheck.NotWaiting:
    discard
  of LoginRecheck.KeepWaiting:
    if self.startupLogin.lastLoginState.readFailed:
      warn "the login state re-read failed, still waiting", error = self.startupLogin.lastLoginState.error
  of LoginRecheck.OwnSession:
    self.postLoginTasks.resumeOwnLogin()
    self.adoptSessionDirectly(self.startupLogin.lastLoginState.account, own = true)
  of LoginRecheck.AdoptedSession:
    self.adoptSessionDirectly(self.startupLogin.lastLoginState.account, own = false)
  of LoginRecheck.AdoptedLogin:
    info "the logged-out login's teardown ended, adopting the running login"
  of LoginRecheck.ResendRequest:
    info "the logged-out login's teardown ended, re-sending the login request"
    # A local copy: the re-sent request replaces or drops the held one while it runs.
    let resend = self.heldLoginRequest
    if resend.isNil:
      self.startupLogin.resendDropped()
      self.onAccountLoginError(LOGIN_BUSY_TRY_AGAIN_ERROR)
    else:
      resend()
  of LoginRecheck.TryAgain:
    warn "the logged-out login's teardown didn't end, giving up the held login request"
    self.view.loginCredentialUnverified()
    self.onAccountLoginError(LOGIN_BUSY_TRY_AGAIN_ERROR)
  of LoginRecheck.EndedReplay:
    let endedSeq = self.startupLogin.lastLoginState.seq
    if not self.replayIgnoredNodeLogin(endedSeq):
      warn "no failed node.login to replay, the next re-check decides", loginSeq = endedSeq
  of LoginRecheck.DeclinedSession:
    if atGate:
      self.postLoginTasks.abandon()
    self.declineSession(self.startupLogin.lastLoginState.account.keyUid,
      self.startupLogin.lastLoginState.seq)
  of LoginRecheck.LoginEnded:
    info "the login the UI waited for ended without its node.login"
    if self.startupLogin.adoptedByRequest:
      self.view.accountLoginError(ADOPTED_LOGIN_ENDED_ERROR, wrongPassword = false)
    else:
      self.view.adoptedLoginFailed("")
  self.releaseHeldRequest()
  self.updateLoginRecheck()

method onNodeStopped*[T](self: Module[T]) =
  self.recheckWaitingLogin()

method onNodeLogin*[T](self: Module[T], loginSeq: uint64, err: string, account: AccountDto, settings: SettingsDto) =
  let owner = self.startupLogin.classifyNodeLogin(loginSeq, failed = err.len > 0)
  self.updateLoginRecheck()
  if owner == NodeLoginOwner.NotTheUIs:
    info "ignoring the node.login of a login the UI didn't start", loginSeq
    self.ignoredNodeLogin = some((loginSeq: loginSeq, err: err, account: account, settings: settings))
    return
  if err.len != 0:
    if owner == NodeLoginOwner.Adopted:
      warn "the login the UI didn't start failed", error = err
      if self.startupLogin.adoptedByRequest:
        # Shown, but not as a wrong password: the typed one was never tested.
        self.view.accountLoginError(err, wrongPassword = false)
      else:
        self.view.adoptedLoginFailed(err)
      return
    self.sessionFlow.nodeLoginFailed(loginSeq)
    self.onAccountLoginError(err)
    return
  if self.startupLogin.declinesAdoptedLogin(owner, err, account.keyUid, autoLoginSuppressed):
    warn "the login the UI didn't start is of a signed-out profile, declined", keyUid = account.keyUid
    self.declineSession(account.keyUid, loginSeq)
    return
  info "account logged in", keyUid = account.keyUid
  self.liftAutoLoginSuppressionOfExplicitLogin(account.keyUid)
  let zeroOnboarded = self.startupLogin.isZeroOnboardedLogin(loginSeq)
  if zeroOnboarded:
    self.postLoginTasks.zeroOnboardedLoggedIn()
  else:
    self.postLoginTasks.nodeLoggedIn()
  self.sessionFlow.nodeLoggedIn(loginSeq, own = owner == NodeLoginOwner.Own or zeroOnboarded)
  let newOnDevice = self.listedKeyUids.isSome and account.keyUid notin self.listedKeyUids.get
  self.controller.setLoggedInAccount(account, newOnDevice)
  discard self.delegate.userLoggedIn()

method onMessengerStarted*[T](self: Module[T], err: string) =
  if not self.startupLogin.ownsMessengerStart:
    # A session adopted at startup: the app controller started the messenger.
    if err.len != 0:
      error "error starting the messenger of an adopted session", err
    return
  if err.len != 0:
    error "error starting messenger", err
    self.onAccountLoginError(err)
    return


  if self.localPairingStatus != nil and self.localPairingStatus.installation != nil and
      self.localPairingStatus.installation.id != "" and self.localPairingStatus.state == LocalPairingState.Error:
    # We tried to login by pairing, so finalize the process
    self.controller.finishPairingThroughSeedPhraseProcess(self.localPairingStatus.installation.id)

  # Run any available post-login tasks
  self.runPostLoginTasks()

  # When converting account to regular, we should not finishAppLoading.
  # The task will convert the account, re-encrypt the database with new password and
  # eventually logout. The user will need to login with a new password.
  for task in self.postLoginTasks.loggedInTasks:
    if task.kind == kConvertKeycardAccountToRegular:
      return

  self.finishAppLoading2()

method onLocalPairingStatusUpdate*[T](self: Module[T], status: LocalPairingStatus) =
  self.localPairingStatus = status
  self.view.setSyncState(status.state)

method onKeycardStateUpdated*[T](self: Module[T], keycardEvent: KeycardEventDto) =
  self.view.setKeycardEvent(keycardEvent)

method onKeycardExportLoginKeysFailure*[T](self: Module[T], error: string) =
  self.view.accountLoginError(error, wrongPassword = true)

method onKeycardExportLoginKeysSuccess*[T](self: Module[T], exportedKeys: KeycardExportedKeysDto) =
  if self.loginFlow != LoginMethod.Keycard:
    info "login flow is not keycard, skipping further processing", loginFlow = $self.loginFlow
    return
  let accountDto = self.controller.getAccountByKeyUid(self.tmpKeyUid)
  self.controller.login(
    accountDto,
    password = "",
    keycard = true,
    publicEncryptionKey = exportedKeys.encryptionKey.publicKey,
    privateWhisperKey = exportedKeys.whisperKey.privateKey,
    walletXPub = exportedKeys.extendedPublicKey.xpub,
  )

method onKeycardAccountConverted*[T](self: Module[T], success: bool) =
  let state = if success: ProgressState.Success else: ProgressState.Failed
  let restartRequired = self.accountsService.isAppRestartRequiredAfterProfileConversion()
  debug "keycard account converted", success, restartRequired
  self.view.setConvertKeycardAccountRestartRequired(restartRequired)
  self.view.setConvertKeycardAccountState(state)
  discard self.generalService.logout()
  self.sessionFlow.loggedOut()
  # Logged out: the login screen binds the selected profile's settings again.
  self.accountsService.clear()
  if success and not restartRequired:
    self.postLoginTasks.loggedOut()
    self.accountsService.clearOpenedAccountsCache()
    discard self.buildLoginAccountsModel()

method getPostOnboardingTasks*[T](self: Module[T]): seq[PostOnboardingTask] =
  return self.postOnboardingTasks

method requestSaveBiometrics*[T](self: Module[T], account: string, credential: string) =
  self.view.saveBiometricsRequested(account, credential)

method requestLocalBackup*[T](self: Module[T], backupImportFileUrl: string) =
  self.controller.asyncImportLocalBackupFile(backupImportFileUrl)

method requestDeleteBiometrics*[T](self: Module[T], account: string) =
  self.view.deleteBiometricsRequested(account)

method requestSaveStayLoggedIn*[T](self: Module[T], account: string, credential: string, enablePreference: bool,
    bootLoginRecord: string) =
  self.view.stayLoggedInSaveRequested(account, credential, enablePreference, bootLoginRecord)

method requestDeleteStayLoggedIn*[T](self: Module[T], account: string) =
  self.view.stayLoggedInDeleteRequested(account)

method removeZeroOnboardedAfterLogin*[T](self: Module[T]) =
  self.removeZeroOnboarded(zeroOnboardedToRemoveOnLogin(self.zeroOnboardedAtLoad,
    self.controller.getLoggedInAccountKeyUid()))
  self.zeroOnboardedAtLoad = @[]

method requestDeleteBootLoginRecord*[T](self: Module[T]) =
  self.view.bootLoginRecordDeleteRequested()

method requestDeleteMultiaccount*[T](self: Module[T], keyUid: string): string =
  let err = self.controller.deleteMultiaccount(keyUid)
  if err.len > 0:
    return err

  self.forgetDeletedAccount(keyUid)
  return ""

proc runPostLoginTasks*[T](self: Module[T]) =
  discard liftAutoLoginSuppression(self.startupLogin.loginAdopted,
    self.accountsService.getLoggedInAccount().keyUid, autoLoginSuppressed,
    proc(keyUid: string, value: bool): bool =
      singletonInstance.localAppSettings.setAutoLoginSuppressed(keyUid, value))
  let tasks = self.postLoginTasks.loggedInTasks
  case bootLoginRecordAfterLogin(tasks, self.startupLogin.loginAdopted):
  of BootLoginRecordAfterLogin.KeptCurrent:
    self.view.bootLoginRecordKeepCurrentRequested(self.accountsService.bootLoginRecordForResumedSession())
  of BootLoginRecordAfterLogin.Removed:
    self.requestDeleteBootLoginRecord()
  of BootLoginRecordAfterLogin.DecidedByTasks:
    discard
  for task in tasks:
    case task.kind:
    of kConvertKeycardAccountToRegular:
      KeycardConvertAccountTask(task).run(self.accountsService, self)
    of kPostOnboardingTaskSaveBiometrics:
      SaveBiometricsTask(task).run(self.accountsService, self)
    of kPostOnboardingTaskSaveStayLoggedIn:
      SaveStayLoggedInTask(task).run(self.accountsService, self)
    of kPostOnboardingTaskLocalBackup:
      LocalBackupTask(task).run(self)
    else:
      error "unknown post login task"
  self.postLoginTasks.tasksRan()

{.pop.}
