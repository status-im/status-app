---
id: keycard-shell
code: KSHL
title: Keycard Shell integration
area: keycard
keywords: [keycard, shell, integration]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: K
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: ""
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22529"
---

# Keycard Shell integration

## Summary

Keycard Shell is a small device that holds a Keycard and signs by QR code, without any connection to the phone or computer. Two things come to Status. First, a user can add a wallet account whose keys live on the Shell: Status scans the Shell's public-key QR and derives the address. Second, when a transaction needs a signature from a keypair on a Keycard, Status shows a QR code, the user scans it with the Shell, confirms on the Shell, and scans the Shell's signature QR back into Status.

Words used in this issue:

- **Shell**: the Keycard Shell device, which holds a Keycard and signs by QR code with no connection to the phone or computer
- **card**: the Keycard inside the Shell, or any Keycard used by NFC or a USB reader
- **extended public key**: the key Status reads from the Shell's QR code to derive wallet addresses without a password
- **Shell account**: a wallet account whose keys live on the Shell

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22529. The plan's requirements table and its Out of scope list are generated from it: SC-KSHL-01 is requirement K1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent.

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source.

## Scenarios

### SC-KSHL-01: Add account MUST offer an origin for a QR hardware wallet
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: Add account MUST offer an origin for a QR hardware wallet.
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: #20295; Figma "Origin Selection"

### SC-KSHL-02: The flow MUST show instructions for Keycard Shell ("unlock it and select Connect software
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: The flow MUST show instructions for Keycard Shell ("unlock it and select Connect software wallet / Ethereum").
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: Figma copy

### SC-KSHL-03: Status MUST read the Shell's public-key QR (UR:CRYPTO-HDKEY) and convert it to an extended
altitudes: [unit, manual, blocked:shell-hardware]

- **Requirement**: Status MUST read the Shell's public-key QR (UR:CRYPTO-HDKEY) and convert it to an extended public key.
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: #20292

### SC-KSHL-04: The account MUST be derived on the default Status path; custom paths MUST NOT be offered
altitudes: [unit, manual, blocked:shell-hardware]

- **Requirement**: The account MUST be derived on the default Status path; custom paths MUST NOT be offered. See question 3.
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: #20294; call 16 June

### SC-KSHL-05: Adding MUST NOT ask for a password or PIN
altitudes: [unit, manual, blocked:shell-hardware]

- **Requirement**: Adding MUST NOT ask for a password or PIN.
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: #20294

### SC-KSHL-06: The new account MUST appear in the wallet with a label that shows its keys are on a Shell
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: The new account MUST appear in the wallet with a label that shows its keys are on a Shell or Keycard, and MUST show balances and activity like any account. See question 4.
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: status-go #7670; QA spec SC-WACC-05

### SC-KSHL-07: The next unused address MUST be preselected; address selection MAY be hidden
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: The next unused address MUST be preselected; address selection MAY be hidden. See question 2.
- **Group**: Adding an account via Shell
- **Release**: in 2.40
- **Sources**: Figma notes

### SC-KSHL-08: A transaction from a keypair whose keys are on a Keycard MUST offer signing via the Shell
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: A transaction from a keypair whose keys are on a Keycard MUST offer signing via the Shell. See question 5.
- **Group**: Signing via Shell
- **Release**: in 2.40
- **Sources**: #20296

### SC-KSHL-09: Status MUST show the transaction as a QR the Shell can read, and MUST read the Shell's sig
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: Status MUST show the transaction as a QR the Shell can read, and MUST read the Shell's signature QR back.
- **Group**: Signing via Shell
- **Release**: in 2.40
- **Sources**: Figma "Scan transaction QR…"; keycard-shell README (ERC-4527)

### SC-KSHL-10: The transaction MUST be sent only after a valid signature is read; a cancelled, unreadable
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: The transaction MUST be sent only after a valid signature is read; a cancelled, unreadable or wrong signature MUST send nothing. See question 7.
- **Group**: Signing via Shell
- **Release**: in 2.40
- **Sources**: inferred; confirm

### SC-KSHL-11: The details shown on the Shell MUST match the transaction in Status (recipient, amount, ne
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: The details shown on the Shell MUST match the transaction in Status (recipient, amount, network).
- **Group**: Signing via Shell
- **Release**: in 2.40
- **Sources**: inferred; confirm

### SC-KSHL-12: Password keypairs MUST keep their password signing; Keycard keypairs MUST keep NFC or read
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: Password keypairs MUST keep their password signing; Keycard keypairs MUST keep NFC or reader signing when a card is present. See question 9.
- **Group**: Signing via Shell
- **Release**: in 2.40
- **Sources**: QA specs SC-SEND-07, SC-SEND-08

### SC-KSHL-13: The feature MUST work on Android and desktop
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: The feature MUST work on Android and desktop. See question 8.
- **Group**: General
- **Release**: in 2.40
- **Sources**: Figma platform notes

### SC-KSHL-14: A Shell account MUST sync to paired devices like any keypair
altitudes: [unit, manual, blocked:shell-hardware]

- **Requirement**: A Shell account MUST sync to paired devices like any keypair. See question 10.
- **Group**: General
- **Release**: in 2.40
- **Sources**: inferred from existing keypair sync

### SC-KSHL-15: Existing Keycard onboarding, login and PIN behaviour MUST be unchanged
altitudes: [manual, blocked:shell-hardware]

- **Requirement**: Existing Keycard onboarding, login and PIN behaviour MUST be unchanged.
- **Group**: General
- **Release**: in 2.40
- **Sources**: QA specs SC-KCON-01 to 15, SC-AUTH-05 to 14

### SC-KSHL-16: Old profiles MUST get an extended public key without a separate step
altitudes: [unit, manual, blocked:shell-hardware]

- **Requirement**: Old profiles MUST get an extended public key without a separate step. See question 11.
- **Group**: General
- **Release**: in 2.40
- **Sources**: #20294 comment 3 July

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 16 live rows of #22529 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-23 | Review of status-im/status-app#23798: "Words used in this issue" gets back its four definitions from the plan, dropped when the spec was drafted. |
