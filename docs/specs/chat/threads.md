---
id: threads
code: THRD
title: Threads
area: chat
keywords: [threads]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: T
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: "https://github.com/status-im/status-app/issues/21090"
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22527"
---

# Threads

## Summary

A thread is a separate conversation that starts from one message, in a community channel, a group chat or a 1:1 chat. Under that message the chat shows a card with the thread's title, the number of replies, the participants and the last reply. Opening the thread shows the first message, the replies and an input for new replies. Threads the user follows appear under their channel in the chat list, and leave the list after a week without messages unless pinned. Notifications, search and the Info panel include threads.

Out of scope, decided by product: sending a copy of a thread reply to the parent chat (#21935, "not included into the Threads MVP"), "closed" threads (replaced on 13 August by the rule that a thread leaves the chat list after a week without messages, [decision](https://github.com/status-im/status-app/issues/21090#issuecomment-5286545579)), and iOS push notifications that name the thread (question 3). The control for sending a copy to the parent chat is visible in the app and does nothing; dev will hide it behind a new feature flag (#23239).

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22527. The plan's requirements table and its Out of scope list are generated from it: SC-THRD-01 is requirement T1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent.

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source. "FURPS" is `docs/FURPS/threads.md` on #21329; "UCn" is a use case in the prototype repo. The rows come from the stories: if a story says something that this table does not, the story is right and the table is incomplete. Layout and visual details follow the mockups linked in each story and are not listed here.

## Scenarios

### SC-THRD-01: The user MUST be able to start a thread from an existing message, from its context menu or
altitudes: [unit, backend, e2e, manual]

- **Requirement**: The user MUST be able to start a thread from an existing message, from its context menu or hover actions. The thread starts from that message. If the message already has a thread, the same action MUST open that thread. The action sits next to Reply in the hover bar and in the context menu.
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: #22274; #23044; UC1; POC #21351

### SC-THRD-02: The user MUST be able to start a thread while composing a new message, with an optional na
altitudes: [unit, backend, manual]

- **Requirement**: The user MUST be able to start a thread while composing a new message, with an optional name.
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: #22273; #22266; question 1
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 1. The board's must-have stories are the 2.40 sign-off set, and the epic is Must have too; a must-have story with no code at the cut is reported as not delivered. Effect: none.

### SC-THRD-40: When a thread is started from the chat input, the typed message MUST be posted in full in
altitudes: [manual]

- **Requirement**: When a thread is started from the chat input, the typed message MUST be posted in full in the parent chat as the thread's first message. The app posts the thread name there today (#23237).
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: #22273 point 3.1; #23237

### SC-THRD-41: In the thread view, that message MUST be the first message and MUST stand alone: it is not
altitudes: [manual]

- **Requirement**: In the thread view, that message MUST be the first message and MUST stand alone: it is not shown as a reply, and the thread name appears only in the header.
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: #22273 point 3.2; #23237

### SC-THRD-03: The thread name MUST default to the first 50 characters of the parent message
altitudes: [unit, backend, e2e, manual]

- **Requirement**: The thread name MUST default to the first 50 characters of the parent message. The creator or a community admin MAY rename it with Edit name in the thread menu.
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: status-im/status-go#7580; #22275; #22737; #23062; question 9
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 9. Only the creator and a community admin delete or rename a thread; the default name is the first 50 characters of the parent message, not 40. Effect: text changed.

### SC-THRD-04: A thread MUST NOT be started from a message inside a thread
altitudes: [unit, backend, manual]

- **Requirement**: A thread MUST NOT be started from a message inside a thread.
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: #21908
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 7. No "Reply in thread" and no pinned messages inside a thread; reactions, images, stickers, text formatting and payment requests work. Effect: none.

### SC-THRD-05: In a community, thread creation MUST respect the admin-only setting when it is on
altitudes: []

- **Requirement**: In a community, thread creation MUST respect the admin-only setting when it is on. Out of scope for 2.40 (question 8).
- **Group**: Creating a thread
- **Release**: out of 2.40: oos-t5
- **Sources**: #21898; status-im/status-go#7580
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 8. Admin-only thread creation is not in the 2.40 sign-off. Effect: none.

### SC-THRD-06: Threads MUST work in community channels, group chats and 1:1 chats
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Threads MUST work in community channels, group chats and 1:1 chats.
- **Group**: Creating a thread
- **Release**: in 2.40
- **Sources**: FURPS; #21895; status-im/status-go#7767; UC10

### SC-THRD-07: Under its parent message the chat MUST show a card with: thread icon and title, message co
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Under its parent message the chat MUST show a card with: thread icon and title, message count including the starting message, up to six participant avatars (creator first, then by most recent activity, "+N" beyond six), an unread badge, and the last reply with sender, text and time.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21932; UC6

### SC-THRD-08: A tap on the card MUST open the thread in the right sidebar on desktop and full screen on
altitudes: [unit, e2e, manual]

- **Requirement**: A tap on the card MUST open the thread in the right sidebar on desktop and full screen on mobile.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #22279; 13 Aug answer
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 3. Mobile is in 2.40 with the full-screen thread view; iOS push is out of scope because push notifications on iOS carry no context. Effect: none.
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@xAlisher), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 6. The card opens the sidebar on desktop, the chat list opens the main pane, and mobile is always full screen. Effect: none.

