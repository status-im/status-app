import nimqml, json, stint, strutils, std/[options, strformat], chronicles

import io_interface
import ../io_interface as delegate_interface
import view, controller, model

import app/core/eventemitter
import app_service/service/settings/service as settings_service
import app_service/service/ens/service as ens_service
import app_service/service/network/service as network_service
import app_service/service/ens/utils as ens_utils
import app_service/service/ens/tx_update
import app_service/service/ens/list_rows
import app_service/service/ens/connection
import app_service/service/wallet_account/service as wallet_account_service
import app_service/service/token/service as token_service
from app_service/service/transaction/dto import PendingTransactionTypeDto

export io_interface

logScope:
  topics = "profile-section-ens-usernames-module"

include app_service/common/json_utils

const cancelledRequest* = "cancelled"

type
  Module* = ref object of io_interface.AccessInterface
    delegate: delegate_interface.AccessInterface
    view: View
    viewVariant: QVariant
    controller: Controller
    moduleLoaded: bool
    events: EventEmitter
    connectionChecks: ConnectionCheckGuard
    unresolvedReverts: UnresolvedReverts

proc newModule*(
  delegate: delegate_interface.AccessInterface, events: EventEmitter,
  settingsService: settings_service.Service, ensService: ens_service.Service,
  walletAccountService: wallet_account_service.Service,
  networkService: network_service.Service,
  tokenService: token_service.Service,
): Module =
  result = Module()
  result.delegate = delegate
  result.view = view.newView(result)
  result.viewVariant = newQVariant(result.view)
  result.controller = controller.newController(result, events, settingsService, ensService, walletAccountService,
    networkService, tokenService)
  result.moduleLoaded = false
  result.events = events

method delete*(self: Module) =
  self.view.delete
  self.viewVariant.delete
  self.controller.delete

method load*(self: Module) =
  self.controller.init()

  let txLink = self.controller.getAppNetwork().blockExplorerUrl & EXPLORER_TX_PATH
  let addressLink = self.controller.getAppNetwork().blockExplorerUrl & EXPLORER_ADDRESS_PATH
  self.view.load(txLink, addressLink)

  self.events.on(SIGNAL_WALLET_ACCOUNT_NETWORK_ENABLED_UPDATED) do(e: Args):
    self.controller.fixPreferredName(true)

  self.controller.fixPreferredName()

method isLoaded*(self: Module): bool =
  return self.moduleLoaded

method viewDidLoad*(self: Module) =
  let rows = rowsOnLoad(
    self.controller.getAllMyEnsUsernames(includePendingEnsUsernames = false),
    self.controller.getMyPendingEnsUsernames())
  for row in rows:
    self.view.model().addItem(Item(chainId: row.chainId, ensUsername: row.ensUsername, isPending: row.isPending))

  self.moduleLoaded = true
  self.delegate.ensUsernamesModuleDidLoad()

method getModuleAsVariant*(self: Module): QVariant =
  return self.viewVariant

method checkEnsUsernameAvailability*(self: Module, desiredEnsUsername: string, statusDomain: bool) =
  self.controller.checkEnsUsernameAvailability(desiredEnsUsername, statusDomain)

method ensUsernameAvailabilityChecked*(self: Module, ensUsername: string, normalizedName: string,
    availabilityStatus: string, ownerAddress: string, minLength: int) =
  self.view.sendUsernameAvailabilityCheckedSignal(ensUsername, normalizedName, availabilityStatus, ownerAddress,
    minLength)

proc checkConnection(self: Module, chainId: int, ensUsernames: seq[string]) =
  self.controller.checkEnsUsernamesConnection(chainId, ensUsernames, self.connectionChecks.startCheck())

method checkEnsUsernamesConnection*(self: Module) =
  let chainId = self.controller.getAppNetwork().chainId
  self.checkConnection(chainId, self.view.model().confirmedEnsUsernames(chainId))

method ensUsernamesConnectionChecked*(self: Module, chainId: int, generation: int, checked: seq[EnsUsernameConnection]) =
  let confirmed = self.view.model().confirmedEnsUsernames(chainId)
  for c in checked:
    let stale = self.connectionChecks.isStale(generation, chainId, c.ensUsername)
    if not connectionResultApplies(c.ensUsername in confirmed, stale):
      continue
    let row = mergeConnection(self.view.model().connectionRow(chainId, c.ensUsername), c.connection)
    self.view.model().updateConnection(chainId, c.ensUsername, row)

