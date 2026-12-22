# Charters for the team day

Status: DRAFT, 5 December 2026. Written by QA with an AI assistant from the 2.40 regression list, then rewritten the same day to the [writing rules](WRITING-TESTS.md). Not tried with a tester, and not read by a colleague yet. QA edits these before anyone gets one.

A charter is one sentence that says what to explore in one session. It is not a script. The tester decides the steps. There is no pass or fail: the tester writes down what they notice.

These 14 charters cover features that users already have in 2.39.4, that automated tests do not cover on phones, and that no scenario in this folder covers. Charters for new features in 2.40 are not here. They follow the release owner's list.

## How a session works

- **Time:** 45 minutes, then 10 minutes for notes. Both numbers are guesses until a tester tries one. A tester who is not in QA works with a second person where possible.
- **Write what you see.** You do not need to know whether it is a bug. QA compares it with 2.39.4.
- **QA answers every session** within one working day: a bug was filed, a new charter was written, or nothing more is needed.
- **A finished charter counts as one session.** It does not mean the area passed.
- **Stop and tell QA at once** if the app shows an address you did not choose, asks you to sign something you did not start, or shows a recovery phrase or a password where it does not belong.

## How to read a charter

- **Area** is the area name used on the test day site.
- **Mission** is the sentence the tester sees: explore something, with something, to find out something. It fits the site's limit of 300 characters.
- **Worry** is what could go wrong for a user.
- **Things to touch** are up to five starting points. The tester may leave them. Nobody ticks or counts them.
- **Needs** is what must be prepared. A charter with "QA only" needs funds, hardware or an owner's rights.

## Wallet

### W1: Collectibles

- **Area:** Wallet
- **Mission:** Explore the collectibles in the wallet, with a profile that holds three or more, to find out what looks different or unclear when you look at one and send one.
- **Worry:** A user sends a collectible and cannot tell whether it left, or sends the wrong one.
- **Things to touch:** The grid. One detail page. Sort and filter. A send to your second address. The activity entry afterwards.
- **Needs:** a profile with at least three collectibles on a test network. QA prepares it.
- **List rows:** B5, C2.

### W2: Receive

- **Area:** Wallet
- **Mission:** Explore the receive window, with three accounts and a second phone, to find out where a user could give someone the wrong address.
- **Worry:** A user shares an address that belongs to another account, and the money goes there.
- **Things to touch:** Each account. Copy and paste. The QR code. A change of account with the window open. A link that opens Receive.
- **Needs:** a profile with three accounts. A second phone to scan with.
- **List rows:** C5. The fixed check "the address is the address of the account you chose" is [R3](R-remaining-checks.md) steps 1 to 4.

### W3: Networks

- **Area:** Wallet
- **Mission:** Explore the network settings of the wallet, with balances on two test networks, to find out what the wallet does when a network is turned off and on. The "are you sure" window was removed in 2.40.
- **Worry:** A user turns a network off by mistake and believes the money is gone.
- **Things to touch:** One network off. Balances and the asset list. A send. The network on again. An edit of a network's details, cancelled.
- **Needs:** a throwaway profile with balances on two test networks.
- **List rows:** C8.

### W4: Bridge

- **Area:** Wallet
- **Mission:** Explore the bridge, with a small real amount of one token and the explorer open, to find out where a number in the app differs from the explorer.
- **Worry:** A user pays more in fees than the app showed, or the money arrives late with no sign of where it is.
- **Things to touch:** The choice of token and networks. The fees. The sign screen. The explorer on both networks. The activity entry.
- **Needs:** QA only. Real funds within the limit in [G2](G2-money-pass.md). Record every amount.
- **List rows:** B7.

### W5: Who you send to

- **Area:** Wallet
- **Mission:** Explore the ways to choose a recipient for a send, with a saved address, an ENS name and a contact, to find out where a user could be unsure who gets the money.
- **Worry:** A user picks a name and cannot see, before signing, which address is behind it.
- **Things to touch:** A saved address. An ENS name. A contact. One of your own accounts. An address in a chat message.
- **Needs:** a profile with a saved address and a contact that has a wallet address. Stop at the sign screen, or send a tiny test-network amount.
- **List rows:** B3, C6. The fixed check "the address on the sign screen is the one you chose" is [R3](R-remaining-checks.md) step 5.

## Messaging

### M1: Pinned messages

- **Area:** Messaging
- **Mission:** Explore pinned messages in a 1:1 chat, a group and a community channel, with a partner, to find out where the two of you see different things. The pinned list is new code in 2.40.
- **Worry:** A message that one person pinned is not pinned for the other, or the list points to the wrong message.
- **Things to touch:** A pinned text, image and reply. The pinned list. The jump from the list to the message. Unpin from the list. The limit of pinned messages.
- **Needs:** two devices, or a partner on a call.
- **List rows:** D3.