### SC-THRD-38: On desktop, a thread started from the chat input MUST open in the right sidebar after Send
altitudes: []

- **Requirement**: On desktop, a thread started from the chat input MUST open in the right sidebar after Send. Out of scope for 2.40: on 20 November product decided not to fix it for now (#23236).
- **Group**: Seeing and opening threads
- **Release**: out of 2.40: oos-t38
- **Sources**: #22273 point 3; #23236
- **Platforms**: Desktop
- **Rulings**:
  - 2026-11-20, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/23236#issuecomment-7027250316: #23236. Product decided not to fix it for now and closed #23236 as not planned. Effect: text changed.

### SC-THRD-09: The thread view MUST show the parent message and the replies, and an input whose placehold
altitudes: [e2e, manual]

- **Requirement**: The thread view MUST show the parent message and the replies, and an input whose placeholder reads "Reply in [icon] [thread name]". The header MUST show the thread's name, not the chat's name.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21933; #21913; `ThreadHeader.qml` on master; FURPS

### SC-THRD-10: The user MUST be able to post and edit their own replies in the thread view
altitudes: [backend, e2e, manual]

- **Requirement**: The user MUST be able to post and edit their own replies in the thread view.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21933; UC2

### SC-THRD-11: On desktop, Cancel in the sidebar MUST close it and widen the main pane
altitudes: [unit, e2e, manual]

- **Requirement**: On desktop, Cancel in the sidebar MUST close it and widen the main pane.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21933
- **Platforms**: Desktop
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@xAlisher), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 6. The card opens the sidebar on desktop, the chat list opens the main pane, and mobile is always full screen. Effect: none.

### SC-THRD-39: On desktop, the widths of the left sidebar, the main pane and the right sidebar MUST be sa
altitudes: [manual]

- **Requirement**: On desktop, the widths of the left sidebar, the main pane and the right sidebar MUST be saved per user and per device, and restored on the next launch and after logging in again.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21969 criterion 5; #23223; #23224
- **Platforms**: Desktop

### SC-THRD-12: Followed threads MUST appear under their channel or chat in the chat list, with unread bad
altitudes: [unit, e2e, manual]

- **Requirement**: Followed threads MUST appear under their channel or chat in the chat list, with unread badges following the channel rules. A tap there MUST open the thread in the main pane.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21931; #22479; UC8
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 5. A thread is followed automatically on posting or being mentioned, and manually from the menu; the same rules apply in 1:1 chats, group chats and channels (22 October). Effect: none.
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@xAlisher), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 6. The card opens the sidebar on desktop, the chat list opens the main pane, and mobile is always full screen. Effect: none.

### SC-THRD-13: The user MUST be able to hide and show all followed threads from the community or Messenge
altitudes: []

- **Requirement**: The user MUST be able to hide and show all followed threads from the community or Messenger menu. Out of scope for 2.40: moved to 2.41.
- **Group**: Seeing and opening threads
- **Release**: out of 2.40: oos-t13
- **Sources**: #21931 6.2; #23233

