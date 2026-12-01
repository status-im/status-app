---
id: deep-link-prettifying
code: DLNK
title: Deep link prettifying
area: links
keywords: [deep, link, prettifying]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: L
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/22031"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22528"
---

# Deep link prettifying

## Summary

When a Status deep link is shared in a chat, the message shows a compact element instead of the raw URL: an avatar and a name for a profile, a community, a channel, or a message, with a channel or thread path where needed. Tapping the element goes where the link goes. If the content cannot be shown, the element shows one of three messages: "Invalid link", "Content unavailable", or "You don't have access".

Words used in this issue:

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22528. The plan's requirements table and its Out of scope list are generated from it: SC-DLNK-01 is requirement L1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent (`qa-next-id DLNK`).

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source.

## Scenarios

### SC-DLNK-01: A profile link MUST render as the user's avatar and profile name
altitudes: [manual]

- **Requirement**: A profile link MUST render as the user's avatar and profile name.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 1.1

### SC-DLNK-02: A community invite link MUST render as the community avatar and name
altitudes: [manual]

- **Requirement**: A community invite link MUST render as the community avatar and name.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 1.2

### SC-DLNK-03: A community channel link MUST render as the community avatar, community name, "#" and the
altitudes: [manual]

- **Requirement**: A community channel link MUST render as the community avatar, community name, "#" and the channel name.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 1.2

### SC-DLNK-04: A message link in a community channel MUST render as L3 plus a message icon
altitudes: [manual]

- **Requirement**: A message link in a community channel MUST render as L3 plus a message icon. A message link in a group chat MUST render as the group avatar, group name and a message icon.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 1.3.1, 1.3.2

### SC-DLNK-05: A message link in a thread MUST add the thread icon and, for group chats, the thread name
altitudes: [manual]

- **Requirement**: A message link in a thread MUST add the thread icon and, for group chats, the thread name. See question 5.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 1.4; #22276

### SC-DLNK-06: Tapping the element MUST go where the original link goes
altitudes: [backend, manual]

- **Requirement**: Tapping the element MUST go where the original link goes.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 1.6

### SC-DLNK-07: A link preview already attached to a message is kept
altitudes: []

- **Requirement**: A preview already attached to the message MUST be kept. See question 6.
- **Group**: Requirements
- **Release**: out of 2.40: skipped-for-now
- **Sources**: #22031 1.7
- **Rulings**:
  - 2026-11-26, product, confirmed by owner, https://github.com/status-im/status-app/issues/22031: question 6. No: product said this can be skipped for now, so it is out of 2.40. Effect: none.

### SC-DLNK-08: An invalid or malformed link MUST show "Invalid link" and the original URL as a normal cli
altitudes: [backend, manual]

- **Requirement**: An invalid or malformed link MUST show "Invalid link" and the original URL as a normal clickable link.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 error table

### SC-DLNK-09: When linked content cannot be found, Status MUST show "Content unavailable"
altitudes: [manual]

- **Requirement**: When linked content cannot be found, Status MUST show "Content unavailable". Tapping the link MUST explain that the content could not be retrieved or may have been deleted.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 2.2

### SC-DLNK-10: Content the user cannot access MUST show "You don't have access" and MUST NOT expose any n
altitudes: [manual]

- **Requirement**: Content the user cannot access MUST show "You don't have access" and MUST NOT expose any name, avatar or other data of that content.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22031 error table

### SC-DLNK-11: The seven message-link states MUST map to L8 to L10 as in question 3
altitudes: [manual]

- **Requirement**: The seven message-link states MUST map to L8 to L10 as in question 3.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: comment 24 Aug
- **Action**: Open a message link in each of the seven states the dev lead listed (question 3)
- **Expected**:
  - Available: the message element
  - In a private channel the user cannot read, in an unknown community, or in an unknown chat: "You don't have access"; a private channel the user can read counts as available
  - Deleted, or in a deleted channel: "Content unavailable"
  - Not yet fetched in an available channel: "Content unavailable" until the message arrives, then the element
  - This is the default of question 3, still open

### SC-DLNK-12: The original URL MUST stay copyable from the message
altitudes: [manual]

- **Requirement**: The original URL MUST stay copyable from the message. See question 9.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: inferred from 1.6; #21485 context menu

### SC-DLNK-13: The rendering MUST work on desktop and mobile
altitudes: [manual]

- **Requirement**: The rendering MUST work on desktop and mobile. See question 10.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: issue has no platform

### SC-DLNK-14: Turning link previews off MUST NOT break the element for links whose data is in the link i
altitudes: [backend, manual]

- **Requirement**: Turning link previews off MUST NOT break the element for links whose data is in the link itself. See question 7.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: comment 24 Aug; QA spec EC-MTYP-01

## Out of scope

- **skipped-for-now**: keeping a link preview already attached to a message; product said on 26 November it can be skipped for now (question 6). Decided by @glitchminer (recording product's answer), https://github.com/status-im/status-app/issues/22031

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 14 live rows of #22528 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
