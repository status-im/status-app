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
  - 2026-12-01, @sunleos, confirmed by owner, https://github.com/status-im/status-app/pull/23397#issuecomment-7328154945: question 10. Desktop and mobile: product reviewed #23397 on Android 15 and Windows 11. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: questions 5 and 7. The name shows where the self chat shows: the Start chat list, the chat list and the Share to list. In Start chat the row is at the top of the contacts. In the chat list the self chat sorts by activity, like any chat. Effect: none.
  - 2026-12-02, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 11. With no contacts, the "(You)" row is at the top of the Start chat list. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 13. Not the default: the self contact shows in the Start chat contact list and in the chat list of Share to Status, and nowhere else. The Share to Status part is the new row Y23. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 14. The default stands: "(You)" is translatable to the supported languages, like any other text in the app. A language without a translation shows the English text. Effect: none.

### SC-SELF-02: The contact MUST exist after installing or upgrading to 2.40 without user action
altitudes: [e2e, manual]

- **Requirement**: The contact MUST exist after installing or upgrading to 2.40 without user action.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 1.2; question 2; #23397 how to test 1
- **Rulings**:
  - 2026-12-01, @jrainville, answered by someone else, not confirmed (@sunleos), https://github.com/status-im/status-app/pull/23397: question 2. The "(You)" row is in Start chat on a fresh or upgraded profile without user action; the chat itself is created when the user first selects the row. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 2. Product confirmed the answer of 1 December. The answer does not say whether the contact can be deleted. Effect: none.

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
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 8. The default stands: text, links with previews, images, stickers, GIFs, emoji reactions, edits and deletes work in the self chat as in any 1:1 chat. Effect: none.

### SC-SELF-06: Messages sent to yourself MUST appear on paired devices
altitudes: [unit, backend, manual]

- **Requirement**: Messages sent to yourself MUST appear on paired devices.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: #22033 2.1; #23397 how to test 4; status-im/status-go#8129
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-go/pull/8128: question 15. status-im/status-go#8128, merged on 2 December, tracks delivery for each paired device and says "Older clients continue to use profile-level delivery". Effect: none.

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
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 4. Product confirmed the answer of 1 December. The Activity Center was not part of the answer, so the default applies there: no Activity Center entry. Effect: none.

### SC-SELF-11: Block, remove and contact request MUST NOT be offered for the self contact
altitudes: [e2e, manual]

- **Requirement**: Block, remove and contact request MUST NOT be offered for the self contact. See question 1.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: inferred; confirm; question 1; #23397
- **Rulings**:
  - 2026-12-01, @sunleos, confirmed by owner, https://github.com/status-im/status-app/pull/23397#issuecomment-7327649462: question 1. The "Send contact request" button must not show in the self chat, on any paired device. Block and remove stay on the default. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 1. Block, remove contact and nickname are not offered for the self chat. Nickname is the new row Y22. Effect: none.

### SC-SELF-22: The self contact's profile and menus MUST NOT offer a nickname
altitudes: [manual]

- **Requirement**: The self contact's profile and menus MUST NOT offer a nickname.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: question 1
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 1. New row for nickname: block, remove contact and nickname are not offered for the self chat. Block, remove and contact request are in Y11. Effect: text changed.

### SC-SELF-23: The self chat is on the share screen, and the self contact is in no other contact list
altitudes: [manual]

- **Requirement**:
  - a: On Android and iOS, the share screen of Share to Status MUST list the self chat, named "[display name] (You)".
  - b: The self contact MUST NOT show in Settings › Contacts.
  - c: The self contact MUST NOT show in the contact list for adding members to a group chat or for inviting to a community.
- **Group**: Requirements
- **Release**: in 2.40
- **Sources**: questions 5 and 13; the platforms are those of the Share to Status spec
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: questions 5 and 13. New row: the self contact is not shown anywhere except the Start chat contact list and the chat list of Share to Status. Parts b and c name the lists QA checks. The answer does not say whether the share screen lists the self chat before the user has opened it. Effect: text changed.

### SC-SELF-12: Start chat finds the self contact by name and by key
altitudes: [component, e2e, manual]

- **Requirement**:
  - a: In Start chat, typing the user's own display name MUST show the "(You)" row. If no other contact matches, Enter MUST open the self chat.
  - b: Typing or pasting the user's own chat key, full or compressed, MUST show the "(You)" row. It MUST NOT open the user's own profile.
  - c: A compressed chat key with the wrong upper or lower case MUST NOT show the "(You)" row.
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

- **Requirement**: After the user selects another contact in Start chat, the "(You)" row MUST be hidden.
- **Group**: Start chat
- **Release**: in 2.40
- **Sources**: #23397; inferred from the code; question 12
- **Rulings**:
  - 2026-12-02, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 12. Product wrote: "nope, this option is closed (i.e. the user can add own user to a group chat) but leaving it to Jo to comment on it as well". QA reads this as: the user cannot add themselves to a group chat. Effect: none.

### SC-SELF-14: The self chat is one chat that keeps its history
altitudes: [e2e, manual]

- **Requirement**: After the user closes the self chat, selecting the "(You)" row again MUST open the same chat with its earlier messages.
- **Group**: Start chat
- **Release**: in 2.40
- **Sources**: question 2; #23397 how to test 1, 2
- **Rulings**:
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22530#issuecomment-7344491111: question 2. Product confirmed that selecting the row again reopens the chat with its history. Effect: none.

### SC-SELF-15: Name and avatar changes show at once
altitudes: [e2e, manual]

- **Requirement**:
  - a: When the user changes their display name, the self chat's chat list row and header MUST show the new name while the chat stays open.
  - b: When the user changes or removes their avatar, the self chat's chat list row and header MUST show the change while the chat stays open.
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
  - a: With paired devices, the sending device MUST show a message to yourself as Delivered when the first paired device acknowledges it.
  - b: The sending device MUST keep retrying for each other paired device until that device acknowledges the message.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: question 3; #23397 how to test 5; status-im/status-go#8129; status-im/status-go#8128
- **Rulings**:
  - 2026-12-01, @jrainville, confirmed by owner, https://github.com/status-im/status-go/pull/8129: question 3. The first valid acknowledgement marks the message Delivered; retries continue for the other supported paired devices. Effect: none.
  - 2026-12-03, QA, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-go/pull/8128: question 15. status-im/status-go#8128, merged on 2 December, tracks delivery for each paired device and says "Older clients continue to use profile-level delivery". Effect: none.

### SC-SELF-18: The receiving device stores the message as Delivered and seen
altitudes: [unit, backend]

- **Requirement**: A paired device that receives a message to yourself MUST save it as Delivered and as seen.
- **Group**: Delivery on paired devices
- **Release**: in 2.40
- **Sources**: question 3; #23397 impact on end user; status-im/status-go#8129

### SC-SELF-19: A message to yourself keeps one message ID
altitudes: [unit, backend]

- **Requirement**:
  - a: A message to yourself MUST have the same message ID on the sending device, on each paired device, and after a restore from local backup.
  - b: Two messages MUST NOT have the same ID.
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
| 3   | 2026-12-03 | Answers of 1 and 2 December on the test plan (#22530) and on #23397 are now recorded as Rulings: questions 1, 2, 4, 5, 7, 8, 10, 11, 12, 13 and 14 from product, and question 15 from status-im/status-go#8128. No existing requirement text changes. Two new rows from product's answers, after Y11: Y22 (no nickname for the self contact) and Y23 (the self chat is on the share screen; the self contact is in no other contact list). Answers that were read only in the code are not recorded here. |