### SC-THRD-14: A followed thread MUST leave the chat list after 7 days without a new message unless pinne
altitudes: [manual]

- **Requirement**: A followed thread MUST leave the chat list after 7 days without a new message unless pinned, and MUST come back when a new message arrives. It MUST stay in the Info panel's Threads tab. Edits, deletions and reactions do not count as new messages. See question 4.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21931 6.1; #21909; #22976; status-im/status-go#8003; #22284
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 4. A thread leaves the chat list 7 days after its last message, as the default said. Effect: none.

### SC-THRD-15: After a restart, the app MUST reopen the thread that was open when the app closed
altitudes: [unit, manual]

- **Requirement**: After a restart, the app MUST reopen the thread that was open when the app closed.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #22264; #22705

### SC-THRD-32: After the user leaves a thread, its chat MUST work as before: new messages show above the
altitudes: [manual]

- **Requirement**: After the user leaves a thread, its chat MUST work as before: new messages show above the input, and the list scrolls. Added by QA from #22902; no story says it.
- **Group**: Seeing and opening threads
- **Release**: in 2.40
- **Sources**: #21933; #22902

### SC-THRD-16: The thread context menu MUST open from the three-dot button in the thread view, and from r
altitudes: [unit, e2e, manual]

- **Requirement**: The thread context menu MUST open from the three-dot button in the thread view, and from right-click (desktop) or long-press (mobile) on a thread in the chat list.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22401; #22506; #22505; #23062

### SC-THRD-17: Follow and Unfollow MUST be in the menu
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Follow and Unfollow MUST be in the menu. Following also happens automatically for the thread's creator, for the author of the parent message, and for a user who posts in the thread. Unfollow MUST remove the thread from the chat list. A mention is T37.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22283; #23048; #23050; status-im/status-go#8041; 13 Aug answer; UC4
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 5. A thread is followed automatically on posting or being mentioned, and manually from the menu; the same rules apply in 1:1 chats, group chats and channels (22 October). Effect: none.

### SC-THRD-37: A user who is mentioned in a thread MUST follow it automatically
altitudes: [manual]

- **Requirement**: A user who is mentioned in a thread MUST follow it automatically. The user can unfollow it again. The app does not do this yet; the fix is status-im/status-go#8093.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #21931 6.0.1; #23230; questions 5 and 13
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 5. A thread is followed automatically on posting or being mentioned, and manually from the menu; the same rules apply in 1:1 chats, group chats and channels (22 October). Effect: none.
  - 2026-11-20, @jrainville, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/23230: question 13. A user who is mentioned in a thread follows it automatically and can unfollow it; the fix is status-im/status-go#8093. Effect: none.

### SC-THRD-18: Mute and Unmute MUST mute only that thread, with the same intervals as a chat
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Mute and Unmute MUST mute only that thread, with the same intervals as a chat. A muted thread MUST give no notification, sound or unread badge for ordinary messages; mentions and replies MUST still notify. It shows greyed out in the chat list and on its card, and stays muted after a restart.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22282; #23063; #23092; status-im/status-go#8049; status-im/status-go#8052

### SC-THRD-19: Pin to list and Unpin from list MUST control whether the thread stays in the chat list
altitudes: [unit, e2e, manual]

- **Requirement**: Pin to list and Unpin from list MUST control whether the thread stays in the chat list.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22284; UC7

### SC-THRD-20: Mark as read MUST clear all unread messages of the thread
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Mark as read MUST clear all unread messages of the thread.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22402; #22050; #23062

### SC-THRD-21: Copy link (desktop) or Share link (mobile) MUST give a link that opens the thread
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Copy link (desktop) or Share link (mobile) MUST give a link that opens the thread. A link to a thread that the user cannot open MUST NOT crash the app.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22285; #23064

### SC-THRD-22: Delete MUST be available to the creator and a community admin, with a confirmation and a "
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Delete MUST be available to the creator and a community admin, with a confirmation and a "don't show again" option; the card is replaced by "`<name>` deleted this thread". The thread's messages MUST be deleted with it.
- **Group**: Managing a thread (context menu)
- **Release**: in 2.40
- **Sources**: #22280; #23014; #23036; status-im/status-go#8030; #22506; UC9
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 9. Only the creator and a community admin delete or rename a thread; the default name is the first 50 characters of the parent message, not 40. Effect: text changed.

