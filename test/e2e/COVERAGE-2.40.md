# Desktop e2e coverage of 2.40 features

This file describes what the **desktop e2e suite checks** for features that are new in 2.40. Tests drive the real Status desktop app on Linux, Windows, and macOS. A plugin clicks and types inside the running app and reads what is on screen. Success means the user-visible result is correct: a thread card appeared, a note survived restart, a file opened in a browser tab, a pairing left the current profile in place.

Many checks start **two or three copies of the app**, so one person can see what another sent. They talk over a local network used only by the tests. Links and files are handed to the running app the way the OS does: a second launch on the same data directory passes the URI and exits.

Labels match `COVERAGE.md`. **Critical** and **smoke** run on pull requests. Everything else runs in the nightly suite on Linux, Windows, and macOS. A check marked *skipped on macOS* needs OS secure storage; ad-hoc macOS builds cannot use the system keychain.

On Linux and Windows, most tests still go through the silent first start and then set a password. That path is the default `create_profile` helper. The dedicated zero-onboarding checks below are the ones that assert the silent profile itself.

The full suite summary stays in `COVERAGE.md`. This file is only the 2.40 slice, written from the tests that exist today.

## Zero onboarding

Five nightly checks in `test_zero_onboarding.py` (*skipped on macOS*):

- **First start with no profile.** A fresh data directory opens Messenger. Welcome is not shown, and the login password field is not shown. The profile menu offers **Set password** and **Create / Log in**.
- **Restart.** The same display name opens again. The profile menu still offers those two actions, and restart does not ask for a password.
- **Set password** from the profile menu. After restart the app opens with that password saved, and **Set password** is gone from the profile menu.
- **Leave Create / Log in.** The test continues into onboarding, stops on the create-profile screen, and restarts. The zero profile is still the one that opens, with the same name and the same menu actions.
- **Create another profile.** After **Create / Log in** and a classic create, the zero-profile files are gone from disk. Sign out then shows a login screen that does not offer the zero profile name.
- **new:** clicking on the "Cancel" button on the zeron onboaridng banner with the buttons "Set passwrod" and "Create/Log in" hides this banner until the next app restart, plus "Set passwrod" and "Create/Log in" options appear on the User profile pop-up (Main nav bar >> User profile icon)

Related critical check: after the last profile is removed, Welcome comes back. A restart on Linux and Windows then opens a new zero profile. On macOS the same restart shows Welcome. *Critical* (`test_remove_last_profile_shows_welcome`).

## Messenger landing, invite, and find users

The critical self-chat check also looks at the first Messenger screen of a new profile (`test_self_chat_round_trip`):

- The landing page shows **Invite to Status** and **Chat to Status team bot**. The test reads those titles. It does not open either tile.
- The own profile is already in the chat list as **Name (You)**.
- **new:** check if the user's QR code is visiale: the Messenger landing page >> Invite to Status >> click on the QR code icon in the Profile link field ---> the user's QR code is shown
- **new:** copy the user's chat key: the Messenger landing page >> Invite to Status >> click on the copy icon in the Chat Key field ---> the user's Chat key is copied to clipboard

## Chat with yourself

`test_self_chat_round_trip` (*Critical*). **Start self-notes** on the landing page opens this same conversation.

- The chat list shows **Name (You)**. Opening that row shows the same name in the header and the line **This is a private chat with yourself. Only you can read the messages you send here.**
- A text note sent there stays in the chat.
- **Start chat** lists the same **Name (You)** contact and opens the same conversation, with the note still there.
- After restart the self-chat is listed again, opens on the same conversation, and the note is still there. On Linux and Windows restart uses automatic login. On macOS the test logs in with the password.
- **new:** If the user doesn't have any paired devices, their messages in the self-chat stays local (i.e. not set anywhere)

Paired-device path, in the same-profile resync check: after two logged-in copies of one profile resync, a self-chat note sent on one device appears on the other. *Nightly* (`test_resync_logged_in_device_of_the_same_profile`).

Expandable input is checked in this same self-chat. See **Expandable chat input**.

## Open files with Status

Three nightly browser checks, all with a small PDF (`test_open_with.py`). The test opens the in-app browser and asserts the tab title and the address field show the file name, and that **Couldn't open the file** is not shown. Rendering of the PDF is not asserted.

