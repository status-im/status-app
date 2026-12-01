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
  qml:
    - ui/app/AppLayouts/Chat/views/CreateChatView.qml
    - ui/app/AppLayouts/Chat/views/MembersSelectorView.qml
    - ui/app/AppLayouts/Chat/views/ChatHeaderContentView.qml
    - ui/StatusQ/src/StatusQ/Components/StatusChatList.qml
  nim:
    - src/app/modules/main/chat_section/chat_content/controller.nim
    - src/app_service/service/contacts/service.nim
  go:
    - internal/protocol/messenger.go
    - internal/protocol/messenger_handler.go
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
altitudes: [component, e2e, manual]

- **Requirement**: The user's own profile MUST appear as a contact in Messenger, named "[display name] (You)".
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1, 1.1; questions 5, 7; #23397
- **Rulings**:
  - 2026-12-01, @jrainville, answered by someone else, not confirmed (@sunleos), https://github.com/status-im/status-app/pull/23397: questions 5 and 7. The pull request shows "[display name] (You)" on the Start chat row, the chat list row and the chat header, and puts the row above the contacts in Start chat. Effect: none.

### SC-SELF-02: The contact MUST exist after installing or upgrading to 2.40 without user action
altitudes: [e2e, manual]

- **Requirement**: The contact MUST exist after installing or upgrading to 2.40 without user action.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.2; question 2; #23397 how to test 1
- **Rulings**:
  - 2026-12-01, @jrainville, answered by someone else, not confirmed (@sunleos), https://github.com/status-im/status-app/pull/23397: question 2. The "(You)" row is in Start chat on a fresh or upgraded profile without user action; the chat itself is created when the user first selects the row. Effect: none.

### SC-SELF-03: The contact MUST use the user's own name, avatar and profile information
altitudes: [e2e, manual]

- **Requirement**: The contact MUST use the user's own name, avatar and profile information.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.4; #23397

### SC-SELF-04: Opening the contact MUST open a 1:1 chat with yourself
altitudes: [component, e2e, manual]

- **Requirement**: Opening the contact MUST open a 1:1 chat with yourself.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.5; #23397 how to test 1

### SC-SELF-05: The self chat MUST appear in the chat list and MUST support the 1:1 messaging functions
altitudes: [e2e, manual]

- **Requirement**: The self chat MUST appear in the chat list and MUST support the 1:1 messaging functions. See question 1.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.6, 1.3; question 1; #23397 how to test 2
- **Rulings**:
  - 2026-12-01, @jrainville, answered by someone else, not confirmed (@sunleos), https://github.com/status-im/status-app/pull/23397: question 1. The pull request lets the user pin messages in the self chat. Effect: none.

### SC-SELF-06: Messages sent to yourself MUST appear on paired devices
altitudes: [unit, backend, manual]

- **Requirement**: Messages sent to yourself MUST appear on paired devices.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.1; #23397 how to test 4; status-im/status-go#8129

### SC-SELF-07: Messages and edits MUST sync between devices through the existing sync
altitudes: [unit, backend, manual]

- **Requirement**: Messages and edits MUST sync between devices through the existing sync.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.2; #23397 how to test 4; status-im/status-go#8129

### SC-SELF-08: The self chat MUST follow the same local backup and recovery as other chats
altitudes: [unit, backend, manual]

- **Requirement**: The self chat MUST follow the same local backup and recovery as other chats. See question 9.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.3; question 9; status-im/status-go#8129
- **Rulings**:
  - 2026-12-01, @jrainville, confirmed by owner, https://github.com/status-im/status-go/pull/8129: question 9. The self chat and its messages are in the local backup and come back on restore, with or without paired devices. Effect: none.

### SC-SELF-09: Messages to yourself MUST use the normal encryption, transport and storage
altitudes: [backend, manual]

- **Requirement**: Messages to yourself MUST use the normal encryption, transport and storage.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.4

### SC-SELF-10: Messages to yourself MUST NOT produce unread badges, push notifications or Activity Center
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Messages to yourself MUST NOT produce unread badges, push notifications or Activity Center entries. See question 4.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: inferred; confirm; question 4; #23397 how to test 4; status-im/status-go#8129
- **Rulings**:
  - 2026-12-01, @jrainville, answered by someone else, not confirmed (@sunleos), https://github.com/status-im/status-app/pull/23397: question 4. Messages to yourself arrive on paired devices as already seen, without unread badges or notifications, and no push notification is sent for them. Effect: none.

### SC-SELF-11: Block, remove and contact request MUST NOT be offered for the self contact
altitudes: [e2e, manual]

- **Requirement**: Block, remove and contact request MUST NOT be offered for the self contact. See question 1.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: inferred; confirm; question 1; #23397
- **Rulings**:
  - 2026-12-01, @sunleos, confirmed by owner, https://github.com/status-im/status-app/pull/23397#issuecomment-7327649462: question 1. The "Send contact request" button must not show in the self chat, on any paired device. Block and remove stay on the default. Effect: none.

