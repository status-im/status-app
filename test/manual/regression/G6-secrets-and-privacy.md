# G6: Secrets and privacy

- **Who:** QA only. Findings are reported **privately** to the release owner, not in a public issue. The steps are public; a failed result is not. See [Reporting privately](README.md#reporting-privately).
- **Time:** 75 minutes. Part 1 is the core; parts 2 and 3 are run if time allows.
- **Why:** the login, password and encryption code changed in 2.40, and Android now sends data between the app and its service in a new way. A change like that can start writing a secret into a log without anyone noticing. Users of this app chose it for privacy; they would count any of the items below as a broken promise.

**What this check can and cannot show.** It searches a few files for secrets written as plain text. "No match" means "no plain-text secret in the files searched". It does not mean no secret is logged: a secret that is encoded or split across lines is missed. The report must not say "no secrets logged", "encryption verified" or "keys safe". Reading the device's memory, taking data off a rooted phone, and intercepting network traffic belong to a specialist audit.

## Part 1: no plain-text secret in the logs or the data folder (40 min; one desktop platform and Android)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:pqxq --> | Create a throwaway profile. **Invent your own password** for it: long, with a rare word in it, and not used anywhere else. Write down its recovery phrase. For the send in step 3, fund a new account from a testnet faucet. Do **not** import the team's shared funded account into this profile: this test searches the logs for keys, and a shared key must never be in a file you search or attach. | | |
| 2 <!-- id:c9j6 --> | In the advanced settings, under "Developer features", turn on "Debug". The app logs you out and back in. If the switch is disabled, the log level was set when the app was started; record that. Note the log folder: the advanced settings page shows it next to "Application Logs". Android: run `adb logcat -c`, then `adb logcat -b all > logcat.txt` on a computer. | | |
| 3 <!-- id:k2hu --> | Do each of these once: log in; sign out; log in with a wrong password; change the password; turn "Save password on this device for automatic login" on and off, and leave it on; reveal the recovery phrase; restore a second profile from a recovery phrase; reveal a private key if the app offers it; send a testnet transaction; run the encryption update if the profile offers it. | | |
| 4 <!-- id:um4w --> | Quit the app. Search every file in the log folder, the backend's own log files in the data folder, any crash report, `logcat.txt`, and (Android) the output of `adb bugreport`, for each of these: the old and new password; three words in a row from each recovery phrase, and the two rarest single words; the first 12 characters of the private key, with and without `0x`. Example: `grep -rn -F '<your password>' <folder>`. | No match. | Proposed no-ship result ([question 1](README.md#open-questions)). Report privately at once. Do not attach the file to anything public |
| 5 <!-- id:kmn2 --> | Search the same files for the words `password`, `mnemonic`, `seed`, `privateKey`. Read the value beside each match. | Each value is empty, masked or absent. | Report privately |
| 6 <!-- id:r652 --> | Desktop, with the saved password still on: search the whole data folder for the password. | No match. The password is in the system's secure storage, not in a file. | Proposed no-ship result. Report privately |
| 7 <!-- id:h3mn --> | Repeat steps 3 and 4 on Android with "Debug" **off**, which is how users run the app. | No match. | As step 4 |
| 8 <!-- id:mj7q --> | Search the same files for the wallet address and for the text of one chat message you sent. | Record what is found. Addresses in a debug log may be accepted; message text should not be there. | Report privately |
| 9 <!-- id:8wrt --> | Delete the log files, `logcat.txt` and the bug report, and run `adb logcat -c`. Remove the profile. | | |

## Part 2: what the device shows to others (20 min; Android and iOS)

For each row, do the same on 2.39.4 and on the candidate, and record both. A difference is the finding.

| # | Do | Record |
| --- | --- | --- |
| 10 <!-- id:87vq --> | Lock the phone. Receive a 1:1 message and a community mention. | What the lock screen shows: sender, message text, community name. Whether a setting controls it and whether the setting still works. |
| 11 <!-- id:tyjw --> | Open the app switcher (recent apps) while a chat is open, and while the recovery phrase is shown. | Whether the preview shows the content. |
| 12 <!-- id:8m7v --> | Copy a wallet address and a recovery phrase word. Wait two minutes. Paste in another app. | Whether the clipboard still holds it. |
| 13 <!-- id:yqdz --> | Send a photo taken with location turned on. On the receiving device, save it and read its details. | Whether the location and the phone model are still in the file. |
| 14 <!-- id:ahcm --> | In the messaging settings, find "Website link previews". For each of "Always ask", "Always show previews" and "Never show previews": paste a link into the message field and wait without sending. | Whether a preview is fetched before you send, for each option. |
| 15 <!-- id:zf4p --> | Turn on the saved password. Then add a new fingerprint or face in the system settings, or remove the screen lock. Open the app. | Whether the app still logs in by itself. Record 2.39.4's biometric login in the same test. |
| 16 <!-- id:z478 --> | Turn on the saved password, uninstall the app, install it again. | Whether anything of the old profile or its saved password comes back. An iPhone keeps keychain entries after an uninstall. |

## Part 3: outside services (15 min; desktop, only if a proxy tool is available)

| # | Do | Record |
| --- | --- | --- |
| 17 <!-- id:gwxk --> | In the privacy and security settings, turn off "Third-party services". The app asks you to log in again, and the wallet, the market, the browser and some community features stop working. Turn off "Receive Status News via RSS" too. Start the app behind a proxy that lists the hosts it contacts. Use chat for five minutes. | The list of hosts. Compare with the same five minutes on 2.39.4 in the same state. |

A new host with third-party services turned off is reported privately to the release owner.

## Record

Use the [result table](README.md#how-to-record-a-result). For parts 2 and 3 the value column holds what 2.39.4 did and what the candidate did. Keep this record out of the shared sheet if it contains a finding: send it to the release owner.

## Checked against

- **Read in the 2.40 code:** the "Debug" switch under "Developer features", its log-out notice and the log folder beside "Application Logs" (`ui/app/AppLayouts/Profile/views/AdvancedView.qml`); the "Website link previews" options (`MessagingView.qml`); the single "Third-party services" switch and what it turns off (`PrivacyAndSecurityView.qml`, `ThirdpartyServicesPopup.qml`). On mobile, tapping "Application Logs", or shaking the phone twice within 3 seconds, opens a popup that shares the logs.
- **From public guidance, not from this project:** checking logs for sensitive data, and screenshots and app-switcher previews of sensitive screens, are standard checks in OWASP's mobile testing guide (storage and platform groups).
- **Not checked:** where the backend writes its own logs and crash reports. What the intended behaviour is for every row in parts 2 and 3: none of it is in a spec that QA read. Whether the app strips location from photos.
