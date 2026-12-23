---
id: token-catalogue
code: TCAT
title: Nim token catalogue
area: wallet
keywords: [nim, token, catalogue]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: C
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/22733"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22773"
---

# Nim token catalogue

## Summary

The wallet needs data about each token: name, symbol, decimals, contract address on each network, and logo. In this issue, "token catalogue" means all the tokens the wallet knows. status-go builds the token catalogue from:

- built-in token lists, which are part of the app;
- saved token lists, which the app downloaded before and stored on the device;
- custom tokens, which the wallet finds in the user's transfers and in communities.

Today, status-go builds the token catalogue with Go code from go-wallet-sdk. This change replaces that code with a Nim library, [status-im/nim-token-lists](https://github.com/status-im/nim-token-lists). status-go calls the Nim library through C.

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22773. The plan's requirements table and its Out of scope list are generated from it: SC-TCAT-01 is requirement C1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent.

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source.

## Scenarios

### SC-TCAT-01: The wallet asset list MUST show the same tokens, balances and fiat values as before this c
altitudes: [unit, e2e, manual]

- **Requirement**: The wallet asset list MUST show the same tokens, balances and fiat values as before this change, for the same account.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912; question 4
- **Rulings**:
  - 2026-10-14, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/22773: question 4. The token data the app receives stays the same; QA notes that `custom` is `true` for tokens found in transfers, an observation from the code. Effect: none.

### SC-TCAT-02: The token selectors in Send, Swap and Bridge MUST show the same tokens as before
altitudes: [unit, e2e, manual]

- **Requirement**: The token selectors in Send, Swap and Bridge MUST show the same tokens as before. Each token MUST have the same symbol, decimals and contract address on each network.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912; question 4
- **Rulings**:
  - 2026-10-14, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/22773: question 4. The token data the app receives stays the same; QA notes that `custom` is `true` for tokens found in transfers, an observation from the code. Effect: none.

### SC-TCAT-03: Settings > Wallet > Manage tokens > Token lists MUST show each token list with its name, n
altitudes: [component, manual]

- **Requirement**: Settings > Wallet > Manage tokens > Token lists MUST show each token list with its name, number of tokens and "Last updated" time. "View" MUST show its source, version and tokens.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: `SupportedTokenListsPanel.qml`; question 4
- **Rulings**:
  - 2026-10-14, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/22773: question 4. The token data the app receives stays the same; QA notes that `custom` is `true` for tokens found in transfers, an observation from the code. Effect: none.

### SC-TCAT-04: Hidden tokens and the token order set in Manage tokens MUST stay the same after the update
altitudes: [unit, manual]

- **Requirement**: Hidden tokens and the token order set in Manage tokens MUST stay the same after the update and after a restart.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: question 4
- **Rulings**:
  - 2026-10-14, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/22773: question 4. The token data the app receives stays the same; QA notes that `custom` is `true` for tokens found in transfers, an observation from the code. Effect: none.

### SC-TCAT-05: Community tokens that the user holds MUST show with their name, image and balance
altitudes: [unit, manual]

- **Requirement**: Community tokens that the user holds MUST show with their name, image and balance.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912 (`community_token.go`)

### SC-TCAT-06: Token-gated community permissions MUST give the same result as before, for the same tokens
altitudes: [unit, manual]

- **Requirement**: Token-gated community permissions MUST give the same result as before, for the same tokens held.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912 (`permission_checker.go`)

### SC-TCAT-07: Buy MUST offer the same tokens as before, for each provider
altitudes: [manual]

- **Requirement**: Buy MUST offer the same tokens as before, for each provider.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912 (`provider_mercuryo.go`)

### SC-TCAT-08: The Market page and token prices MUST load as before
altitudes: [manual]

- **Requirement**: The Market page and token prices MUST load as before.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912 (CoinGecko client)

### SC-TCAT-09: Wallet activity MUST show token transfers with the correct token symbol and amount
altitudes: [backend, manual]

- **Requirement**: Wallet activity MUST show token transfers with the correct token symbol and amount.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912 (activity)

### SC-TCAT-10: After the user logs out and logs in again, without closing the app, the asset list and the
altitudes: [unit, backend, e2e, manual]

- **Requirement**: After the user logs out and logs in again, without closing the app, the asset list and the token selectors MUST load.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7902, status-im/status-go#7912

### SC-TCAT-11: A new account created with no internet connection MUST show the tokens from the built-in t
altitudes: [unit, manual]

- **Requirement**: A new account created with no internet connection MUST show the tokens from the built-in token lists.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7900

### SC-TCAT-12: With third-party services on and auto-refresh on, the app MUST refresh token lists in the
altitudes: [unit, manual]

- **Requirement**: With third-party services on and auto-refresh on, the app MUST refresh token lists in the background.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7901

### SC-TCAT-13: With third-party services off, the app MUST NOT send any network request for token lists
altitudes: [unit, manual]

- **Requirement**: With third-party services off, the app MUST NOT send any network request for token lists.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #18978; status-im/status-go#7912 (`token.go`)

### SC-TCAT-14: With auto-refresh off in Manage tokens, the app MUST NOT refresh token lists, from the nex
altitudes: [unit, manual]

- **Requirement**: With auto-refresh off in Manage tokens, the app MUST NOT refresh token lists, from the next login on.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: `ManageTokensView.qml`; status-im/status-go#7912 (`token.go`)

### SC-TCAT-15: After an update from the 2.39 release, the user MUST be able to log in and MUST keep the s
altitudes: [unit, manual]

- **Requirement**: After an update from the 2.39 release, the user MUST be able to log in and MUST keep the saved token lists, hidden tokens and community tokens.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7912

### SC-TCAT-16: When a refresh fails, or a downloaded token list is too large or not valid, the app MUST k
altitudes: [unit, manual]

- **Requirement**: When a refresh fails, or a downloaded token list is too large or not valid, the app MUST keep the token lists it already had and MUST NOT crash.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7901

### SC-TCAT-17: Every build MUST include the Nim library at the commit that status-go sets
altitudes: [unit, manual]

- **Requirement**: Every build MUST include the Nim library at the commit that status-go sets. The status-go library (`libstatus`) MUST NOT export the Nim library functions (`tkl_*`).
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7904, status-im/status-go#7908; #22733

### SC-TCAT-18: On Android, login time, memory at login and APK size MUST be no worse than on `master`, wi
altitudes: [manual]

- **Requirement**: On Android, login time, memory at login and APK size MUST be no worse than on `master`, within the normal difference between two runs; the APK MUST NOT grow by more than 2 MB (QA's threshold). A wallet that receives a new token MUST NOT trigger a full refetch of the token lists. See questions 7 and 9.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: questions 7 and 9; reply of 12 October
- **Platforms**: Android
- **Rulings**:
  - 2026-10-14, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/22773: question 7. There is no performance target; the default stands as a no-regression check, and the 2 MB APK limit is QA's own threshold. Effect: none.
  - 2026-10-14, @saledjenic, confirmed by owner, https://github.com/status-im/status-app/issues/22773: question 9. The app fetches a token list only when its ETag changes, so a new token in the wallet must not cause a full refetch; QA measures this on Android. Effect: text changed.

### SC-TCAT-19: "Last check" in Manage tokens MUST show the time of the last successful check, also when n
altitudes: [unit, manual]

- **Requirement**: "Last check" in Manage tokens MUST show the time of the last successful check, also when no token list changed.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: `ManageTokensView.qml`; behaviour before this change

### SC-TCAT-20: On mobile, the app MUST pause token list refresh while it is in the background
altitudes: [unit, manual]

- **Requirement**: On mobile, the app MUST pause token list refresh while it is in the background. When the app comes back, it MUST refresh if a refresh is due.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: status-im/status-go#7901
- **Platforms**: Android, iOS

### SC-TCAT-21: A community token on a network that is not enabled MUST show with its balance after the us
altitudes: [unit, manual]

- **Requirement**: A community token on a network that is not enabled MUST show with its balance after the user enables that network, for example by switching to testnet mode.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: behaviour before this change

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 21 live rows of #22773 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-23 | Review of status-im/status-app#23798: the Summary gets back the list of the catalogue's three sources, dropped when the spec was drafted. C1, C2 and C10 list `e2e`, as the plan's Test levels line plans e2e for the asset list, the send token selector and logging out and in. |
