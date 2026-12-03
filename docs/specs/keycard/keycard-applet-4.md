---
id: keycard-applet-4
code: APLT
title: Keycard applet 4.x
area: keycard
keywords: [keycard, applet, x]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: A
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/21397"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/23000"
---

# Keycard applet 4.x

## Summary

New Keycards ship with applet 4.x from October 2026. A 4.x card has no pairing: the app stores nothing per card, there is no pairing password, and there are no pairing slots to run out of. Each session starts with a new key exchange. The card proves who it is with a certificate signed by Keycard. Status reads the applet version of every card and keeps every 3.x flow as it was. An uncertified card still works, with a warning. An unverified card is refused.

On a 3.x card every flow is unchanged, with one new thing: the app now checks the certificate of 3.x cards too and can show the warning (A15). On a 4.x card, the user never sees a pairing password prompt or "All pairing slots occupied".

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#23000. The plan's requirements table and its Out of scope list are generated from it: SC-APLT-01 is requirement A1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent (`qa-next-id APLT`).

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source. "spec KCON" is the QA spec for Keycard onboarding, "spec AUTH" the QA spec for password and Keycard settings, in the QA guide.

## Scenarios

### SC-APLT-01: When a card is read, the app MUST detect its applet generation
altitudes: [unit, manual]

- **Requirement**: When a card is read, the app MUST detect its applet generation. A 3.x card uses password pairing as before. A 4.x card uses the new secure channel with no pairing.
- **Group**: Reading a card
- **Release**: in 2.40
- **Sources**: status-im/keycard-qt#16; status-im/status-keycard-qt#40; #22984

### SC-APLT-02: Cards with applet 4.0 and with applet 4.0.1 MUST both work
altitudes: [unit, manual]

- **Requirement**: Cards with applet 4.0 and with applet 4.0.1 MUST both work. A 4.0 card reports its SELECT answer one byte too short; the library handles this. See question 1.
- **Group**: Reading a card
- **Release**: in 2.40
- **Sources**: status-im/keycard-qt#16; #21397
- **Rulings**:
  - 2026-10-30, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 1. Cards sold now carry applet 4.0, and 4.0 and 4.0.1 behave the same; @sunleos ticked it on 4 November. Effect: none.

### SC-APLT-03: With a 4.x card, the app MUST NOT show "All pairing slots occupied" or any free-slots coun
altitudes: [unit, component, manual]

- **Requirement**: With a 4.x card, the app MUST NOT show "All pairing slots occupied" or any free-slots count, MUST NOT ask for a pairing password, and MUST NOT read or write the pairings file.
- **Group**: Reading a card
- **Release**: in 2.40
- **Sources**: #22984; status-im/status-keycard-qt#40

### SC-APLT-04: With a 3.x card, pairing MUST work as in 2.39: the pairing password prompt, the stored pai
altitudes: [unit, component, manual]

- **Requirement**: With a 3.x card, pairing MUST work as in 2.39: the pairing password prompt, the stored pairing, and "All pairing slots occupied" when the five slots are used.
- **Group**: Reading a card
- **Release**: in 2.40
- **Sources**: #22984; spec EC-KCON-02

### SC-APLT-05: A blank 4.x card MUST be treated as blank: the create flows set a PIN
altitudes: [unit, component, manual]

- **Requirement**: A blank 4.x card MUST be treated as blank: the create flows set a PIN. It MUST NOT be treated as a card with only a PIN, even though it reports a card ID.
- **Group**: Reading a card
- **Release**: in 2.40
- **Sources**: #22984; status-im/status-keycard-qt#40

### SC-APLT-06: A 4.x card with a PIN and no keys MUST be treated as a card with only a PIN: importing ont
altitudes: [component, manual]

- **Requirement**: A 4.x card with a PIN and no keys MUST be treated as a card with only a PIN: importing onto it asks for the existing PIN.
- **Group**: Reading a card
- **Release**: in 2.40
- **Sources**: status-im/status-keycard-qt#40

