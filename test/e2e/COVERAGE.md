# Desktop e2e coverage

Tests drive the **real Status desktop app** (Linux, Windows, macOS). A plugin clicks and types inside the running app and reads what is on screen. Success means the user-visible result is correct: a message arrived, a list updated, a badge cleared, a history row appeared, a toast showed. Many checks start **two or three copies of the app** so one person can see what another sent. They talk over a local network used only by the tests.

Wallet sends use a **funded test account on public test networks** (Sepolia and related testnets), not mainnet. Keycard checks use a **software card**, not a physical card.

## When it runs

- **Every pull request:** 23 critical checks, on Linux only. The Windows and macOS builds are not tested until the nightly run. To test them earlier, start `e2e manual` on the build of the pull request. A push to master builds the app and does not run this suite.
- **Pull requests into a release branch:** the same checks also run on Windows and macOS, because the nightly run tests only master. A failure there does not fail the pull request. The target branch is read after the build. If it changes later, re-run the `e2e-scope` job of `CI windows` and `CI macos`.
- **Every night:** the full desktop suite on Linux, Windows, and macOS, plus a separate Keycard run on a special build. A failure on any system is a real failure.
- **Windows only, nightly:** performance (how long screens and sends take). They do not decide whether a feature works.
- **Release smoke** is a smaller label inside the suite (15 checks). It is not a separate scheduled job.

## Onboarding and login

- **Import a recovery phrase.** The wallet address matches that phrase. Importing the same phrase again is refused. *Critical and smoke.*
- **Back up the recovery phrase**, then sign out. The backup reminder disappears. Profile and share QR are visible. *Critical and smoke.*
- **Change password**, restart, log in with the new password. *Critical.*
- **Wrong password** shows an error and does not log in. *Critical.*
- **Delete the last profile.** Welcome screen comes back, including after restart. *Critical.*
- **Language on the welcome screen** switches to Korean or Czech and back to English.
- **Stay logged in.** With “save password” on, restart opens the app without asking. With it off, restart asks for the password. Signing out always asks again. *Skipped on macOS* (those builds cannot use the system keychain).
- **Sync a second device during setup** with a code. A messaging setting stays in sync while paired, and stops syncing after unpair. *Critical and smoke.*
- **Pair a second device later** and turn on message sync. The new device gets the same chat and the same messages. *Smoke.*
- **Recover a profile after QR pairing fails.** The restoring device logs in with the recovery phrase, the original device verifies the installation ID and chooses Pair and Sync, and both devices show as paired. The request is not sent when recovery restores a different profile, or when login did not follow a failed pairing attempt.

## Messaging

- **1:1 chat.** Contact request from Settings, accept, then text, emoji, image, edit, reply, reaction, delete own message, clear history (only on this device), close the chat. A wallet address in chat opens Send. *Critical and smoke.*
- **Group chat** (three people). Create, rename, mentions show real names, send text, image, and GIF, remove a member, link preview on and off, clear history, leave. The removed person no longer sees the chat as a member. *Critical and smoke.*
- **Chat with yourself.** The note stays in the chat after reopening it. *Critical.*
- **Self-chat notes with emoji, an image, and a link.** Each note stays in the chat with yourself. *Nightly.*
- **Copy a message link in a 1:1 chat and in a group.** The other person sees the message; the link targets an older note, another chat is open first, and the link shows that note without scrolling. *Nightly.*
- **Chat to Status team bot from the landing page.** The landing tile opens a contact request prefilled with the bot intro; we do not send it (same flow as any other contact request; routing is covered in QML). *Nightly.*
- **Expandable chat input.** In the chat with yourself the handle grows the input by tap and by mouse drag, a drag across the text does not resize it, a long note sends and the input shrinks again, a draft survives leaving Messages, and the newest note can be scrolled above the expanded input. *Nightly.*
- **New notes under an expanded chat input.** After the other person sends while the input covers the bottom, the new notes stay reachable: they sit above the input or the recent-messages button appears, then the notes are visible. A draft survives switching to another chat, a mention still inserts while the input is expanded, and Start chat and New thread show the handle. *Nightly.*
- **Mention someone the other person does not know.** Both sides see the real display name, not a raw address.
- **Payment request in chat.** The other person sees the same amount and can open Send already filled in. The test stops before signing. *Critical.*
- **Block and unblock** from contacts. The blocked person disappears from the contact list and comes back after unblock. *Smoke.*
- **Reject a contact request.** Neither side becomes contacts, and the request cannot be sent again.