### SC-THRD-23: Reactions MUST work on thread messages and MUST be scoped to the thread
altitudes: [unit, backend, manual]

- **Requirement**: Reactions MUST work on thread messages and MUST be scoped to the thread.
- **Group**: Inside a thread
- **Release**: in 2.40
- **Sources**: #21900; #22243; status-im/status-go#7795
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 7. No "Reply in thread" and no pinned messages inside a thread; reactions, images, stickers, text formatting and payment requests work. Effect: none.

### SC-THRD-24: Images, stickers, text formatting and payment requests MUST display and send in threads
altitudes: [unit, e2e, manual]

- **Requirement**: Images, stickers, text formatting and payment requests MUST display and send in threads.
- **Group**: Inside a thread
- **Release**: in 2.40
- **Sources**: #21896; #22242; question 7
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 7. No "Reply in thread" and no pinned messages inside a thread; reactions, images, stickers, text formatting and payment requests work. Effect: none.

### SC-THRD-25: Pinning messages MUST NOT be offered inside a thread
altitudes: [unit, backend, e2e, manual]

- **Requirement**: Pinning messages MUST NOT be offered inside a thread.
- **Group**: Inside a thread
- **Release**: in 2.40
- **Sources**: #21897; #22706
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 7. No "Reply in thread" and no pinned messages inside a thread; reactions, images, stickers, text formatting and payment requests work. Effect: none.

### SC-THRD-26: New thread messages MUST update the badge on the thread row and on the card, and MUST NOT
altitudes: [unit, backend, e2e, manual]