### SC-APLT-07: Creating a profile on a blank 4.x card, with a new seed phrase or with an existing one, MU
altitudes: [backend, manual]

- **Requirement**: Creating a profile on a blank 4.x card, with a new seed phrase or with an existing one, MUST work and MUST log in.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: #22984; status-im/status-go#8005

### SC-APLT-08: Logging in to a profile with a 4.x card MUST work
altitudes: [unit, backend, manual]

- **Requirement**: Logging in to a profile with a 4.x card MUST work. The error "keycard not found in pairings file" MUST NOT appear.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: status-im/status-go#8005; #22984

### SC-APLT-09: Restoring a profile from a seed phrase onto a 4.x card (onboarding, and "Lost this Keycard
altitudes: [backend, manual]

- **Requirement**: Restoring a profile from a seed phrase onto a 4.x card (onboarding, and "Lost this Keycard") MUST work.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: #22984

### SC-APLT-10: Moving an existing profile to a 4.x card (Settings › Keycard) MUST make it a Keycard profi
altitudes: [unit, backend, manual]

- **Requirement**: Moving an existing profile to a 4.x card (Settings › Keycard) MUST make it a Keycard profile: after a restart, login asks for the card, and the wallet shows the key pair on a Keycard. status-go stores the marker `secure-channel-v2` in place of a pairing.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: status-im/status-go#8005; #22984
- **Rulings**:
  - 2026-10-30, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 7. "all should be the same"; no test covers it, so QA tests to the default. Effect: none.

### SC-APLT-11: status-go MUST refuse to convert a profile that has neither a pairing nor the no-pairing f
altitudes: [unit, backend, manual]

- **Requirement**: status-go MUST refuse to convert a profile that has neither a pairing nor the no-pairing flag `keycardSecureChannelV2`, and MUST leave the profile as it was.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: status-im/status-go#8005

### SC-APLT-12: Stopping using the Keycard, for a profile or for a wallet key pair, MUST work with a 4.x c
altitudes: [backend, manual]

- **Requirement**: Stopping using the Keycard, for a profile or for a wallet key pair, MUST work with a 4.x card as with a 3.x card, and MUST clear the `secure-channel-v2` marker. See question 6.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: status-im/status-go#8005 (ConvertToRegularAccount clears the pairing field); question 6
- **Rulings**:
  - 2026-10-30, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 6. "all is as it was"; the reply does not mention `secure-channel-v2`, so QA tests to the default. Effect: none.

### SC-APLT-13: Wallet key pairs on a 4.x card MUST work: adding accounts from the card, and signing a tra
altitudes: [unit, manual]

- **Requirement**: Wallet key pairs on a 4.x card MUST work: adding accounts from the card, and signing a transaction with it. Exporting the extended public key MUST work on applet 4.0 (the version check was wrong for 4.0).
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: status-im/status-keycard-qt#40; status-im/keycard-qt#16

### SC-APLT-14: Removing the card right after it was read MUST NOT make the app forget that it was a 4.x c
altitudes: [manual]

- **Requirement**: Removing the card right after it was read MUST NOT make the app forget that it was a 4.x card. A flow that finishes just after the card is gone (move to Keycard, login) still sends the no-pairing flag.
- **Group**: Profiles on a 4.x card
- **Release**: in 2.40
- **Sources**: #22984

### SC-APLT-15: An uncertified card MUST stay fully usable
altitudes: [unit, component, manual]