method numOfPendingEnsUsernames*(self: Module): int =
  return self.controller.getMyPendingEnsUsernames().len

method fetchDetailsForEnsUsername*(self: Module, chainId: int, ensUsername: string) =
  self.controller.fetchDetailsForEnsUsername(chainId, ensUsername)

method onDetailsForEnsUsername*(self: Module, chainId: int, ensUsername: string, address: string, pubkey: string, isStatus: bool,
  expirationTime: int) =
  self.view.processObtainedEnsUsermesDetails(chainId, ensUsername, address, pubkey, isStatus, expirationTime)

proc onEnsUsernameRemoved(self: Module, chainId: int, ensUsername: string, repairPreferredName = true) =
  if repairPreferredName and self.controller.getPreferredEnsUsername() == ensUsername:
    self.controller.fixPreferredName(ignoreCurrentValue = true, removedEnsUsername = ensUsername)
  self.view.model().removeItemByEnsUsername(chainId, ensUsername)

method removeEnsUsername*(self: Module, chainId: int, ensUsername: string): bool =
  if (not self.controller.removeEnsUsername(chainId, ensUsername)):
    info "an error occurred removing ens username", methodName="removeEnsUsername", ensUsername, chainId
    return false
  self.onEnsUsernameRemoved(chainId, ensUsername)
  return true

method connectOwnedUsername*(self: Module, ensUsername: string, isStatus: bool) =
  let chainId = self.controller.getAppNetwork().chainId
  let finalEnsUsername = ens_utils.addDomain(ensUsername)
  if(not self.controller.addEnsUsername(chainId, finalEnsUsername)):
    info "an error occurred saving ens username", methodName="connectOwnedUsername"
    return
  self.controller.fixPreferredName()
  self.view.model().addItem(Item(chainId: chainId, ensUsername: finalEnsUsername, isPending: false))

proc applyRowChange(self: Module, chainId: int, ensUsername: string, change: EnsRowChange) =
  case change.kind
  of EnsRowUnchanged:
    discard
  of EnsRowAddPending:
    if self.view.model().containsEnsUsername(chainId, ensUsername):
      self.view.model().updatePendingStatus(chainId, ensUsername, true)
    else:
      self.view.model().addItem(Item(chainId: chainId, ensUsername: ensUsername, isPending: true))
  of EnsRowMarkPending:
    self.view.model().updatePendingStatus(chainId, ensUsername, true)
  of EnsRowRemove:
    self.view.model().removeItemByEnsUsername(chainId, ensUsername)
  of EnsRowUpdatePendingAndClearConnection:
    self.view.model().updatePendingStatus(chainId, ensUsername, change.isPending)
    self.view.model().updateConnection(chainId, ensUsername, EnsConnectionRow())
  of EnsRowAdd:
    self.view.model().addItem(Item(chainId: chainId, ensUsername: ensUsername, isPending: change.isPending))
  of EnsRowClearPendingAndRecheck:
    self.view.model().updatePendingStatus(chainId, ensUsername, false)
    self.checkConnection(chainId, @[ensUsername])

method ensTransactionSent*(self: Module, trxType: string, chainId: int, ensUsername: string, txHash: string, err: string) =
  var finalError = err
  defer:
    self.view.emitTransactionWasSentSignal(trxType, chainId, txHash, ensUsername, finalError)
  if err.len != 0:
    error "sending ens tx failed", errMsg=err, methodName="ensTransactionSent"
    return
  let txType = parseEnum[PendingTransactionTypeDto](trxType, PendingTransactionTypeDto.Unknown)
  let change = rowChangeOnSent(txType, sendFailed = false)
  let finalEnsUsername = ens_utils.addDomain(ensUsername)
  self.connectionChecks.noteTx(chainId, finalEnsUsername)
  self.unresolvedReverts.forget(chainId, finalEnsUsername)
  if change.kind == EnsRowUnchanged:
    finalError = "unknown ens action"
    error "sending ens tx failed", errMsg=finalError, methodName="ensTransactionSent"
    return
  self.applyRowChange(chainId, finalEnsUsername, change)