### SC-SELF-12: Start chat finds the self contact by name and by key
altitudes: [component, e2e, manual]

- **Requirement**:
  - a: In Start chat, a search that matches the user's own display name MUST show the "(You)" row, and when no other contact matches, Enter MUST open the self chat.
  - b: Typing or pasting the user's own chat key, full or compressed, MUST show the "(You)" row, and MUST NOT open the user's own profile.
  - c: A compressed chat key typed in the wrong letter case MUST NOT show the "(You)" row.
- **Group**: Start chat
- **Release**: in 2.40
- **Sources**: #23397 review comments on self-only search and own keys
- **Preconditions**:
  - A profile with at least one contact whose name differs from the user's
- **Action**: Open Messenger, Start chat, and type the own name, the own key, or another contact's name
- **Expected**:
  - Own name or own key: the "(You)" row shows; Enter or a tap opens the self chat
  - Another contact's name: the usual suggestions show, and Enter adds that contact

### SC-SELF-13: The self contact cannot be combined with other contacts
altitudes: [component, manual]

- **Requirement**: Once another contact is selected in Start chat, the "(You)" row MUST be hidden.
- **Group**: Start chat
- **Release**: in 2.40
- **Sources**: #23397; inferred from the code; question 12

### SC-SELF-14: The self chat is one chat that keeps its history
altitudes: [e2e, manual]

- **Requirement**: Closing the self chat and selecting the "(You)" row again MUST open the same chat with its earlier messages.
- **Group**: Start chat
- **Release**: in 2.40
- **Sources**: question 2; #23397 how to test 1, 2

### SC-SELF-15: Name and avatar changes show at once
altitudes: [e2e, manual]

- **Requirement**:
  - a: After the user changes their display name, the self chat's row in the chat list and its header MUST show the new name without reopening the chat.
  - b: After the user changes or removes their avatar, the self chat's row in the chat list and its header MUST show the change without reopening the chat.
- **Group**: Profile changes
- **Release**: in 2.40
- **Sources**: #23397 how to test 3

### SC-SELF-21: A profile picture changed on a paired device shows without a restart
altitudes: [unit, backend, manual]

- **Requirement**: When a paired device changes the profile picture, this device MUST show the new picture without a restart.
- **Group**: Profile changes
- **Release**: in 2.40
- **Sources**: #23397 (second commit); status-im/status-go#8129

### SC-SELF-16: With no paired device a message is saved and shows Sent
altitudes: [unit, backend, manual]

- **Requirement**: With no paired device, a message to yourself MUST be saved on the device and MUST show Sent.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: question 3; #23397 impact on end user; status-im/status-go#8129
- **Rulings**:
  - 2026-12-01, @jrainville, confirmed by owner, https://github.com/status-im/status-go/pull/8129: question 3. With no paired devices the message is marked Sent after the local save, and never Delivered. Effect: none.

### SC-SELF-17: Delivered after the first paired device acknowledges
altitudes: [unit, backend, manual]

- **Requirement**:
  - a: With paired devices, the sending device MUST show a message to yourself as Delivered once one paired device acknowledges it.
  - b: The sending device MUST keep retrying delivery to every other paired device until that device acknowledges the message.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: question 3; #23397 how to test 5; status-im/status-go#8129; status-im/status-go#8128
- **Rulings**:
  - 2026-12-01, @jrainville, confirmed by owner, https://github.com/status-im/status-go/pull/8129: question 3. The first valid acknowledgement marks the message Delivered; retries continue for the other supported paired devices. Effect: none.

### SC-SELF-18: The receiving device stores the message as Delivered and seen
altitudes: [unit, backend]

- **Requirement**: A paired device that receives a message to yourself MUST store it as Delivered and as already seen.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: question 3; #23397 impact on end user; status-im/status-go#8129

### SC-SELF-19: A message to yourself keeps one message ID
altitudes: [unit, backend]

- **Requirement**: A message to yourself MUST have the same message ID on the sending device, on each paired device and after a restore from local backup, and two messages MUST NOT share an ID.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: status-im/status-go#8129

### SC-SELF-20: Deletes sync to paired devices
altitudes: [unit, backend, manual]

- **Requirement**: Deleting a message in the self chat MUST delete it on paired devices.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: #22033 2.2; #23397 how to test 4; status-im/status-go#8129

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 11 live rows of #22530 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-01 | First code: status-im/status-app#23397 at 9671916 and status-im/status-go#8129 at 92ec90b. Rows 1 to 11 keep their words; sources and rulings added from the pull requests and the product comments on #23397. New rows 12 to 21 for what the pull requests add: Start chat search and keys, one chat with history, live name and avatar changes, delivery states, message IDs, deletes, and the profile picture fix. |
