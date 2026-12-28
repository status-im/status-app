import std/[importutils, tables, unittest]

import app/core/eventemitter
import app/global/global_singleton
import app/global/user_profile
import app/modules/main/profile_section/wallet/accounts/module as accounts_module
import app/modules/main/profile_section/wallet/accounts/view as accounts_view
import app/modules/main/profile_section/wallet/io_interface as wallet_io
import app/modules/shared_models/keypair_item
import app/modules/shared_models/keypair_model
import app_service/service/currency/service as currency_service
import app_service/service/network/service as network_service
import app_service/service/settings/service as settings_service
import app_service/service/token/service as token_service
import app_service/service/wallet_account/service as wallet_account_service
import ./support/qt_app

privateAccess(UserProfile)
privateAccess(accounts_module.Module)
privateAccess(accounts_view.View)
privateAccess(settings_service.Service)
privateAccess(currency_service.Service)
privateAccess(wallet_account_service.Service)

ensureQtCoreApp()

const ProfileKeyUid = "profile-key-uid"

type
  WalletDelegate = ref object of wallet_io.AccessInterface
    loaded: bool

method viewDidLoad(self: WalletDelegate) =
  discard

method accountsModuleDidLoad(self: WalletDelegate) =
  self.loaded = true

proc profileKeypair(name: string): KeyPairItem =
  newKeyPairItem(keyUid = ProfileKeyUid, name = name, pairType = KeyPairType.Profile)

proc newAccountsModule(events: EventEmitter, settings: settings_service.Service): accounts_module.Module =
  let network = network_service.newService(events, settings)
  let tokens = token_service.newService(events, nil, network, settings)
  let currency = currency_service.newService(events, nil, tokens, settings)
  currency.currencyFormatCache = initTable[string, currency_service.CurrencyFormatDto]()
  let walletAccounts = wallet_account_service.newService(events, nil, settings, nil, tokens, network, currency)
  walletAccounts.keypairs = initTable[string, wallet_account_service.KeypairDto]()
  walletAccounts.watchOnlyAccounts = initTable[string, wallet_account_service.WalletAccountDto]()
  result = accounts_module.newModule(WalletDelegate(), events, walletAccounts, network)
  result.load()

suite "ENS preferred name updates the profile keypair":
  test "preferred ENS name replaces the profile keypair name":
    let profile = singletonInstance.userProfile
    let savedUid = profile.keyUid
    let savedDisplay = profile.displayName
    let savedPreferred = profile.preferredName
    defer:
      profile.keyUid = savedUid
      profile.setDisplayName(savedDisplay)
      profile.setPreferredName(savedPreferred)

    profile.keyUid = ProfileKeyUid
    profile.setDisplayName("Alice")
    profile.setPreferredName("")

    let events = createEventEmitter()
    let settings = settings_service.newService(events)
    settings.settings.displayName = "Alice"
    settings.settings.preferredName = ""

    let module = newAccountsModule(events, settings)
    defer: module.delete()
    module.view.setKeyPairModelItems(@[profileKeypair("Alice")])

    settings.settings.preferredName = "alice.eth"
    profile.setPreferredName("alice.eth")
    events.emit(settings_service.SIGNAL_PREFERRED_NAME_UPDATED, settings_service.SettingsTextValueArgs(value: "alice.eth"))

    let item = module.view.keyPairModel.findItemByKeyUid(ProfileKeyUid)
    check item.getName() == "alice.eth"
    check profile.getName() == "alice.eth"

  test "a later display name change keeps the preferred ENS name":
    let profile = singletonInstance.userProfile
    let savedUid = profile.keyUid
    let savedDisplay = profile.displayName
    let savedPreferred = profile.preferredName
    defer:
      profile.keyUid = savedUid
      profile.setDisplayName(savedDisplay)
      profile.setPreferredName(savedPreferred)

    profile.keyUid = ProfileKeyUid
    profile.setDisplayName("Alice")
    profile.setPreferredName("")

    let events = createEventEmitter()
    let settings = settings_service.newService(events)
    settings.settings.displayName = "Alice"
    settings.settings.preferredName = ""

    let module = newAccountsModule(events, settings)
    defer: module.delete()
    module.view.setKeyPairModelItems(@[profileKeypair("Alice")])

    profile.setDisplayName("Bob")
    events.emit(settings_service.SIGNAL_DISPLAY_NAME_UPDATED, settings_service.SettingsTextValueArgs(value: "Bob"))

    let item = module.view.keyPairModel.findItemByKeyUid(ProfileKeyUid)
    check item.getName() == "Bob"
    check profile.getName() == "Bob"

    settings.settings.preferredName = "alice.eth"
    profile.setPreferredName("alice.eth")
    events.emit(settings_service.SIGNAL_PREFERRED_NAME_UPDATED, settings_service.SettingsTextValueArgs(value: "alice.eth"))

    check item.getName() == "alice.eth"
    check profile.getName() == "alice.eth"

    profile.setDisplayName("Carol")
    events.emit(settings_service.SIGNAL_DISPLAY_NAME_UPDATED, settings_service.SettingsTextValueArgs(value: "Carol"))

    check item.getName() == "alice.eth"
    check profile.getName() == "alice.eth"
