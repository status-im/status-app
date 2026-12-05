import nimqml, tables, os, json, std/strformat, sequtils, strutils, std/options
import json_serialization, chronicles

import app/global/global_singleton
import app/global/feature_flags
import ./dto/accounts as dto_accounts
import ./dto/generated_accounts as dto_generated_accounts
import ./dto/login_request
import ./dto/restore_account_request
import ./boot_login_record

from ../keycardV2/dto import KeycardExportedKeysDto, KeyDetailsV2
from ../wallet_account/dto/keypair_dto import ColdWalletTypeStatusKeycard
import backend/general as status_general
import backend/core as status_core
import backend/privacy as status_privacy

import app/core/eventemitter
import app/core/signals/types
import app/core/tasks/[qt, threadpool]
import app_service/common/[account_constants, utils]
from app_service/service/contacts/dto/contacts import Images
import constants as main_constants

export dto_accounts
export dto_generated_accounts


logScope:
  topics = "accounts-service"

const ACCOUNT_ALREADY_EXISTS_ERROR* =  "account already exists"
const KDF_ITERATIONS* {.intdefine.} = 256_000
const DEFAULT_CUSTOMIZATION_COLOR = "primary"  # to match `CustomizationColor` on the go side
const MOBILE_WAKU_V2_NAMESERVER = "8.8.8.8"  # Temporary fix until status-go#3024/status-go#7606 is resolved

# allow runtime override via environment variable. core contributors can set a
# specific peer to set for testing messaging and mailserver functionality with squish.
let TEST_PEER_ENR = getEnv("TEST_PEER_ENR").string

const SIGNAL_CONVERTING_PROFILE_KEYPAIR* = "convertingProfileKeypair"
const SIGNAL_DERIVED_ADDRESSES_FROM_NOT_IMPORTED_MNEMONIC_FETCHED* = "derivedAddressesFromNotImportedMnemonicFetched"
const SIGNAL_LOGIN_ERROR* = "errorWhileLogin"
const SIGNAL_LOGIN_REQUEST_ACCEPTED* = "loginRequestAccepted"

type ResultArgs* = ref object of Args
  success*: bool

type LoginErrorArgs* = ref object of Args
  error*: string

type LoginRequestAcceptedArgs* = ref object of Args
  seq*: uint64 # the login seq its node.login will carry

type DerivedAddressesFromNotImportedMnemonicArgs* = ref object of Args
  error*: string
  derivations*: Table[string, DerivedAccountDetails]

include utils
include async_tasks
include ../../common/async_tasks