method ensTransactionConfirmed*(self: Module, chainId: int, trxType: string, ensUsername: string, transactionHash: string,
    stillPending: bool) =
  let finalEnsUsername = ens_utils.addDomain(ensUsername)
  self.connectionChecks.noteTx(chainId, finalEnsUsername)
  self.unresolvedReverts.forget(chainId, finalEnsUsername)
  let appChainId = self.controller.getAppNetwork().chainId
  let txType = parseEnum[PendingTransactionTypeDto](trxType, PendingTransactionTypeDto.Unknown)
  let change = rowChangeOnConfirmed(txType,
    self.view.model().containsEnsUsername(chainId, finalEnsUsername), stillPending)
  if txType == PendingTransactionTypeDto.ReleaseENS:
    let preferredName = self.controller.getPreferredEnsUsername()
    let nextPreferredName = preferredNameAfterRelease(preferredName, finalEnsUsername, chainId, appChainId,
      self.controller.lookupMyEnsUsernames())
    if nextPreferredName != preferredName:
      self.controller.setPreferredName(nextPreferredName)
    self.onEnsUsernameRemoved(chainId, finalEnsUsername, repairPreferredName = false)
  else:
    if takesPreferredName(self.controller.getPreferredEnsUsername(), chainId, appChainId):
      self.controller.setPreferredName(finalEnsUsername)
    self.applyRowChange(chainId, finalEnsUsername, change)
  self.view.emitTransactionCompletedSignal(true, transactionHash, finalEnsUsername, trxType)

method ensTransactionReverted*(self: Module, chainId: int, trxType: string, ensUsername: string, transactionHash: string,
    stillPending: bool) =
  let finalEnsUsername = ens_utils.addDomain(ensUsername)
  self.connectionChecks.noteTx(chainId, finalEnsUsername)
  defer:
    self.view.emitTransactionCompletedSignal(false, transactionHash, finalEnsUsername, trxType)
  let txType = parseEnum[PendingTransactionTypeDto](trxType, PendingTransactionTypeDto.Unknown)
  let outcome = if stillPending: RevertUnresolved
    else: revertOutcome(txType, chainId, finalEnsUsername, self.controller.lookupMyEnsUsernames())
  let change = rowChangeOnReverted(stillPending, outcome)
  if change.kind == EnsRowUnchanged and not stillPending:
    self.unresolvedReverts.add(chainId, finalEnsUsername, txType)
    self.controller.scheduleSavedNamesRetry()
    return
  self.applyRowChange(chainId, finalEnsUsername, change)

method savedNamesRetryDue*(self: Module) =
  if self.unresolvedReverts.len == 0:
    return
  let decided = self.unresolvedReverts.resolve(self.controller.lookupMyEnsUsernames())
  if self.unresolvedReverts.len > 0:
    self.controller.scheduleSavedNamesRetry()
    return
  for d in decided:
    if not self.controller.isPendingEnsUsername(d.chainId, d.ensUsername):
      self.applyRowChange(d.chainId, d.ensUsername, rowChangeOnReverted(stillPending = false, d.outcome))

method getWalletDefaultAddress*(self: Module): string =
  return self.controller.getWalletDefaultAddress()

method getCurrentCurrency*(self: Module): string =
  return self.controller.getCurrentCurrency()

method getFiatValue*(self: Module, cryptoBalance: string, tokenKey: string): string =
  var floatCryptoBalance: float = 0
  try:
    floatCryptoBalance = parseFloat(cryptoBalance)
  except ValueError:
    return "0.00"

  if (cryptoBalance == "" or tokenKey == ""):
    return "0.00"

  let price = self.controller.getPriceForToken(tokenKey)
  let value = floatCryptoBalance * price
  return fmt"{value}"

method getCryptoValue*(self: Module, fiatAmount: string, tokenKey: string): string =
  var fiatAmountBalance: float = 0
  try:
    fiatAmountBalance = parseFloat(fiatAmount)
  except ValueError:
    return "0.00"

  if (fiatAmount == "" or tokenKey == ""):
    return "0.00"

  let price = self.controller.getPriceForToken(tokenKey)
  let value = fiatAmountBalance / price
  return fmt"{value}"

method setPrefferedEnsUsername*(self: Module, ensUsername: string) =
  self.controller.setPreferredName(ensUsername)

method ensnameResolverAddress*(self: Module, ensUsername: string): string =
  return self.controller.ensnameResolverAddress(ensUsername)

method ensRegisteredAddressFetched*(self: Module, registeredAddress, error: string) =
  if error.len != 0:
    error "fetching ENS registered address failed", errMsg=error, methodName="ensRegisteredAddressFetched"
    return

  self.view.setEnsRegisteredAddress(registeredAddress)