- **Requirement**: An uncertified card MUST stay fully usable. Both Keycard details screens (onboarding, and Settings › Keycard) MUST show the warning "This Keycard isn't certified by Keycard. It may be a development or custom-made card. Use it only if you trust where it came from." This applies to 3.x cards (checked with IDENTIFY) and to 4.x cards (reported in SELECT). See question 4.
- **Group**: Card trust
- **Release**: in 2.40
- **Sources**: #22984; status-im/status-keycard-qt#40; status-im/keycard-qt#16
- **Rulings**:
  - 2026-10-30, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 11. The reply asks why this matters; if another key signed a card, its owner sees the warning after the update. Release check: #22999. Effect: none.
  - 2026-11-12, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/23000#issuecomment-6823123956: question 11. Every Keycard produced so far is signed with the same CA key, `029AB99EE1E7A71BDF45B3F9C58C99866FF1294D2C1E304E228A86E10C3343501C`, the one the library trusts. Effect: none.
  - 2026-10-30, @saledjenic, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 4. The app checks which CA signed the certificate and still shows the PIN field for an uncertified card, as the default said. Effect: none.

### SC-APLT-16: A blank 3.x card has no card ID, so the app learns whether it is certified only after the
altitudes: [unit, component, manual]

- **Requirement**: A blank 3.x card has no card ID, so the app learns whether it is certified only after the card is set up. A blank 3.x card MUST show no warning.
- **Group**: Card trust
- **Release**: in 2.40
- **Sources**: #22984; status-im/status-keycard-qt#40

### SC-APLT-17: An unverified card MUST be refused
altitudes: [unit, component, manual]

- **Requirement**: An unverified card MUST be refused. The login box MUST show "This Keycard could not be verified as genuine." and, on a second line, "Try again with another Keycard." in red, and MUST hide the PIN field and the biometric icon; the Keycard popups MUST show "Keycard not verified"; the authentication and signing popup MUST treat it as an error. See question 3.
- **Group**: Card trust
- **Release**: in 2.40
- **Sources**: #22984 (the PIN field: review thread, 28 to 30 October); status-im/keycard-qt#16
- **Rulings**:
  - 2026-10-30, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 3. On the login screen the app shows no PIN field for an unverified card; #22984 changed this before it merged, and the row was reworded on 11 November. Effect: text changed.

### SC-APLT-18: A card made by Keycard, 3.x or 4.x, MUST show no warning
altitudes: [unit, component, manual]

- **Requirement**: A card made by Keycard, 3.x or 4.x, MUST show no warning. The library trusts one CA key, which signed every Keycard produced so far; the release check is #22999. Simulator builds also trust the simulator's test CA. See question 11.
- **Group**: Card trust
- **Release**: in 2.40
- **Sources**: status-im/keycard-qt#16; status-im/status-keycard-qt#40; question 11
- **Rulings**:
  - 2026-10-30, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 11. The reply asks why this matters; if another key signed a card, its owner sees the warning after the update. Release check: #22999. Effect: none.
  - 2026-11-12, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/23000#issuecomment-6823123956: question 11. Every Keycard produced so far is signed with the same CA key, `029AB99EE1E7A71BDF45B3F9C58C99866FF1294D2C1E304E228A86E10C3343501C`, the one the library trusts. Effect: text changed.

### SC-APLT-19: Every Keycard flow with a 3.x card MUST work as in 2.39: create, login, wrong PIN, unblock
altitudes: [manual]

- **Requirement**: Every Keycard flow with a 3.x card MUST work as in 2.39: create, login, wrong PIN, unblock with PUK, factory reset, import a seed phrase, move a key pair to the card, change PIN, stop using the Keycard (spec SC-KCON-01 to SC-KCON-15, spec SC-AUTH-05 to SC-AUTH-14).
- **Group**: Cards already in use
- **Release**: in 2.40
- **Sources**: #22984; spec KCON; spec AUTH
- **Rulings**:
  - 2026-10-30, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 11. The reply asks why this matters; if another key signed a card, its owner sees the warning after the update. Release check: #22999. Effect: none.
  - 2026-11-12, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/23000#issuecomment-6823123956: question 11. Every Keycard produced so far is signed with the same CA key, `029AB99EE1E7A71BDF45B3F9C58C99866FF1294D2C1E304E228A86E10C3343501C`, the one the library trusts. Effect: none.

### SC-APLT-20: A profile created in 2.39 with a 3.x card MUST log in after the update to 2.40, with its s
altitudes: [backend, manual]