- **macOS.** Finder-style **Open With** hands the PDF to Status. The browser shows that file.
- **Windows and Linux, second launch.** A second Status process is started with the file URI. The process exits after the handoff, and the already running app shows the file.
- **Windows and Linux, file manager.** The file is handed over as a bare path, including a name that needs escaping. The running app shows the file.
- **new:** the user can make Status default app to open pdf files: open a pdf file in browser, the banner suggesting to make the app the default app for pdf files, click Continue, on the "Open with" modal, click "Always". The result: the user is shown the banner saysing "Status is now the default app to open pdf files" and in Settings >> Browser >> the "Status is default for" section lists pdf file (Android Mobile; don't know if on Desktop this features works as well)


## Threads

Threads are on by default. Desktop e2e covers them in a 1:1 chat, a group, and a community channel. Most of these checks start two or three copies of the app.

### 1:1 thread, list, image, and new threads from the input

`test_messaging_1x1_thread_side_panel_list_and_image` (*Critical and smoke*):

- One person sends a parent message. The other starts a thread from that message and replies in the side panel.
- The parent message shows a thread card with the thread title, the reply as preview, and a reply count.
- A later message in the main chat stays in the main chat.
- The thread row under the contact opens the thread in the main panel, and the reply is there.
- An image sent in the thread stays in the thread. Going back to the contact chat, that image is not in the main transcript.
- A new thread started from the main chat input with a caption and two images: the parent chat shows the thread card and the caption, and does not show the album inline. Opening the card shows both images in the thread. A reply sent from that thread updates the card preview.
-- "and does not show the album inline" - this is one is a bug to fix https://github.com/status-im/status-app/issues/23888
- Further starts from the input: three images with no caption, one image with a caption, and a text-only root. Each parent row keeps the sender header, shows the thread card, and does not show an album inline.
-- "and does not show the album inline" - this is one is a bug to fix https://github.com/status-im/status-app/issues/23888
- The other person opens the captioned album thread from the card and sees the full album and the latest reply.

### Follow, unfollow, and delete a 1:1 thread

`test_messaging_1x1_thread_follow_and_delete` (*Nightly*):

- The other person starts a thread and replies. The thread row appears under the contact.
- **new:** if User A starts a thread in a 1:1 with User B without tagging User B there, this thread should not appear under the User A contact on the User B's device
- **Unfollow** hides the thread row and returns to the contact chat. The parent message is still there.
- **Follow** from the thread card brings the row back.
- The author of the parent message does not get **Delete** in the thread menu.
- The person who started the thread deletes it. The thread row disappears, and the parent message stays.
- The other person sees the card preview **deleted this thread**, with no thread title, and no list row.

### Group thread: create, reply, rename

`test_messaging_group_thread_create_reply_and_rename` (*Nightly*), three people:

- One member posts the parent message. Another starts a thread, replies, and sees the thread row.
- Opening the thread from the list and renaming it updates the list row.
- The first member sees the renamed row, the thread card on the parent message, and the reply after opening the thread from the list.

### Group thread: mute, mention, unfollow

`test_messaging_group_thread_mute_and_mention` (*Nightly*), three people:

- A member starts a thread, replies, and mutes it until turned back on. The thread row shows as muted.
- Another member sends an ordinary reply. The muted member sees that reply on the thread card, with no badge on the thread row, and no Activity Center entry for that reply.
- A mention of the muted member still arrives. Activity Center **Mentions** opens that thread, and the thread badge clears.
- After unmute, a new reply puts a badge on the thread row, and the row is no longer muted.
- The third member, mentioned in the thread, sees the thread row and can unfollow it. The row then disappears.

### Community channel thread

`test_community_channel_thread_reply_edit_navigation_and_badge` (*Nightly*), two members:

- One member posts in the general channel. The other starts a thread and replies. The first thread message is not rendered as a reply. The reply stays out of the main channel. The parent message shows a thread card.
- Editing the reply inside the thread panel updates the text in the thread.
- The card opens the side panel. The thread row appears in the community chat list and opens the thread in the main panel, with the edited reply.
- **Pin** is not offered on a message inside the thread.
- The other member gets a badge on the thread row. The channel badge does not grow for activity that is only inside the thread.
- Activity Center **Replies** opens the thread. The received message is not rendered as a reply. The thread badge clears after that open.

### Payment request that starts a thread

`test_messaging_1x1_payment_request_starts_thread` (*Nightly*):

- With the new-thread control on in the main chat input, a text message plus a 1 ETH payment request is sent as a thread.
- The parent chat shows the thread card and the payment-request card.
- The other person sees the same amount on that thread and can open **Send** already filled in. The test stops before signing.

### Thread links and the expanded input

- A thread link copied from the thread header, pasted into a channel with community, channel, and message links, is shown by the thread name. Opening that chip opens the thread and shows the reply. *Nightly* (`test_inline_channel_message_and_thread_links_open_from_chat`).
- **New thread** shows the expand handle on the chat input, and the first reply still sends. *Nightly* (`test_expanded_chat_input_keeps_new_messages_reachable`).

Not covered by desktop e2e: a new thread from the main chat input with images in a **group** or a **community** channel; a payment request plus images in one send from the main input; partial album send toasts. Those stay on protocol, wakuext, and QML tests unless product asks for nightly UI coverage.

## Community message catch-up

`test_community_general_delivered_after_member_ack` (*Nightly*):

Two members are in the same community, both on the general channel. The owner sends text, then a GIF, then a link. For each send the test waits until the message is visible, then **sent**. The member receives it and posts a short ACK in the same channel. The owner's message then reaches **delivered**.

- *new:* in v2.40,we need to add a test to test the message delivered event based on the SDS periodic-sync notificaations (more details in the ticket https://github.com/status-im/status-go/issues/7992). This is one of the key SDS improvements in v2.40, hence, let's test if it trully works.

That is the SDS delivered path with both members online. The test does not look for a **Fetch messages** gap, does not close the app or take a member offline, and does not assert message order after coming back.

- *new:* It would be good to add a test to see if SDS catches up with the missed community messages if the user becomes online after being offline for 1-2 hours (or at least for 30minutes)
  
Windows nightly timing also measures how long a community send takes to become visible, sent, and delivered. Those timings do not decide whether catch-up works.

## Remember password

Two nightly checks in `test_stay_logged_in.py` (*skipped on macOS*). They leave the zero profile and create a password on the classic create-password screen, because that is where the save-password switch is asserted.

- **On by default.** The switch is checked. After the profile is created, restart opens the app without asking for the password.
- **Sign out.** Sign out from Settings returns to the login screen. An explicit password login stores the credential again. The following restart opens without asking.
- **Off.** With the switch turned off at create, restart still asks for the password.
- "new:" turning off the "Remember passwrod" in Settings requires authentification.

## Spell check

`test_spell_check` (*Nightly*), English, in a community general channel:

- Typing `hello wrld friend` flags the misspelling. Choosing **world** from the input context menu replaces the word, and the corrected message sends.
- Turning **Spell Check** off in Language settings stops flags at once. The same misspelled word typed again reports no issues.
- After restart, spell check is still off.
- With spell check off, the misspelled word can still be sent.
- "new:" Enable two dictionaries (English and other other language) and check if misspelled words in both languages are highlighted and the right suggestions are provided

## Same profile on another device

`test_resync_logged_in_device_of_the_same_profile` (*Nightly*):

- The same recovery phrase is imported on two copies of the app. Each copy is already logged in, and each has its own display name.
- The first device shows a sync code with message sync on. The second device resyncs from Settings by entering that code, without leaving the profile: Welcome does not appear, and Messenger stays available.
- The display name of the device that was already logged in is kept.
-- *Question:* this line above is not clear. Do the frist and second devcies keep their different profile display names, or the second devices syncs the first profile displaye name?
- The first device confirms **Device synced!**
- A self-chat note sent on the first device after pairing appears in the self-chat of the second device.
- *new:* in v2.40, let's add a test for this use case: https://github.com/status-im/status-app/pull/23545#issuecomment-7469369092 
<img width="915" height="697" alt="image" src="https://github.com/user-attachments/assets/f9077dad-34fd-45e4-abdd-f30bfb23bcfe" />


Related pairing already in the suite:

- Sync a second device during setup with a code. A messaging setting stays in sync while paired, and stops after unpair. *Critical and smoke.*
- Pair a second device later and turn on message sync. The new device gets the same chat and the same messages. *Smoke.*
- Recover a profile after QR pairing fails. The restoring device logs in with the recovery phrase, the original device verifies the installation ID and chooses **Pair and Sync**, and both devices list each other as paired. The restored device receives the original profile name. *Nightly.*
- That fallback request is not sent when recovery restores a different profile, or when login did not follow a failed pairing attempt. *Nightly.*

## Message links

Nightly deep-link checks in `test_deep_links.py`. Copied share links are asserted to start with `https://status.app/`. Opening a link leaves Wallet first, so staying on the previous screen cannot pass.

- **Copy.** A community invite copies the community link. Channel options copy the channel link. The message menu copies the message link. The thread header copies the thread link. The profile menu copies the profile link.
- **Open from the OS.** The community link opens the community. The channel link opens the channel. The message link opens that channel and that message. The profile link opens the profile. A 1:1 chat link opens a chat with that user. A join-request link opens membership requests for the owner, including after restart while Wallet is still the open screen.
- **Unknown community.** A viewer who is not in the community opens a copied message link and lands on that community and channel.
- **Logged out.** After sign out and restart, a notifications link handed over on the login screen opens Notifications after password login.
-- *Question* this log out test is about push notifications? What would be an example of notifications link?
Critical navigation links open market, wallet, home, browser, communities, chats, profile, Activity Center, contact requests, send, swap, buy, receive, and settings pages. `https://status.app/wallet` opens the wallet.

## Pretty links

`test_inline_channel_message_and_thread_links_open_from_chat` (*Nightly*):

- Community, channel, message, and thread links are sent together in another channel.
- The message shows the community name, `# channel`, and the thread title. The raw `https://status.app` URL is gone from the visible text. The unparsed message still contains the URLs.
- Copying the message yields the URLs, not only the names.
- The community chip opens the community. The channel chip opens the channel. The message chip opens that message. The thread chip opens the thread and shows the reply.
- *new:* let's these tests: 
          + User A in their 1:1 with User B gets a message link to a message in the 1:1 chat between User B and User C. Expected: the user A should see the "Content unavailable" chip (once clicked, it opens the Content unavailable pop-up
          + User A in their 1:1 with User B gets a message link to a message in a group chat that User A is not member of. Expected: the user A should see the "Content unavailable" chip (once clicked, it opens the Content unavailable pop-up

A bad link handed to the running app shows the could-not-open toast. *Nightly.*

## Sign out and Quit

- **Sign out from Settings.** After backup of the recovery phrase, Sign out keeps the app open and shows the login screen. *Critical and smoke* (`test_back_up_recovery_phrase_sign_out`). Stay-logged-in, last-profile removal, and several other checks also sign out this way.
- **Quit shortcut.** The shortcut closes the app even when “minimize to tray on close” is on, and again when that option is off. *Nightly.* Skipped only if the machine has no system tray.
- **Close button.** With “minimize to tray on close” on, the window close button hides the app in the tray on Windows and Linux and minimizes it to the Dock on macOS. With the option off, the same button quits the app. *Nightly.*
- *new:" sign out should not take more than XX seconds [suggest up to 10 seconds] (I recall some issues whith how lot it could take, hence, it is good to have this test)


## Languages

- **Welcome.** The selector starts on English, switches to Korean or Czech, the Create profile label changes, and English comes back. The picker search is used to find the language. *Nightly.*
- **Settings.** Korean or Czech survives automatic login in the same process and a full restart. *Critical.*
- *new:" after installing the app, Status should switch to the user device language if it is supported by Status, or else, default to English (i.e. after installing the app the Messenger landing screens should be shown in the user's device language (if supported by Status) or else in English)


## Expandable chat input

`test_chat_input_expands_from_the_handle` (*Nightly*), in the chat with yourself:

- The expand handle is visible.
- A tap grows the input; a second tap brings it back near the collapsed height.
- A drag of the handle leaves the input taller.
- A mouse drag across the typed text does not change the height.
- A long note grows the input. Send delivers the note, and the input shrinks again.
- A draft survives expanding the input, leaving Messages, and coming back.
- After several notes, the newest note can be scrolled above the expanded input.

`test_expanded_chat_input_keeps_new_messages_reachable` (*Nightly*), two people in a 1:1 chat:

- **Start chat** shows the expand handle after a contact is chosen.
- A draft survives switching to the self-chat and back. The input returns to the collapsed height.
- A mention still inserts while the input is expanded, and send shrinks the input.
- After the other person sends while the expanded input covers the bottom, the new notes stay reachable: they sit above the input, or the recent-messages button appears. Opening recent messages, collapsing the input, and scrolling shows the newest note. The recent-messages button then hides.
- **New thread** shows the expand handle, and the first reply sends.
