---
id: zero-onboarding
code: ZOB
title: Zero onboarding
area: onboarding
keywords: [zero, onboarding]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: Z
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/20438"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22810"
---

# Zero onboarding

## Summary

On first launch after install, Status creates a profile with a generated password and opens the Home page. There are no onboarding steps. The user never sees the password. An orange banner offers two actions: set a password for this profile, or create or log in to another profile, which deletes this one. The user can collapse the banner to a small sign and open it again from the sign.

Until the user sets a password, Log out and Settings › Password are hidden. Actions that need authentication open the set-password popup first, the view address popup shortens the address and blurs the QR code, and Copy address opens "Set password to copy address" and copies nothing. The same two actions stay in the profile menu. Once the user sets a password, the profile is a normal profile.

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22810. The plan's requirements table and its Out of scope list are generated from it: SC-ZOB-01 is requirement Z1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent.

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source; numbers such as 1.3.2 are sections of #20438 as rewritten on 15 October and changed on 16 October.

## Scenarios

### SC-ZOB-01: On first launch after install, Status MUST create a profile with a generated password and
altitudes: [manual]

- **Requirement**: On first launch after install, Status MUST create a profile with a generated password and open the Home page, with no onboarding steps.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.1; question 6

### SC-ZOB-04: Closing and relaunching the app MUST open the same zero profile without a prompt
altitudes: [manual]

- **Requirement**: Closing and relaunching the app MUST open the same zero profile without a prompt. See question 7.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.1.2; #22009
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 7. The default stands: the zero profile always opens without asking for a password. After the user sets a password, the remember-password choice the user made in the popup applies. Effect: none.

### SC-ZOB-05: An orange banner MUST read "[Set password] for this profile or [Create / Log in] for anoth
altitudes: [manual]

- **Requirement**: An orange banner MUST read "[Set password] for this profile or [Create / Log in] for another". It MUST show on first launch.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3

### SC-ZOB-08: Create / Log in MUST show "Create or log in to another profile?" with the text that the cu
altitudes: [manual]

- **Requirement**: Create / Log in MUST show "Create or log in to another profile?" with the text that the current profile and all its data will be deleted once the user creates a new profile or logs in to one, and Cancel and Continue. Cancel MUST return to the zero profile. Continue MUST open the first onboarding screen with Create and Log in. The zero profile MUST be deleted only after the user creates a profile or logs in to one. See question 4.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3.3; #19878
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 4. The default stands: when the user taps Continue and then closes the app without creating a profile or logging in, the zero profile still exists and opens on the next launch. It exists until the user has created a new profile through the normal onboarding. Effect: none.

### SC-ZOB-09: After the user sets a password, the banner MUST never show again
altitudes: [manual]

- **Requirement**: After the user sets a password, the banner MUST never show again.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3.2.1

### SC-ZOB-10: A zero profile MUST be encrypted like any new profile, with a key created at profile creat
altitudes: [manual]

- **Requirement**: A zero profile MUST be encrypted like any new profile, with a key created at profile creation.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: encryption document

### SC-ZOB-11: The flow MUST be the same on desktop and mobile
altitudes: [manual]

- **Requirement**: The flow MUST be the same on desktop and mobile. See question 1.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: roadmap; question 1
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 1. The default stands: mobile and desktop, same flow. Effect: none.

### SC-ZOB-12: The generated password MUST NOT be shown or reachable anywhere in the UI
altitudes: [backend, manual]

- **Requirement**: The generated password MUST NOT be shown or reachable anywhere in the UI, and MUST NOT be stored. The device MUST store the profile's encryption key instead, the way #22009 does (SC-RPWD-05).
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.1.1, 1.1.2
- **Rulings**:
  - 2026-12-23, QA, answered by someone else, not confirmed (@sunleos), https://github.com/status-im/status-app/blob/52a9098ef46cfe1a23b7fc2bb0ccf91946375cae/src/app_service/common/keychain_credential.nim#L39-L50: the app stores the encryption key for a zero-onboarded profile (`dekCredentialForZeroOnboardedSession`), never the password, as SC-RPWD-05 requires. The row said the password was stored. Effect: text changed.

### SC-ZOB-13: While the profile has a generated password, an action that needs authentication MUST open
altitudes: [manual]

