# S1: Smoke check

- **Status:** Not run yet. Rewritten on 5 December 2026 to the [writing rules](WRITING-TESTS.md).
- **Purpose:** find out in 25 minutes whether a user of this platform can install, log in, send a message and open the app again.
- **Who:** QA or a developer. Anyone else runs it with a QA partner. No funds needed. Steps 6 to 13 need a partner who is present at the same time.
- **Platforms:** every platform, on the candidate build. It gives one comparable line per platform in the report.
- **Time:** 25 minutes with a prepared profile and a partner. 40 minutes from a new profile. Both are guesses.
- **Use:** on the gate days to decide whether the team day goes ahead, and as the first part of each platform check. If S1 fails on Android, iOS or macOS on the gate day, the regression lead tells the release owner, and the release owner decides whether the team day moves ([question 2](README.md#open-questions)).
- **Stop if** the candidate does not install, or the app closes by itself two times at the same step. Tell QA in the test day channel.
- **After you finish:** leave the candidate installed. The platform checks continue from here.
- **Covers:** not mapped to the rows of the regression list yet.

Android release builds are shrunk for the first time in 2.40. Code that is removed by mistake fails only in a release build. Steps 8 to 17 touch Android features exposed to that, so do not skip them on Android. The deeper check is [C3](C-changes-in-2.40.md).

## You need

- A throwaway profile that is already a contact of your partner and a member of the test community. Without one, add 15 minutes for a contact request and a community join.
- A partner on a second device who answers during your 25 minutes.
- From the [preparation list](README.md#needed-before-the-gate): the `status.app` link to the test community.

**Words used here.** *Candidate*: the 2.40 build being tested. *Throwaway profile*: a profile made for testing, with no real money. *NO-SHIP*: a failure on the [proposed no-ship list](README.md#proposed-no-ship-results). The number after it is the line on that list. *Record step*: write down what happens. *Working limit*: a number QA chose. It is not a requirement.

If you are not in QA and a step is different from what "Expect" says: stop, take a screenshot, and tell your QA partner. You do not need to decide how serious it is.

A step that starts with "Android:", "iOS:" or "Desktop:" is only for that platform.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:grxa --> | Install the candidate from the link QA gave for your platform. If 2.39.4 is installed, do not remove it first. | The install ends with no error message. The device shows one Status app, not two. | Stop. Tell QA in the test day channel. |
| 2 <!-- id:369w --> | Record the file name of the build you installed. | Record step. | Ask QA where to find the name. |
| 3 <!-- id:rhws --> | Open the app. Record the seconds until the welcome screen or the login screen shows. | Record step. Working limit, not a requirement: 10 seconds. | If the app closes by itself, tell QA now. **NO-SHIP 9**. |
| 4 <!-- id:yj5b --> | Log in to your throwaway profile. If you have none, create one. | The main screen shows. | Stop. Tell QA now. After an upgrade from 2.39.4 with the right password this is **NO-SHIP 6**. |
| 5 <!-- id:yrn8 --> | Open the wallet. | The accounts are listed. Each account shows a balance, or zero for a new profile. No error message stays on the screen. | Take a screenshot. File a bug, or tell your QA partner. |
| 6 <!-- id:qggv --> | Send the message "S1 test 1" to your partner. | The message shows in the chat on your device and on your partner's device. | Take a screenshot. Go to step 7. |
| 7 <!-- id:qktr --> | Ask your partner to send "S1 reply 1". Record the seconds from their send until it shows on your device. | Record step. Working limit, not a requirement: 60 seconds. | If step 6 and step 7 both show nothing after 5 minutes, tell QA now. **NO-SHIP 5**. |
| 8 <!-- id:2h3z --> | Send the thumbs-up emoji to your partner. | Both devices show a picture of a thumb, not an empty box. | Take a screenshot. File a bug, or tell your QA partner. |
| 9 <!-- id:mktk --> | Send one photo from the gallery to your partner. | The photo shows on both devices. | Take a screenshot. File a bug, or tell your QA partner. |
| 10 <!-- id:w3ep --> | Ask your partner to send a photo. Save it to your device. | The saved photo is in the gallery, or in the folder you chose. | File a bug, or tell your QA partner. |
| 11 <!-- id:ey7v --> | Android, iOS: put the app in the background. Desktop: minimise the window. Then ask your partner to send "S1 test 2". | A notification shows. | File a bug, or tell your QA partner. |
| 12 <!-- id:d6ve --> | Open the notification. | The app opens the chat with your partner. | File a bug, or tell your QA partner. |
| 13 <!-- id:ch3q --> | Android, iOS: put the app in the background. Ask your partner to send "S1 test 3". Answer "S1 reply 3" from the notification, without opening the app. | Your partner sees "S1 reply 3". | File a bug, or tell your QA partner. |
| 14 <!-- id:24p2 --> | In a web browser, open the `status.app` link to the test community. | Status opens and shows the test community. | File a bug, or tell your QA partner. |
| 15 <!-- id:2qkp --> | Android: in the gallery, share one photo to Status. Sharing to Status is new in 2.40. | Status opens and asks where to send the photo. | File a bug. Mark it as a new feature, not a regression. |
| 16 <!-- id:ns33 --> | Open the browser inside Status and load `https://status.app`. | The page loads. | File a bug, or tell your QA partner. |
| 17 <!-- id:x5mn --> | Android, iOS: ask your partner to show the QR code of their wallet receive window. Scan it from the send window of your wallet. | The camera opens. The recipient field shows an address. Do not send. | File a bug, or tell your QA partner. |
| 18 <!-- id:gt95 --> | Open Settings. Open each page: "Messaging". "Wallet". "Notifications". | Each page opens. No text or button is cut off or lies over another. | Write the name of the page. Take a screenshot. File a bug, or tell your QA partner. |
| 19 <!-- id:fa6j --> | Open the test community. | The list of channels shows, and the newest messages show in one channel. | File a bug, or tell your QA partner. |
| 20 <!-- id:fy2m --> | Android, iOS: turn the device on its side and back. Desktop: make the window half as wide and back. | The content follows the new shape. No text or button is cut off. | Take a screenshot. File a bug, or tell your QA partner. |
| 21 <!-- id:2bh2 --> | In Settings, choose "Sign out". | The login screen shows. The app does not close and does not show its start-up screen. | Write what you saw. File a bug, or tell your QA partner. |
| 22 <!-- id:nkeq --> | Log in again with the same profile. | The main screen shows. | Stop. Tell QA now. **NO-SHIP 6**: this profile can no longer be opened. |
| 23 <!-- id:cg95 --> | Quit the app. Android, iOS: swipe it away in the app switcher. Desktop: choose Quit in the menu, not the close button. | The app is no longer in the app switcher or the list of running apps. | File a bug, or tell your QA partner. |
| 24 <!-- id:xfyy --> | Open the app. | The login screen shows. The app does not close by itself. | Tell QA now. **NO-SHIP 9**. |

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step. Also record: `Fresh install or upgrade · Prepared profile or new`.

## Checked against

- **Read in the 2.40 code:** release build shrinking is on (`minifyEnabled = true` and `shrinkResources = true` in `mobile/android/qt6/build.gradle`; `minifyEnabled = false` in 2.39.4); emoji images were removed in favour of a font; sign-out no longer restarts the app.
- **Read in the 2.40 code (master `3f806f1`):** the labels "Messaging", "Wallet", "Notifications" and "Sign out" exist in the settings code. Where each is shown was not checked.
- **Not checked:** the times in steps 3 and 7 are working limits, not requirements. Step 14 on desktop assumes `status.app` links open the app; confirm on each desktop platform. Step 17 assumes the send window has a QR scanner on phones. No step has been run.
- **Step numbers:** the steps were renumbered on 5 December 2026, before any run. From the first run they stay fixed.
