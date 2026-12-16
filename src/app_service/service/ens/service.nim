import nimqml, os, tables, json, options, sequtils, strutils, stint, sugar, chronicles
import web3/eth_api_types, stew/byteutils, nimcrypto, json_serialization

import app/core/eventemitter
import app/core/tasks/[qt, threadpool]

import app/global/global_singleton
import backend/ens as status_ens
import backend/backend as status_go_backend

import utils as ens_utils
import tx_update
import connection
import names
export connection
import app_service/common/account_constants
import app_service/service/settings/service as settings_service
import app_service/service/wallet_account/service as wallet_account_service
import app_service/service/transaction/service as transaction_service
import app_service/service/network/service as network_service
import app_service/service/token/service as token_service
import app_service/service/eth/dto/coder
import dto/ens_username_dto

export ens_username_dto

logScope:
  topics = "ens-service"


const ENS_AVAILABILITY_STATUS_ALREADY_CONNECTED = "already-connected"
const ENS_AVAILABILITY_STATUS_AVAILABLE = "available"
const ENS_AVAILABILITY_STATUS_OWNED = "owned"
const ENS_AVAILABILITY_STATUS_CONNECTED = "connected"
const ENS_AVAILABILITY_STATUS_CONNECTED_DIFFERENT_KEY = "connected-different-key"
const ENS_AVAILABILITY_STATUS_TAKEN = "taken"
const ENS_AVAILABILITY_STATUS_ENS_V2 = "ensv2"
const ENS_AVAILABILITY_STATUS_UNSUPPORTED = "unsupported"
const ENS_AVAILABILITY_STATUS_PENDING = "pending"

include ../../common/json_utils
include async_tasks

type
  TransactionArgs = transaction_service.TransactionArgs
  EnsUsernameAvailabilityArgs* = ref object of Args
    availabilityStatus*: string
    ownerAddress*: string

  EnsUsernameDetailsArgs* = ref object of Args
    chainId*: int
    ensUsername*: string
    address*: string
    pubkey*: string
    isStatus*: bool
    expirationTime*: int

  GasPriceArgs* = ref object of Args
    gasPrice*: string

  EnsTransactionArgs* = ref object of Args
    chainId*: int
    txHash*: string
    ensUsername*: string
    transactionType*: string
    ## Another transaction of the same name has not settled yet.
    stillPending*: bool

  EnsTxResultArgs* = ref object of Args
    transactionType*: string
    chainId*: int
    ensUsername*: string
    txHash*: string
    error*: string

  EnsUsernameConnection* = object
    ensUsername*: string
    connection*: EnsConnection

  EnsUsernamesConnectionArgs* = ref object of Args
    chainId*: int
    generation*: int
    checked*: seq[EnsUsernameConnection]

  EnsRegisteredAddressArgs* = ref object of Args
    registeredAddress*: string
    error*: string

# Signals which may be emitted by this service:
const SIGNAL_ENS_USERNAME_AVAILABILITY_CHECKED* = "ensUsernameAvailabilityChecked"
const SIGNAL_ENS_USERNAME_DETAILS_FETCHED* = "ensUsernameDetailsFetched"
const SIGNAL_ENS_TRANSACTION_SENT* = "ensTransactionSent"
const SIGNAL_ENS_TRANSACTION_CONFIRMED* = "ensTransactionConfirmed"
const SIGNAL_ENS_TRANSACTION_REVERTED* = "ensTransactionReverted"
const SIGNAL_ENS_REGISTERED_ADDRESS_FETCHED* = "ensRegisteredAddressFetched"
const SIGNAL_ENS_USERNAMES_CONNECTION_CHECKED* = "ensUsernamesConnectionChecked"
const SIGNAL_ENS_SAVED_NAMES_RETRY* = "ensSavedNamesRetry"

const SAVED_NAMES_RETRY_DELAY_MS = 10_000