- **Requirement**: While the profile has a generated password, an action that needs authentication MUST open the set-password popup. See questions 2 and 11.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.2
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 2. Not the default, which was a fixed list of actions. Every flow that asks the user for a password opens the set-password popup at the step where the user would enter the password. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 11. The default stands: the user can cancel the popup and keep using the app, the action is not done, and the next such action opens the popup again. Effect: none.

### SC-ZOB-14: Set password MUST open the set-password popup with two toggles: "Save password on this dev
altitudes: [manual]

- **Requirement**: Set password MUST open the set-password popup with two toggles: "Save password on this device for automatic login" with an info icon, and "Enable biometrics to autofill password". See question 5.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3.2; #22009; #22836
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 7. The default stands: the zero profile always opens without asking for a password. After the user sets a password, the remember-password choice the user made in the popup applies. Effect: none.

### SC-ZOB-16: While the profile has a generated password, the profile menu MUST always offer "Set passwo
altitudes: [manual]

- **Requirement**: While the profile has a generated password, the profile menu MUST always offer "Set password for this profile" and "Create / Log in for another".
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.1

### SC-ZOB-17: While the profile has a generated password, Log out in the profile menu and Password in Se
altitudes: [manual]

- **Requirement**: While the profile has a generated password, Log out in the profile menu and Password in Settings MUST be hidden.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.2

### SC-ZOB-18: Once the user sets a password: Log out and Settings › Password MUST appear, the two profil
altitudes: [manual]

- **Requirement**: Once the user sets a password: Log out and Settings › Password MUST appear, the two profile-menu actions in Z16 MUST go, actions in Z13 MUST NOT open the set-password popup, and the restrictions in Z23, Z26, Z28, Z29 and Z48 MUST go: full addresses show, the QR code is clear, and Copy address copies.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3.2.1

### SC-ZOB-19: A device that already has a profile MUST NOT get a zero profile, on install over an old ve
altitudes: [backend, manual]

- **Requirement**: A device that already has a profile MUST NOT get a zero profile, on install over an old version or on update. See question 6.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.1 ("after installation"); question 6

### SC-ZOB-20: Creating a new profile or logging in to another, from the zero profile, MUST leave no data
altitudes: [manual]

- **Requirement**: Creating a new profile or logging in to another, from the zero profile, MUST leave no data of the zero profile on the device.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3.3

### SC-ZOB-21: The user MUST be able to collapse the banner to a small sign that stays on screen
altitudes: [manual]

- **Requirement**: The user MUST be able to collapse the banner to a small sign that stays on screen. Tapping or clicking the sign MUST open the banner again. See question 3.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.3.1
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 3. The default stands: the banner stays collapsed across relaunches until the user opens it. Effect: none.

### SC-ZOB-22: After the user sets a password from the popup that an action opened, the action MUST conti
altitudes: [manual]

- **Requirement**: After the user sets a password from the popup that an action opened, the action MUST continue from where it stopped. The user MUST NOT have to start it again.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.2.1

### SC-ZOB-23: While the profile has a generated password, the view address popup MUST blur the QR code a
altitudes: [manual]