QtObject:
  type Service* = ref object of QObject
    events: EventEmitter
    threadpool: ThreadPool
    accounts: seq[AccountDto]
    loggedInAccount: AccountDto

  proc restoreAccountAndLogin(self: Service, request: RestoreAccountRequest): string

  proc delete*(self: Service)
  proc newService*(events: EventEmitter, threadpool: ThreadPool): Service =
    new(result, delete)
    result.QObject.setup
    result.events = events
    result.threadpool = threadpool

  proc getLoggedInAccount*(self: Service): AccountDto =
    return self.loggedInAccount

  proc updateLoggedInAccount*(self: Service, displayName: string, images: Images) =
    self.loggedInAccount.name = displayName
    self.loggedInAccount.images = images

  proc clearLoggedInAccountZeroOnboarded*(self: Service) =
    self.loggedInAccount.zeroOnboarded = false

  proc init*(self: Service) =
    discard

  proc clear*(self: Service) =
    self.loggedInAccount = AccountDto()

  proc getRandomMnemonic*(self: Service): string =
    try:
      let response = status_general.getRandomMnemonic()
      if not response.error.isNil:
        raise newException(RpcException, response.error.message)
      return response.result.getStr
    except Exception as e:
      error "error: ", procName="getRandomMnemonic", errName = e.name, errDesription = e.msg

  proc validateMnemonic*(self: Service, mnemonic: string): (string, string) =
    try:
      let response = status_general.validateMnemonic(mnemonic)
      if response.result.contains("error"):
        return ("", response.result["error"].getStr)
      return (response.result["keyUID"].getStr, "")
    except Exception as e:
      error "error: ", procName="validateMnemonic", errName = e.name, errDesription = e.msg

  proc openedAccounts*(self: Service): seq[AccountDto] =
    # Fetching is InitializeApplication: with a profile logged in it would restart the media
    # server and reset logging, so the cache is all there is
    if self.accounts.len > 0 or self.loggedInAccount.isValid():
      return self.accounts

    try:
      let response = status_account.openedAccounts(main_constants.STATUSGODIR)

      self.accounts = map(response.result{"accounts"}.getElems(), proc(x: JsonNode): AccountDto = toAccountDto(x))

      return self.accounts

    except Exception as e:
      error "error: ", procName="openedAccounts", errName = e.name, errDesription = e.msg
      raise

  proc clearOpenedAccountsCache*(self: Service) =
    self.accounts = @[]

  proc localProfileNames(self: Service, keyUid: string):
      tuple[displayName: string, otherProfiles: seq[ProfileName]] =
    ## Empty if the profiles can't be read.
    var accounts: seq[AccountDto]
    try:
      accounts = self.openedAccounts()
    except CatchableError:
      return
    for account in accounts:
      if account.keyUid == keyUid:
        result.displayName = account.name
      else:
        result.otherProfiles.add((keyUid: account.keyUid, displayName: account.name))

  proc bindLocalAccountSettings(self: Service, keyUid: string, newOnDevice: bool) =
    let settings = singletonInstance.localAccountSettings
    if newOnDevice:
      settings.bindAccount(keyUid)
      settings.markNewOnDevice()
      return

    let (displayName, otherProfiles) = self.localProfileNames(keyUid)
    settings.bindAccount(keyUid, displayName, otherProfiles)

  proc setLoggedInAccount*(self: Service, account: AccountDto, newOnDevice = false) =
    self.loggedInAccount = account
    if self.loggedInAccount.isValid():
      self.bindLocalAccountSettings(account.keyUid, newOnDevice)

  proc selectLoginAccount*(self: Service, keyUid: string) =
    ## The login screen selection; empty while a new profile is being onboarded.
    # Once logged in, a login screen still alive during the transition must not rebind.
    if self.loggedInAccount.isValid():
      return
    if keyUid.len == 0:
      singletonInstance.localAccountSettings.detach()
    else:
      self.bindLocalAccountSettings(keyUid, newOnDevice = false)

  proc isAppRestartRequiredAfterProfileConversion*(self: Service): bool =
    return DB_BLOCKED_DUE_TO_PROFILE_MIGRATION

  proc openedAccountsContainsKeyUid*(self: Service, keyUid: string): bool =
    try:
      return (keyUID in self.openedAccounts().mapIt(it.keyUid))
    except Exception as e:
      error "error: ", procName="openedAccountsContainsKeyUid", errName = e.name, errDesription = e.msg
      return false

  proc getAccountByKeyUid*(self: Service, keyUid: string): AccountDto =
    for account in self.openedAccounts():
      if account.keyUid == keyUid:
        return account

  # FIXME: remove this method, settings should be processed in status-go
  # https://github.com/status-im/status-go/issues/5359
  proc addKeycardDetails(self: Service, kcInstance: string, settingsJson: var JsonNode, accountData: var JsonNode) =
    let keycardPairingJsonString = readFile(main_constants.KEYCARDPAIRINGDATAFILE)
    let keycardPairingJsonObj = keycardPairingJsonString.parseJSON
    for instanceUid, kcDataObj in keycardPairingJsonObj:
      if instanceUid != kcInstance:
        continue
      if not accountData.isNil:
        accountData["keycard-pairing"] = kcDataObj{"key"}

  proc toInt(value: string, defaultValue: int): int =
    try:
      return parseInt(value)
    except ValueError:
      return defaultValue

  proc buildWalletSecrets(): WalletSecretsConfig =
    return WalletSecretsConfig(
      poktToken: POKT_TOKEN_RESOLVED,
      infuraToken: INFURA_TOKEN_RESOLVED,
      infuraSecret: INFURA_TOKEN_SECRET_RESOLVED,
      openseaApiKey: OPENSEA_API_KEY_RESOLVED,
      raribleMainnetApiKey: RARIBLE_MAINNET_API_KEY_RESOLVED,
      raribleTestnetApiKey: RARIBLE_TESTNET_API_KEY_RESOLVED,
      alchemyApiKey: ALCHEMY_API_KEY_RESOLVED,
      lifiApiKey: LIFI_API_KEY_RESOLVED,
      relayApiKey: RELAY_API_KEY_RESOLVED,
      statusProxyStageName: STATUS_PROXY_STAGE_NAME_RESOLVED,
      marketDataProxyUrl: MARKET_DATA_PROXY_URL_RESOLVED,
      marketDataProxyUser: MARKET_DATA_PROXY_USER_RESOLVED,
      marketDataProxyPassword: MARKET_DATA_PROXY_PASSWORD_RESOLVED,
      marketDataProxyUsePuzzleAuth: MARKET_DATA_PROXY_USE_PUZZLE_AUTH_RESOLVED,
      ethRpcProxyUser: ETH_RPC_PROXY_USER_RESOLVED,
      ethRpcProxyPassword: ETH_RPC_PROXY_PASSWORD_RESOLVED,
      ethRpcProxyUrl: ETH_RPC_PROXY_URL_RESOLVED,
      ethRpcProxyUsePuzzleAuth: ETH_RPC_PROXY_USE_PUZZLE_AUTH_RESOLVED,
      nftProxyUrl: NFT_PROXY_URL_RESOLVED,
      nftProxyStageName: NFT_PROXY_STAGE_NAME_RESOLVED,
      nftProxyUser: NFT_PROXY_USER_RESOLVED,
      nftProxyPassword: NFT_PROXY_PASSWORD_RESOLVED,
      nftProxyUsePuzzleAuth: NFT_PROXY_USE_PUZZLE_AUTH_RESOLVED,

    )

  proc buildWalletConfig(): WalletConfig =
    return WalletConfig(
      tokensListsAutoRefreshInterval: 0,
      tokensListsAutoRefreshCheckInterval: 0,
      marketDataFullDataRefreshInterval: toInt(MARKET_DATA_FULL_REFRESH_INTERVAL, 0),
      marketDataPriceRefreshInterval: toInt(MARKET_DATA_PRICE_REFRESH_INTERVAL, 0),
      enableParaswapProvider: PARASWAP_PROVIDER_ENABLED,
      enableLiFiProvider: LIFI_PROVIDER_ENABLED,
      enableRelayProvider: RELAY_PROVIDER_ENABLED,
    )

  proc defaultCreateAccountRequest*(): CreateAccountRequest =
    return CreateAccountRequest(
        rootDataDir: main_constants.STATUSGODIR,
        kdfIterations: KDF_ITERATIONS,
        customizationColor: DEFAULT_CUSTOMIZATION_COLOR,
        logLevel: some(main_constants.getStatusGoLogLevel()),
        logFilePath: main_constants.LOGDIR,
        wakuV2LightClient: main_constants.IS_MOBILE,
        wakuV2Nameserver: if main_constants.IS_MOBILE: some(MOBILE_WAKU_V2_NAMESERVER) else: none(string),
        wakuV2EnableMissingMessageVerification: true,
        wakuV2EnableStoreConfirmationForMessagesSent: true,
        previewPrivacy: true,
        autoRefreshTokensEnabled: true,
        torrentConfigEnabled: some(false),
        torrentConfigPort: some(TORRENT_CONFIG_PORT),
        keycardPairingDataFile: main_constants.KEYCARDPAIRINGDATAFILE,
        walletSecretsConfig: buildWalletSecrets(),
        walletConfig: buildWalletConfig(),
        apiConfig: defaultApiConfig(),
        walletConnectProjectID: main_constants.WALLET_CONNECT_PROJECT_ID,
      )

  proc buildCreateAccountRequest(password: string, displayName: string, imagePath: string,
    imageCropRectangle: ImageCropRectangle, thirdpartyServicesEnabled: bool,
    zeroOnboarded = false): CreateAccountRequest =
    var request = defaultCreateAccountRequest()
    request.password = hashPassword(password)
    request.displayName = displayName
    request.imagePath = imagePath
    request.imageCropRectangle = imageCropRectangle
    request.thirdpartyServicesEnabled = thirdpartyServicesEnabled
    request.zeroOnboarded = zeroOnboarded
    return request

  proc createAccountAndLogin*(self: Service, password: string, displayName: string,
    imagePath: string, imageCropRectangle: ImageCropRectangle, thirdpartyServicesEnabled: bool,
    zeroOnboarded = false): string =
    try:
      let request = buildCreateAccountRequest(password, displayName, imagePath, imageCropRectangle,
        thirdpartyServicesEnabled, zeroOnboarded)
      let response = status_account.createAccountAndLogin(request)

      if not response.result.contains("error"):
        error "invalid status-go response", response
        return "invalid response: no error field found"

      let error = response.result["error"].getStr
      if error == "":
        debug "Account saved succesfully"
        self.events.emit(SIGNAL_LOGIN_REQUEST_ACCEPTED, LoginRequestAcceptedArgs(seq: toLoginSeq(response.result)))
        return ""

      error "createAccountAndLogin status-go error: ", error
      return "createAccountAndLogin failed: " & error

    except Exception as e:
      error "failed to create account or login", procName="createAccountAndLogin", errName = e.name, errDesription = e.msg
      return e.msg

  proc importAccountAndLogin*(self: Service,
    mnemonic: string,
    password: string,
    displayName: string,
    imagePath: string,
    imageCropRectangle: ImageCropRectangle,
    keycardInstanceUID: string,
    keycardSecureChannelV2: bool,
    thirdpartyServicesEnabled: bool
  ): string =

    var request = RestoreAccountRequest(
      mnemonic: mnemonic,
      createAccountRequest: buildCreateAccountRequest(password, displayName, imagePath, imageCropRectangle, thirdpartyServicesEnabled),
    )
    request.createAccountRequest.keycardInstanceUID = keycardInstanceUID
    request.createAccountRequest.keycardSecureChannelV2 = keycardSecureChannelV2

    self.restoreAccountAndLogin(request)

  proc restoreKeycardAccountAndLoginV2*(self: Service,
    keyUid: string,
    instanceUid: string,
    keycardSecureChannelV2: bool,
    keycardKeys: KeycardExportedKeysDto,
    thirdpartyServicesEnabled: bool
    ): string =

    let keycard = KeycardData(
      keyUid: keyUid,
      address: keycardKeys.masterKey.address,
      whisperPrivateKey: keycardKeys.whisperKey.privateKey,
      whisperPublicKey: keycardKeys.whisperKey.publicKey,
      whisperAddress: keycardKeys.whisperKey.address,
      walletPublicKey: keycardKeys.walletKey.publicKey,
      walletAddress: keycardKeys.walletKey.address,
      walletRootAddress: keycardKeys.walletRootKey.address,
      eip1581Address: keycardKeys.eip1581Key.address,
      encryptionPublicKey: keycardKeys.encryptionKey.publicKey,
      walletXPub: keycardKeys.extendedPublicKey.xpub,
      coldWallet: ColdWalletTypeStatusKeycard,
    )

    var request = RestoreAccountRequest(
      keycard: keycard,
      createAccountRequest: buildCreateAccountRequest(
        password = "",
        displayName = "",
        imagePath = "",
        imageCropRectangle = ImageCropRectangle(),
        thirdpartyServicesEnabled
      ),
    )
    request.createAccountRequest.keycardInstanceUID = instanceUid
    request.createAccountRequest.keycardSecureChannelV2 = keycardSecureChannelV2

    return self.restoreAccountAndLogin(request)

  proc restoreAccountAndLogin(self: Service, request: RestoreAccountRequest): string =
    try:
      let response = status_account.restoreAccountAndLogin(request)

      if not response.result.contains("error"):
        error "invalid status-go response", response
        return "invalid response: no error field found"

      let error = response.result["error"].getStr
      if error == "":
        debug "Account saved succesfully"
        self.events.emit(SIGNAL_LOGIN_REQUEST_ACCEPTED, LoginRequestAcceptedArgs(seq: toLoginSeq(response.result)))
        return ""

      error "restoreAccountAndLogin status-go error: ", error
      return "restoreAccountAndLogin failed: " & error

    except Exception as e:
      error "restore account failed", procName="restoreAccountAndLogin", errName = e.name, errDesription = e.msg

  proc deleteMultiaccount*(self: Service, keyUid: string): string =
    let (displayName, otherProfiles) = self.localProfileNames(keyUid)
    try:
      let response = status_account.deleteMultiaccount(keyUid, joinPath(main_constants.ROOTKEYSTOREDIR, keyUid))

      if not response.result.contains("error"):
        error "invalid status-go response", response
        raise newException(RpcException, "invalid response: no error field found")

      let error = response.result["error"].getStr
      if error != "":
        raise newException(RpcException, error)
      debug "Account deleted succesfully"
    except Exception as e:
      error "deleteMultiaccount failed", procName="deleteMultiaccount", errName = e.name, errDesription = e.msg
      return "deleteMultiaccount failed: " & e.msg

    self.clearOpenedAccountsCache()
    singletonInstance.localAccountSettings.removeAccount(keyUid, displayName, otherProfiles)
    return ""

  proc removeLocalProfileData*(self: Service, keyUid: string) =
    ## The profile's qt/<keyUid> settings, for a delete that failed after removing the record.
    let (displayName, otherProfiles) = self.localProfileNames(keyUid)
    self.clearOpenedAccountsCache()
    singletonInstance.localAccountSettings.removeAccount(keyUid, displayName, otherProfiles)

  proc createAccountFromPrivateKey*(self: Service, privateKey: string): GeneratedAccountDto =
    if privateKey.len == 0:
      error "empty private key"
      return
    try:
      let response = status_account.createAccountFromPrivateKey(privateKey)
      return toGeneratedAccountDto(response.result)
    except Exception as e:
      error "error: ", procName="createAccountFromPrivateKey", errName = e.name, errDesription = e.msg

  proc createAccountFromMnemonic*(self: Service, mnemonic: string, paths: seq[string]): GeneratedAccountDto =
    if mnemonic.len == 0:
      error "empty mnemonic"
      return
    try:
      let response = status_account.createAccountFromMnemonicAndDeriveAccountsForPaths(mnemonic, paths)
      return toGeneratedAccountDto(response.result)
    except Exception as e:
      error "error: ", procName="createAccountFromMnemonicAndDeriveAccountsForPaths", errName = e.name, errDesription = e.msg

  proc createAccountFromMnemonic*(self: Service, mnemonic: string, includeEncryption = false, includeWhisper = false,
    includeRoot = false, includeDefaultWallet = false, includeEip1581 = false): GeneratedAccountDto =
    var paths: seq[string]
    if includeEncryption:
      paths.add(PATH_ENCRYPTION)
    if includeWhisper:
      paths.add(PATH_WHISPER)
    if includeRoot:
      paths.add(PATH_WALLET_ROOT)
    if includeDefaultWallet:
      paths.add(PATH_DEFAULT_WALLET)
    if includeEip1581:
      paths.add(PATH_EIP_1581)
    return self.createAccountFromMnemonic(mnemonic, paths)

  proc deriveAccountsPublicInfoFromExtendedPublicKeyForPaths*(self: Service, extendedPublicKey: string, paths: seq[string]): DerivedAccounts =
    if extendedPublicKey.len == 0:
      error "empty extended public key"
      return
    try:
      let response = status_account.deriveAccountsPublicInfoFromExtendedPublicKeyForPaths(extendedPublicKey, paths)
      if not response.error.isNil:
        error "error: ", procName="deriveAccountsPublicInfoFromExtendedPublicKeyForPaths", errName = response.error.message, errDesription = response.error.message
        return
      return toDerivedAccounts(response.result)
    except Exception as e:
      error "error: ", procName="deriveAccountsPublicInfoFromExtendedPublicKeyForPaths", errName = e.name, errDesription = e.msg

  proc deriveExtendedPublicKeyAtPath*(self: Service, mnemonic: string, passphrase: string, path: string): string =
    if mnemonic.len == 0:
      error "empty mnemonic"
      return
    try:
      let response = status_account.deriveExtendedPublicKeyAtPath(mnemonic, passphrase, path)
      if not response.error.isNil:
        error "error: ", procName="deriveExtendedPublicKeyAtPath", errName = response.error.message, errDesription = response.error.message
        return
      return response.result.getStr
    except Exception as e:
      error "error: ", procName="deriveExtendedPublicKeyAtPath", errName = e.name, errDesription = e.msg

  proc convertURCryptoHDKeyToXPub*(self: Service, ur: string): string =
    if ur.len == 0:
      error "empty ur"
      return
    try:
      let response = status_account.convertURCryptoHDKeyToXPub(ur)
      if not response.error.isNil:
        error "error: ", procName="convertURCryptoHDKeyToXPub", errName = response.error.message, errDesription = response.error.message
        return
      return response.result.getStr
    except Exception as e:
      error "error: ", procName="convertURCryptoHDKeyToXPub", errName = e.name, errDesription = e.msg

  proc fetchAddressesFromNotImportedMnemonic*(self: Service, mnemonic: string, paths: seq[string])=
    let arg = FetchAddressesFromNotImportedMnemonicArg(
      mnemonic: mnemonic,
      paths: paths,
      tptr: fetchAddressesFromNotImportedMnemonicTask,
      vptr: cast[uint](self.vptr),
      slot: "onAddressesFromNotImportedMnemonicFetched",
    )
    self.threadpool.start(arg)

  proc onAddressesFromNotImportedMnemonicFetched*(self: Service, jsonString: string) {.slot.} =
    var data = DerivedAddressesFromNotImportedMnemonicArgs()
    try:
      let response = parseJson(jsonString)
      data.error = response["error"].getStr()
      if data.error.len == 0:
        data.derivations = toGeneratedAccountDto(response["derivedAddresses"]).derivedAccounts.derivations
    except Exception as e:
      error "error: ", procName="fetchAddressesFromNotImportedMnemonic", errName = e.name, errDesription = e.msg
      data.error = e.msg
    self.events.emit(SIGNAL_DERIVED_ADDRESSES_FROM_NOT_IMPORTED_MNEMONIC_FETCHED, data)

  proc buildLoginRequest(self: Service, account: AccountDto, passwordHash: string, chatPrivateKey: string = "",
      mnemonic: string = "", walletXPub: string = "", dek: string = ""): LoginAccountRequest =
    result = LoginAccountRequest(
      keyUid: account.keyUid,
      kdfIterations: account.kdfIterations,
      passwordHash: passwordHash,
      dek: dek,
      keycardWhisperPrivateKey: chatPrivateKey,
      walletXPub: walletXPub,
      mnemonic: mnemonic,
      walletSecretsConfig: buildWalletSecrets(),
      walletConfig: buildWalletConfig(),
      bandwidthStatsEnabled: false,
      apiConfig: defaultApiConfig(),
      walletConnectProjectID: main_constants.WALLET_CONNECT_PROJECT_ID,
      wakuV2Nameserver: if main_constants.IS_MOBILE: MOBILE_WAKU_V2_NAMESERVER else: "",
      logFilePath: main_constants.LOGDIR,
    )

    if main_constants.runtimeLogLevelSet():
      result.runtimeLogLevel = main_constants.getStatusGoLogLevel()

  proc doLogin(self: Service, account: AccountDto, passwordHash: string, chatPrivateKey: string = "", mnemonic: string = "",
    walletXPub: string = "", dek: string = "") =
    let request = self.buildLoginRequest(account, passwordHash, chatPrivateKey, mnemonic, walletXPub, dek)

    let response = status_account.loginAccount(request)

    if response.result{"error"}.getStr != "":
      self.events.emit(SIGNAL_LOGIN_ERROR, LoginErrorArgs(error: response.result{"error"}.getStr))
      return

    debug "login request accepted, waiting for node.login signal"
    self.events.emit(SIGNAL_LOGIN_REQUEST_ACCEPTED, LoginRequestAcceptedArgs(seq: toLoginSeq(response.result)))

  proc bootLoginRecord*(self: Service, keyUid: string): string =
    ## The boot-login record for the logged-in profile, built with the same builders as a
    ## regular login. Empty when the feature is off or the platform has no boot login.
    when not defined(android):
      return ""
    else:
      if not RESUME_AFTER_RESTART_ENABLED:
        return ""
      let account = self.getLoggedInAccount()
      if keyUid.len == 0 or account.keyUid != keyUid:
        return ""
      var request = self.buildLoginRequest(account, passwordHash = "")
      return buildBootLoginRecord(keyUid,
        status_account.initializeApplicationRequest(main_constants.STATUSGODIR), request.toJson())

  proc bootLoginRecordForResumedSession*(self: Service): string =
    ## The record a resumed session keeps current (see resumedSessionKeepsBootLoginRecord).
    let account = self.getLoggedInAccount()
    if not resumedSessionKeepsBootLoginRecord(singletonInstance.localAccountSettings.getStayLoggedIn(),
        keycardProfile = account.keycardPairing.len > 0):
      return ""
    self.bootLoginRecord(account.keyUid)

  proc login*(self: Service, account: AccountDto, hashedPassword: string, chatPrivateKey: string = "", mnemonic: string = "",
    walletXPub: string = "", dek: string = "") =
    try:
      self.doLogin(account, hashedPassword, chatPrivateKey, mnemonic, walletXPub, dek)

    except Exception as e:
      error "login failed", errName = e.name, errDesription = e.msg
      self.events.emit(SIGNAL_LOGIN_ERROR, LoginErrorArgs(error: e.msg))

  proc isProfileMigratedToDEKEncryption*(self: Service, keyUid: string): bool =
    try:
      let response = status_privacy.getProfileEncryptionInfo(keyUid)
      return response.result{"migrated"}.getBool(false)
    except Exception as e:
      error "error: ", procName="isProfileMigratedToDEKEncryption", errName = e.name, errDesription = e.msg
    return false

  proc convertRegularProfileKeypairToKeycard*(self: Service, keycardUid, currentPassword: string, newPassword: string,
      keycardSecureChannelV2: bool) =
    var accountDataJson = %* {
      "key-uid": self.getLoggedInAccount().keyUid,
      "kdfIterations": KDF_ITERATIONS
    }
    var settingsJson = %* { }

    # An applet 4.x keycard has no pairing to copy; status-go marks the account itself
    if not keycardSecureChannelV2:
      self.addKeycardDetails(keycardUid, settingsJson, accountDataJson)

    let hashedCurrentPassword = hashPassword(currentPassword)
    let arg = ConvertRegularProfileKeypairToKeycardTaskArg(
      tptr: convertRegularProfileKeypairToKeycardTask,
      vptr: cast[uint](self.vptr),
      slot: "onConvertRegularProfileKeypairToKeycard",
      accountDataJson: accountDataJson,
      settingsJson: settingsJson,
      keycardUid: keycardUid,
      hashedCurrentPassword: hashedCurrentPassword,
      newPassword: newPassword,
      keycardSecureChannelV2: keycardSecureChannelV2,
    )

    if not self.isProfileMigratedToDEKEncryption(self.getLoggedInAccount().keyUid):
      DB_BLOCKED_DUE_TO_PROFILE_MIGRATION = true
    self.threadpool.start(arg)

  proc onConvertRegularProfileKeypairToKeycard*(self: Service, response: string) {.slot.} =
    var result = false
    try:
      let rpcResponse = Json.decode(response, RpcResponse[JsonNode])
      if(rpcResponse.result.contains("error")):
        let errMsg = rpcResponse.result["error"].getStr
        if(errMsg.len == 0):
          result = true
        else:
          error "error: ", procName="onConvertRegularProfileKeypairToKeycard", errDesription = errMsg
    except Exception as e:
      error "error handilng migrated keypair response", procName="onConvertRegularProfileKeypairToKeycard", errDesription=e.msg
    self.events.emit(SIGNAL_CONVERTING_PROFILE_KEYPAIR, ResultArgs(success: result))

  proc convertKeycardProfileKeypairToRegular*(self: Service, mnemonic: string, currentPassword: string, newPassword: string) =
    let hashedNewPassword = hashPassword(newPassword)
    let arg = ConvertKeycardProfileKeypairToRegularTaskArg(
      tptr: convertKeycardProfileKeypairToRegularTask,
      vptr: cast[uint](self.vptr),
      slot: "onConvertKeycardProfileKeypairToRegular",
      mnemonic: mnemonic,
      currentPassword: currentPassword,
      hashedNewPassword: hashedNewPassword
    )

    if not self.isProfileMigratedToDEKEncryption(self.getLoggedInAccount().keyUid):
      DB_BLOCKED_DUE_TO_PROFILE_MIGRATION = true
    self.threadpool.start(arg)

  proc onConvertKeycardProfileKeypairToRegular*(self: Service, response: string) {.slot.} =
    var result = false
    try:
      let rpcResponse = Json.decode(response, RpcResponse[JsonNode])
      if(rpcResponse.result.contains("error")):
        let errMsg = rpcResponse.result["error"].getStr
        if(errMsg.len == 0):
          result = true
        else:
          error "failed to convert keycard account", procName="onConvertKeycardProfileKeypairToRegular", errDesription = errMsg
    except Exception as e:
      error "error handilng migrated keypair response", procName="onConvertKeycardProfileKeypairToRegular", errDesription=e.msg
    self.events.emit(SIGNAL_CONVERTING_PROFILE_KEYPAIR, ResultArgs(success: result))

  proc verifyPassword*(self: Service, password: string): bool =
    try:
      let hashedPassword = hashPassword(password)
      let response = status_account.verifyPassword(hashedPassword)
      return response.result.getBool
    except Exception as e:
      error "error: ", procName="verifyPassword", errName = e.name, errDesription = e.msg
    return false

  proc getKdfIterations*(self: Service): int =
    return KDF_ITERATIONS

  proc delete*(self: Service) =
    self.QObject.delete

  proc fetchLoginState*(self: Service): LoginStateDto =
    try:
      let response = status_account.getLoginState()
      result = toLoginStateDto(response.result)
    except Exception as e:
      result = LoginStateDto(state: LoginState.None, error: e.msg)
    if result.readFailed:
      error "fetchLoginState failed", error = result.error
