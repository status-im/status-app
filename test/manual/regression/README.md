# Manual regression tests

These are the manual regression test cases and exploratory charters for the Status app: the checks, with exact steps, that features users already have still work in a new release. QA runs them on each release candidate, and the whole team runs some of them on the test day. They are written for people, not for a machine; the automated tests are in [`test/e2e_appium`](../../e2e_appium) (mobile) and [`test/e2e`](../../e2e) (desktop).

Status: DRAFT, written for 2.40 in December 2026 by QA with an AI assistant. Not yet run on a 2.40 candidate, and not yet read by product or development. Each file has its own status line and a "Checked against" section that says what was read in the code and what was not.

## Start here

| You are | Read | Then |
| --- | --- | --- |
| A developer testing on the team day | [S1](S1-smoke.md), and your charter in [CHARTERS.md](CHARTERS.md) | Run S1 first; it takes about 25 minutes |
| The development lead | [F](F-release-line-fixes.md) | Name a developer for the two checks in F |
| QA | This page, then G1 to G4 | Complete the [preparation list](#needed-before-the-gate) |
| From marketing, social or design | [J1](J1-first-time-journey.md) only | Your partner arranges the rest |
| Writing or changing a test | [WRITING-TESTS.md](WRITING-TESTS.md) | Never edit a step's hidden ID; see [Changing these files](#changing-these-files) |

## Words used in these files

- *Candidate*: the 2.40 build being tested. One file per platform.
- *The gate*: two days on which QA alone runs the core test cases on the candidate, to decide whether the team day goes ahead.
- *Team day*: the day the whole team tests.
- *Charter*: a one-sentence mission for a 45-minute exploratory session. Fourteen draft charters for existing features are in [CHARTERS.md](CHARTERS.md). Charters for new features are not written yet.
- *Release owner*: the person who decides whether 2.40 ships.
- *Regression lead*: the person in QA who runs the gate and writes the report.
- *Regression list*: QA's list of released features to check before 2.40 ships, also called the regression scope. Its rows have short codes such as `B5`; elsewhere write them `FT-B5`. The list is kept by QA, outside this folder.
- *QA partner*: someone from QA, or a developer who has read the test case, who runs it with a tester who is not in QA.
- *Test day site*: QA's web app where testers pick a test case, answer each step and record findings. It reads the files in this folder. It needs a sign-in link from QA.
- *NO-SHIP*: a failure on the [proposed no-ship list](#proposed-no-ship-results). The release owner hears about it at once.
- *Finding*: nothing written says what should happen, so you record what did happen. It is not a pass or a fail.
- *Throwaway profile*: a profile made for testing, with no real money and a recovery phrase nobody needs.
- *Long-lived profile*: a test profile that QA has kept and upgraded through several releases.
- *Testnet*: a copy of a blockchain where the money has no value. *Mainnet* is the real one.
- *Explorer*: a public website that shows every transaction on a network.
- *Release line*: the branch that 2.39.1 to 2.39.4 were built from.
- *Encryption update*: moving a profile's data to the new encryption format, started by the button "Migrate to the new encryption format".
- *Sign screen*: the last screen before a transaction is signed.
- *Quit*: mobile, swipe the app away from recent apps. Desktop, Quit from the app menu or the tray icon, not the window's close button.

## Names and IDs

The pack uses the standard test words ([ISTQB Foundation syllabus 4.0.1](https://www.istqb.org/wp-content/uploads/2024/11/ISTQB_CTFL_Syllabus_v4.0.1.pdf), section 1.4). Each kind of thing has a prefix, so that a code is never read as the wrong kind. Inside its own table a short code is enough: `G1` in the table below is test case `TC-G1`. Anywhere else, such as an issue, a report or a message, write the full ID.

| Word | What it is | ID |
| --- | --- | --- |
| Test plan | When tests run, the entry and exit conditions. QA keeps it for each release; it is not in this folder | "2.40 test plan" |
| Regression scope | The list of released features to check before 2.40 ships, with their priority | "2.40 regression scope" |
| Feature to be tested | One row of the regression scope (ISTQB: test condition) | `FT-A1` |
| Requirement | One rule in a feature's spec | `SC-LOGIN-16` |
| Regression test suite | This folder | |
| Test case | A test with numbered steps, such as G1; the files below | `TC-G1` |
| Test step | One step of a test case; its number is its place in the table, and a hidden ID that never changes follows it ([rule 7](WRITING-TESTS.md)) | `TC-G1.14` |
| Test charter | A mission for a timed exploratory session | `CH-W1` |
| Test cycle | One round of testing on QA's test day site, such as the 2.40 regression | its short name |
| Test run | One person, one test case or charter, one platform, one build | `RUN-128` |
| Finding | Something a tester saw that needs a look | `FN-37` |

A test case is checked against features, not the other way round: G1 covers `FT-A1`, `FT-A2` and more, and only some of its steps may cover a given feature. The "Covers" line at the top of a test case is not the same kind of link in every file: G1 to G4 name spec requirements (`SC-`, `EC-`), R1 to R3 name features of the regression scope, S1 says it is not mapped yet, and the other files have no such line. Only the `SC-` and `EC-` names trace a test case to requirements.

## The test cases

| ID | Test case | Who | List | Time |
| --- | --- | --- | --- | --- |
| G1 | [Upgrade from 2.39.4](G1-upgrade.md), with the encryption update and Keycard | QA | Core | 3 h first platform, 90 min each further one |
| G2 | [Money pass](G2-money-pass.md) | QA | Core (one mobile), second (macOS, swap) | 90 min per platform |
| G3 | [Login and recovery](G3-login-and-recovery.md) | QA | Core (mobile), second (macOS) | 60 min per platform |
| G4 | [Messaging between 2.39.4 and 2.40](G4-cross-version-messaging.md) | QA, three devices | Core (7 steps), second (rest) | 90 min |
| S1 | [Smoke check](S1-smoke.md) | QA or a developer | Core, then every platform | 25 min prepared, 40 min from a new profile (guess) |
| F1 to F3 | [Fixes that exist only on the 2.39 release line](F-release-line-fixes.md) | QA, and one developer for the two commands | Core (F1), second | 30 min |
| C1 to C5 | [Changes in 2.40 under existing features](C-changes-in-2.40.md): message list, sign-out, Android build shrinking, Android service link, emoji | QA; developers for C1, C2, C5 | Second (C2, C3), third | 2 h |
| R1, R2, R3 | [Checks the other test cases miss](R-remaining-checks.md): every window opens; activity list, camera, chat panel, delivery on 2.40, iOS notification tap, joining a community; the address is the one you chose, and a block holds | QA or a developer | Proposed: second | 40 min per platform, 45 min, 30 min |
| G6 | [Secrets and privacy](G6-secrets-and-privacy.md) | QA, reported privately | Second (part 1), third | 75 min |
| G5 | [Paired devices, the install route, going back](G5-devices-and-install-route.md) | QA | Third | 90 min |
| P1 to P5 | [Platform checks](P-platforms.md): Windows, Linux, GrapheneOS, tablet, folding phone | QA | Second (P5), third | 30 to 45 min each, plus S1 |
| J1, J2 | [First-time user journey](J1-first-time-journey.md) and [partner notes](J1-partner-notes.md) | Marketing or social with a partner | Any day | 60 min, 30 min |

"List" is the order QA runs them in: core first, then second, then third. All of it together is about 35 hours, which is more than two QA have. The core list is about 12 hours and is what the gate must finish. A test case that is not reached is named in the report as not tested.

Authors: the rules for writing a test case or a charter are in [WRITING-TESTS.md](WRITING-TESTS.md).

## Rules for every test case

1. Test the candidate, never a master or pull request build. Master and pull request builds for Android use a different package name, so they install beside the release app and cannot upgrade it. Write the file name and checksum of the build on the first line of your result.
2. Use a throwaway profile. Never your real profile, never a real recovery phrase.
3. Never put a recovery phrase, password or private key in a screenshot, a log or a bug report. The one exception is G3 step 6, which tests whether a screenshot is blocked.
4. Testnet by default. Mainnet only where the test case says so, with the wallet and the limit named in the funds runbook.
5. Record values, not impressions. Where a step says "record", write the value down.
6. At a NO-SHIP result, tell the release owner at once, then continue with the next test case.
7. A step that says **"Report privately"**: if it fails, tell QA directly, by direct message. Do not file a public issue, and do not post the result, a screenshot or a log in a public channel. See [Reporting privately](#reporting-privately).
8. Treat debug logs as if they could hold keys and addresses. After any test case where you imported a key or typed a recovery phrase with debug logging on, delete the log files.

## Reporting privately

Some steps check that the app does not leak a secret: a password, a recovery phrase, a private key, message text, or a location. Their "If not" column says **"Report privately"**, and G6 is reported privately as a whole.

The steps themselves are public. A failed result may not be: it can be a security hole that users are exposed to until it is fixed. So:

- If such a step fails, tell QA directly, by direct message. QA passes it to the release owner and the people who handle security.
- Never file a public issue for it, and never attach the log, screenshot or file that shows the secret to anything public.
- A pass can be recorded like any other result.

## Severity

Rate what the **user** loses, not how hard the fix is. When a bug is fixed is a separate decision that the release owner and the development lead make at triage.

| Severity | Meaning for a user | Examples |
| --- | --- | --- |
| **Blocker** (a NO-SHIP result) | Loses money, a profile, keys or message history. Cannot log in. The app does not start on a supported platform. A secret is exposed. The user cannot avoid it. | Wrong recipient on the sign screen. Upgrade loses a chat. Recovery phrase restores another address. Password found in a log. |
| **Major** | Cannot finish a main task, and there is no reasonable other way to do it. Or a privacy or security expectation is broken without loss. | Cannot send an image. Notifications never arrive. Saved password survives sign-out. |
| **Minor** | Can finish the task another way, or a secondary task fails. | A PageUp key does nothing. A setting needs two tries. |
| **Trivial** | Looks wrong. Nothing is lost and nothing is blocked. | A cut-off label. A wrong icon colour. |

Every bug also says **"Also in 2.39.4: yes / no / not checked"**. A bug that is also in 2.39.4 is not a regression. It is rated the same way, but it rarely blocks 2.40.

A **finding** is different from a bug: nothing written says what should happen, so the tester records what did happen and product decides whether it is a bug.

## Proposed no-ship results

A test case marks a step **NO-SHIP** when a failure there is on this list. The list is QA's proposal until the release owner agrees it ([question 1](#open-questions)).

1. The upgrade from 2.39.4 damages a profile, or loses history, accounts or membership, or leaves history that cannot be reached.
2. The encryption update fails, never finishes, or loses data.
3. A wrong recipient, amount, token or network on the sign screen or on the explorer, or a balance shown wrongly.
4. Funds leave and nothing arrives, or something is sent after the user cancelled.
5. Messages never arrive between two devices, on the same version or between 2.39.4 and 2.40, or iOS drops community messages again.
6. Login fails after the upgrade. A correct password, recovery phrase or Keycard no longer opens the profile it belongs to, or the Keycard can no longer sign. A profile can no longer be opened after ordinary use.
7. One profile shows another profile's data.
8. A password, recovery phrase or private key is found in plain text in a log or in the data folder.
9. The app crashes at launch on Android, iOS, macOS or Windows.

Steps marked "proposed no-ship result" in G5, G6 and P1 wait for question 1c: a published file that fails its signature check, a store update that fails, and a paired 2.39.4 device that loses access.

## Open questions

The test cases point here where the expected result waits for an answer. Until it comes, the step says what to record, and QA's proposal stands.

| # | Question | Who answers | QA's proposal | Used by |
| --- | --- | --- | --- | --- |
| 1a | Is the proposed no-ship list the bar for 2.40? | Release owner | Yes. | All |
| 1b | Does a launch crash on Linux or on GrapheneOS block the release? | Release owner | Linux: yes. GrapheneOS: no, it becomes a known issue. | P3 |
| 1c | Do these block the release: a published installer that fails its signature check; a store update that fails; a paired device still on 2.39.4 that loses access; a plain-text secret in a log? | Release owner | Yes to all four. | P1, G5, G6 |
| 2 | If the gate fails, who moves the team day, and by when? | Release owner | The release owner, by 16:00 UTC on gate day 2. | S1 |
| 3 | The encryption update can be interrupted: the battery dies, the phone closes the app, or the user leaves the app. What is acceptable for 2.40? | Product and development | Leaving the app and coming back must be safe (G1 step 23), and a failure there blocks. The app's text for the related password change already warns that quitting loses the profile. Loss after a forced quit or power loss is a known issue, if the warning is shown before the user starts. | G1 steps 23, 24 |
| 4 | Does an unlimited token approval in swap block the release? | Release owner | Yes. | G2 step 18 |
| 5 | On which networks does the first-transfer fee note show? | A developer | None. If on no testnet, G2 step 6 is named as not tested. Product owns the expected results of the fee note, the migrate button and the "re-encrypt my data" option. | G2 step 6 |
| 6 | What delivery times are acceptable between two online devices, and after one comes back online? | The developer who owns delivery | 60 seconds, and 5 minutes. | G4, R2 |
| 7 | Is swap on iOS meant to be on or off in 2.40, and why was it turned off on the 2.39 line? | Product, and a developer | Off, as in 2.39.4, until the reason is known. | F2 |
| 8 | Does a mismatch between the release notes and the app change the notes or hold the release? | Release owner | Change the notes. | J2 |
| 9 | What do we tell a user who wants to go back to 2.39.4? | Product | QA drafts the sentence from G5 step 16. | G5 step 16 |
| 10 | Is a profile created on 2.39.4 already in the new encryption format? | A developer who knows the login code | None. This decides whether G1 part 2 can be run on a fresh profile, so it is needed first. | G1 part 2 |

## Needed before the gate

Nothing below exists yet. The regression lead gives each line an owner and ticks it before the gate. The fallback column says what happens if the line is still empty.

| Needed | Used by | Fallback if missing | Owner | Done |
| --- | --- | --- | --- | --- |
| The results sheet, with one tab per test case and a link in this file | All | Results go in a copy of each test case file | | |
| Where the candidate builds are downloaded, per platform, and the command to check a checksum (`shasum -a 256 <file>`; Windows `Get-FileHash <file>`) | All | No gate | | |
| Where the released 2.39.4 builds are downloaded | G1, G4, G5 | No gate | | |
| The path of the app's data folder on macOS, Windows and Linux | G1, G3, G6 | Ask a developer on the day | | |
| The funded testnet account: where its key is kept, which testnet, which test token, which explorer | G1, G2, C3, J1 | A new account funded from a faucet | | |
| The funds runbook for mainnet: wallet, limit, who may use it | G2 part 3 | G2 part 3 is not run | | |
| The test community: who owns it, its `status.app` link, two channels with history | G1, G4, S1, F1, C1, C4, J1 | QA creates one the day before | | |
| A QR code to scan (a wallet receive screen on a second device is enough) | S1, C3 | Any QR code | | |
| A prepared list of 500 numbered messages to paste | C1, F1, G1 step 23 | The long-lived profile's longest chat | | |
| Where the Android build's `mapping.txt` is kept | C3 | Crashes are filed without readable text; say so in the bug | | |
| Device list: one line per tester with platform, device and system version | All | No team day | | |
| A third phone or computer on 2.39.4 | G4 step 12 | Step 12 is not run | | |
| Long-lived profile B: which one, first created on which version | G1 | See G1 "Before you start" | | |
| Whether a Keycard, a physical folding phone, a GrapheneOS phone, a Windows machine and a BrowserStack account are available, and with whom | G1, P1, P3, P4, P5 | Named as not tested | | |
| The charters, the area list rated by product and development, and the grid of developers and areas | Team day | No team day | | |
| The answer to [question 10](#open-questions), and the date of the candidate | G1, all | G1 part 2 only on profile B; no dates | | |

## Standard profile

Every tester who prepares a profile prepares the same one, so that results can be compared:

- A password. Biometrics as the test case says.
- Two wallet accounts: the default one and one generated account. The funded testnet account imported.
- One saved address.
- One 1:1 chat with at least 20 messages, one image, one reply and one emoji reaction.
- One group chat with at least three members.
- The test community joined, with messages in two channels.
- One changed setting in each of: appearance, language or currency, notifications.

## How to record a result

One row per step, in the sheet tab for the test case. "Pass" written once for a whole test case is not a result.

| Step | Result | Value | Time (UTC) | Evidence | Bug |
| --- | --- | --- | --- | --- | --- |
| 5 | pass / fail / blocked / not applicable / not run | what the step said to record | 14:32 | link to screenshot, recording or explorer | link |

*Blocked* means an earlier failure or a missing device stopped you. *Not applicable* means the platform does not have the feature. Evidence is needed for a fail, and for any step that says "record". A pass with nothing to record needs none.

First line of every result: `Build file and checksum · Version and commit from the About page · Device and system version · Profile: new, upgraded from which version, or long-lived · Network: wifi, mobile data, VPN · Testnet mode on or off`.

## What every bug needs

From everyone who files a bug:

- Title in the team's form: `[test area] short description`.
- Steps, what you expected, what happened.
- The build, and the device and system version.
- A screen recording or a screenshot.

QA adds the rest at triage if it is missing:

- Severity, from the [severity scale](#severity), and "Also in 2.39.4: yes / no / not checked".
- The version and commit from the About page, the profile's history, and the network.
- The time it happened, in UTC.
- Logs. Desktop: the advanced settings page shows the log folder next to "Application Logs". Mobile: tap "Application Logs", or shake the phone twice, to share them. Android: also `adb logcat -d > logcat.txt` straight after the failure, and for a crash the build's `mapping.txt`, because 2.40 crash text cannot be read without it. iPhone: a sysdiagnose, or the crash entry from the phone's analytics data.
- Search a log for passwords, recovery phrases and keys before you attach it, and do not attach it to a public issue if you find any.

If you are not QA or a developer, a screenshot and one sentence to your QA partner is enough.

## Not in these test cases

The report names each of these as not tested, unless a charter covers it:

- An accessibility pass: the largest system text size, dark appearance, a screen reader through onboarding and one send, one language with long words and one right-to-left language.
- A store install on a low-memory Android phone and on the oldest supported iPhone, and the permission prompts a new user meets in the first hour.
- An upgrade that skips a version (2.38 straight to 2.40), an upgrade with almost no free storage, and a very large profile (ten or more accounts, twenty or more communities, an owned community). Profile B covers part of this if it is large.
- Recovery from a local backup file.
- Connecting the wallet to outside apps.
- Performance and battery, apart from the few times the test cases record.

## How each step was checked

Each test case ends with a "Checked against" section. It says which steps were read in the 2.40 code (master at commit `50f27b9`, 2 December 2026), which come from an older spec that has not been checked, and what could not be checked from the code at all. When the 2.40 release branch exists, the test cases need one more read against it. No step in G5 was checked against the code, apart from the Android permission list; a developer should read G5 before QA runs it.

Spec IDs such as `SC-LOGIN-16` name one requirement in the product specs that QA keeps. They are there so a result can be traced to a requirement; a tester does not need them.

## Changing these files

This folder is where the test cases live. QA's test day site reads them from here, so a change merged here is what testers see.

- Follow [WRITING-TESTS.md](WRITING-TESTS.md). Number the steps 1, 2, 3 in table order; each step also has a hidden ID, such as `<!-- id:k7qa -->` after its number, that never changes. After adding or copying rows, delete any copied ID and run `python3 add-step-ids.py`; `python3 add-step-ids.py --check` fails if a row has no ID or an ID is used twice. Bugs cite the step as `TC-S1.7` and quote it, because the number can change.
- Keep the step tables in the form `| # | Do | Expect | If not |`, with each ID comment right after the step number, and the words "Report privately" and "NO-SHIP" exactly as written: the site reads them.
- Never put a real recovery phrase, password, private key, funded address, or a description of an unfixed security problem in these files.
- Each release starts from the last one. Change the version numbers, the "Checked against" sections and the open questions for the new release in one pull request.
