# Zero-onboarding

On a first start with no profile on the device, the app creates a profile silently and opens the
main app, without asking anything. The profile has a generated password that is never shown or
stored; its data key (DEK) is kept in secure storage as a "Stay logged in" credential, and every
start logs in with it.

It is off by default, behind `FLAG_ZERO_ONBOARDING` (see [Turning it on](#turning-it-on)).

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

## Turning it on

| Platform | How |
| --- | --- |
| Desktop | `FLAG_ZERO_ONBOARDING=1` in the environment of the app; read at runtime, e.g. `FLAG_ZERO_ONBOARDING=1 make run-macos-signed` |
| Android, iOS | `FLAG_ZERO_ONBOARDING=1` when building; fixed in the build, e.g. `FLAG_ZERO_ONBOARDING=1 make mobile-run` |

Test mode (`STATUS_RUNTIME_TEST_MODE=1`) keeps it off even with the flag on, so automated tests
start from Welcome.

## Trying it locally

It needs working secure storage, otherwise the app shows Welcome as before:

- **macOS**: a signed build, see [macos-secure-storage-testing.md](macos-secure-storage-testing.md).
  An unsigned `make run` build has no secure storage.
- **Linux**: an unlocked Secret Service keyring (GNOME Keyring / KWallet). A locked keyring refuses
  the test write, so the app shows Welcome.
- **Windows**: works out of the box (DPAPI).
- **Android / iOS**: a build with the flag on.

Start with an empty data dir, e.g.
`FLAG_ZERO_ONBOARDING=1 make run-macos-signed ARGS="-d=/tmp/zero-onboarding"`.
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
| `feature flag off` | `FLAG_ZERO_ONBOARDING` is not on (the default) |
| `test mode` | an automated-test launch |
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
