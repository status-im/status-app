import chronicles
import io_interface
import uuids
import app/core/eventemitter
import app/core/signals/types
import app/global/app_signals
import app_service/service/general/service as general_service
import app_service/service/accounts/service as accounts_service
import app_service/service/accounts/dto/image_crop_rectangle
import app_service/service/wallet_account/service as wallet_account_service
import app_service/service/devices/service as devices_service
import app_service/service/keycardV2/service as keycard_serviceV2
import app_service/common/utils
import app_service/common/types
import app_service/common/account_constants
from app_service/service/keycardV2/dto import KeycardExportedKeysDto
from app_service/service/chat/service import SIGNAL_CHATS_LOADING_FAILED

logScope:
  topics = "onboarding-controller"

type
  Controller* = ref object of RootObj
    delegate: io_interface.AccessInterface
    events: EventEmitter
    connectionIds: seq[UUID]
    generalService: general_service.Service
    accountsService: accounts_service.Service
    walletAccountService: wallet_account_service.Service
    devicesService: devices_service.Service
    keycardServiceV2: keycard_serviceV2.Service

proc newController*(
    delegate: io_interface.AccessInterface,
    events: EventEmitter,
    generalService: general_service.Service,
    accountsService: accounts_service.Service,
    walletAccountService: wallet_account_service.Service,
    devicesService: devices_service.Service,
    keycardServiceV2: keycard_serviceV2.Service,
  ):
  Controller =
  result = Controller()
  result.delegate = delegate
  result.events = events
  result.generalService = generalService
  result.accountsService = accountsService
  result.walletAccountService = walletAccountService
  result.devicesService = devicesService
  result.keycardServiceV2 = keycardServiceV2

proc disconnect*(self: Controller) =
  for id in self.connectionIds:
    self.events.disconnect(id)

proc delete*(self: Controller) =
  self.disconnect()

proc init*(self: Controller) =
  var handlerId = self.events.onWithUUID(SignalType.NodeLogin.event) do(e:Args):
    let signal = NodeSignal(e)
    self.delegate.onNodeLogin(signal.seq, signal.error, signal.account, signal.settings)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SignalType.NodeStopped.event) do(e:Args):
    self.delegate.onNodeStopped()
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_LOCAL_PAIRING_STATUS_UPDATE) do(e: Args):
    let args = LocalPairingStatus(e)
    if args.pairingType != PairingType.AppSync:
      return
    self.delegate.onLocalPairingStatusUpdate(args)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_KEYCARD_STATE_UPDATED) do(e: Args):
    let args = KeycardEventArg(e)
    self.delegate.onKeycardStateUpdated(args.keycardEvent)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_KEYCARD_LOGIN_FINISHED) do(e: Args):
    let args = KeycardLoginArgs(e)
    if args.error.len > 0:
      self.delegate.onKeycardExportLoginKeysFailure(args.error)
    else:
      self.delegate.onKeycardExportLoginKeysSuccess(args.exportedKeys)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_LOGIN_ERROR) do(e: Args):
    let args = LoginErrorArgs(e)
    self.delegate.onLoginRequestFailed(args.error)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_LOGIN_REQUEST_ACCEPTED) do(e: Args):
    let args = LoginRequestAcceptedArgs(e)
    self.delegate.onLoginRequestAccepted(args.seq)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SignalType.DBReEncryptionStarted.event) do(e: Args):
    debug "reencryption process started"
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SignalType.DBReEncryptionFinished.event) do(e: Args):
    debug "reencryption process finished"
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_CONVERTING_PROFILE_KEYPAIR) do(e: Args):
    let args = ResultArgs(e)
    self.delegate.onKeycardAccountConverted(args.success)
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_MAIN_LOADED) do(e: Args):
    self.delegate.onMainLoaded()
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_CHATS_LOADING_FAILED) do(e: Args):
    self.delegate.onMainFailedToLoad()
  self.connectionIds.add(handlerId)

  handlerId = self.events.onWithUUID(SIGNAL_MESSENGER_STARTED) do(e: Args):
    let args = MessengerStartedArgs(e)
    if args.retry and args.error.len > 0:
      # The first failure was reported, the general service retries again.
      return
    self.delegate.onMessengerStarted(args.error)
  self.connectionIds.add(handlerId)

proc loginKeycard*(self: Controller, keyUid: string, pin: string, pairingPassword: string = "") =
  self.keycardServiceV2.asyncLogin(keyUid, pin, xPubPath = account_constants.PATH_WALLET_XPUB, extendedResponse = false, pairingPassword)

proc getPasswordStrengthScore*(self: Controller, password, userName: string): int =
  return self.generalService.getPasswordStrengthScore(password, userName)

proc isProfileMigratedToDEKEncryption*(self: Controller, keyUid: string): bool =
  return self.accountsService.isProfileMigratedToDEKEncryption(keyUid)