QtObject:
  type
    Service* = ref object of QObject
      events: EventEmitter
      threadpool: ThreadPool
      pendingEnsUsernames*: Table[string, EnsUsernameDto]
      settingsService: settings_service.Service
      walletAccountService: wallet_account_service.Service
      transactionService: transaction_service.Service
      networkService: network_service.Service
      tokenService: token_service.Service
      savedNamesRetryScheduled: bool

  ## Forward declarations
  proc add*(self: Service, chainId: int, username: string): bool
  proc remove*(self: Service, chainId: int, username: string): bool
  proc getEnsRegisteredAddressAsync*(self: Service)

  proc delete*(self: Service)
  proc newService*(
      events: EventEmitter,
      threadpool: ThreadPool,
      settingsService: settings_service.Service,
      walletAccountService: wallet_account_service.Service,
      transactionService: transaction_service.Service,
      networkService: network_service.Service,
      tokenService: token_service.Service
      ): Service =
    new(result, delete)
    result.QObject.setup
    result.events = events
    result.threadpool = threadpool
    result.pendingEnsUsernames = initTable[string, EnsUsernameDto]()
    result.settingsService = settingsService
    result.walletAccountService = walletAccountService
    result.transactionService = transactionService
    result.networkService = networkService
    result.tokenService = tokenService

  proc getChainId(self: Service): int =
    return self.networkService.getAppNetwork().chainId

  proc formatUsername(self: Service, username: string, isStatus: bool): string =
    result = username
    if isStatus:
      result = ens_utils.addDomain(result)

  proc updateEnsUsernames(self: Service, chainId: int, transactionHash: string, status: string,
      sendDetails: SendDetailsDto) =
    let update = takeEnsTxUpdate(self.pendingEnsUsernames, chainId, transactionHash, status, sendDetails)
    let data = EnsTransactionArgs(chainId: update.chainId, txHash: transactionHash, ensUsername: update.username,
      transactionType: $update.txType, stillPending: update.stillPending)
    case update.kind:
    of EnsTxConfirmed:
      self.events.emit(SIGNAL_ENS_TRANSACTION_CONFIRMED, data)
    of EnsTxReverted:
      self.events.emit(SIGNAL_ENS_TRANSACTION_REVERTED, data)
    of EnsTxNone:
      discard

  proc doConnect(self: Service) =
    self.events.on(SIGNAL_TRANSACTION_SENT) do(e:Args):
      let args = TransactionArgs(e)
      let txType = SendType(args.sendDetails.sendType)
      if txType != SendType.ENSRegister and txType != SendType.ENSSetPubKey and txType != SendType.ENSRelease:
        return
      if args.sendDetails.errorResponse.routeNeedsReview():
        # nothing was sent; the send modal fetches a new route
        return

      let err = if not args.sendDetails.errorResponse.isNil: args.sendDetails.errorResponse.details else: ""
      # nil when building or sending failed
      let txHash = if args.sentTransaction.isNil: "" else: args.sentTransaction.hash
      var dto = EnsUsernameDto(
        chainId: args.sendDetails.fromChain,
        username: args.sendDetails.username,
        txHash: txHash,
        txStatus: args.status
      )
      case txType:
      of SendType.ENSRegister: dto.txType = RegisterENS
      of SendType.ENSSetPubKey: dto.txType = SetPubKey
      else: dto.txType = ReleaseENS

      if err.len == 0:
        self.pendingEnsUsernames.trackEnsTx(dto)

      let data = EnsTxResultArgs(
        transactionType: $dto.txType,
        chainId: args.sendDetails.fromChain,
        ensUsername: args.sendDetails.username,
        txHash: txHash,
        error: err
      )
      self.events.emit(SIGNAL_ENS_TRANSACTION_SENT, data)

    self.events.on(SIGNAL_TRANSACTION_STATUS_CHANGED) do(e:Args):
      let args = TransactionArgs(e)
      self.updateEnsUsernames(args.sentTransaction.fromChain, args.sentTransaction.hash, args.status, args.sendDetails)

  proc init*(self: Service) =
    self.doConnect()

    try:
      let response = status_ens.getPendingUsernames()
      if response.error.isNil:
        self.pendingEnsUsernames = restorePendingEnsUsernames(response.result)
      else:
        error "error restoring pending ens usernames", msg = response.error.message
    except Exception as e:
      error "error restoring pending ens usernames", msg = e.msg

    self.getEnsRegisteredAddressAsync()

  proc getMyPendingEnsUsernames*(self: Service): seq[EnsUsernameDto] =
    return pendingNames(self.pendingEnsUsernames)

  proc isPendingEnsUsername*(self: Service, chainId: int, username: string): bool =
    return self.getMyPendingEnsUsernames().anyIt(it.chainId == chainId and it.username.addDomain() == username.addDomain())

  ## Emits SIGNAL_ENS_SAVED_NAMES_RETRY after a delay, once however often it is asked for.
  proc scheduleSavedNamesRetry*(self: Service) =
    if self.savedNamesRetryScheduled:
      return
    self.savedNamesRetryScheduled = true
    self.threadpool.start(SavedNamesRetryTaskArg(
      tptr: savedNamesRetryTask,
      vptr: cast[uint](self.vptr),
      slot: "onSavedNamesRetry",
      delayMs: SAVED_NAMES_RETRY_DELAY_MS
    ))

  proc onSavedNamesRetry*(self: Service, response: string) {.slot.} =
    self.savedNamesRetryScheduled = false
    self.events.emit(SIGNAL_ENS_SAVED_NAMES_RETRY, Args())

  ## The saved usernames, or none when they could not be read.
  proc lookupMyEnsUsernames*(self: Service): Option[seq[EnsUsernameDto]] =
    try:
      let rpcResponse = status_ens.getEnsUsernames()
      if rpcResponse.error != nil:
        error "failed to get ens usernames", procName="lookupMyEnsUsernames", error = $rpcResponse.error
        return
      if rpcResponse.result.kind != JArray:
        warn "expected response is not a json array", procName="lookupMyEnsUsernames"
        return
      var saved: seq[EnsUsernameDto]
      for jsonContact in rpcResponse.result:
        saved.add(jsonContact.toEnsUsernameDto())
      return some(saved)
    except Exception as e:
      error "error occurred", procName="lookupMyEnsUsernames", msg = e.msg

  proc getAllMyEnsUsernames*(self: Service, includePending: bool): seq[EnsUsernameDto] =
    result = self.lookupMyEnsUsernames().get(@[])
    if (includePending):
      for dto in self.getMyPendingEnsUsernames():
        result.add(dto)

  proc add*(self: Service, chainId: int, username: string): bool =
    try:
      let response = status_ens.add(chainId, username)
      if (not response.error.isNil):
        let msg = response.error.message
        error "error adding ens username ", msg
        return false
    except Exception as e:
      error "error occurred", procName="add", msg = e.msg
      return false
    return true

  proc remove*(self: Service, chainId: int, username: string): bool =
    try:
      let response = status_ens.remove(chainId, username)
      if (not response.error.isNil):
        let msg = response.error.message
        error "error removing ens username ", msg
        return false
    except Exception as e:
      error "error occurred", procName="remove", msg = e.msg
      return false
    return true

  proc onEnsUsernameAvailabilityChecked*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "expected response is not a json object")

      if responseObj.contains("error"):
        raise newException(CatchableError, responseObj{"error"}.getStr)

      var availablilityStatus: string
      var ownerAddress: string
      discard responseObj.getProp("availability", availablilityStatus)
      discard responseObj.getProp("ownerAddress", ownerAddress)
      let data = EnsUsernameAvailabilityArgs(availabilityStatus: availablilityStatus, ownerAddress: ownerAddress)
      self.events.emit(SIGNAL_ENS_USERNAME_AVAILABILITY_CHECKED, data)
    except Exception as e:
      error "error: ", procName="onEnsUsernameAvailabilityChecked", msg = e.msg
      # notify view, this is important
      self.events.emit(SIGNAL_ENS_USERNAME_AVAILABILITY_CHECKED, EnsUsernameAvailabilityArgs())

  proc checkEnsUsernameAvailability*(self: Service, ensUsername: string, isStatus: bool) =
    let dto = EnsUsernameDto(chainId: self.getChainId(),
                             username: self.formatUsername(ensUsername, isStatus))
    if self.getMyPendingEnsUsernames().anyIt(it.chainId == dto.chainId and it.username.addDomain() == dto.username):
      let data = EnsUsernameAvailabilityArgs(availabilityStatus: ENS_AVAILABILITY_STATUS_PENDING)
      self.events.emit(SIGNAL_ENS_USERNAME_AVAILABILITY_CHECKED, data)
      return
    let arg = CheckEnsAvailabilityTaskArg(
      tptr: checkEnsAvailabilityTask,
      vptr: cast[uint](self.vptr),
      slot: "onEnsUsernameAvailabilityChecked",
      ensUsername: ensUsername,
      chainId: self.getChainId(),
      isStatus: isStatus,
      myPublicKey: self.settingsService.getPublicKey(),
      myAddresses: self.walletAccountService.getWalletAccounts().map(a => a.address),
      alreadyAdded: self.getAllMyEnsUsernames(false).find(dto) >= 0
    )
    self.threadpool.start(arg)

  proc onEnsUsernameDetailsFetched*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      if (responseObj.kind != JObject):
        raise newException(CatchableError, "expected response is not a json object")

      if responseObj.contains("error"):
        raise newException(CatchableError, responseObj{"error"}.getStr)

      var data = EnsUsernameDetailsArgs()
      discard responseObj.getProp("chainId", data.chainId)
      discard responseObj.getProp("ensUsername", data.ensUsername)
      discard responseObj.getProp("address", data.address)
      discard responseObj.getProp("pubkey", data.pubkey)
      discard responseObj.getProp("isStatus", data.isStatus)
      discard responseObj.getProp("expirationTime", data.expirationTime)
      self.events.emit(SIGNAL_ENS_USERNAME_DETAILS_FETCHED, data)
    except Exception as e:
      error "error: ", procName="onEnsUsernameDetailsFetched", msg = e.msg
      # notify view, this is important
      self.events.emit(SIGNAL_ENS_USERNAME_DETAILS_FETCHED, EnsUsernameDetailsArgs())

  proc onEnsUsernamesConnectionChecked*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      var data = EnsUsernamesConnectionArgs(chainId: responseObj{"chainId"}.getInt,
        generation: responseObj{"generation"}.getInt)
      for item in responseObj{"checked"}.getElems():
        let state = item{"state"}.getInt
        if state < ord(EnsConnectionState.low) or state > ord(EnsConnectionState.high):
          continue
        data.checked.add(EnsUsernameConnection(
          ensUsername: item{"ensUsername"}.getStr,
          connection: EnsConnection(state: EnsConnectionState(state),
            reconnectAddress: item{"reconnectAddress"}.getStr)
        ))
      self.events.emit(SIGNAL_ENS_USERNAMES_CONNECTION_CHECKED, data)
    except Exception as e:
      error "error: ", procName="onEnsUsernamesConnectionChecked", msg = e.msg

  proc checkEnsUsernamesConnection*(self: Service, chainId: int, ensUsernames: seq[string], generation: int) =
    if ensUsernames.len == 0:
      return
    let arg = CheckEnsUsernamesConnectionTaskArg(
      tptr: checkEnsUsernamesConnectionTask,
      vptr: cast[uint](self.vptr),
      slot: "onEnsUsernamesConnectionChecked",
      chainId: chainId,
      generation: generation,
      ensUsernames: ensUsernames,
      myPublicKey: self.settingsService.getPublicKey(),
      myAddresses: self.walletAccountService.getWalletAccounts().map(a => a.address)
    )
    self.threadpool.start(arg)

  proc fetchDetailsForEnsUsername*(self: Service, chainId: int, ensUsername: string) =
    var isStatus = false
    var username = ensUsername
    if ensUsername.endsWith(ens_utils.STATUS_DOMAIN):
      username = ensUsername.replace(ens_utils.STATUS_DOMAIN, "")
      isStatus = true

    let arg = EnsUsernamDetailsTaskArg(
      tptr: ensUsernameDetailsTask,
      vptr: cast[uint](self.vptr),
      slot: "onEnsUsernameDetailsFetched",
      ensUsername: username,
      chainId: chainId,
      isStatus: isStatus
    )
    self.threadpool.start(arg)

  proc extractCoordinates(self: Service, pubkey: string):tuple[x: string, y:string] =
    result = ("0x" & pubkey[4..67], "0x" & pubkey[68..131])

  proc ensnameResolverAddress*(self: Service, username: string): (string) =
    try:
      let usernameWithDomain = ens_utils.addDomain(username)
      let res = status_ens.resolver(self.getChainId(), usernameWithDomain)
      if res.error != nil:
        raise newException(ValueError, res.error.message)
      return res.result.getStr
    except Exception as e:
      error "Error getting ENS resolver address", err=e.msg
      return ""

  proc onEnsRegisteredAddressFetched*(self: Service, response: string) {.slot.} =
    try:
      let responseObj = response.parseJson
      if responseObj.kind != JObject:
        raise newException(CatchableError, "expected response is not a json object")

      if responseObj.contains("error"):
        raise newException(CatchableError, responseObj{"error"}.getStr)

      var registeredAddress: string
      discard responseObj.getProp("registeredAddress", registeredAddress)
      let data = EnsRegisteredAddressArgs(registeredAddress: registeredAddress)
      self.events.emit(SIGNAL_ENS_REGISTERED_ADDRESS_FETCHED, data)
    except Exception as e:
      error "error: ", procName="onEnsRegisteredAddressFetched", msg = e.msg
      # notify view, this is important
      self.events.emit(SIGNAL_ENS_REGISTERED_ADDRESS_FETCHED, EnsRegisteredAddressArgs(error: e.msg))

  proc getEnsRegisteredAddressAsync*(self: Service) =
    let arg = GetEnsRegisteredAddressTaskArg(
      tptr: getEnsRegisteredAddressTask,
      vptr: cast[uint](self.vptr),
      slot: "onEnsRegisteredAddressFetched",
      chainId: self.getChainId()
    )
    self.threadpool.start(arg)

  proc resourceUrl*(self: Service, username: string): (string, string, string) =
    try:
      let response = status_ens.resourceURL(self.getChainId(), username)
      return (response.result{"Scheme"}.getStr, response.result{"Host"}.getStr, response.result{"Path"}.getStr)
    except Exception as e:
      error "Error getting ENS resourceUrl", username=username, exception=e.msg
      raise

  proc delete*(self: Service) =
    self.QObject.delete

