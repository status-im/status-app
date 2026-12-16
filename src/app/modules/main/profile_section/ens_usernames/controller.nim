import std/options
import uuids, chronicles
import io_interface

import app/global/global_singleton
import app/core/eventemitter
import app_service/service/settings/service as settings_service
import app_service/service/ens/service as ens_service
import app_service/service/network/service as network_service
import app_service/service/wallet_account/service as wallet_account_service
import app_service/service/token/service as token_service
import app_service/service/network/network_item

logScope:
  topics = "profile-section-ens-usernames-module-controller"

type
  Controller* = ref object of RootObj
    delegate: io_interface.AccessInterface
    events: EventEmitter
    settingsService: settings_service.Service
    ensService: ens_service.Service
    networkService: network_service.Service
    walletAccountService: wallet_account_service.Service
    tokenService: token_service.Service
    connectionKeycardResponse: UUID

proc newController*(
  delegate: io_interface.AccessInterface, events: EventEmitter,
  settingsService: settings_service.Service, ensService: ens_service.Service,
  walletAccountService: wallet_account_service.Service, networkService: network_service.Service,
  tokenService: token_service.Service,
): Controller =
  result = Controller()
  result.delegate = delegate
  result.events = events
  result.settingsService = settingsService
  result.ensService = ensService
  result.walletAccountService = walletAccountService
  result.networkService = networkService
  result.tokenService = tokenService

proc delete*(self: Controller) =
  discard

proc init*(self: Controller) =
  self.events.on(SIGNAL_ENS_USERNAME_AVAILABILITY_CHECKED) do(e:Args):
    let args = EnsUsernameAvailabilityArgs(e)
    self.delegate.ensUsernameAvailabilityChecked(args.ensUsername, args.normalizedName, args.availabilityStatus,
      args.ownerAddress, args.minLength)

  self.events.on(SIGNAL_ENS_USERNAME_DETAILS_FETCHED) do(e:Args):
    let args = EnsUsernameDetailsArgs(e)
    self.delegate.onDetailsForEnsUsername(args.chainId, args.ensUsername, args.address, args.pubkey, args.isStatus, args.expirationTime)

  self.events.on(SIGNAL_ENS_TRANSACTION_SENT) do(e:Args):
    let args = EnsTxResultArgs(e)
    self.delegate.ensTransactionSent(args.transactionType, args.chainId, args.ensUsername, args.txHash, args.error)

  self.events.on(SIGNAL_ENS_TRANSACTION_CONFIRMED) do(e:Args):
    let args = EnsTransactionArgs(e)
    self.delegate.ensTransactionConfirmed(args.chainId, args.transactionType, args.ensUsername, args.txHash,
      args.stillPending)

  self.events.on(SIGNAL_ENS_TRANSACTION_REVERTED) do(e:Args):
    let args = EnsTransactionArgs(e)
    self.delegate.ensTransactionReverted(args.chainId, args.transactionType, args.ensUsername, args.txHash,
      args.stillPending)

  self.events.on(SIGNAL_ENS_SAVED_NAMES_RETRY) do(e:Args):
    self.delegate.savedNamesRetryDue()

  self.events.on(SIGNAL_ENS_USERNAMES_CONNECTION_CHECKED) do(e:Args):
    let args = EnsUsernamesConnectionArgs(e)
    self.delegate.ensUsernamesConnectionChecked(args.chainId, args.generation, args.checked)

  self.events.on(SIGNAL_ENS_REGISTERED_ADDRESS_FETCHED) do(e:Args):
    let args = EnsRegisteredAddressArgs(e)
    self.delegate.ensRegisteredAddressFetched(args.registeredAddress, args.error)

proc getAppNetwork*(self: Controller): NetworkItem =
  return self.networkService.getAppNetwork()

proc checkEnsUsernameAvailability*(self: Controller, desiredEnsUsername: string, statusDomain: bool) =
  self.ensService.checkEnsUsernameAvailability(desiredEnsUsername, statusDomain)

proc getMyPendingEnsUsernames*(self: Controller): seq[EnsUsernameDto] =
  return self.ensService.getMyPendingEnsUsernames()

proc lookupMyEnsUsernames*(self: Controller): Option[seq[EnsUsernameDto]] =
  return self.ensService.lookupMyEnsUsernames()

proc isPendingEnsUsername*(self: Controller, chainId: int, ensUsername: string): bool =
  return self.ensService.isPendingEnsUsername(chainId, ensUsername)

proc scheduleSavedNamesRetry*(self: Controller) =
  self.ensService.scheduleSavedNamesRetry()

proc getAllMyEnsUsernames*(self: Controller, includePendingEnsUsernames: bool): seq[EnsUsernameDto] =
  return self.ensService.getAllMyEnsUsernames(includePendingEnsUsernames)

proc fetchDetailsForEnsUsername*(self: Controller, chainId: int, ensUsername: string) =
  self.ensService.fetchDetailsForEnsUsername(chainId, ensUsername)

proc addEnsUsername*(self: Controller, chainId: int, ensUsername: string): bool =
  return self.ensService.add(chainId, ensUsername)

proc removeEnsUsername*(self: Controller, chainId: int, ensUsername: string): bool =
  return self.ensService.remove(chainId, ensUsername)

proc checkEnsUsernamesConnection*(self: Controller, chainId: int, ensUsernames: seq[string], generation: int) =
  self.ensService.checkEnsUsernamesConnection(chainId, ensUsernames, generation)

proc getPreferredEnsUsername*(self: Controller): string =
  return self.settingsService.getPreferredName()

proc setPreferredName*(self: Controller, preferredName: string) =
  if(self.settingsService.savePreferredName(preferredName)):
    singletonInstance.userProfile.setPreferredName(preferredName)
  else:
    info "an error occurred saving prefered ens username", methodName="setPreferredName"

proc fixPreferredName*(self: Controller, ignoreCurrentValue: bool = false, removedEnsUsername: string = "") =
  # TODO: Remove this workaround and make proper prefferedName-chainId database storage
  let currentPreferredName = singletonInstance.userProfile.getPreferredName()
  if (not ignoreCurrentValue and currentPreferredName.len > 0):
    return
  let saved = self.lookupMyEnsUsernames()
  if saved.isNone:
    return
  let currentChainId = self.getAppNetwork().chainId
  var firstEnsName = ""
  for ensUsername in saved.get:
    if ensUsername.chainId == currentChainId and ensUsername.username != removedEnsUsername:
      firstEnsName = ensUsername.username
      break
  if firstEnsName != currentPreferredName:
    self.setPreferredName(firstEnsName)

proc getWalletDefaultAddress*(self: Controller): string =
  return self.walletAccountService.getWalletAccount(0).address

proc getCurrentCurrency*(self: Controller): string =
  return self.settingsService.getCurrency()

proc getPriceForToken*(self: Controller, tokenKey: string): float64 =
  return self.tokenService.getPriceForToken(tokenKey)

proc ensnameResolverAddress*(self: Controller, ensUsername: string): string =
  return self.ensService.ensnameResolverAddress(ensUsername)
