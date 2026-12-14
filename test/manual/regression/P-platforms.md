# P1 to P5: Platform checks

Each platform check is the [smoke check](S1-smoke.md) first (about 25 minutes, not included in the times below), then the steps below. A step that sends you to G1 adds 90 minutes or more. The steps below are the things only that platform can break.

Record every check in the [result table](README.md#how-to-record-a-result), one row per step, with the smoke result on its first row.

Words used here: *quit* means Quit from the app menu or the tray icon, so that no Status process is left. *Close* means the window's close button, which may leave the app running in the tray.

If nobody has the device, write **"not tested: (platform)"** in the report. Do not leave it blank.

## P1: Windows (45 min)

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:nmg7 --> | Take the installer from the place users will download it, not from a build server. Check its signature: right-click, Properties, Digital Signatures, or run `Get-AuthenticodeSignature .\<file>.exe` in PowerShell. | A signature is present and its status is Valid. Record the signer name and whether a timestamp is present (`signtool verify /pa /v <file>.exe` shows both). Without a timestamp the signature stops being valid when the certificate expires. An unsigned or invalid published installer is proposed as a no-ship result: see [question 1](README.md#open-questions). |
| 2 <!-- id:9syt --> | Run the downloaded installer on a machine with 2.39.4 installed and a profile. | The installer finishes. Windows shows no warning that the publisher is unknown, and record what SmartScreen shows. The profile is still there. |
| 3 <!-- id:vy2u --> | Start the app from the Start menu. | One window opens. One tray icon. |
| 4 <!-- id:372n --> | Close the window with the X. | Record whether the app stays in the tray or exits, and whether this matches 2.39.4. |
| 5 <!-- id:upwg --> | Set display scaling to 150% and move the window to a second monitor with a different scaling. | Text and icons are sharp. Nothing is cut off. |
| 6 <!-- id:hy5e --> | Receive a message with the window minimised. | A Windows notification appears. Clicking it opens the chat. |
| 7 <!-- id:gfjr --> | Click a `status.app` link in a web browser. | Status opens the linked item. |
| 8 <!-- id:qtq9 --> | Type a non-English character and an emoji in chat. Paste an image from the clipboard. | All three work. |
| 9 <!-- id:yqb3 --> | With a Keycard reader, if you have one: log in to a Keycard profile. | The card is read. |
| 10 <!-- id:v6m3 --> | Uninstall. | The uninstaller finishes. Record whether the profile data folder is kept, and whether that matches 2.39.4. |
| 11 <!-- id:zyua --> | Run [G1](G1-upgrade.md) parts 1 and 2 on this machine. | As G1. |

## P2: Linux (45 min)

Record the distribution, the desktop, and whether the session is Wayland or X11.

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:t24a --> | Start the 2.40 package with a profile created on 2.39.4. Record the package type. | The app starts. The profile opens. |
| 2 <!-- id:kejm --> | Repeat step 1 in the other session type (Wayland or X11) if you can. | The app starts in both. |
| 3 <!-- id:6zbx --> | Check the tray icon and close the window. | Record the behaviour and compare with 2.39.4. |
| 4 <!-- id:egwn --> | Receive a message with the window in the background. | A desktop notification appears. |
| 5 <!-- id:tkm9 --> | Click a `status.app` link in a web browser. | Status opens the linked item. |
| 6 <!-- id:uwaf --> | Open a file picker (send an image). Download a file in the browser. | The picker opens. The file is saved where you chose. |
| 7 <!-- id:t3tf --> | Copy text from Status to another app and back. Type with an input method if you use one. | Both work. |
| 8 <!-- id:3rpg --> | Open the password page in settings and read "Save password on this device for automatic login". | Either the switch can be used, or the page says "Secure storage is unavailable on this device". Record which, with the desktop and keyring in use. The second is not a bug. |
| 9 <!-- id:htyh --> | If the switch can be used: turn it on, restart the machine and start the app. Then turn it off. | The saved login still works, or the app asks for the password. It does not fail. Record where the password was stored (for example the name of the keyring entry) and whether the entry is gone after turning the switch off. |
| 10 <!-- id:u75g --> | Run [G1](G1-upgrade.md) parts 1 and 2 on this machine. The 2.39.4 profile is made on this machine with the 2.39.4 package before the candidate replaces it. | As G1. |

## P3: GrapheneOS (45 min)

Needs a real Pixel with GrapheneOS. Record whether sandboxed Google Play services are installed, and run step 3 in the state most of these users are in: **without** them, if you can. If nobody in the team has the device, the report says "not tested: GrapheneOS" by name.

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:hrzb --> | Install the candidate from a source these users have: the APK from the release page, the F-Droid build, or Google Play through sandboxed Play services. Record which. | Installs. |
| 2 <!-- id:g56m --> | Open the app and log in. Watch for a crash at start or at login. | No crash. GrapheneOS uses a hardened memory allocator that makes some memory errors crash at once. A crash here that does not happen on other Android phones is a real bug: file it with the system crash report. |
| 3 <!-- id:zf45 --> | Unplug the phone. Put the app in the background with the screen off. Send it a message after 10 minutes and another after 60 minutes. Do the same on a stock Android phone if one is free. | Record whether each notification arrives, and how late, on both phones. This is the most important line for these users. |
| 4 <!-- id:4dh5 --> | Turn off the Network permission for Status in the system settings. GrapheneOS closes the app when this permission changes. Open the app. Then turn the permission on and open the app again. | Without the permission the app opens, shows that it is offline and does not crash. With it, the app reconnects and messages arrive. |
| 5 <!-- id:9f9w --> | Send an image using storage scopes or the photo picker, without giving full storage access. | The image is sent. |
| 6 <!-- id:3vgb --> | Scan a QR code. Deny the camera permission once, then allow it. | Denial is handled with a message. The scanner works once allowed. |
| 7 <!-- id:m8u2 --> | Turn on biometric login and use it. | Works. |
| 8 <!-- id:nzwp --> | Open the browser and load one site. | The page loads. |
| 9 <!-- id:nxt3 --> | Leave the app running for the rest of the session with battery optimisation at its default. | Record whether messages keep arriving. |

**Caution:** the expectations in this section come from general knowledge of GrapheneOS. Nothing about it is in QA's notes, and how Status delivers notifications on Android was not checked. Whether a launch crash on GrapheneOS or Linux blocks the release is [question 1](README.md#open-questions).

## P4: Tablet in landscape (30 min)

Android tablet and iPad. iPad needs iOS 17 or later. BrowserStack can supply both.

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:v62e --> | Open the app with the tablet held in landscape. | The layout uses the width. Nothing is stretched, cut off or behind the system bars. |
| 2 <!-- id:uafj --> | Visit chat, a community, the wallet, the browser and settings in landscape. | Each is usable. Record any screen that is clearly a phone layout stretched wide. |
| 3 <!-- id:xecc --> | Rotate to portrait and back **in the middle of** each of these: typing a message, the send window, the sign screen, a settings page with unsaved text. | Typed text and entered values are kept. The window stays open. On the sign screen, recipient, amount and network are unchanged. |
| 4 <!-- id:3dx7 --> | Open the keyboard in landscape in chat and in the send window. | The field you are typing in stays visible above the keyboard. |
| 5 <!-- id:44u2 --> | Use split screen with another app. Change the split size. | The layout follows. No crash. |
| 6 <!-- id:4j5w --> | Open an image full screen and rotate. | The image follows. |

## P5: Folding phone (30 min)

Use a **physical** folding phone if anyone in the team has one, as near as possible to a model that users of the app have. A Galaxy Z Fold 5 on BrowserStack covers steps 1 to 6 only: it cannot half-fold, and it is not the way an upgrade reaches a real phone. If the check ran on BrowserStack only, the report says so.

| # | Do | Expect |
| --- | --- | --- |
| 1 <!-- id:d393 --> | Open the app with the phone **unfolded**. | The app opens in the right orientation for the inner screen. In 2.38 it opened in landscape (#21234): record whether that is still so. |
| 2 <!-- id:ncmr --> | Type a message in a 1:1 chat on the inner screen and on the outer screen. | The keyboard appears and typing works on both. This failed on a foldable in 2.38 (#20363). |
| 3 <!-- id:dpxm --> | Fold and unfold **in the middle of** each of these: typing a message, the send window, the sign screen, the QR scanner, an open image. | The app follows without a restart. Typed text and entered values are kept. On the sign screen, recipient, amount and network are unchanged. |
| 4 <!-- id:qn3t --> | Put the app in the background unfolded. Fold. Open it from the outer screen. | The app comes back within 3 seconds to the same place. |
| 5 <!-- id:uwqa --> | Repeat step 4 after 10 minutes in the background. | The app comes back. No frozen splash screen. |
| 6 <!-- id:jwmw --> | Receive a notification while folded. Tap it, then unfold. | The right chat opens and stays open. |
| 7 <!-- id:wmat --> | Physical device only: half-fold the phone (flex mode) on a chat. | The layout stays usable. Record what happens; nothing says what is intended. |
| 8 <!-- id:dhpc --> | Physical device only: run [G1](G1-upgrade.md) parts 1 and 2 on it, with a profile created on 2.39.4. | As G1. Use a test profile only, never a real one. |

## Checked against

- **From QA's notes:** the two foldable bugs from 2.38 and the once-per-release foldable check; the iPad minimum of iOS 17; BrowserStack having a Z Fold 5.
- **Read in the release line's commit list:** Windows signing changed in November ("sign only on publish"), which is why P1 steps 1 and 2 check the signature and the publisher warning.
- **Not checked:** what close-to-tray is meant to do on Windows and Linux, which Linux package types 2.40 ships, and every GrapheneOS expectation. Where a step says "record", there is no written requirement and the result is a finding, not a pass or fail.