### M2: Groups from start to end

- **Area:** Messaging
- **Mission:** Explore the whole life of a group chat, with two other people and at least one phone and one desktop, to find out where the members see different things.
- **Worry:** A person who was removed can still read, or a person who was added sees nothing.
- **Things to touch:** A new group and its name. A person added later. A new name. A person removed, and what they see. Leaving the group.
- **Needs:** three profiles that are contacts of each other. Two partners, or QA's devices.
- **List rows:** D8.

### M3: Contacts you do not want

- **Area:** Messaging
- **Mission:** Explore blocking, unblocking, removing and rejecting a contact, with a partner, to find out what each side sees afterwards and what is unclear or unkind.
- **Worry:** A person who blocked someone still sees something from them, or the blocked person is told about it.
- **Things to touch:** Block from the profile. A message from the blocked person. Unblock. Remove the contact. A rejected new request.
- **Needs:** two devices, or a partner on a call.
- **List rows:** D10. The fixed check "nothing from a blocked person arrives" is [R3](R-remaining-checks.md) steps 7 to 9.

## Notifications

### N1: Notification settings

- **Area:** Notifications
- **Mission:** Explore the notification settings, with a partner who sends messages when asked, to find out where the phone does something other than what a setting says.
- **Worry:** A user mutes a chat and is still disturbed, or turns notifications on and misses a message.
- **Things to touch:** 1:1 messages off. One muted chat. One muted community. Mentions only. The sound setting.
- **Needs:** a partner who sends messages when asked. Android and iOS if possible.
- **List rows:** E5.

### N2: Activity centre

- **Area:** Notifications
- **Mission:** Explore the activity centre as your inbox, with a partner who mentions you, replies to you and sends a request, to find out which entries are wrong or lead to the wrong place.
- **Worry:** A user taps an entry and lands somewhere else, or an entry never shows.
- **Things to touch:** A contact request. A mention. A reply. Mark all as read. The filter tabs.
- **Needs:** a partner who mentions you, replies to you and sends a request from a new profile.
- **List rows:** E6.

## Communities

### C-A: Run a community

- **Area:** Communities
- **Mission:** Explore owning a small community on a phone, with one member in it, to find out what is hard or broken when you create it and look after it.
- **Worry:** An owner on a phone cannot do something that the desktop app allows, and nothing says so.
- **Things to touch:** A new community with name, picture and intro. A channel and a category. An edit of the channel. A join request. A member kicked, who joins again.
- **Needs:** a partner as the member. Desktop automation covers this well, so use a phone.
- **List rows:** F3, F2.

### C-B: Channels behind a token

- **Area:** Communities
- **Mission:** Explore channels that only token holders can see, with one member who holds the token and one who does not, to find out where the wrong person can see or do something.
- **Worry:** A member without the token reads a channel that was meant to be hidden from them.
- **Things to touch:** A new permission. The view of the member without the token. The view of the member with it. The permission removed. A permission to join the whole community.
- **Needs:** QA only. An owned community and a test-network token. Two member profiles, one holding the token.
- **List rows:** F4.

### C-C: Community tokens

- **Area:** Communities
- **Mission:** Explore community tokens on a test network, with an owned community, one member and the explorer open, to find out where an amount in the app differs from the explorer.
- **Worry:** An owner mints or burns a different amount than the app showed.
- **Things to touch:** A new asset. An airdrop to one member. The member's wallet. A burn of part of it. The history in the community.
- **Needs:** QA only. An owned community with the owner token minted, and test-network funds. The automated test for this needed a second try on every system in its last run.
- **List rows:** F6.

## Browser

### B1: Connect the wallet to a site

- **Area:** Browser
- **Mission:** Explore connecting the wallet to an outside app, with the app's browser and with WalletConnect, to find out where it is unclear what you are asked to approve.
- **Worry:** A user approves a request and cannot tell what it allows the site to do.
- **Things to touch:** A dApp in the app's browser. A signed message. A rejected request. WalletConnect from another device. Disconnect in settings.
- **Needs:** a throwaway profile with test-network funds. A list of two test dApps from QA. Never connect a profile with real money.
- **List rows:** G6, G7.

## Not written as a charter

- **Keycard settings** (change PIN, unblock with PUK, factory reset; row H3). This needs a real card and can destroy it, so QA runs it with the card in [G1](G1-upgrade.md) part 4. It should become three steps there.
- **Charters for new features in 2.40.** They wait for the release owner's list.

## Checked against

- The missions come from the regression list of 4 December and its comparison with this folder on 5 December.
- **Not read:** the code of each feature. A charter may name a control that moved in 2.40. That is a finding for the tester to record, not an error in the session.
- No charter has been tried with a tester.