## Threads

Threads are checked in a 1:1 chat, a group, and a community channel.

- **1:1 thread.** Reply in the side panel, thread appears in the list, an image stays inside the thread and does not leak into the main chat. *Critical and smoke.*
- **Start a new thread from the main chat input with images.** Captioned multi-image album, named image-only root (“N images”), single image with caption, and text-only root; parent chat shows the thread card (not the album inline); the other person can open the thread and see the full album. *Critical and smoke* (`test_messaging_1x1_thread_side_panel_list_and_image`).
- **Payment request that starts a thread.** Text plus a payment request, with the new-thread toggle on in the main chat input, is delivered as a thread. The message shows a thread card. The other person sees the same amount and can open Send. The test stops before signing. *Nightly threads.*
- **Follow, unfollow, and delete** a 1:1 thread. The other person sees “this thread was deleted.” The original message stays.
- **Group thread.** Create, reply, rename. Mute hides badges and Activity Center for normal replies; a mention still notifies. Unfollow removes the thread from the list.
- **Community thread.** Reply and edit stay out of the main channel. Opening the thread from the card, the list, or Activity Center works. The other member gets a thread badge that clears when they open it. Pin is not offered inside a thread.

Not covered by desktop e2e (lower layers instead): new thread from the main chat input with images in **group/community** chats; **payment request plus images** in one send from the main input; partial album send toasts. Rely on **status-im/status-go** protocol tests, functional wakuext (`test_start_thread_from_new_message_with_image_album`), and Nim/QML unit tests unless product asks for nightly UI coverage.

## Communities

- **Create, edit, invite, and join.** Name, intro, and media update for the other member. Pin and unpin a message so the other person sees it. A sticker is delivered. *Critical and smoke.*
- **Categories.** Add, edit, and delete. Channels move in and out of the category. Deleting the category keeps the channels.
- **Permissions.** Add, edit, delete, and duplicate. A duplicate is warned. *Critical.* (The final list check after the duplicate path is not asserted.)
- **Channels.** Create, edit, and delete, including the general channel. An open channel can be used by a member. A hidden channel that requires a token is visible to the owner and hidden from the member after the member opens the community.
- **Join requests.** Decline one invite and accept another. Only the accepted person becomes a member. *Smoke.*
- **Kick and ban.** A banned member cannot rejoin until unbanned. A kicked member can rejoin.
- **Pins survive leave and rejoin.**
- **Profile showcase.** A joined community is hidden on the profile by default, can be shown to everyone, and disappears from the list after leaving.
- **Delivery in the general channel.** Text, GIF, and a link reach “delivered” after the other member receives them.
- **Community tokens** (Base Sepolia). Mint owner and token-master roles, mint an NFT and an asset, airdrop, destroy, and burn. History shows each step.

## Wallet

- **Generated accounts.** Add, rename, restart, add another, delete. The default account cannot be deleted. Receive shows a QR and an address. *Critical.*
- **Account from Settings.** Short names are accepted, an empty name is not, and the new account shows in the wallet. Details show origin, derivation path, and “stored on this device.” Deleting it removes it from the wallet and from Home. *Critical.*
- **Other ways to add an account.** Seed phrase, private key, a new generated seed, a custom derivation path, and a watch-only address. Re-importing the same seed is refused. *Watch-only add is critical and smoke.*
- **Edit the default account** from the right-click menu. Watch-only accounts can be renamed and deleted from the empty-area menu.
- **Saved addresses.** Add, rename, and delete, from the wallet and from Wallet settings. *Settings path is critical and smoke.*
- **Scan a QR image.** Send opens with that address filled in. *Critical.*
- **Asset details.** Balance is shown and the yearly chart loads, for a common token (ETH, USDC, DAI, and similar).
- **Market.** The token list is not empty, and Swap can be opened from Market.
- **Send 0 ETH** on Sepolia. History shows the send. *Smoke.*
- **Send 1 STT** (a test token) on Sepolia. History shows it.
- **Send an NFT** on Arbitrum Sepolia or Optimism Sepolia. History shows it.
- **Buy an ENS name** in Settings. The name registers and History shows the purchase on Sepolia.
- **ENS search rejects bad names.** A Status username with a hyphen, a too-short Status username, and an address-like name show the matching error, and Next stays hidden.
- **Swap ETH to WETH** on Base Sepolia, a tiny amount. History shows the swap and the received WETH amount.
- **Bridge ETH** from Base Sepolia to Sepolia, a tiny amount. History shows the bridge on Base Sepolia.

