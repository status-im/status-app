import std/[importutils, unittest]

import app/core/eventemitter
import app_service/service/accounts/service as accounts_service
import app_service/service/privacy/service as privacy_service
import app_service/service/settings/service as settings_service
import ./support/qt_app

privateAccess(settings_service.Service)

ensureQtCoreApp()

suite "profile keypair conversion cache":
  test "conversion clears the mnemonic and the migration flag immediately":
    let events = createEventEmitter()
    let settings = settings_service.newService(events)
    settings.settings.mnemonic = "seed words"
    settings.settings.profileMigrationNeeded = true
    var removed = 0
    var migration: seq[bool]
    events.on(settings_service.SIGNAL_MNEMONIC_REMOVED) do(e: Args):
      inc removed
    events.on(settings_service.SIGNAL_PROFILE_MIGRATION_NEEDED_UPDATED) do(e: Args):
      migration.add(settings_service.SettingsBoolValueArgs(e).value)

    settings.onProfileKeypairConverted()

    check settings.settings.mnemonic == ""
    check not settings.settings.profileMigrationNeeded
    check removed == 1
    check migration == @[false]

  test "privacy clears the cache only after a successful conversion":
    let events = createEventEmitter()
    let settings = settings_service.newService(events)
    settings.settings.mnemonic = "seed words"
    settings.settings.profileMigrationNeeded = true
    let privacy = privacy_service.newService(events, nil, settings, nil)
    privacy.init()

    events.emit(accounts_service.SIGNAL_CONVERTING_PROFILE_KEYPAIR,
      accounts_service.ResultArgs(success: false))
    check settings.settings.mnemonic == "seed words"
    check settings.settings.profileMigrationNeeded

    events.emit(accounts_service.SIGNAL_CONVERTING_PROFILE_KEYPAIR,
      accounts_service.ResultArgs(success: true))
    check settings.settings.mnemonic == ""
    check not settings.settings.profileMigrationNeeded
