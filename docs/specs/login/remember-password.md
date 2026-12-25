---
id: remember-password
code: RPWD
title: Remember password
area: login
keywords: [remember, password]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: S
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/22009"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22525"
---

# Remember password

## Summary

A toggle on the password screen, in onboarding and in Settings: "Save password on this device for automatic login". When it is on, opening Status goes straight to the last screen. The app does not ask for the password. The device's own secure storage holds the profile's unlock key, not the password. Logging out clears the stored key.

Zero onboarding (#20438) depends on this feature: a profile created without the user choosing a password can only reopen if the device stores the key. That feature has its own list, #22810.

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22525. The plan's requirements table and its Out of scope list are generated from it: SC-RPWD-01 is requirement S1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent.

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source. "Encryption document" is `docs/FURPS/dek-encryption-and-biometrics.md` in status-app. Item numbers of #22009 are those of 23 October.

## Scenarios

### SC-RPWD-01: The password screen in onboarding and in Settings MUST show the toggle "Save password on t
altitudes: [component, manual]

- **Requirement**: The password screen in onboarding and in Settings MUST show the toggle "Save password on this device for automatic login", with an info icon that opens "Your password is stored using your system's default secure credential storage". When the device's secure storage is unavailable, onboarding MUST NOT offer the toggle, and Settings MUST show it off and disabled with the notice "Secure storage is unavailable on this device."
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 1.1
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 5. Not the default, which was no toggle on Windows and Linux in 2.40. The encryption document says "Platforms (stay logged in): all five": macOS, iOS, Android, Windows and Linux. It says the toggle is hidden "when secure storage is unavailable". S1 applies on all five platforms. Effect: none.
  - 2026-12-23, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/52a9098ef46cfe1a23b7fc2bb0ccf91946375cae/ui/imports/shared/views/StayLoggedInSectionView.qml#L66-L81: question 5. The row said the toggle always shows. Without secure storage the onboarding password form hides it (`CreatePasswordForm.qml`, `visible: root.stayLoggedInAvailable`), and Settings shows it off and disabled with "Secure storage is unavailable on this device." Effect: text changed.

### SC-RPWD-02: The toggle MUST be on by default for a new profile and off for an existing profile
altitudes: [component, manual]

- **Requirement**: The toggle MUST be on by default for a new profile and off for an existing profile. See questions 1 and 7.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 1.2
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22525#issuecomment-7347880715: questions 1 and 7. The default stands: the toggle is off by default for an existing profile. It is on by default for each new profile (the Create user flows), where the user can turn it off in onboarding. Effect: none.

### SC-RPWD-03: With the toggle on, the next launch MUST open the last screen without asking for the passw
altitudes: [e2e, manual]

- **Requirement**: With the toggle on, the next launch MUST open the last screen without asking for the password. See question 4.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 4
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 4. The encryption document says the stored key is "Readable without any user-presence prompt" and that automatic login goes by "splash screen, no login-screen flash". So with the toggle on, the launch does not ask for the password. Effect: none.

### SC-RPWD-04: With the toggle off, every launch MUST ask for the password (or biometrics)
altitudes: [e2e, manual]

- **Requirement**: With the toggle off, every launch MUST ask for the password (or biometrics).
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 5
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 4. The encryption document says the stored key is "Readable without any user-presence prompt" and that automatic login goes by "splash screen, no login-screen flash". So with the toggle on, the launch does not ask for the password. Effect: none.

### SC-RPWD-05: The stored secret MUST be the profile's encryption key, held in the platform's secure stor
altitudes: [manual]

- **Requirement**: The stored secret MUST be the profile's encryption key, held in the platform's secure storage, never the password and never in plain text.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 6; comments 17 and 18 August; encryption document
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22525#issuecomment-7347880715: question 2. Product wrote: "check the security comment on the original ticket. The green light from the Security team." So product confirms in writing that the security team approved the feature. QA did not find a comment from the security team on #22009. Effect: none.

### SC-RPWD-06: Manual logout MUST clear the stored key, whatever the toggle says
altitudes: [e2e, manual]

- **Requirement**: Manual logout MUST clear the stored key, whatever the toggle says.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 7
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22525#issuecomment-7347880715: question 2. Product wrote: "check the security comment on the original ticket. The green light from the Security team." So product confirms in writing that the security team approved the feature. QA did not find a comment from the security team on #22009. Effect: none.
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 8. The default named four events: logout, a password change, profile deletion and turning the toggle off. The encryption document names more: a move to a Keycard, a failed automatic login, a stored value that is not a valid key, and a login with the password while the toggle is off. It also says the toggle stays on after logout. The first two events and the logout rule are the new row S15. Effect: none.

### SC-RPWD-07: A password change, profile deletion, or turning the toggle off MUST remove or replace the
altitudes: [component, manual]

- **Requirement**: A password change, profile deletion, or turning the toggle off MUST remove or replace the stored key.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: comment 17 August; encryption document
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22525#issuecomment-7347880715: question 2. Product wrote: "check the security comment on the original ticket. The green light from the Security team." So product confirms in writing that the security team approved the feature. QA did not find a comment from the security team on #22009. Effect: none.
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 8. The default named four events: logout, a password change, profile deletion and turning the toggle off. The encryption document names more: a move to a Keycard, a failed automatic login, a stored value that is not a valid key, and a login with the password while the toggle is off. It also says the toggle stays on after logout. The first two events and the logout rule are the new row S15. Effect: none.

### SC-RPWD-08: The password MUST NOT appear in the UI, logs or error messages
altitudes: [unit, manual]

- **Requirement**: The password MUST NOT appear in the UI, logs or error messages.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 8
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22525#issuecomment-7347880715: question 2. Product wrote: "check the security comment on the original ticket. The green light from the Security team." So product confirms in writing that the security team approved the feature. QA did not find a comment from the security team on #22009. Effect: none.

### SC-RPWD-09: The toggle MUST NOT be offered for Keycard profiles
altitudes: [component, manual]

- **Requirement**: The toggle MUST NOT be offered for Keycard profiles. The card and PIN are always required.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: comment 17 August; encryption document

### SC-RPWD-10: Device pairing and keystore export MUST still require the typed password
altitudes: [e2e, manual]

- **Requirement**: Device pairing and keystore export MUST still require the typed password.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: encryption document

### SC-RPWD-11: Signing a transaction MUST still ask for the password or biometrics
altitudes: [manual]

- **Requirement**: Signing a transaction MUST still ask for the password or biometrics. See question 3.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: comment 18 August; Figma
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22525#issuecomment-7347880715: question 3. The default stands: signing a transaction still asks for the password or biometrics when the toggle is on. Effect: none.

### SC-RPWD-12: The toggle MUST be per device and MUST NOT sync to paired devices
altitudes: [manual]

- **Requirement**: The toggle MUST be per device and MUST NOT sync to paired devices. See question 6.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: call 10 August
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 6. The default stands for the stored key: the encryption document says "The silent credential is strictly device-local on every platform". It keeps the choice in a settings file of the profile on the device. Effect: none.

### SC-RPWD-13: On the Change password screen in Settings, turning the toggle on or off MUST ask for the c
altitudes: [component, manual]

- **Requirement**: On the Change password screen in Settings, turning the toggle on or off MUST ask for the current password or biometrics first.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 3

### SC-RPWD-14: On the Change password screen in Settings, turning the biometrics toggle on or off MUST as
altitudes: [component, manual]

- **Requirement**: On the Change password screen in Settings, turning the biometrics toggle on or off MUST ask for the current password or biometrics first.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22836 3.1; Figma node 7361-90941

### SC-RPWD-15: Other events that remove the stored key, and logout keeps the toggle
altitudes: [manual]

- **Requirement**:
  - a: After the profile is moved to a Keycard, the next launch MUST ask for the Keycard and MUST NOT log in with a stored key.
  - b: When an automatic login fails with a login error, the app MUST delete the stored key and MUST show the login screen that asks for the password.
  - c: When the toggle is on and the user logs out, the toggle MUST stay on. After the next login with the password, the launch after that MUST open without asking for the password.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: encryption document, "Stay logged in"; question 8
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@saledjenic), https://github.com/status-im/status-app/blob/cbd459133a/docs/FURPS/dek-encryption-and-biometrics.md: question 8. New row from the encryption document: "Converting the profile to Keycard requires verified removal — or verified absence — of the silent credential BEFORE the flow may start"; "On a login error, a consume-once fallback deletes that profile's credential and shows the normal login screen"; "with it ON, the next explicit login silently re-stores the credential". Effect: text changed.

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 14 live rows of #22525 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-03 | Answers of 2 and 3 December on the test plan (#22525) are now recorded as Rulings: questions 1, 2, 3 and 7 from product; questions 4, 5, 6 and 8 from the encryption document. No existing requirement text changes. New row S15, from the encryption document: a move to a Keycard and a failed automatic login remove the stored key, and the toggle stays on after logout. Answers that were read only in the code are not recorded here. |
| 3   | 2026-12-23 | Review of status-im/status-app#23798: SC-RPWD-01 says what happens when the device's secure storage is unavailable: onboarding does not offer the toggle, and Settings shows it off and disabled with a notice, as the app does. |