## Browser, links, and settings

- **In-app browser signature.** A local test page asks for a signature. Reject is shown as rejected. Approve with the password is shown as signed. *Critical.*
- **Wallet after reload.** MetaMask test dApp: connect via Status, reload, account still shown.
- **WalletConnect personal sign.** A small test app connects, the user approves, and the signature matches the Status account.
- **No browser extension port.** After login the app does not listen on the port the removed browser extension used.
- **Open a file in the in-app browser.** On macOS this is “Open With.” On Windows and Linux a second launch hands the file to the app that is already open.
- **Deep links** open the right place: market, wallet, home, browser, communities, chats, profile, activity center, contact requests, send, swap, buy, receive, and settings pages (profile, password, keycard, notifications). `https://status.app/wallet` opens the wallet. *Those navigation links are critical.* Share links open a community, channel, message, profile, or 1:1 chat. A bad link shows “could not be opened.” A link received while logged out opens after login.
- **Profile.** Name, bio, and social links survive a restart. *Critical and smoke.*
- **Language in Settings** (Korean or Czech) survives re-login and a full restart. *Critical.*
- **Spell check.** A suggestion can be applied. Turning spell check off stops suggestions, including after restart.
- **Privacy Mode.** Turning off third-party services in Settings logs the profile in again. Wallet shows the privacy wall, Settings → P2P network still shows peers, and a 1:1 chat still delivers. Turning the services back on finds peers again. A profile created from Welcome with third-party services already off also finds peers and can chat. After a full restart with Privacy Mode still on, peers come back. *Nightly.*
- **Quit shortcut** closes the app even when “minimize to tray on close” is on. Skipped only if the machine has no system tray.
- **Close button.** With “minimize to tray on close” on, the window close button hides the app in the tray on Windows and Linux and minimizes it to the Dock on macOS. The app keeps running and comes back. With the option off, the same button quits the app. Skipped only if the machine has no system tray.

## Keycard (separate nightly run)

These run against a build that includes the card simulator, on Linux, Windows, and macOS. They are **not** part of the pull-request suite.

- **Create a profile on an empty card** (new phrase, PIN). Restart and log in with the PIN. The wallet address still matches the phrase.
- **Import an existing phrase onto an empty card** during setup.
- **Log in with this Keycard** on a fresh install (as if it were another computer).
- **Lost card.** Continue with a password and no card, or replace it with a spare card that has the same phrase.
- **Move keys onto a card, or take them off.** Profile key and extra wallet keys. Import a phrase, create a new key on the card, or add a key that is already on the card into Status.
- **Factory reset** empties the card. A new key can be imported afterward.
- **Wrong PIN blocks the card.** Unblock with the recovery phrase or with the PUK, then use a new PIN. The same unblock works from the login screen.
- **Uncertified card** shows a warning (depends on the card software version). A **counterfeit card** is refused in Settings and at login.
- **Sign with the card:** send 0 ETH on Sepolia, approve a WalletConnect signature, and sign when joining a community while sharing addresses.
- **One gap:** moving the profile key onto an empty card is skipped on macOS until those builds are signed properly.

## Performance (Windows only, separate nightly job)

These time how long things take. They do not replace the functional checks above.

- First open and repeat open of Wallet, of one account, and of the Assets, Collectibles, and History tabs.
- Opening Send, Receive, Swap, and Add account.
- First open and repeat open of the Status community.
- How long a send takes to become visible, sent, and delivered: long text, several images, a GIF, and a burst of messages, in a 1:1 chat, a group, and a community channel.
