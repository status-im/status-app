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

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22525. The plan's requirements table and its Out of scope list are generated from it: SC-RPWD-01 is requirement S1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent (`qa-next-id RPWD`).

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source. "Encryption document" is `docs/FURPS/dek-encryption-and-biometrics.md` in status-app. Item numbers of #22009 are those of 23 October.

## Scenarios

### SC-RPWD-01: The password screen in onboarding and in Settings MUST show the toggle "Save password on t
altitudes: [component, manual]

- **Requirement**: The password screen in onboarding and in Settings MUST show the toggle "Save password on this device for automatic login", with an info icon that opens "Your password is stored using your system's default secure credential storage".
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 1.1

### SC-RPWD-02: The toggle MUST be on by default for a new profile and off for an existing profile
altitudes: [component, manual]

- **Requirement**: The toggle MUST be on by default for a new profile and off for an existing profile. See questions 1 and 7.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 1.2

### SC-RPWD-03: With the toggle on, the next launch MUST open the last screen without asking for the passw
altitudes: [e2e, manual]

- **Requirement**: With the toggle on, the next launch MUST open the last screen without asking for the password. See question 4.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 4

### SC-RPWD-04: With the toggle off, every launch MUST ask for the password (or biometrics)
altitudes: [e2e, manual]

- **Requirement**: With the toggle off, every launch MUST ask for the password (or biometrics).
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 5

### SC-RPWD-05: The stored secret MUST be the profile's encryption key, held in the platform's secure stor
altitudes: [manual]

- **Requirement**: The stored secret MUST be the profile's encryption key, held in the platform's secure storage, never the password and never in plain text.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 6; comments 17 and 18 August; encryption document

### SC-RPWD-06: Manual logout MUST clear the stored key, whatever the toggle says
altitudes: [e2e, manual]

- **Requirement**: Manual logout MUST clear the stored key, whatever the toggle says.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 7

### SC-RPWD-07: A password change, profile deletion, or turning the toggle off MUST remove or replace the
altitudes: [component, manual]

- **Requirement**: A password change, profile deletion, or turning the toggle off MUST remove or replace the stored key.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: comment 17 August; encryption document

### SC-RPWD-08: The password MUST NOT appear in the UI, logs or error messages
altitudes: [unit, manual]

- **Requirement**: The password MUST NOT appear in the UI, logs or error messages.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22009 8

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

### SC-RPWD-12: The toggle MUST be per device and MUST NOT sync to paired devices
altitudes: [manual]

- **Requirement**: The toggle MUST be per device and MUST NOT sync to paired devices. See question 6.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: call 10 August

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

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 14 live rows of #22525 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