- **Requirement**: A profile created in 2.39 with a 3.x card MUST log in after the update to 2.40, with its stored pairing.
- **Group**: Cards already in use
- **Release**: in 2.40
- **Sources**: status-im/status-go#8005

### SC-APLT-21: On desktop, a card that fails to connect MUST be reported once per insertion
altitudes: [manual]

- **Requirement**: On desktop, a card that fails to connect MUST be reported once per insertion. The app MUST retry it only when the reader state changes, not every 100 ms.
- **Group**: Cards already in use
- **Release**: in 2.40
- **Sources**: status-im/keycard-qt#16
- **Platforms**: Desktop

### SC-APLT-22: After a factory reset, a 4.x card keeps its card ID, which comes from the card's identity
altitudes: [manual]

- **Requirement**: After a factory reset, a 4.x card keeps its card ID, which comes from the card's identity key. The app MUST let the reset card be set up again as a new card. See question 5.
- **Group**: Cards already in use
- **Release**: in 2.40
- **Sources**: status-im/keycard-qt#16; question 5
- **Rulings**:
  - 2026-10-30, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 5. A reset does not change the applet version; what the app does with a reset card that keeps its instance UID is still open. Effect: none.
  - 2026-11-12, @saledjenic, meaning open, https://github.com/status-im/status-app/issues/23000#issuecomment-6823123956: question 5. A 4.x card has no stored instance UID: the library derives it from the identity public key, which is written once when the applet is installed and cannot be changed. Whether the app sets up a reset card as a new card is still open. Effect: none.

### SC-APLT-23: On Android and iOS, a 4.x card over NFC MUST behave as on desktop (A1 to A18)
altitudes: [manual]

- **Requirement**: On Android and iOS, a 4.x card over NFC MUST behave as on desktop (A1 to A18). See question 2.
- **Group**: Mobile
- **Release**: in 2.40
- **Sources**: #22984 (shared code; Keycard is on in mobile builds); question 2
- **Platforms**: Android, iOS
- **Rulings**:
  - 2026-10-30, @saledjenic, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/23000#issuecomment-6520160289: question 2. All platforms are affected and in scope for 2.40; @sunleos ticked it on 4 November. Effect: none.

### SC-APLT-24: The account's `keycard-pairing` value and `keycardPairingKey` MUST be redacted from the st
altitudes: [unit, manual]

- **Requirement**: The account's `keycard-pairing` value and `keycardPairingKey` MUST be redacted from the status-go API request log.
- **Group**: Security and logging
- **Release**: in 2.40
- **Sources**: status-im/status-go#8005

### SC-APLT-25: Commands that applet 4.x removed, including PAIR, UNPAIR, IDENTIFY, DERIVE KEY, pinless si
altitudes: [unit, manual]

- **Requirement**: Commands that applet 4.x removed, including PAIR, UNPAIR, IDENTIFY, DERIVE KEY, pinless signing and GET STATUS for the key path, MUST fail inside the library without sending anything to the card.
- **Group**: Security and logging
- **Release**: in 2.40
- **Sources**: status-im/keycard-qt#16

### SC-APLT-26: In the Keycard simulator controller, "Use applet tag 4.0 (SecureChannel V2)" MUST run appl
altitudes: [manual]

- **Requirement**: In the Keycard simulator controller, "Use applet tag 4.0 (SecureChannel V2)" MUST run applet 4.0.1, and "Create keycard" MUST offer "Identity certificate no trusted CA signed" for both generations. A card that cannot be created MUST be reported in the controller.
- **Group**: Simulator (desktop builds with the simulated Keycard)
- **Release**: in 2.40
- **Sources**: #22984

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 26 live rows of #23000 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-02 | SC-APLT-18: the "still to be confirmed" clause replaced, now that the owner of question 11 confirmed on 12 November that every Keycard produced so far is signed with the one CA key the library trusts. That ruling is also on SC-APLT-15 and SC-APLT-19, and the 12 November note on question 5 is on SC-APLT-22. |
