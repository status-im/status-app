# G1: Upgrade from 2.39.4

- **Covers:** SC-LOGIN-16, SC-LOGIN-01, SC-LOGIN-12, SC-AUTH-01, SC-AUTH-02, SC-DM-05, and the update to the new encryption format.
- **Platforms:** Android, iOS, macOS on the gate days. Windows in P1 step 11 and Linux in P2 step 10. The folding phone too, if a physical one is available (see P5).
- **Time:** about 3 hours for the first platform, including preparing the profiles. About 90 minutes for each further platform.
- **Why it is first:** only an upgraded profile can reach the encryption update, and automation cannot test an upgrade, because test builds cannot upgrade a release install.

## Before you start

- Install the released 2.39.4 build. Record its file name. iOS: 2.39.4 must come from the App Store or TestFlight, and the candidate by the same route, or the update will not install over it.
- Create profile **A** with a password, to the [standard profile recipe](README.md#standard-profile). Turn on biometric login if the device has it.
- Create profile **A2** the same way, with biometrics **off**. It is used in step 19.
- Fill in the snapshot table below for profile A.
- Profile **B** is a long-lived profile: first created on 2.38 or earlier, upgraded through each release since, and **never had its password changed on 2.39**. It is needed on one mobile platform and one desktop platform. The new encryption format arrived during 2.39: a password change on 2.39.4 already moves a profile to it, and a profile created on 2.39.4 may already be in it (see step 12 and [question 10](README.md#open-questions)). If that is so, **part 2 and steps 23 and 24 can only be run on profiles like B**, and several are needed because steps 23 and 24 may destroy theirs. To make one when none exists: install a 2.38 build, create the profile, then install 2.39.4 over it. If no such profile can be made, write "not tested: encryption update" in the report; do not record part 2 as run. Do not use a personal profile that holds real funds.
- Turn on a screen recording before step 1 and before step 13. Some results in this scenario are messages that show for a few seconds only.

"Save password on this device for automatic login" does not exist in 2.39.4. Do not look for it before the upgrade.

Desktop wording: *quit* means Quit from the app menu or the tray icon. *The device* means the computer. The profile menu is the one behind your profile picture.

| Snapshot before upgrade | Value |
| --- | --- |
| Account names and addresses | |
| Balance per account and token | |
| Saved address | |
| Last message in the 1:1 chat | |
| Number of messages in the 1:1 chat | |
| Number of joined communities | |
| Changed settings | |
| Biometric login on or off | |
| Free storage on the device | |

## Part 1: upgrade

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:24eh --> | Install the 2.40 candidate over 2.39.4. Do not uninstall first. Desktop: run the new installer or replace the app, leaving the data folder alone. | The install completes as an update. Mobile: one app icon, not two. | Mobile: two icons means the build has the wrong package name. Stop: this is not the candidate. |
| 2 <!-- id:q7y2 --> | Open the app from a cold start. Record the seconds from opening the app to the login screen. | The login screen shows profile A. No crash, no blank window. | **NO-SHIP** (crash at launch) |
| 3 <!-- id:bukf --> | Log in with the password. Record the time from "Log In" to the main screen. | Login succeeds. | **NO-SHIP** (login fails after upgrade) |
| 4 <!-- id:5p4d --> | Compare accounts, addresses and balances with the snapshot. | Every account is present. Addresses match exactly. Balances match once loaded. | **NO-SHIP** if an account is missing or an address differs |
| 5 <!-- id:efjt --> | Open the 1:1 chat and scroll to the oldest message. | All messages are present, in order. The image, the reply and the reaction show. Emoji are drawn clearly, not as empty boxes. | File a bug. **NO-SHIP** if history is lost |
| 6 <!-- id:ffp4 --> | Open the group chat and the community. | Membership is unchanged. Both channels show their history. | **NO-SHIP** if history or membership is lost |
| 7 <!-- id:3knx --> | Send one message in the 1:1 chat and receive one reply from a second device. | Both are delivered. | File a bug |
| 8 <!-- id:yzun --> | Check the saved address and the three changed settings. | All are unchanged. | File a bug |
| 9 <!-- id:uz9z --> | Sign out from the profile menu. | A "Sign out" confirmation asks first. After you confirm, the app returns to the login screen **without restarting**: no splash screen. | File a bug. Record any message such as "Signing out did not complete" |
| 10 <!-- id:ntvm --> | Log in again, with biometrics if they were on. | Login succeeds. | **NO-SHIP** |
| 11 <!-- id:342g --> | Quit the app (mobile: swipe it away from recent apps; desktop: Quit from the menu or tray, not the window's close button) and open it again. | The app opens to the login screen. | File a bug |

## Part 2: move to the new encryption format

Run on profile A after part 1 passes, and on profile B.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 12 <!-- id:gvmt --> | Open the password page in settings. Find "Save password on this device for automatic login". | **Either** the switch is disabled, with the text "To use this feature, update your password (you can provide the same one) or migrate to the new encryption format" and a button **"Migrate to the new encryption format"**. **Or** the switch can be used and there is no button: this profile is already in the new format. Record which. | If profile A shows no button, part 2 can only be run on profile B. On Linux, "Secure storage is unavailable on this device" hides the button: record it as not applicable |
| 13 <!-- id:ahn6 --> | Press "Migrate to the new encryption format" and authenticate. | A window titled "Updating encryption" covers the app. It cannot be closed. It says not to quit the app or turn off the device. | File a bug if the window can be closed |
| 14 <!-- id:2euv --> | Wait. Do not touch the device. Record how long it takes. Watch for short messages at the bottom or top of the screen and **screenshot every one**. | The window changes to "Encryption updated" with a "Log in again" button. | **NO-SHIP** if it never finishes or a message starts "Failed to migrate to the new encryption format". Record the full error text |
| 15 <!-- id:rr6h --> | Press "Log in again" and log in with the same password. | Login succeeds. | **NO-SHIP** |
| 16 <!-- id:2vyq --> | Repeat steps 4 to 6. | Nothing is lost. | **NO-SHIP** |
| 17 <!-- id:vjz4 --> | If biometrics were on: open the password page in settings and read the biometric switch. Then quit the app, open it and log in. | If step 14 showed "Biometric login disabled — re-enable it in Settings", the switch is off: record it as a finding, turn it on again and check that biometric login then works. If no such message showed, the switch is still on and biometric login works. | File a bug if the switch is on but biometric login fails, or off with no message shown |
| 18 <!-- id:eehm --> | Change the password. Leave "Also re-encrypt my data with a new encryption key" off. | The window says the change "takes a moment" and you stay logged in. The result says "Password changed". | File a bug |
| 19 <!-- id:ymph --> | On profile **A2**, or a second profile like B, that step 12 showed as not yet in the new format: change the password without pressing the migrate button first. This route already exists in 2.39.4; the check is that it still works after the upgrade. | The confirmation says the data must be re-encrypted in a "one-time process" and that "Future password changes will be instant". It finishes and asks you to log in again. After login, repeat steps 4 to 6: nothing is lost. | **NO-SHIP** if it never finishes or data is lost |
| 20 <!-- id:rtyj --> | On each profile whose password changed: sign out and log in with the new password. Then try the old password once. | The new one works. The old one is refused with "Password incorrect". | **NO-SHIP** if the new password fails |
| 21 <!-- id:8zbh --> | Turn on "Save password on this device for automatic login" and authenticate. Quit and open the app. | The switch can now be used. The app logs in without asking. | File a bug |

## Part 3: interruption (Android, once)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 22 <!-- id:kh84 --> | Prepare a fresh 2.39.4 profile and install the candidate over it. Open the app, enter the password and tap "Log In". Five seconds later run `adb shell am force-stop app.status.mobile` (confirm the package name with `adb shell pm list packages \| grep status`). Open the app again. | The app recovers and logs in. No data is lost. | **NO-SHIP** if the profile cannot be opened |
| 23 <!-- id:5qpv --> | On a profile made only for this, with a chat history of at least 500 messages: start the encryption update (step 13). While "Updating encryption" shows, press Home, wait 60 seconds, and return. | Record what you see: still updating, finished, or failed. Record whether the screen stayed awake. | Result is a finding until product and development answer [question 3](README.md#open-questions). **NO-SHIP** if the profile can no longer be opened after doing only this |
| 24 <!-- id:yt2h --> | On another profile made only for this: start the encryption update and force-stop the app while it runs. Open the app. | Record what happens. The app's own text for the password change says that quitting "will lead to data corruption, loss of your Status profile and the inability to restart Status". | Record only, until question 3 is answered. Send the result to the release owner the same day |

## Part 4: Keycard profile (only with a real card)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 25 <!-- id:8hrd --> | On 2.39.4, create a Keycard profile. Install the candidate over it. Log in with the card. | Login works. The card is still paired. | **NO-SHIP** |
| 26 <!-- id:3dcd --> | Open the wallet. | The Keycard account still shows its Keycard badge. In 2.39 an upgraded profile lost it. | File a bug |
| 27 <!-- id:jjsx --> | Use the card to authorise one testnet send. | The card is asked for and the send completes. | **NO-SHIP** if signing fails |
| 28 <!-- id:z8z7 --> | Open the password page in settings. | Under "Save password on this device for automatic login": "Not available for Keycard profiles - the Keycard is always required to log in." No migrate button. | File a bug |

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step. Also record: `From: 2.39.4 <file> · Profile A, A2 or B, and the version B was first created on · Time for steps 2, 3 and 14 · Size of the data folder if you can read it`.

## Checked against

- **Read in the 2.40 code (master `50f27b9`):** the encryption update flow, its wording and its short messages (`ui/app/mainui/ProfileEncryptionMigrationFlow.qml`); the saved-password switch, the migrate button and the Keycard and secure-storage texts (`ui/imports/shared/views/StayLoggedInSectionView.qml`); the password change wording and the second way to migrate (`ui/app/AppLayouts/Profile/popups/ConfirmChangePasswordModal.qml`); sign-out wording (`SignOutConfirmationDialog.qml`, `SessionTransitionView.qml`); "Password incorrect" (`ui/app/AppLayouts/Onboarding/pages/LoginScreen.qml`); the Android package rule (`mobile/android/qt6/build.gradle`).
- **From a spec checked on 26 November:** SC-LOGIN-16 (upgrade keeps local preferences), SC-LOGIN-12.
- **Read in the 2.39.4 code:** the password change already carries the "one-time process" text, so the new encryption format arrived during 2.39. Only the migrate button and the saved password are new in 2.40.
- **Not checked:** whether a profile created on 2.39.4 is already in the new encryption format. That is decided in the backend, which was not read. Until a developer answers question 10, step 12 accepts both results, but only a profile that shows the button counts as a run of part 2. The label of the password page in the settings menu. What iOS and desktop do in step 1 if the build identifier differs. The intended behaviour for steps 23 and 24.
- **Known from 2.39:** an upgraded Keycard profile lost its Keycard badge in the wallet (step 26).