- **Requirement**: While the profile has a generated password, the view address popup MUST blur the QR code and show a "Set password" button that opens the set-password popup. The address field MUST show the address shortened with an ellipsis in the middle (for example 0x1cd2...12b5). The copy button MUST open "Set password to copy address" and MUST copy nothing.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.3
- **Rulings**:
  - 2026-10-15, product lead (#20438 1.4.3 and 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 9. Every place that shows the full address shows it shortened in the middle, every Copy address opens "Set password to copy address" and copies nothing, and the view address popup blurs the QR code. Effect: text changed.

### SC-ZOB-25: While the profile has a generated password, the "Secure your recovery phrase" banner MUST
altitudes: [manual]

- **Requirement**: While the profile has a generated password, the "Secure your recovery phrase" banner MUST NOT show. It MUST show as for any new profile once the user sets a password. See questions 10 and 12.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: product lead, 16 October; `ui/app/mainui/GlobalBanner.qml`
- **Rulings**:
  - 2026-10-16, product lead (team chat), confirmed by owner: question 10. The recovery phrase banner does not show until the user sets a password or creates or logs in to another profile. Effect: text changed.
  - 2026-10-16, product lead (team chat), confirmed by owner: question 12. The Settings entry stays; backing up the recovery phrase from the zero profile is fine. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 12. Product confirmed on the test plan the ruling of 16 October: the Settings entry stays, and the user can back up the phrase without setting a password. Effect: none.
  - 2026-12-03, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7377718691: question 10. Product confirmed on the test plan the ruling of 16 October: the recovery phrase banner does not show until the user sets a password. This replaces product's reply of 2 December, which said the default was correct. Effect: none.

### SC-ZOB-26: While the profile has a generated password, Copy address MUST open "Set password to copy a
altitudes: [manual]

- **Requirement**: While the profile has a generated password, Copy address MUST open "Set password to copy address" and MUST copy nothing in: the wallet account menu; Settings › Wallet › account › Address; the browser wallet menu; the profile's showcased accounts. Each of these places MUST show the address shortened with an ellipsis in the middle. See questions 9 and 13.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.4
- **Rulings**:
  - 2026-10-15, product lead (#20438 1.4.3 and 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 9. Every place that shows the full address shows it shortened in the middle, every Copy address opens "Set password to copy address" and copies nothing, and the view address popup blurs the QR code. Effect: text changed.
  - 2026-10-15, product lead (#20438 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 13. The account lists under the key pair in Settings › Wallet and the derivation path screen stay, with every address shortened in the middle; Copy address opens the set-password popup and copies nothing. Effect: text changed.
  - 2026-12-03, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7377718691: question 13. Product wrote that "View on blockchain explorer" in the wallet settings will be hidden for a zero profile, in a separate development ticket that product will create. This replaces product's reply of 2 December, which said the default (the full address and the explorer link both stay) was correct. The answer does not speak about the shortened addresses; they rest on #20438 1.4.4. Effect: none.

### SC-ZOB-27: While the profile has a generated password, Settings › "Back up recovery phrase" MUST stay
altitudes: [manual]

- **Requirement**: While the profile has a generated password, Settings › "Back up recovery phrase" MUST stay available and MUST NOT ask for a password. See question 12.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: product lead, 16 October; question 12
- **Rulings**:
  - 2026-10-16, product lead (team chat), confirmed by owner: question 12. The Settings entry stays; backing up the recovery phrase from the zero profile is fine. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7347300980: question 12. Product confirmed on the test plan the ruling of 16 October: the Settings entry stays, and the user can back up the phrase without setting a password. Effect: none.

### SC-ZOB-28: While the profile has a generated password, Settings › Wallet MUST show the list of accoun
altitudes: [manual]

- **Requirement**: While the profile has a generated password, Settings › Wallet MUST show the list of accounts under the key pair with each address shortened with an ellipsis in the middle. See question 13.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.4
- **Rulings**:
  - 2026-10-15, product lead (#20438 1.4.3 and 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 9. Every place that shows the full address shows it shortened in the middle, every Copy address opens "Set password to copy address" and copies nothing, and the view address popup blurs the QR code. Effect: text changed.
  - 2026-10-15, product lead (#20438 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 13. The account lists under the key pair in Settings › Wallet and the derivation path screen stay, with every address shortened in the middle; Copy address opens the set-password popup and copies nothing. Effect: text changed.
  - 2026-12-03, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22810#issuecomment-7377718691: question 13. Product wrote that "View on blockchain explorer" in the wallet settings will be hidden for a zero profile, in a separate development ticket that product will create. This replaces product's reply of 2 December, which said the default (the full address and the explorer link both stay) was correct. The answer does not speak about the shortened addresses; they rest on #20438 1.4.4. Effect: none.

### SC-ZOB-29: While the profile has a generated password, Wallet › Add new account › Derivation path (Ad
altitudes: [manual]

- **Requirement**: While the profile has a generated password, Wallet › Add new account › Derivation path (Advanced) MUST show every address shortened with an ellipsis in the middle, including the list of derived addresses.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.4
- **Rulings**:
  - 2026-10-15, product lead (#20438 1.4.3 and 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 9. Every place that shows the full address shows it shortened in the middle, every Copy address opens "Set password to copy address" and copies nothing, and the view address popup blurs the QR code. Effect: text changed.
  - 2026-10-15, product lead (#20438 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 13. The account lists under the key pair in Settings › Wallet and the derivation path screen stay, with every address shortened in the middle; Copy address opens the set-password popup and copies nothing. Effect: text changed.

### SC-ZOB-30: status-go MUST store the zero-onboarded mark on the profile's account row when it creates
altitudes: [backend, manual]

- **Requirement**: status-go MUST store the zero-onboarded mark on the profile's account row when it creates the profile, and MUST report it in the accounts list and in the login event.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-31: A profile created without the zero-onboarded flag MUST NOT have the mark
altitudes: [backend, manual]

- **Requirement**: A profile created without the zero-onboarded flag MUST NOT have the mark.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-32: Saving the profile's account row again, for example after a name change, MUST NOT set or c
altitudes: [backend, manual]

- **Requirement**: Saving the profile's account row again, for example after a name change, MUST NOT set or clear the mark.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-33: status-go MUST refuse to create a zero-onboarded Keycard profile
altitudes: [backend, manual]

- **Requirement**: status-go MUST refuse to create a zero-onboarded Keycard profile.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-34: status-go MUST refuse the zero-onboarded flag when a profile is restored from a recovery p
altitudes: [backend, manual]

- **Requirement**: status-go MUST refuse the zero-onboarded flag when a profile is restored from a recovery phrase.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-35: Set password (`SetZeroOnboardedProfilePassword`) MUST be refused for any profile that is n
altitudes: [backend, manual]

- **Requirement**: Set password (`SetZeroOnboardedProfilePassword`) MUST be refused for any profile that is not the logged-in profile.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-36: Set password MUST be refused when the stored mark is not set: a regular profile, or a prof
altitudes: [backend, manual]

- **Requirement**: Set password MUST be refused when the stored mark is not set: a regular profile, or a profile whose password was set or changed. A mark only in the session copy MUST NOT be enough.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132, status-im/status-go#8133

### SC-ZOB-37: Set password MUST be refused for a profile with a Keycard pairing
altitudes: [backend, manual]

- **Requirement**: Set password MUST be refused for a profile with a Keycard pairing.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8133

### SC-ZOB-38: Set password MUST be refused while an interrupted rekey is pending
altitudes: [backend, manual]

- **Requirement**: Set password MUST be refused while an interrupted rekey is pending.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-39: After set password, the new password MUST open the profile and the generated password MUST
altitudes: [backend, manual]

- **Requirement**: After set password, the new password MUST open the profile and the generated password MUST NOT. The data key (DEK) MUST stay the same: nothing is re-encrypted.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-40: Set password MUST clear the mark, in the database and in the logged-in session
altitudes: [backend, manual]

- **Requirement**: Set password MUST clear the mark, in the database and in the logged-in session.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132

### SC-ZOB-41: Any successful password change (`ChangeDatabasePassword`, with or without rekey, Keycard c
altitudes: [backend, manual]

- **Requirement**: Any successful password change (`ChangeDatabasePassword`, with or without rekey, Keycard conversion included) MUST clear the mark.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132, status-im/status-go#8133

### SC-ZOB-42: After a password is set or changed, the profile MUST NOT be zero-onboarded again after a n
altitudes: [backend, manual]

- **Requirement**: After a password is set or changed, the profile MUST NOT be zero-onboarded again after a new login or a node restart.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8132, status-im/status-go#8133

### SC-ZOB-43: A password change MUST clear the mark before the re-encryption lock is released, so no set
altitudes: [backend, manual]

- **Requirement**: A password change MUST clear the mark before the re-encryption lock is released, so no set-password or export call sees the changed password with the mark still set.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8133

### SC-ZOB-44: DEK export (`ExportZeroOnboardedSessionDEK`) MUST be refused for any profile that is not t
altitudes: [backend, manual]

- **Requirement**: DEK export (`ExportZeroOnboardedSessionDEK`) MUST be refused for any profile that is not the logged-in profile.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8133

### SC-ZOB-45: DEK export MUST be refused when the stored mark is not set: a regular profile, or a profil
altitudes: [backend, manual]

- **Requirement**: DEK export MUST be refused when the stored mark is not set: a regular profile, or a profile whose password was set or changed. A mark only in the session copy MUST NOT be enough.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8133

### SC-ZOB-46: DEK export MUST be refused for a profile with a Keycard pairing
altitudes: [backend, manual]

- **Requirement**: DEK export MUST be refused for a profile with a Keycard pairing.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8133

### SC-ZOB-47: DEK export MUST be refused while an interrupted rekey is pending
altitudes: [backend, manual]

- **Requirement**: DEK export MUST be refused while an interrupted rekey is pending.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#8133

### SC-ZOB-48: While the profile has a generated password, Add account › Enter private key › the address
altitudes: [manual]

- **Requirement**: While the profile has a generated password, Add account › Enter private key › the address field MUST show the address shortened with an ellipsis in the middle. Its copy button MUST open "Set password to copy address" and MUST copy nothing. Planned: not tested yet.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: 1.4.4
- **Rulings**:
  - 2026-10-15, product lead (#20438 1.4.3 and 1.4.4), confirmed by owner, https://github.com/status-im/status-app/issues/20438: question 9. Every place that shows the full address shows it shortened in the middle, every Copy address opens "Set password to copy address" and copies nothing, and the view address popup blurs the QR code. Effect: text changed.

### SC-ZOB-02: The generated password MUST be visible in Settings › Password › Current password
altitudes: []

- **Requirement**: The generated password MUST be visible in Settings › Password › Current password.
- **Group**: Requirements
- **Release**: out of 2.40: oos-z2
- **Sources**: #20438 of 23 September, 1.1.1

### SC-ZOB-03: The user MUST be able to use the app without restrictions before setting a password
altitudes: []

- **Requirement**: The user MUST be able to use the app without restrictions before setting a password.
- **Group**: Requirements
- **Release**: out of 2.40: oos-z3
- **Sources**: #20438 of 23 September, 2

### SC-ZOB-06: Update password MUST open Settings › Password with the current password filled in
altitudes: []

- **Requirement**: Update password MUST open Settings › Password with the current password filled in.
- **Group**: Requirements
- **Release**: out of 2.40: oos-z6
- **Sources**: #20438 of 23 September, 3.2

### SC-ZOB-07: Changing the password MUST use the normal change-password flow
altitudes: []

- **Requirement**: Changing the password MUST use the normal change-password flow.
- **Group**: Requirements
- **Release**: out of 2.40: oos-z7
- **Sources**: #20438 of 23 September, 3.2.2

### SC-ZOB-15: The user MUST be able to dismiss the banner; it MUST show again after 24 hours, again afte
altitudes: []

- **Requirement**: The user MUST be able to dismiss the banner; it MUST show again after 24 hours, again after 7 days, and not by itself after the third dismissal.
- **Group**: Requirements
- **Release**: out of 2.40: oos-z15
- **Sources**: #20438 of 14 October, 1.3.1

### SC-ZOB-24: While the banner is collapsed, the "Secure your recovery phrase" banner SHOULD show, and t
altitudes: []

- **Requirement**: While the banner is collapsed, the "Secure your recovery phrase" banner SHOULD show, and the user SHOULD be able to back up the recovery phrase before setting a password.
- **Group**: Requirements
- **Release**: out of 2.40: oos-z24
- **Sources**: meeting 14 October

## Out of scope

- **oos-z2**: the password was to be visible in Settings; #20438 of 14 October hides it (now Z12). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22810
- **oos-z3**: no restrictions before a password was set; #20438 1.4.2 now asks for a password on some actions (now Z13). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22810
- **oos-z6**: Update password opened Settings › Password prefilled; #20438 1.3.2 now opens the set-password popup (now Z14). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22810
- **oos-z7**: the normal change-password flow; there is no change step any more, only set (now Z14). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22810
- **oos-z15**: the banner could be dismissed and came back after 24 hours and 7 days; #20438 of 15 October collapses it instead (now Z21). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22810
- **oos-z24**: the recovery phrase banner was to show while the banner is collapsed; product decided on 16 October that it does not (now Z25). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22810

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 48 live rows of #22810 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-03 | Answers of 2 and 3 December on the test plan (#22810) are now recorded as Rulings: questions 1, 2, 3, 4, 7, 10, 11, 12 and 13 from product. No existing requirement text changes. No row is added for hiding "View on blockchain explorer": product will create a ticket for it. Answers that were read only in open pull requests are not recorded here. |
| 3   | 2026-12-23 | Review of status-im/status-app#23798: the Summary says the view address popup shortens the address and blurs the QR code, and Copy address opens "Set password to copy address", as Z23, Z26 and Z48 say. |
| 4   | 2026-12-23 | Review of status-im/status-app#23798: SC-ZOB-12 says the device stores the profile's encryption key, never the generated password, as the app does and as SC-RPWD-05 says. |