proc validMnemonic*(self: Controller, mnemonic: string): bool =
  let (_, err) = self.accountsService.validateMnemonic(mnemonic)
  return err.len == 0

proc isMnemonicDuplicate*(self: Controller, mnemonic: string): bool =
  let (keyUID, err) = self.accountsService.validateMnemonic(mnemonic)
  return self.accountsService.openedAccountsContainsKeyUid(keyUID)

proc validateLocalPairingConnectionString*(self: Controller, connectionString: string): bool =
  let err = self.devicesService.validateConnectionString(connectionString)
  return err.len == 0

proc inputConnectionStringForBootstrapping*(self: Controller, connectionString: string) =
  self.devicesService.inputConnectionStringForBootstrapping(connectionString)

proc createAccountAndLogin*(self: Controller, password: string, thirdpartyServicesEnabled: bool,
    zeroOnboarded = false): string =
  return self.accountsService.createAccountAndLogin(
    password,
    displayName = "",
    imagePath = "",
    ImageCropRectangle(),
    thirdpartyServicesEnabled,
    zeroOnboarded,
  )

proc restoreAccountAndLogin*(self: Controller, password, mnemonic: string,
  keycardInstanceUID: string, keycardSecureChannelV2: bool, thirdpartyServicesEnabled: bool): string =
  return self.accountsService.importAccountAndLogin(
    mnemonic,
    password,
    displayName = "",
    imagePath = "",
    ImageCropRectangle(),
    keycardInstanceUID,
    keycardSecureChannelV2,
    thirdpartyServicesEnabled,
  )

proc deleteMultiaccount*(self: Controller, keyUid: string): string =
  return self.accountsService.deleteMultiaccount(keyUid)

proc removeLocalProfileData*(self: Controller, keyUid: string) =
  self.accountsService.removeLocalProfileData(keyUid)

proc restoreKeycardAccountAndLogin*(self: Controller, keyUid, instanceUid: string, keycardSecureChannelV2: bool,
  keycardKeys: KeycardExportedKeysDto, thirdpartyServicesEnabled: bool): string =
  return self.accountsService.restoreKeycardAccountAndLoginV2(
    keyUid,
    instanceUid,
    keycardSecureChannelV2,
    keycardKeys,
    thirdpartyServicesEnabled,
  )

proc setLoggedInAccount*(self: Controller, account: AccountDto, newOnDevice = false) =
  self.accountsService.setLoggedInAccount(account, newOnDevice)
  self.accountsService.updateLoggedInAccount(account.name, account.images)

proc loginLocalPairingAccount*(self: Controller, account: AccountDto, password, chatkey: string) =
  self.accountsService.login(
    account,
    password,
    chatPrivateKey = chatKey
  )

proc finishPairingThroughSeedPhraseProcess*(self: Controller, installationId: string) =
  self.devicesService.finishPairingThroughSeedPhraseProcess(installationId)

proc getLoggedInAccountKeyUid*(self: Controller): string =
  return self.accountsService.getLoggedInAccount().keyUid

proc getOpenedAccounts*(self: Controller): seq[AccountDto] =
  return self.accountsService.openedAccounts()

proc getAccountByKeyUid*(self: Controller, keyUid: string): AccountDto =
  return self.accountsService.getAccountByKeyUid(keyUid)

proc selectLoginAccount*(self: Controller, keyUid: string) =
  self.accountsService.selectLoginAccount(keyUid)

proc login*(
    self: Controller,
    account: AccountDto,
    password: string,
    keycard: bool = false,
    publicEncryptionKey: string = "",
    privateWhisperKey: string = "",
    mnemonic: string = "",
    keycardReplacement: bool = false,
    walletXPub: string = "",
  ) =
  var passwordHash, chatPrivateKey = ""

  if not keycard:
    passwordHash = hashPassword(password)
  else:
    passwordHash = publicEncryptionKey
    chatPrivateKey = privateWhisperKey

  self.accountsService.login(
    account,
    passwordHash,
    chatPrivateKey,
    mnemonic,
    walletXPub,
  )

proc loginWithDEK*(self: Controller, account: AccountDto, dek: string) =
  self.accountsService.login(account, hashedPassword = "", dek = dek)

proc getKeypairByKeyUidFromDb*(self: Controller, keyUid: string): wallet_account_service.KeypairDto =
  return self.walletAccountService.getKeypairByKeyUidFromDb(keyUid)

proc asyncImportLocalBackupFile*(self: Controller, filePath: string) =
  self.generalService.asyncImportLocalBackupFile(filePath)

proc createAccountFromMnemonic*(self: Controller, mnemonic: string, paths: seq[string]): GeneratedAccountDto =
  return self.accountsService.createAccountFromMnemonic(mnemonic, paths)