- **Requirement**: New thread messages MUST update the badge on the thread row and on the card, and MUST NOT count as unread on the parent chat. As in channels, a message that arrives while the thread is open on screen is read.
- **Group**: Notifications, search, details
- **Release**: in 2.40
- **Sources**: #21911; #22050; #23026; status-im/status-go#7735; question 10
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 10. Activity Center breadcrumbs (#22271) are in the MVP, and thread badges follow the same logic and look as those of groups and channels. Effect: text changed.

### SC-THRD-27: Activity Center reply and mention entries from threads MUST show the thread breadcrumb
altitudes: [backend, e2e, manual]

- **Requirement**: Activity Center reply and mention entries from threads MUST show the thread breadcrumb. A tap on the entry MUST open the thread at that message.
- **Group**: Notifications, search, details
- **Release**: in 2.40
- **Sources**: #22271; #22927; question 10
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 10. Activity Center breadcrumbs (#22271) are in the MVP, and thread badges follow the same logic and look as those of groups and channels. Effect: text changed.

### SC-THRD-34: Unread messages and mentions in a followed thread MUST show on its section (the community
altitudes: [backend, manual]

- **Requirement**: Unread messages and mentions in a followed thread MUST show on its section (the community, or Messenger): a marker for unread messages and a count for mentions. A thread that is not followed MUST NOT add to the marker of its channel or of its section.
- **Group**: Notifications, search, details
- **Release**: in 2.40
- **Sources**: #23048; #23068; #23100; status-im/status-go#8050

### SC-THRD-28: On Android, a push notification for a thread message MUST show the thread name in its titl
altitudes: [unit, manual]

- **Requirement**: On Android, a push notification for a thread message MUST show the thread name in its title and MUST open the thread.
- **Group**: Notifications, search, details
- **Release**: in 2.40
- **Sources**: #22267; #22727; status-im/status-go#7802; status-im/status-go#7895; question 3
- **Platforms**: Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 3. Mobile is in 2.40 with the full-screen thread view; iOS push is out of scope because push notifications on iOS carry no context. Effect: none.
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 10. Activity Center breadcrumbs (#22271) are in the MVP, and thread badges follow the same logic and look as those of groups and channels. Effect: text changed.

### SC-THRD-29: Search inside a thread MUST use the standard content search with the "In" field set to the
altitudes: [unit, backend, manual]

- **Requirement**: Search inside a thread MUST use the standard content search with the "In" field set to the thread.
- **Group**: Notifications, search, details
- **Release**: in 2.40
- **Sources**: #22281; #22864; status-im/status-go#7948; question 1
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 1. The board's must-have stories are the 2.40 sign-off set, and the epic is Must have too; a must-have story with no code at the cut is reported as not delivered. Effect: none.

### SC-THRD-33: In 1:1 chats, group chats and community channels, the chat's Info panel MUST have a Thread
altitudes: [unit, manual]

- **Requirement**: In 1:1 chats, group chats and community channels, the chat's Info panel MUST have a Threads tab that lists the chat's threads.
- **Group**: Notifications, search, details
- **Release**: in 2.40
- **Sources**: #21971; #22844; question 1
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 1. The board's must-have stories are the 2.40 sign-off set, and the epic is Must have too; a must-have story with no code at the cut is reported as not delivered. Effect: none.

### SC-THRD-30: A thread MUST inherit the permissions and encryption of its parent chat; a thread opens in
altitudes: [manual]

- **Requirement**: A thread MUST inherit the permissions and encryption of its parent chat; a thread opens in under 500 ms in chats under 1,000 messages; a reply sends or queues in under 1 s.
- **Group**: Rules and performance
- **Release**: in 2.40
- **Sources**: status-im/status-go#7580; FURPS; question 12
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 12. A thread opens in under 500 ms in chats under 1,000 messages and a reply sends in under 1 s, on the Samsung A36. Effect: none.

### SC-THRD-31: With `THREADS_ENABLED` off, the chat list, the message context menu and opening a chat MUS
altitudes: [unit, e2e, manual]

- **Requirement**: With `THREADS_ENABLED` off, the chat list, the message context menu and opening a chat MUST work as in 2.39.
- **Group**: Rules and performance
- **Release**: in 2.40
- **Sources**: #22479; #22552
- **Rulings**:
  - 2026-12-03, QA, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/pull/22244: question 2. #22244, merged on 26 November, turns Threads on by default on master. Effect: none.

### SC-THRD-35: A 2.39 client in a chat with threads MUST show thread replies as normal messages in the ch
altitudes: [manual]

- **Requirement**: A 2.39 client in a chat with threads MUST show thread replies as normal messages in the chat, and MUST keep working when a thread in that chat is deleted.
- **Group**: Older clients and backup
- **Release**: in 2.40
- **Sources**: question 11; #23014
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 11. A 2.39 client shows thread replies in the main chat, and threads are in the local backup in 2.40. Effect: none.

### SC-THRD-36: A local backup MUST include threads and their messages, and a restore MUST bring them back
altitudes: [backend, manual]

- **Requirement**: A local backup MUST include threads and their messages, and a restore MUST bring them back. With message sync on, pairing a second device MUST transfer them too.
- **Group**: Older clients and backup
- **Release**: in 2.40
- **Sources**: #21912; status-im/status-go#7886; question 11
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@jrainville), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911: question 11. A 2.39 client shows thread replies in the main chat, and threads are in the local backup in 2.40. Effect: none.

## Out of scope

- **oos-t5**: admin-only thread creation is not in the 2.40 sign-off (question 8). The setting is off and the app does not show it, so every member of a community can start a thread (#22922). T5 comes back if #21898 lands before the cut. Decided by @sunleos (question 8), https://github.com/status-im/status-app/issues/22527#issuecomment-6179057911
- **oos-t13**: hiding and showing all followed threads moved to 2.41 on 20 November (#23233). Decided by @glitchminer (recorded on the test plan), https://github.com/status-im/status-app/issues/22527
- **oos-t38**: a thread started from the chat input opening in the right sidebar on desktop. On 20 November product decided not to fix it for now (#23236). Decided by @sunleos, https://github.com/status-im/status-app/issues/23236#issuecomment-7027250316

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 41 live rows of #22527 (read 1 December 2026), word for word, with the answered questions as Rulings. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-03 | Question 2 of the test plan (#22527) is now recorded as a Ruling on T31: #22244 turns Threads on by default. No existing requirement text changes. |
| 3   | 2026-12-23 | Review of status-im/status-app#23798: T38 is out of 2.40: on 20 November product decided not to fix it for now (#23236). The Summary links the 13 August decision on closed threads. T22 shows `<name>` in code so it renders. |
