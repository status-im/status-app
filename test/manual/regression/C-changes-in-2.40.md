# C1 to C5: Changes in 2.40 that sit under existing features

These five changes are not new features. They replace code underneath features users already have, so they belong to regression. Each check is short and aims at what that change can break. C2 steps 1 to 4 and C3 are on the second list in the [test case table](README.md#the-test-cases); the rest are on the third. A check that was not run is named in the report.

- **Who:** QA. A developer who did not write the change can run C1, C2 and C5, if QA gives them what the "You need" line names.
- **Time:** about 2 hours for all five.

**Words used here.** *Candidate*: the 2.40 build being tested. *Throwaway profile*: a profile made for testing, with no real money. *Profile B*: QA's long-lived test profile, described in G1. *NO-SHIP*: a failure serious enough that the release owner must hear about it now. *Record*: nothing written says what should happen, so write down what does happen; it is a finding, not a pass or fail.

In C3 and C5, which have no "If not" column: a crash or a button that does nothing is a bug rated Major; anything else that differs from the Expect column is a bug rated by the [severity scale](README.md#severity).

## C1: Message list (30 min; one mobile platform and one desktop)

**You need:** a profile with a long chat, supplied by QA, and a second device with a contact of that profile.

The message list was rewritten in 2.40. Use a chat with **at least 500 messages** that includes images, replies and links. Profile B from G1 usually has one; otherwise paste messages from a prepared list on a second device.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:ubbd --> | Open the chat. Scroll to the very first message. | Scrolling stays smooth. Older messages load without a gap, a jump or a duplicate. | File a bug. **NO-SHIP** if older messages cannot be reached |
| 2 <!-- id:494k --> | Scroll back to the newest message. | You land on the newest message. | File a bug |
| 3 <!-- id:ngdz --> | Tap a reply whose original message is far up. | The list jumps to the original and marks it. | File a bug |
| 4 <!-- id:5ge3 --> | Scroll up about 50 messages. The second device sends three messages. | Your position does not move. Record how the app shows that new messages arrived, and whether one tap takes you to them. | File a bug if your position jumps or there is no way to reach the new messages |
| 5 <!-- id:chbp --> | Leave the chat. The second device sends five messages. Open the chat. | The list opens at the first unread message, with an unread marker. | File a bug |
| 6 <!-- id:ewhy --> | Desktop: use the mouse wheel, PageUp, PageDown, Home and End. | Each moves the list as expected. Record any key that does nothing, and whether it worked in 2.39.4. | File a bug if it worked in 2.39.4 |
| 7 <!-- id:4any --> | Type a long message, scroll the list while the keyboard is open, then send. | The text is kept. The list goes to your new message. | File a bug |
| 8 <!-- id:bhm2 --> | Repeat steps 1, 4 and 5 in a busy community channel. | As above. | File a bug |

## C2: Sign-out without restart (25 min; Android and one desktop)

**You need:** two throwaway profiles on the test device, and a second device with a profile that is a contact of the first one.

In 2.39.4, signing out restarted the app, which cleared everything in memory. In 2.40 the app stays running, so anything left in memory can leak into the next login.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:xw4u --> | With two profiles on the device, log in to the first. Note its chats, wallet balance and display name. | | |
| 2 <!-- id:vwq2 --> | Start sending a large image, and sign out at once. | The app signs out. It may show "Finishing background work…" first. Record every message, especially "Signing out did not complete" or "Signed out, but Status could not get ready". | File a bug if the app is stuck for more than 2 minutes |
| 3 <!-- id:n3da --> | Log in to the **second** profile. Open the wallet, start a send and reach the sign screen, then cancel. | Only the second profile's chats, contacts, accounts, balances, display name and settings show. The send window offers only the second profile's accounts. Nothing from the first. | **NO-SHIP**: one profile shows another's data |
| 4 <!-- id:x32z --> | Stay in the second profile for 5 minutes. The second device sends a message to the **first** profile. | No notification and no message for the first profile appears. | **NO-SHIP** if the first profile's message shows |
| 5 <!-- id:jzmr --> | Sign out and stay on the login screen. The second device sends another message to the first profile. | Android: no notification appears while signed out. Record what desktop does. | File a bug |
| 6 <!-- id:z7d3 --> | Sign out and log in five times in a row, changing profile each time. | Every login succeeds and takes about as long as the first. Record the time of the first and the fifth. | File a bug if a login fails or the fifth takes more than twice the first |
| 7 <!-- id:26uf --> | Log in to the first profile again. | The image from step 2 is either sent or clearly marked as not sent. Nothing is half-sent. | File a bug |

## C3: Android release build shrinking (30 min; Android release build only)

2.40 is the first release whose Android build removes code that looks unused (`minifyEnabled` and `shrinkResources`). Code that is reached only by name from the native side can be removed by mistake. The failure is a crash or a button that does nothing, and it happens **only in the release build**. The build's keep rules list what is reached that way; this check touches each item once.

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:pxpp --> | Turn on biometric login and use it. Authorise one testnet send with biometrics. | Both work. |
| 2 <!-- id:gpt9 --> | Turn on "Save password on this device for automatic login", quit and open the app. | The app logs in. |
| 3 <!-- id:5mrq --> | With a Keycard: tap the card when asked (NFC). | The card is read. |
| 4 <!-- id:5vtb --> | Scan a QR code with the camera. | The code is read. |
| 5 <!-- id:4hhy --> | Save a received image to the gallery. Open the downloads list from the app's browser after a download. | The image is in the gallery. The downloads screen opens. |
| 6 <!-- id:anxt --> | In a file manager, open a file and choose Status ("open with"). Share a photo and a link to Status from another app. Both are **new in 2.40**: a failure is a new-feature bug, with no 2.39.4 behaviour to compare. | Status opens and offers where to send it. |
| 7 <!-- id:azsz --> | Choose a folder for the local backup in settings and create a backup. | The folder picker opens and the file is written there. |
| 8 <!-- id:2jec --> | Open the keyboard in chat, in the send window and in the browser. Switch the phone to silent and back. Shake the phone twice within 3 seconds. | The field stays above the keyboard. No crash. The two shakes open the share popup (the one used to send logs). |
| 9 <!-- id:54w7 --> | Change between light and dark appearance. | The status bar icons stay readable. |
| 10 <!-- id:6av9 --> | Swipe back from the edge on three screens. | Each goes back. |
| 11 <!-- id:gzn5 --> | Clear the browsing data in the app's browser. Open a downloaded file so that another app shows it. Open the notification settings from the app, and allow notifications if the system asks. | Each works. |
| 12 <!-- id:mvj2 --> | Open ten different screens you have not opened yet, including three settings pages with images or icons. | No missing image, no blank icon. Removed resources show as empty squares. |

Any crash in C3 is filed with the `adb logcat` output **and** the build's `mapping.txt`, because the crash text is scrambled without it. Ask the release owner where `mapping.txt` for the candidate is kept before the gate. It must be the file from that exact build. If the store delivers the build differently from the file QA was given, run C3 on the store-delivered build too. The F-Droid build is shrunk too: if it is published, run steps 1, 4, 5 and 6 on it.

## C4: Android link between the app and its background service (15 min; Android)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:pcw7 --> | Send and receive an image of 5 MB or more. | It is sent and shown on both sides. | File a bug |
| 2 <!-- id:tc7r --> | Swipe the app away from recent apps. Do not use Force stop in the system settings: Android then blocks notifications by design. Another device sends a message. | A notification arrives. Opening it logs in or returns to the chat. | File a bug |
| 3 <!-- id:8h32 --> | The app and its background service are two processes. Run `adb shell ps \| grep status` and note both. Put the app in the background and run `adb shell am kill app.status.mobile` (only release builds use this package name). Run `ps` again and record which process is gone; the service usually survives. Open the app. | The app returns to where you were. No endless spinner. | File a bug. **NO-SHIP** if the profile cannot be opened without reinstalling |
| 4 <!-- id:ykce --> | Open a community with many members and scroll the member list, then open the wallet activity list. | Both load. Large answers from the service are not cut off. | File a bug |

## C5: Emoji drawn from a font (15 min; every platform, inside S1 if short of time)

2.40 removed the emoji images and draws emoji from a font.

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:smnd --> | Send one message containing each of: a face, a flag, a hand with a skin tone, a family or couple emoji (several emoji joined into one), a number key emoji, and an emoji added in the last two years. | Each is drawn as one clear picture on both sides. No empty box, no emoji split into parts. |
| 2 <!-- id:dz8d --> | React to a message with a flag and with a skin-tone emoji. | The reactions show correctly on both sides. |
| 3 <!-- id:n44e --> | Check the same message in the notification, in the chat list preview, in a reply quote and in a pinned message. | The emoji are drawn in each place. |
| 4 <!-- id:9tud --> | Put an emoji in the display name and in a community channel name, if 2.39.4 allowed it. | It is drawn everywhere the name shows. |
| 5 <!-- id:qhat --> | Read the message on a 2.39.4 device. | The same emoji show. An emoji newer than 2.39.4's set may show as a box there: record it, it is not a 2.40 bug. |

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step.

## Checked against

- **Read in the 2.40 code (master `50f27b9`):** the sign-out states and their wording (`ui/app/mainui/SessionTransitionView.qml`, `SignOutConfirmationDialog.qml`); the list of Android classes reached by name, from which C3's steps are taken (`mobile/android/qt6/proguard-rules.pro`: biometrics and secure storage, share, save to gallery, opened-file intake, folder access, keyboard, status bar, silent mode, shake, swipe, the background service); shrinking on for `release` and `fdroid` builds (`build.gradle`); the removal of 3,841 emoji image files.
- **Read in both manifests:** sharing to Status and "open with" exist only in 2.40. The shake gesture needs two shakes within 3 seconds (`ui/main.qml`).
- **Not read:** the new message list code itself. C1's steps are the usual risks of a rewritten list, not behaviour read from the code, and nothing written says what "new messages while scrolled up" should look like. Which keys the desktop list supported in 2.39.4.
