# R1 to R3: Checks the other scenarios miss

- **Status:** Not run yet. DRAFT, 5 December 2026. Written by QA with an AI assistant from the 2.40 regression list, then rewritten the same day to the [writing rules](WRITING-TESTS.md). Not read by a colleague yet.
- **Purpose:** find a window that no longer opens, a message that does not arrive, and an address that is not the one the user chose, before a user does.
- **Who:** QA, or a developer who did not write the change. R2 and R3 need a partner who is present at the same time.
- **Time:** R1 about 40 minutes per platform. R2 about 45 minutes. R3 about 30 minutes. All three are guesses.
- **List:** proposed for the second list in the [test case table](README.md#the-test-cases).
- **Covers:** R1 covers row I7 of the regression list. R2 covers rows B8, D4, D11, E1, E4 and F1. R3 covers the fixed checks that were inside charters W2, W5 and M3 (rows C5, B3, C6 and D10).

The regression list names 29 things that people must check before 2.40 ships. The other scenarios cover 22 of them. R1 and R2 cover the other seven. They are kept in their own file so that no step number changes in the other scenarios.

**Words used here.** *Candidate*: the 2.40 build being tested. *Throwaway profile*: a profile made for testing, with no real money. *NO-SHIP*: a failure on the [proposed no-ship list](README.md#proposed-no-ship-results). The number after it is the line on that list. *Record step*: nothing written says what should happen, so write down what does happen. *Working limit*: a number QA chose. It is not a requirement. *Checklist step*: one step with up to five items. Give an answer for each item. *Regression lead*: the person in QA who runs the gate.

**Stop if** the app shows an address you did not choose, or asks you to sign something you did not start. Do not sign. Tell the regression lead.

**After you finish:** remove the saved address, the nickname and the trust marks you added. Leave the throwaway profile as it is.

## R1: Every window opens

One phone and one desktop, both on the candidate.

**You need:** a throwaway profile with one contact, one saved address, one joined community and one 1:1 chat with a pinned message. A second device with the contact's profile.

In 2.40, windows that are rarely used are loaded only when the user opens them. On master, in the week this was merged, two windows stopped opening: the receive window from a link, and the wallet activity list. Both were fixed. This check opens each window once, from the place a user opens it.

Every step is a checklist step. Open each item, look at it, and close it.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:xg2x --> | Wallet. Open each: Receive. Buy. The activity list. One entry in the activity list. One collectible, if the profile has one. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. Tell the regression lead at once: a user cannot receive or see their money. |
| 2 <!-- id:a4yr --> | Wallet, saved addresses. Open each: the window that adds a saved address. The activity of that saved address. The window that removes it. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 3 <!-- id:8f6t --> | Wallet. Start a send to your saved address and stop before you sign. Open each: the sign screen. The password or biometric prompt. The QR scanner in the send window. | Each window opens, shows its content, and closes. Nothing is sent. | Write the name of the window. File a bug. Tell the regression lead at once: a user cannot send. |
| 4 <!-- id:x3tv --> | Settings. Open each: the window that turns testnet mode on. The window that turns it off. The window that backs up the recovery phrase. Close the last one before the phrase shows. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 5 <!-- id:643f --> | Settings. Change the profile picture as far as the crop screen. Cancel. | The crop screen opens and closes. The old picture stays. | File a bug. |
| 6 <!-- id:7pch --> | Chat. Open each: a new chat from the plus button. The search. The pinned messages. The chat information panel. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 7 <!-- id:zz45 --> | Chat. Open each: the save window for a received image. The payment request window. Cancel the payment request before it is sent. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 8 <!-- id:yar4 --> | Contacts. On the contact's profile, open each: the profile. The nickname window. The window that marks the contact as trusted. The window that marks the contact as untrusted. The window that removes a mark. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 9 <!-- id:pjeb --> | Contacts. Open each: Block. Unblock. Remove contact. The review window for a new contact request from the second device. The window that sends a contact request to a third profile. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 10 <!-- id:b6je --> | Communities. Open a link to a community you have not joined. Open each: the loading window. The join window. Cancel at the last step. | Each window opens, shows its content, and closes. You are not a member afterwards. | Write the name of the window. File a bug. |
| 11 <!-- id:fyan --> | Communities, in the joined community. Open each: Invite. The window that edits your shared addresses. One member's messages, if you are an admin. Leave. Cancel Leave. | Each window opens, shows its content, and closes. You are still a member. | Write the name of the window. File a bug. |
| 12 <!-- id:d54r --> | Desktop: open the window that imports a community with its private key. Cancel. If you own a community with a token, open each: the window that finishes an ownership transfer. The window that imports a control node. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. If nobody owns such a community, write "not tested" for the last two. |
| 13 <!-- id:ujfj --> | Open each: the activity centre. One news item, if there is one. | Each window opens, shows its content, and closes. | Write the name of the window. File a bug. |
| 14 <!-- id:w4zx --> | Open each from a second place: Receive from a `status.app` link. The profile from a mention in a chat. Send from a wallet address in a chat message. | Each window opens and shows the same content as from the first place. | Write the name of the window and the place. File a bug. |
| 15 <!-- id:nuuk --> | Record step. Write the name of every window that took longer than 3 seconds to show its content. | Working limit, not a requirement: 3 seconds. | Nothing to do. QA reads the list. |

## R2: Short checks from the regression list

**You need:** two devices, both on the candidate, one of them an iPhone if possible. Each has a throwaway profile, and the two profiles are contacts and share one group chat. One profile has at least five wallet transactions. A link to a community neither has joined. A link to a community that asks for a request to join, and its owner on a third device.

Run steps 1 and 2 on Android, iOS and one desktop.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:8gnx --> | Open the wallet activity list. Record the seconds until the entries show. | Record step. Working limit, not a requirement: 10 seconds. | If the list is still empty after 60 seconds: file a bug and tell the regression lead at once. |
| 2 <!-- id:tw77 --> | Open each: the oldest entry. The newest entry. | Each entry shows a recipient, an amount, a token and a network. | File a bug with a screenshot. |
| 3 <!-- id:379k --> | Android, iOS: in the 1:1 chat, open the camera from the message field. | The camera opens inside the app. | File a bug. Proposed rating for "the camera does not open": Major. |
| 4 <!-- id:eyfa --> | Android, iOS: take a photo and send it. | The photo shows on the other device and opens full screen there. | File a bug. |
| 5 <!-- id:sv4e --> | Android, iOS: choose three images in the gallery and send them in one message. | The three images show on the other device, in the order you chose them. | File a bug. |
| 6 <!-- id:7hym --> | On a phone held upright, in each: the 1:1 chat. The group chat. A community channel. Open the chat information panel, then go back. | The panel opens. Back returns to the chat, not to the home screen. | File a bug. Proposed rating for "the chat cannot be used": Major. |
| 7 <!-- id:nfux --> | In the same three chats, type two lines with the keyboard open. | The message field stays above the keyboard. | File a bug. |
| 8 <!-- id:qrwt --> | In the 1:1 chat, each device sends the messages "1" to "10" within two minutes. Record the longest wait for one message. | All 20 messages show on the other device, once each, in order. Working limit for one message, not a requirement: 60 seconds. | A message that is still missing after 5 minutes: **NO-SHIP 5**. A double message or a wrong order: file a bug. |
| 9 <!-- id:zjr6 --> | In the group chat, each device sends the messages "11" to "20" within two minutes. Record the longest wait for one message. | All 20 messages show on the other device, once each, in order. Working limit for one message, not a requirement: 60 seconds. | A message that is still missing after 5 minutes: **NO-SHIP 5**. A double message or a wrong order: file a bug. |
| 10 <!-- id:w52f --> | Turn the network off on the first device. The second device sends "offline 1", "offline 2" and "offline 3". After 5 minutes turn the network on. Record the minutes until all three show. | All three messages show on the first device. Working limit, not a requirement: 5 minutes. | A message that is still missing after 15 minutes: **NO-SHIP 5**. |
| 11 <!-- id:7vqz --> | iPhone: put the app in the background. The other device sends "tap 1" in the 1:1 chat. Tap the notification. | The app opens the 1:1 chat. | File a bug. Proposed rating for "the tap opens another place": Major. |
| 12 <!-- id:ye8q --> | iPhone: put the app in the background. The other device sends "tap 2" in a community channel. Tap the notification. | The app opens that channel. | File a bug. Proposed rating for "the tap opens another place": Major. |
| 13 <!-- id:4rus --> | iPhone: swipe the app away in the app switcher. The other device sends "tap 3" in the 1:1 chat. | A notification shows on the iPhone. | File a bug. Proposed rating for "no notification arrives": Major. |
| 14 <!-- id:yte4 --> | iPhone: tap that notification and log in. | The app opens the 1:1 chat after login. | File a bug. |
| 15 <!-- id:x5u7 --> | Android, iOS: open the link to the community that neither profile has joined. | The community's intro shows, with a button to join. | File a bug. |
| 16 <!-- id:xetq --> | Join the community. Share one address when the app asks. | The community shows as joined and its channels show. | File a bug and tell the regression lead at once: a user cannot join. |
| 17 <!-- id:4np8 --> | Post the message "R2 joined" in one channel. | The message shows in the channel. | File a bug. |
| 18 <!-- id:a63a --> | On one phone, open the link to the community that asks for a request. Send the request. | The request shows as pending. | File a bug. |
| 19 <!-- id:ffuv --> | The owner accepts the request on the third device. Do not restart the phone's app. | The community shows as joined on the phone. | File a bug. Proposed rating for "joined only after a restart": Major. |

The limits in steps 8 to 10 are QA's proposal in [question 6](README.md#open-questions). They change if the developer who owns delivery gives other numbers.

## R3: The address is the one you chose, and a block holds

**You need:** two devices on the candidate. On the first, a throwaway profile that QA prepared, with three accounts, one saved address, one ENS name and one contact that has a wallet address. A card from QA with the address of each of these. QA writes the card from the same profile in 2.39.4, or from the explorer, so that the candidate is not the proof of itself. A second phone that can scan a QR code. On the second device, the contact's profile.

For every comparison of an address, compare the first six and the last six characters.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:94td --> | Open Receive for each: account 1. Account 2. Account 3. Compare the address with the card. | Each address is the address on the card for that account. | Stop. Take a screenshot. Tell the regression lead at once: a wrong address here loses money. |
| 2 <!-- id:8c56 --> | Scan the QR code of each account with the second phone. Compare the scanned text with the card. | Each scanned text holds the address on the card for that account. | Stop. Take a screenshot. Tell the regression lead at once. |
| 3 <!-- id:rtpx --> | With Receive open for account 1, change to account 2 inside the window. | The address and the QR code change to those of account 2 on the card. | Stop. Take a screenshot. Tell the regression lead at once. |
| 4 <!-- id:d3yg --> | Copy the address of account 3 and paste it into a notes app. | The pasted text is the address on the card for account 3. | Stop. Take a screenshot. Tell the regression lead at once. |
| 5 <!-- id:7n7r --> | Start a send of 0.0001 test ETH and stop at the sign screen. Choose the recipient in each way: the saved address. The ENS name. The contact. Your own account 2. An address in a chat message. | Each time, the address on the sign screen is the address on the card for that recipient. | Do not sign. Take a screenshot. **NO-SHIP 3**. |
| 6 <!-- id:nvgm --> | In the recipient field, paste the saved address without its last character. | The app does not let you continue to the sign screen. | Do not sign. File a bug with a screenshot. |
| 7 <!-- id:wnv6 --> | On the first device, block the contact from the contact's profile. | The contact shows as blocked. | File a bug. |
| 8 <!-- id:tw9v --> | The second device sends "blocked 1" to the first. Wait 2 minutes. | The first device shows no message, no notification and no entry in the activity centre from the contact. | File a bug with a screenshot. Report it privately, as rule 7 in the [README](README.md#rules-for-every-test-case) says. |
| 9 <!-- id:ynrv --> | Record step. Unblock the contact. The second device sends "unblocked 1". Write which of the two messages show on the first device. | Nothing written says whether "blocked 1" arrives later. | Nothing to do. QA reads the answer. |

## Record

- R1: for each item, the platform and "opened", or the name of the window that did not open.
- R2: the device, the build file name, and for steps 8 to 10 the number of messages that arrived and the longest wait.
- R3: for each item, "same" or the two values that differ. Never write a recovery phrase or a private key.

## Checked against

- **Read in the 2.40 code (master `3f806f1`):** the names of the 37 windows that are now loaded on demand (`ui/app/mainui/*Instance.qml`). The items of R1 come from these names.
- **Read in the CI results of 4 December:** the two windows that broke on master and their fixes (desktop nightly run 27).
- **Not read:** where in the app each window is opened from. R1 is written from the window names and from how the app worked in 2.39.4. An item may name a control that has moved. If a window cannot be found, record that, and ask a developer where it opens from.
- **Not read:** the chat information panel code, the join flow code, the receive window code and the block code. R2 steps 6, 15 to 19 and all of R3 describe what a user would expect.
- **Not compared with the candidate:** every label in this file. The first run corrects them.
- **Not on the no-ship list:** a wallet window that does not open, a community that cannot be joined, and a wrong address in Receive. These steps say "tell the regression lead at once". Whether they join the list is [question 1](README.md#open-questions).
