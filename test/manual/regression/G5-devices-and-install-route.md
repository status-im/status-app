# G5: Paired devices, the install route, and going back

- **Who:** QA.
- **Time:** 90 minutes.
- **Why:** three things real users do that a single test device never shows. They use the same profile on a phone and a computer and update one before the other. They get the update from a store or an updater, not from a file a tester was handed. And when something goes wrong they try to go back.

Most expected results here are **not written down anywhere**. Where the Expect column says "record", the result is a finding for product, not a pass or fail.

## Part 1: one profile on two devices, updated at different times (45 min)

Before you start: a phone and a desktop, both on 2.39.4, with the same throwaway profile paired through the syncing page in settings. Confirm that a message sent on one shows on the other before you begin.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:mhjx --> | Update the **phone** to the candidate. Leave the desktop on 2.39.4. Log in on both. | Both log in. The desktop still lists the phone as a paired device. | **NO-SHIP** (login fails after the upgrade) |
| 2 <!-- id:crzm --> | Send a 1:1 message from the phone. Send another from the desktop. | Each shows on the other device as sent by you. | File a bug |
| 3 <!-- id:2mma --> | On the phone: add a contact, join a community, change the display name. | The desktop shows all three. Record how long each takes. | File a bug |
| 4 <!-- id:gs48 --> | On the desktop: add a saved address or a watched account, and change one synced setting. | The phone shows them. | File a bug |
| 5 <!-- id:pdjs --> | On the phone, run the encryption update ([G1](G1-upgrade.md) steps 12 to 15). Then repeat step 2. | Messages still pass both ways. The desktop on 2.39.4 still logs in. | Proposed no-ship result ([question 1](README.md#open-questions)) if the 2.39.4 device loses access or sync stops for good |
| 6 <!-- id:z8e7 --> | Update the desktop to the candidate. Repeat steps 2 and 3. | As before. | File a bug |
| 7 <!-- id:4r9e --> | Pair a **new** device on 2.39.4 with a profile on 2.40, and a new device on 2.40 with a profile on 2.39.4. | Record whether each pairing works, and the message shown if it does not. | Record. Product decides whether an unclear refusal is a bug |

## Part 2: the route a user's update takes (30 min)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 8 <!-- id:ubkq --> | Ask the release owner which route each platform's users get the update by: Google Play, the App Store, F-Droid, a download from the website, or the desktop app's own update notice. Record the answer. | A route is named for each platform. | The route is unknown: record that |
| 9 <!-- id:2zcf --> | Android and iOS: install 2.39.4 from the store, create a profile, then take the candidate from the store's test track (Play internal testing, TestFlight). Keep to one route: a build installed from a file is signed with a different key from the store's, and one cannot update the other. Android: record the signing certificate of each route with `apksigner verify --print-certs <file>.apk` (find the store's copy with `adb shell pm path app.status.mobile`). | The update installs over 2.39.4 and the profile opens. The version in the About page is the candidate. | Proposed no-ship result if the store update fails on a profile that the file install handled. If there is no test track, record "not tested: store update" |
| 10 <!-- id:6fx2 --> | Desktop: on 2.39.4, look for the update notice. Follow it. | Record what 2.39.4 shows and where it sends you. The download is the candidate and its checksum matches the published one. | File a bug |
| 11 <!-- id:2q6t --> | For every published file: compare its checksum with the one in the release notes or release page. macOS: `spctl -a -vv /Applications/Status.app`, `xcrun stapler validate` on the disk image and on the app, and open a copy downloaded with a web browser for the first time. Windows: see [P1](P-platforms.md) step 1. Linux: check the package or AppImage signature if one is published; record if there is none. | Checksums match. macOS reports the app as accepted and notarised, and the first launch shows no warning that the app is damaged or from an unknown developer. A checksum published on the same page as the file shows only that the download is complete, not who built it. | Proposed no-ship result: a published file that fails its signature check |
| 12 <!-- id:r6xb --> | Android: compare the two builds with `aapt2 dump badging <file>.apk` for 2.39.4 and for the candidate. Read the permissions, the features and the system versions supported. | The permission lists are the same: the app's own list did not change between the two versions. A new one can only come from a library. | File a bug for an unexplained new permission |

## Part 3: going back (15 min)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 13 <!-- id:xq8z --> | Desktop: after a profile has been opened by the candidate (not yet migrated to the new encryption), quit, install 2.39.4 again and open the profile. | Record what happens: opens normally, opens with errors, or refuses. | Record. Proposed no-ship result if the candidate can no longer open the profile afterwards. Check by installing the candidate again |
| 14 <!-- id:pqm7 --> | Repeat step 13 with a profile that **has** been migrated to the new encryption format. | Record. | As step 13 |
| 15 <!-- id:ttvz --> | Android: try to install the 2.39.4 file over the candidate. | Android refuses with `INSTALL_FAILED_VERSION_DOWNGRADE`. That is the system's rule, not a bug. Going back means uninstalling, which deletes the profile from the phone. iPhone: the App Store offers no older version at all. | Record |
| 16 <!-- id:v34c --> | Write one sentence for the release notes: "If 2.40 does not work for you, you can / cannot go back to 2.39.4 by …". On a phone the honest sentence includes "uninstalling removes your profile from the phone, so have your recovery phrase first". | Product confirms or corrects the sentence ([question 9](README.md#open-questions)). | |

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step. Also record both devices' builds and the install route used for each.

## Checked against

- **Read in the 2.40 code:** nothing in this scenario. No step here was checked against the code.
- **From general knowledge of the platforms, not verified this week:** Android refuses a downgrade; TestFlight and Play internal testing deliver builds the way the store does; Google Play re-signs and splits the build it delivers; `spctl`, `stapler`, `apksigner` and `Get-AuthenticodeSignature` report signature state.
- **Read in both Android manifests:** the app's own permission list is the same in 2.39.4 and 2.40.
- **Not checked:** how pairing and syncing behave between versions; whether Status has store test tracks; what the desktop update notice does; what 2.39.4 does with a profile touched by 2.40. This whole scenario should be read by a developer before it is run.
