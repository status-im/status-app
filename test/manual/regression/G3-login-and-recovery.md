# G3: Login and recovery

- **Covers:** SC-LOGIN-01, -02, -03, -04, -10, -12, -14, -15, -21, -22, SC-SEED-01, -02, -04, -09, -10, SC-SGUP-01.
- **Platforms:** Android, iOS, macOS.
- **Time:** 60 minutes per platform.
- **Why it has exact steps:** a recovery phrase that does not restore the same wallet is the worst failure this app can have, and it is only found by comparing addresses character by character.

## Before you start

- A clean install of the 2.40 candidate. No existing profile on the device. Desktop: uninstalling keeps the data folder, so remove or rename the data folder too.
- Paper or a password manager entry for a throwaway recovery phrase. Never photograph it.
- *Quit* means: on mobile, swipe the app away from recent apps; on desktop, Quit from the app menu or the tray icon, not the window's close button.

## Part 1: create, back up, restore

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:hn79 --> | Open the app for the first time. | The welcome screen offers to create a profile and to log in. No crash. | **NO-SHIP** (crash at launch) |
| 2 <!-- id:g4gn --> | Create a profile with a password. Try a password that is too short first. | The short password is refused. The screen warns that the password cannot be recovered. A valid password is accepted. | File a bug |
| 3 <!-- id:axws --> | Finish onboarding. Note whether the app offers biometrics during onboarding. | You reach the main screen. 2.40 removed the biometrics page from onboarding; biometrics are turned on in settings, and a popup may also offer them. | Record what you see |
| 4 <!-- id:qphp --> | **Record** the wallet address of the default account in full. | | |
| 5 <!-- id:rrju --> | Back up the recovery phrase: reveal it, write it down, confirm the words asked for. Enter one wrong word first. | The wrong word is refused. The right words are accepted. | File a bug |
| 6 <!-- id:nav7 --> | QA only, throwaway phrase only: while the phrase is shown, try to take a screenshot. Android: also try a screen recording and `adb shell screencap`. | Android: record whether each was blocked, and whether 2.39.4 blocks it on the same device. iPhone and desktop: the system does not let an app block screenshots, so record only whether the app warns or hides the phrase. Delete anything captured at once, including from the recently deleted folder. This step is the one exception to rule 3. | Record only. Report privately if the phrase can be captured where 2.39.4 blocked it |
| 7 <!-- id:vy96 --> | Remove the profile: uninstall and reinstall the candidate. Desktop: quit, remove the data folder, start again. | The app is back at the welcome screen with no profile. | File a bug |
| 8 <!-- id:99jf --> | Log in with the recovery phrase from step 5. Set a new password. | The profile is restored. | **NO-SHIP** |
| 9 <!-- id:qab9 --> | Compare the wallet address with step 4, every character. | Identical. | **NO-SHIP** |
| 10 <!-- id:zp6a --> | Try to add the same recovery phrase again as another profile. | Refused with "The entered recovery phrase is already added". | File a bug |
| 11 <!-- id:zq9k --> | Enter a phrase with one misspelled word. | Refused with "Invalid recovery phrase". You cannot continue. | File a bug |

## Part 2: login, sign-out, saved password

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 12 <!-- id:qhye --> | Sign out. Cancel at the confirmation. | You stay logged in. | File a bug |
| 13 <!-- id:522c --> | Sign out and confirm. | You return to the login screen without the app restarting: no splash screen. | File a bug |
| 14 <!-- id:tqp6 --> | Log in with a wrong password. | Refused with "Password incorrect" and a "Forgot password?" link. The field is ready for another try. | File a bug |
| 15 <!-- id:uj8x --> | Log in with the right password. | Login succeeds. | **NO-SHIP** if a correct password is refused |
| 16 <!-- id:tcq7 --> | Open the password page in settings. Turn on "Save password on this device for automatic login" and authenticate. | The switch turns on. The information button beside it says the password is stored in the system's secure storage. On a Mac, authenticate means the profile password or Touch ID, whichever the app asks for. Linux: if the page says "Secure storage is unavailable on this device", record steps 16 to 18 as not applicable. That is not a bug. | File a bug |
| 17 <!-- id:zjsa --> | Quit the app and open it. | The app logs in without asking for the password. | File a bug |
| 18 <!-- id:jmy7 --> | Sign out, then quit and open the app. | The app asks for the password. Signing out removes the saved password. | File a bug: this is a security expectation. Record a message such as "Failed to turn off automatic login — sign out aborted" |
| 19 <!-- id:c4mb --> | Turn on biometric login on the password page in settings. Quit and open the app. | Biometrics are asked for and log you in. | File a bug |
| 20 <!-- id:2mt2 --> | Fail biometrics on purpose. Android: use a finger that is not enrolled, three times, or tap the cancel or password option. iPhone with Face ID: cover the camera, twice. Mac: use a finger that is not enrolled, or press Cancel. | The app falls back to the password field, and the password logs you in. | File a bug |
| 21 <!-- id:yguj --> | Create a second profile from the login screen. Switch between the two. | Each profile opens its own data: its own chats, accounts and balances. The saved-password choice of one does not apply to the other. | **NO-SHIP** if one profile opens the other's data |

The Keycard checks are in [G1 part 4](G1-upgrade.md), because they start from a 2.39.4 profile.

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step. Also record: `Address before and after restore match: yes / no`.

Do not write the address of a wallet that holds real funds. Throwaway addresses only.

## Checked against

- **Read in the 2.40 code:** recovery wording "Log in with your Status recovery phrase", "Invalid recovery phrase", "The entered recovery phrase is already added", "This password can't be recovered" (`ui/app/AppLayouts/Onboarding/`); the removal of `EnableBiometricsPage.qml`; sign-out without restart (`SignOutConfirmationDialog.qml`); "Password incorrect" (`ui/app/AppLayouts/Onboarding/pages/LoginScreen.qml`); the saved-password switch and its texts (`ui/imports/shared/views/StayLoggedInSectionView.qml`). The switch is in settings, not on the login screen.
- **From a spec checked on 26 November against 2.40:** every SC-LOGIN scenario used here, including saved password and sign-out removing it.
- **From specs last checked in March:** SC-SEED and SC-SGUP details, including the exact minimum password length, which is why step 2 does not name a number.
- **Not checked:** whether screenshots of the phrase are blocked on each platform; the exact behaviour of each platform's biometric prompt in step 20. Recovery from a local backup file (SC-SEED-11, -12) and login by syncing from another device are not in this scenario. Syncing is in G5; the backup file should be named as not tested unless a charter covers it.
