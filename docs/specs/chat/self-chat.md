---
id: self-chat
code: SELF
title: Self chat
area: chat
keywords: [self, chat]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: Y
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/22033"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22530"
---

# Self chat

## Summary

The user's own profile appears as a contact named "[name] (You)". Opening it opens a 1:1 chat with yourself, for notes, links, images and files. Messages sent there appear on the user's other paired devices.

Words used in this issue:

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22530. The plan's requirements table and its Out of scope list are generated from it: SC-SELF-01 is requirement Y1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent (`qa-next-id SELF`).

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source.

## Scenarios

### SC-SELF-01: The user's own profile MUST appear as a contact in Messenger, named "[display name] (You)"
altitudes: [manual]

- **Requirement**: The user's own profile MUST appear as a contact in Messenger, named "[display name] (You)".
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1, 1.1

### SC-SELF-02: The contact MUST exist after installing or upgrading to 2.40 without user action
altitudes: [manual]

- **Requirement**: The contact MUST exist after installing or upgrading to 2.40 without user action.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.2

### SC-SELF-03: The contact MUST use the user's own name, avatar and profile information
altitudes: [manual]

- **Requirement**: The contact MUST use the user's own name, avatar and profile information.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.4

### SC-SELF-04: Opening the contact MUST open a 1:1 chat with yourself
altitudes: [manual]

- **Requirement**: Opening the contact MUST open a 1:1 chat with yourself.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.5

### SC-SELF-05: The self chat MUST appear in the chat list and MUST support the 1:1 messaging functions
altitudes: [manual]

- **Requirement**: The self chat MUST appear in the chat list and MUST support the 1:1 messaging functions. See question 1.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.6, 1.3

### SC-SELF-06: Messages sent to yourself MUST appear on paired devices
altitudes: [backend, manual]

- **Requirement**: Messages sent to yourself MUST appear on paired devices.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.1

### SC-SELF-07: Messages and edits MUST sync between devices through the existing sync
altitudes: [backend, manual]

- **Requirement**: Messages and edits MUST sync between devices through the existing sync.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.2

### SC-SELF-08: The self chat MUST follow the same local backup and recovery as other chats
altitudes: [manual]

- **Requirement**: The self chat MUST follow the same local backup and recovery as other chats. See question 9.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.3

### SC-SELF-09: Messages to yourself MUST use the normal encryption, transport and storage
altitudes: [backend, manual]

- **Requirement**: Messages to yourself MUST use the normal encryption, transport and storage.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.4

### SC-SELF-10: Messages to yourself MUST NOT produce unread badges, push notifications or Activity Center
altitudes: [manual]

- **Requirement**: Messages to yourself MUST NOT produce unread badges, push notifications or Activity Center entries. See question 4.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: inferred; confirm

### SC-SELF-11: Block, remove and contact request MUST NOT be offered for the self contact
altitudes: [manual]

- **Requirement**: Block, remove and contact request MUST NOT be offered for the self contact. See question 1.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: inferred; confirm

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 11 live rows of #22530 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
