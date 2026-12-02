# Zero-onboarding

On a first start with no profile on the device, the app creates a profile silently and opens the
main app, without asking anything. The profile has a generated password that is never shown or
stored; its data key (DEK) is kept in secure storage as a "Stay logged in" credential, and every
start logs in with it.

It is on by default; `FLAG_ZERO_ONBOARDING=0` turns it off (see [Switches](#switches)).

Until the user sets a password, the profile is limited: no Sign out and no Password settings,
anything that needs authentication or signing asks to create a password first (Keycard key pairs
keep their PIN), and the full address of the user's own accounts is hidden (elided, copy and
explorer links ask for a password; watch-only and Keycard accounts are shown as usual). Two banners
offer the way out:

- **Set password**: the profile becomes a regular profile for good.
- **Create / Log in**: signs out to Welcome. The zero-onboarded profile is deleted once another
  profile is created or logged in, the only way it is ever deleted; quitting before that reopens it.

The status-go side is a `zeroOnboarded` mark on the account row plus two calls that work only for
the logged-in, still marked profile: `SetZeroOnboardedProfilePassword` and
`ExportZeroOnboardedSessionDEK` (stores the credential again if it was never saved, e.g. the
Android UI process stopped during creation).

## Switches

| Switch | Values | Where it applies |
| --- | --- | --- |
| `FLAG_ZERO_ONBOARDING` | `1` (default), `0` | Kill switch. Read at runtime on desktop; fixed at build time on Android and iOS (pass it to `make mobile-run` / the mobile build). |
| `STATUS_TEST_ZERO_ONBOARDING` | `0` off, `1` on | For automated tests, one launch. Honoured only in desktop test mode (`STATUS_RUNTIME_TEST_MODE=1`) and in mobile builds made with `STATUSQ_TESTMODE=true`; ignored everywhere else. `1` never overrides the flag or an existing profile. |

Test mode (`STATUS_RUNTIME_TEST_MODE=1`) turns zero-onboarding off unless the test switch says `1`.

The existing e2e tests run with it off:

- **Desktop**: the launch is always in test mode (`test/e2e/driver/aut.py`).
- **Android**: Appium passes the switch as an intent extra of the same name
  (`--es STATUS_TEST_ZERO_ONBOARDING 0`, `test/e2e_appium/config`); the app keeps the last value
  for relaunches of the same install.
- **iOS**: Appium passes it in the launch environment (`appium:processArguments` `env`), for the
  launches the session starts. The CI iOS build is not made with `STATUSQ_TESTMODE=true`, so it
  ignores the switch: run the iOS e2e tests against a build made with `STATUSQ_TESTMODE=true` or
  with `FLAG_ZERO_ONBOARDING=0`, otherwise they start in the silently created profile instead of
  Welcome.

## Trying it locally

It needs working secure storage, otherwise the app shows Welcome as before:

- **macOS**: a signed build, see [macos-secure-storage-testing.md](macos-secure-storage-testing.md).
  An unsigned `make run` build has no secure storage.
- **Linux**: an unlocked Secret Service keyring (GNOME Keyring / KWallet). A locked keyring refuses
  the test write, so the app shows Welcome.
- **Windows**: works out of the box (DPAPI).
- **Android / iOS**: build with the flag on (the default), e.g. `make mobile-run`.

Start with an empty data dir, e.g. `make run-macos-signed ARGS="-d=/tmp/zero-onboarding"`.
To start over, quit and remove that dir. On Android, clear the app data
(`adb shell pm clear app.status.mobile.debug`).

The credential stays in the OS store after the data dir is removed (service
`StatusDesktop.AutoLogin`, account = key UID). It is harmless, because a new profile gets a new key
UID. Remove it in Keychain Access (macOS) or Seahorse (Linux) if you want a clean store.

## Reading the logs

`chronicles` logs `zero-onboarding disabled` with a `reason` whenever the app doesn't create a
profile at start:

| Reason | Meaning |
| --- | --- |
| `feature flag off` | `FLAG_ZERO_ONBOARDING=0`, or a mobile build made with it off |
| `test mode` / `test switch off` | an automated-test launch |
| `a profile exists` | any profile, zero-onboarded or not, is already on the device |
| `not at process start` | a sign-out back to Welcome in the same run |
| `profiles could not be listed` | the accounts list failed to load |

The QML side logs with the `zero-onboarding:` prefix:

| Message | Meaning |
| --- | --- |
| `secure storage unavailable` / `refuses writes` | no profile is created; Welcome is shown (retried when the app comes back on mobile) |
| `opening the profile` | the stored credential was found; logging in |
| `no usable credential … keeping the profile` | the credential was not found, could not be read or is not a DEK; the profile is kept, Welcome shows a notice and the next start tries again. "Not found" may only mean this build can't see the item (another keychain access group, a restored data dir), so it never deletes the profile |

## Where the code is

- Creation, reopening and removal: `src/app/modules/onboarding/module.nim`,
  `zero_onboarded_accounts.nim`, `ui/app/AppLayouts/Onboarding/OnboardingLayout.qml`,
  `StartupOnboardingWrapper.qml`
- Set password: `src/app_service/service/privacy/service.nim`,
  `ui/app/mainui/Handlers/CreatePasswordPopupHandler.qml`, `ui/imports/shared/popups/CreatePasswordPopup.qml`
- Gates and banners: `ui/app/mainui/ZeroOnboardingGate.qml`, `ZeroOnboardingAuthentication.qml`,
  `ZeroOnboardingBanner.qml`, `TermsOfUseBanner.qml`, `CreateOrLoginConfirmationPopup.qml`
- Credential repair at session start: `ui/app/mainui/ZeroOnboardedCredentialKeeper.qml`
- Android secure storage: `mobile/android/qt6/src/app/status/mobile/SecureStorageHelper.java`
- status-go: `pkg/backend/zero_onboarded.go`
