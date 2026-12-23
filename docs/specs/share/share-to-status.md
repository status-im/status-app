---
id: share-to-status
code: SHARE
title: Share to Status
area: share
keywords: [share, share sheet, share screen, intent, share extension, send to chat, destination, picker, open link, deep link]
platforms: [ios, android]
risk: medium
tier: asserted
status: draft
app_version: "2.40"
tree_letter: R
code_paths:
  qml:
    - ui/app/mainui/panels/
    - ui/app/mainui/sectionLoaders/
    - ui/StatusQ/src/
  nim:
    - src/app/core/intake/
    - src/app/modules/main/share_send.nim
    - src/app/modules/main/shared_urls/
  go: []
  platform:
    - mobile/android/qt6/AndroidManifest.xml
    - mobile/android/qt6/src/app/status/mobile/
    - mobile/ios/shareExtension/
refs:
  epic: "https://github.com/status-im/status-app/issues/20439"
  figma: "https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=14813-162346"
  qa_tree: "https://github.com/status-im/status-app/issues/22522"
---

# Share to Status

## Summary

A user is in another app, such as Photos or a web browser, taps Share and
chooses Status. Status opens its share screen, where the user picks up to five
chats, can change the text, and taps Send. Each chat gets the text, link or
images as a normal message from the user. One share attaches at most 30
images, and more than six images are sent as several messages. On Android, the
user can also choose Status to open web links in its own browser.

This spec is the master copy of the requirements of the QA test plan for this
feature, status-im/status-app#22522. The plan's requirements table and its Out
of scope list are generated from it: SC-SHARE-05 is requirement R5 there. To
change a requirement, comment on the plan; QA changes this file. Numbers are
permanent, and SC and EC numbers come from one sequence.

Words used in this spec:

- **share sheet**: the phone's list of apps that opens when the user taps
  Share in another app
- **share screen**: the Status screen where the user picks chats and sends
- **chat**: a 1:1 chat, a group chat or a community channel
- **image limit tooltip**: the message over the message input when the user
  adds more images than allowed

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is
allowed. "Epic n" is item n in the product requirements of #20439. "PRD story
n" is user story n in the developer's product requirements document,
alexjba/status-desktop#7. Where the epic and the PRD disagree, this list
follows the epic.

## Scenarios

### SC-SHARE-01: Status is offered for text, links and images
altitudes: [e2e, manual]

- **Requirement**: On Android, Status MUST appear in the share sheet for plain text, links, one image, several images and an image with a caption.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: epic 1, 2; PRD stories 1 to 6; #21684; question 20
- **Priority**: Critical
- **Platforms**: Android
- **Rulings**:
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so the wider text and file intake is not in 2.40, and this row no longer covers it. Effect: text changed.
- **Preconditions**:
  - Status is installed and the user is logged in
  - The user has at least one 1:1 chat with a contact
- **Action**: From another app, share plain text, a web link, one image, several
  images and an image with a caption, choosing Status each time and sending to
  the 1:1 chat
- **Expected**:
  - Status is in the share sheet for each content type
  - Shared text and a shared link arrive in the chat as a text message with the
    same content
  - A shared image arrives as an image message
  - An image with a caption arrives as one image message whose text is the
    caption
  - Several images, up to six, arrive as one image message with all of them

### SC-SHARE-02: Status is offered in the iOS share sheet
altitudes: [manual]

- **Requirement**: On iOS, Status MUST appear in the share sheet for the same content as R1, and for text with a link.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: epic 1, 2; #21559; question 20
- **Priority**: Critical
- **Platforms**: iOS
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@alexjba), https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 14. After 120 seconds the iOS share extension passes on only the images it has copied so far. Effect: none.
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so the wider text and file intake is not in 2.40, and this row no longer covers it. Effect: text changed.
- **Preconditions**:
  - Status is installed and the user is logged in
- **Action**: From another app, share each content type of SC-SHARE-01 and
  text that contains a link, choosing Status each time
- **Expected**:
  - Status is in the share sheet for each content type
  - The share screen opens in Status with the shared content in the message
    input

### SC-SHARE-03: A share opens in the running Status, not inside the other app
altitudes: [component, manual]

- **Requirement**: On Android, a share MUST open in the Status app that is already running. It MUST NOT start a second Status inside the other app.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: #21684
- **Priority**: High
- **Platforms**: Android
- **Preconditions**:
  - Status is running
- **Action**: Share text from another app and choose Status
- **Expected**:
  - The share screen opens in the existing Status task
  - The phone's recent apps list shows one Status, not a second Status inside
    the sharing app

### SC-SHARE-04: A share opens once
altitudes: [e2e, manual]

- **Requirement**: A share MUST open once. When Android recreates the screen, or iOS reads the share again, the same share MUST NOT open a second time.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: #21684, #21559
- **Priority**: High
- **Platforms**: iOS, Android
- **Preconditions**:
  - Status was started by a share and has handled it
- **Action**: Make the platform hand the same share to Status again: on
  Android, stop Status and reopen it from the recent apps list, which replays
  the launch intent flagged as a history launch; on iOS, bring Status to the
  foreground again after the share was taken
- **Expected**:
  - The share screen does not open a second time
  - A new share still opens the share screen and sends

### SC-SHARE-05: A share opens the share screen whatever state Status is in
altitudes: [e2e, manual]

- **Requirement**: A share MUST open the share screen when Status is closed, in the background, or open. When Status is open on another screen, the share screen MUST open on top.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: PRD story 26; #21559, #21560
- **Priority**: Critical
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user has logged in on this device; a closed Status asks for the
    password again when it starts
- **Action**: Share text to Status three times: with Status open on a chat,
  with Status in the background, and with Status closed
- **Expected**:
  - With Status open, the share screen opens on top of the chat
  - With Status in the background, Status comes to the front with the share
    screen open
  - With Status closed, Status starts, the user logs in, and the share screen
    then opens; Send delivers the text to the chosen chat

### SC-SHARE-06: A share before login waits for login
altitudes: [e2e, manual]

- **Requirement**: If the user is not logged in, the share MUST wait and open after login. It MUST NOT open before login.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: PRD stories 20, 22; #21560
- **Priority**: Critical
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 5. A share before login is kept and opens after login or onboarding. If two arrive, the newest one wins. Effect: none.
- **Preconditions**:
  - Status is at the login screen
- **Action**: Share text to Status, then log in
- **Expected**:
  - The share screen does not open before login; the login screen stays
  - After login the share screen opens with the shared text
  - Send delivers the text to the chosen chat

### SC-SHARE-07: Copied files are deleted after the share
altitudes: [component, manual]

- **Requirement**: Status MUST delete the files it copied for a share after send or cancel. It MUST also delete old copies.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: PRD story 24; #21684, #21559
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user has shared images to Status at least once
- **Action**: Share images and send; share images again and cancel; then
  force-stop Status while a share is open and start it again
- **Expected**:
  - After Send and after Cancel, the copies Status made of the shared images
    are gone from its private cache
  - On the next start, copies left by the stopped share are deleted
  - Files the user picked from inside Status are never deleted by this cleanup

### SC-SHARE-08: Each app build receives only its own shares
altitudes: [component, manual]

- **Requirement**: Each app build (Status, Status Debug, Status PR) MUST receive only the shares sent to it.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: #21559
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - Two Status builds are installed side by side, for example Status and
    Status PR
- **Action**: Share text and choose one of the two builds
- **Expected**:
  - The chosen build opens its share screen
  - The other build does not open and does not receive the share, now or on
    its next start

### SC-SHARE-29: Of two shares before login, the newest wins
altitudes: [e2e, manual]

- **Requirement**: If two shares arrive before login, the newest one MUST win.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: PRD story 23
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 5. A share before login is kept and opens after login or onboarding. If two arrive, the newest one wins. Effect: none.
- **Preconditions**:
  - Status is at the login screen
- **Action**: Share text to Status twice with different texts, then log in
- **Expected**:
  - No share screen opens before login
  - After login one share screen opens, with the second text
  - Send delivers the second text; the first text never reaches the chat and
    no second share screen opens

### SC-SHARE-30: Status is not offered for video or audio
altitudes: [e2e, manual]

- **Requirement**: Status MUST NOT be offered in the share sheet when the other app shares only video or audio.
- **Group**: Receiving a share
- **Release**: in 2.40
- **Sources**: PRD story 25; question 20; master 75762ca7
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-08-10, team chat, confirmed by owner (@sunleos): question 13. All text types are shared, not only plain text. Replaced for 2.40 by the ruling on question 20. Effect: none.
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so the wider text and file intake is not in 2.40, and this row no longer covers it. Effect: text changed.
  - 2026-12-01, QA, meaning open, https://github.com/status-im/status-app/commit/75762ca7e239f760af609ec9ae66525b472efc7e: master now offers Status in "Open with" for audio and video files (30 November). That is opening files by type (#21889), which this plan leaves out. The row now says it is about the share sheet only; no marker or session result exists for it yet. Effect: text changed.
- **Preconditions**:
  - Status is installed
- **Action**: Share a video, then an audio file, from another app
- **Expected**:
  - Status is not in the share sheet for either
  - Status may be offered in "Open with" for the same files: that is opening
    a file by type, not a share, and is not checked here

### SC-SHARE-36: A shared text file is pasted as text
altitudes: []

- **Requirement**: Status MUST paste a shared text file into the message input as text. Several files MUST be joined in the order shared, with an empty line between them. If the other app also sends text, Status MUST use that text instead of the file. The message length limit MUST apply.
- **Group**: Wider text and file intake (out of scope for 2.40; question 20)
- **Release**: out of 2.40: wider-intake
- **Sources**: question 13; #22656
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-08-10, team chat, confirmed by owner (@sunleos): question 13. All text types are shared, not only plain text. Replaced for 2.40 by the ruling on question 20. Effect: none.
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so this row is out of scope for 2.40. Effect: none.
- **Preconditions**:
  - Status includes the text-file share support from status-im/status-app#22656
- **Action**: Share one text file; share two text files; share a text file
  together with text from the same app
- **Expected**:
  - One file is pasted into the message input as its text
  - Two files are joined in the order shared, with an empty line between them
  - When the other app also sends text, that text is used instead of the file
  - Text longer than the message limit is cut to the limit

### SC-SHARE-37: A shared contact card is pasted as readable text
altitudes: []

- **Requirement**: Status MUST paste a shared contact card as readable text: name, job title, organisation, phone numbers with their labels, emails, web links, addresses and note. It MUST leave out the photo and MUST NOT show encoded data. If Status cannot read the card, it MAY paste the card as it is.
- **Group**: Wider text and file intake (out of scope for 2.40; question 20)
- **Release**: out of 2.40: wider-intake
- **Sources**: #22656
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so this row is out of scope for 2.40. Effect: none.
- **Preconditions**:
  - Status includes the contact-card share support from
    status-im/status-app#22656
- **Action**: Share a contact card (.vcf) with a photo, phone numbers, emails,
  addresses and a note
- **Expected**:
  - The message input shows the name, job title, organisation, phone numbers
    with their labels, emails, web links, addresses and note
  - The photo is left out and no encoded data is shown
  - A card Status cannot read may be pasted as it is

### SC-SHARE-38: A shared calendar event is pasted as readable text
altitudes: []

- **Requirement**: Status MUST paste a shared calendar event as readable text: title, start and end time with the time zone, place, description and link. If the file has no event, Status MAY paste it as it is.
- **Group**: Wider text and file intake (out of scope for 2.40; question 20)
- **Release**: out of 2.40: wider-intake
- **Sources**: #22656
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so this row is out of scope for 2.40. Effect: none.
- **Preconditions**:
  - Status includes the calendar-event share support from
    status-im/status-app#22656
- **Action**: Share a calendar event (.ics) with a place, description and link
- **Expected**:
  - The message input shows the title, start and end time with the time zone,
    place, description and link
  - A file with no event may be pasted as it is

### SC-SHARE-39: A share with nothing usable tells the user
altitudes: []

- **Requirement**: When a share has nothing Status can use, such as an empty file or a binary file, Status MUST tell the user: a notice in the share sheet on iOS, a short message on Android. Status MUST NOT paste binary content as text.
- **Group**: Wider text and file intake (out of scope for 2.40; question 20)
- **Release**: out of 2.40: wider-intake
- **Sources**: #22656
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-11-19, QA, default applied, https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987: question 20. #22656 closed without merging, so this row is out of scope for 2.40. Effect: none.
- **Preconditions**:
  - Status includes the file share support from status-im/status-app#22656
- **Action**: Share an empty file, then a binary file, to Status
- **Expected**:
  - On iOS a notice shows in the share sheet; on Android a short message shows
  - No binary content is pasted into the message input

### SC-SHARE-34: The share sheet shows only the Status app
altitudes: [manual]

- **Requirement**: The share sheet MUST NOT show Status contacts, chats or their photos. It shows only the Status app.
- **Group**: Privacy on the phone
- **Release**: in 2.40
- **Sources**: epic 4
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-09-24, @sunleos, confirmed by owner, https://github.com/status-im/status-app/pull/21770#issuecomment-5812240394: question 3. The share sheet shows only the Status app, never Status chats, contacts or their photos. Effect: none.
- **Preconditions**:
  - The user has used Status with contacts and chats
- **Action**: Share text from another app and look at the share sheet
- **Expected**:
  - The Status app is offered
  - No Status contact, chat or photo is offered as a target

### SC-SHARE-35: A long press on the app icon shows no recent contacts
altitudes: [manual]

- **Requirement**: On Android, a long press on the Status icon MUST NOT show recent contacts or chats. See question 16.
- **Group**: Privacy on the phone
- **Release**: in 2.40
- **Sources**: epic 5
- **Priority**: Medium
- **Platforms**: Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 16. A long press on the Status icon shows no recent contacts; epic item 5 removes them for privacy. This goes against the default and the app at the time. Effect: none.
- **Preconditions**:
  - The user has received chat notifications
- **Action**: Long-press the Status icon on the home screen
- **Expected**:
  - The menu shows no recent contacts or chats

### SC-SHARE-09: The share screen opens on top of the app
altitudes: [manual]

- **Requirement**: The share screen MUST open on top of the app, full screen on a phone. See question 1.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 6; #21773
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@Rsttskyy), https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 1. On a phone the share screen opens full screen, not as the bottom drawer in Figma. Effect: none.
- **Preconditions**:
  - The user is logged in
- **Action**: Share text to Status
- **Expected**:
  - The share screen opens full screen on top of whatever Status was showing
  - Closing it returns the user to the sharing app

### SC-SHARE-10: A sixth chat cannot be selected
altitudes: [e2e, manual]

- **Requirement**: The user MUST be able to select up to five chats. When five are selected, the user MUST NOT be able to select another chat until they unselect one.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 3, 3.1; #22577, #22578
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-09-25, epic #20439 items 3 and 3.1, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/20439: question 9. A share goes to up to five chats. Effect: none.
  - 2026-10-23, team chat and #22833, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/22833: question 12. More than six images and five chats ship in 2.40; one share attaches up to 30 images, with the image limit tooltip. Earlier answers (25 September: yes; 14 October: 10 images) are replaced. Effect: text changed.
- **Preconditions**:
  - The user has at least six chats they can post in
  - The share screen is open
- **Action**: Select five chats, try to select a sixth, then clear one of the
  five
- **Expected**:
  - The first five chats get a tick
  - The sixth chat is shown but takes no tick
  - After one tick is cleared, the sixth chat can be selected

### SC-SHARE-11: The share screen lists 1:1 chats, groups and channels
altitudes: [manual]

- **Requirement**: The share screen MUST list 1:1 chats, group chats and community channels.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 3; PRD story 8; #21684
- **Priority**: High
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user has a 1:1 chat, a group chat and a community channel they can
    post in
- **Action**: Open the share screen
- **Expected**:
  - The 1:1 chat, the group chat and the channel are all listed
  - Each row names the chat

### SC-SHARE-24: Only chats the user can post in are listed
altitudes: [manual]

- **Requirement**: The share screen MUST list only chats the user can post in.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: PRD story 9
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user is a member of a community with a channel they cannot post in,
    for example a read-only or token-gated channel
- **Action**: Open the share screen
- **Expected**:
  - The channel the user cannot post in is not listed
  - Chats the user can post in are listed

### SC-SHARE-12: A channel shows its community name
altitudes: [manual]

- **Requirement**: A channel MUST show its community name under the channel name. If threads are listed, each MUST show its path: community › channel, or group. See questions 6 and 7.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: Figma
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 6. Threads are listed once threads are in place; the team chat later added: once threads are in the app's global search. This goes against the default of no threads. Effect: none.
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@Rsttskyy), https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 7. Channels are not grouped under their community. There is one list, with the community name under each channel. Effect: none.
- **Preconditions**:
  - The user is a member of a community with a channel they can post in
- **Action**: Open the share screen and find the channel
- **Expected**:
  - The channel row shows the community name under the channel name

### SC-SHARE-41: Threads are listed once they are in global search
altitudes: [manual]

- **Requirement**: Once threads are in the app's global search, the share screen MUST list the threads the user can post in, and a share sent to a thread MUST arrive in the thread, not in its parent chat. Until then, the share screen MUST NOT list threads.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 3; question 6; team chat, October
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 6. Threads are listed once threads are in place; the team chat later added: once threads are in the app's global search. This goes against the default of no threads. Effect: none.
- **Preconditions**:
  - Threads are on
  - The user can post in a thread in a group chat and in a community channel
  - Run once on a build where threads do not show in the app's global search,
    and once on a build where they do
- **Action**: On each build, open the share screen and search for each
  thread. On the build with threads in global search, select each thread and
  send text and images
- **Expected**:
  - On the build without threads in global search, the share screen lists no
    thread
  - On the build with threads in global search, each thread is listed with
    its path: community › channel, or group (SC-SHARE-12)
  - The text and the images arrive in the thread, not in its parent chat

### SC-SHARE-13: The share screen has four tabs with All first
altitudes: [manual]

- **Requirement**: The share screen MUST have four tabs: All, Contacts, Groups and Communities. All MUST open first.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 6.1; #22578
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-09-25, epic #20439 items 6.1 and 6.4, confirmed by owner (@Rsttskyy), https://github.com/status-im/status-app/issues/20439: question 10. The tabs are All, Contacts, Groups and Communities, with All first. Effect: none.
  - 2026-12-02, @sunleos, answered by someone else, not confirmed (@Rsttskyy), https://github.com/status-im/status-app/issues/22522#issuecomment-7348108640: question 10. Product wrote: "the name of the App tab is replaced with the Grid icon". Effect: none.
- **Preconditions**:
  - The user has at least one 1:1 chat, one group chat and one channel
- **Action**: Open the share screen and change tabs
- **Expected**:
  - The tabs are All, Contacts, Groups and Communities, and All is open first
  - Contacts lists only 1:1 chats, Groups only group chats, Communities only
    channels

### SC-SHARE-31: The Selected switch shows the count and filters the list
altitudes: [manual]

- **Requirement**: A Selected switch MUST show in the header when at least one chat is selected. It MUST show how many chats are selected. When it is on, the list MUST show only the selected chats.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 6.4
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-09-25, epic #20439 items 6.1 and 6.4, confirmed by owner (@Rsttskyy), https://github.com/status-im/status-app/issues/20439: question 10. The tabs are All, Contacts, Groups and Communities, with All first. Effect: none.
  - 2026-12-02, @sunleos, answered by someone else, not confirmed (@Rsttskyy), https://github.com/status-im/status-app/issues/22522#issuecomment-7348108640: question 10. Product wrote: "the name of the App tab is replaced with the Grid icon". Effect: none.
- **Preconditions**:
  - The share screen is open with several chats listed
- **Action**: Select two chats, turn the Selected switch on, then off
- **Expected**:
  - The switch is not shown until a chat is selected
  - The switch shows the number of selected chats
  - With the switch on, only the selected chats are listed; off, the full list
    returns

### SC-SHARE-14: Search is hidden until opened and searches chat names
altitudes: [manual]

- **Requirement**:
  - a: Search MUST be hidden until the user taps the search icon.
  - b: The search field MUST show above the tabs, MUST be the same search field as in the chat list, and MUST stay when the user changes tabs.
  - c: It MUST search chat names.
  - d: Tapping the icon again MUST clear and hide the field.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 6.5.1 to 6.5.4; #21773
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - The share screen is open with several chats listed
- **Action**: Open search, enter part of a chat name, change tabs, then close
  search
- **Expected**:
  - No search field shows until the user opens search
  - The search field shows above the tabs and filters the list by chat name
  - The field and its text stay when the user changes tabs
  - Closing search clears the text and hides the field

### SC-SHARE-32: The clear button stays while a search field has text
altitudes: [manual]

- **Requirement**: The clear button in a search field MUST stay visible while the field has text, also when the field is not focused. This applies to every search field in the app.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 6.5.5
- **Priority**: Low
- **Platforms**: iOS, Android
- **Preconditions**:
  - A search field in the app, for example on the share screen, has text
- **Action**: Move focus away from the field
- **Expected**:
  - The clear button stays visible while the field has text, focused or not
  - Tapping it clears the text

### SC-SHARE-15: Chats the user sent to come first
altitudes: [manual]

- **Requirement**:
  - a: Chats the user has sent to MUST come first, newest send first.
  - b: The remaining chats MUST be ordered by their latest message, newest first.
  - c: Contact requests and other system messages MUST NOT count.
  - d: The order MUST stay the same after a restart.
- **Group**: Choosing chats
- **Release**: in 2.40
- **Sources**: epic 6.2; question 2; #22936; #21773; #22574; status-im/status-go#7855
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 2. Chats are ordered by their latest message, whoever sent it (epic item 6.2). Withdrawn by the ruling of 2 November. Effect: text changed.
  - 2026-11-02, product on #22936, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/22936#issuecomment-6575638665: question 2. Product accepted the default, sent-first order, and the epic now says so. The 14 October answer is withdrawn. Effect: text changed.
  - 2026-11-25, QA, meaning open: part c says contact requests and other system messages do not count, but the system message types are not listed. Until product lists them, a test names the types it checks. Effect: none.
- **Preconditions**:
  - The user has several chats: some the user has sent to, at different times,
    and some with only messages from others
  - One chat the user has not sent to has a newer message than every chat the
    user has sent to
  - One chat has a contact request or other system message as its newest item
- **Action**: Open the share screen, then restart Status and open it again
- **Expected**:
  - The chats the user has sent to come first, newest send first, even below
    a chat with a newer incoming message
  - The other chats follow, ordered by their latest message, newest first
  - The contact request or system message does not move its chat up
  - The order is the same after the restart
  - Chats from before the 2.40 update have no last-send time, so they follow
    their latest message until the user sends in them

### SC-SHARE-16: The share screen uses the message input with the shared text
altitudes: [manual]

- **Requirement**: The share screen MUST use the message input, with the shared text in it. The user MAY change the text. The input MUST have text formatting, image upload, payment request and the emoji picker. It MUST NOT have GIFs, stickers or mentions: "@" stays plain text and no mention list opens. See question 11.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: epic 6.3; PRD story 10; #22578
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 11. The share screen's message input has text formatting, image upload, payment request, the @-mention list and the emoji picker, but no GIFs or stickers. This goes against the default and the app at the time. Effect: text changed.
  - 2026-12-03, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/23370#issuecomment-7377486123: question 11. Product decided to hide the "@" mention control in the share screen's input: removing mentions that stop being valid when the user changes the selected chats would be confusing. The dev lead agreed. #23495 implements it: "@" is plain text there. Effect: text changed.
- **Preconditions**:
  - The share screen is open after sharing text
- **Action**: Write a message with each kind of content the input allows,
  including an @, then change the text and send
- **Expected**:
  - The shared text is in the message input when the screen opens
  - Text formatting, image upload, payment request and the emoji picker
    are available; GIFs, stickers and the mention button are not
  - Typing @ opens no mention list; the @ stays as text
  - The user can edit it; the edited text is what the chat receives

### SC-SHARE-17: Shared images show as attachments and the keyboard opens
altitudes: [manual]

- **Requirement**: Shared images MUST show as attachments in the message input, and the keyboard MUST open.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: #21683; #22578
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user shares one or more images
- **Action**: Open the share screen
- **Expected**:
  - Each shared image shows as an attachment in the message input
  - The keyboard is open

### SC-SHARE-40: A share attaches at most 30 images
altitudes: [component, manual]

- **Requirement**:
  - a: A share MUST attach at most 30 images.
  - b: When the user shares more, the share screen MUST attach the first 30 and show the image limit tooltip with "30 images" in place of "6 images".
  - c: The tooltip MUST show over the message input and MUST NOT make the input taller.
  - d: It MUST go away after Send. See questions 18 and 19.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: question 12; #22833; team chat, 23 October
- **Priority**: High
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@alexjba), https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 14. After 120 seconds the iOS share extension passes on only the images it has copied so far. Effect: none.
  - 2026-10-23, team chat and #22833, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/22833: question 12. More than six images and five chats ship in 2.40; one share attaches up to 30 images, with the image limit tooltip. Earlier answers (25 September: yes; 14 October: 10 images) are replaced. Effect: text changed.
  - 2026-10-24, @alexjba, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6380455844: question 18. When the user shares more than 30 images, the first 30 in the order the other app hands them over are attached. Effect: none.
  - 2026-12-02, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-7348108640: question 19. The default stands: the limit of 30 includes the images shared from the other app and the images the user adds with the image button. Images are still sent six per message. Effect: none.
- **Preconditions**:
  - Status includes the image limit from status-im/status-app#22956
  - The user selects images in another app in a known order. The first 30
    are the first 30 in the order the other app hands them to Status, which
    is normally the order the user selected them (test plan question 18)
- **Action**: Share exactly 30 images, then 31, then about 100. Each time,
  look at the share screen, then send to one chat
- **Expected**:
  - With 30 images, all 30 are attached and no tooltip shows
  - With 31 or more, the first 30 are attached and the rest are not
  - With 31 or more, the tooltip "You can only upload 30 images at a time"
    shows over the message input, and the input does not get taller
  - The tooltip is gone after Send
  - The chat receives the 30 images as five messages (SC-SHARE-33)
  - With about 100 images, the share screen opens and the app does not close.
    The copies of the images that were not attached are deleted (SC-SHARE-07)

### SC-SHARE-25: Cancel sends nothing and returns to the sharing app
altitudes: [e2e, manual]

- **Requirement**: Cancel MUST send nothing and MUST take the user back to the app they shared from.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: PRD story 11
- **Priority**: Critical
- **Platforms**: iOS, Android
- **Preconditions**:
  - The share screen is open with a chat selected
- **Action**: Cancel the share
- **Expected**:
  - The share screen closes and the app the user shared from is in front
  - The cancelled text never reaches the chat, also after later messages are
    sent in it

### SC-SHARE-18: Send delivers to every selected chat
altitudes: [e2e, manual]

- **Requirement**: On Send, each selected chat MUST get the content as a message from the user.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: epic 3; #21684, #22577
- **Priority**: Critical
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-09-25, epic #20439 items 3 and 3.1, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/20439: question 9. A share goes to up to five chats. Effect: none.
  - 2026-10-14, @sunleos, answered by someone else, not confirmed (@alexjba), https://github.com/status-im/status-app/issues/22522#issuecomment-6180467832: question 4. When one of several chats fails, the other chats still get the message, and a text that fails is removed from its chat. Effect: none.
  - 2026-10-24, @alexjba, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6380455844: question 17. 30 images to five chats is 25 messages from one Send. The network's rate limit for each user may delay them in group chats; every message arrives, and none is lost without the user seeing it fail. Effect: none.
- **Preconditions**:
  - The user has at least five chats they can post in
- **Action**: Share text, select one chat and send; share text again, select
  five chats and send
- **Expected**:
  - With one chat selected, that chat receives the text as a message from the
    user
  - With five chats selected, all five receive the text, as seen by another
    member of each chat

### SC-SHARE-33: More than six images are sent as several messages
altitudes: [component, manual]

- **Requirement**: A message with more than six images MUST be sent as several messages of up to six images, in the order shared, with the text in the first one. 30 images make five messages. This applies to every chat, not only to shares. See questions 12 and 17.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: #22575, #22577
- **Priority**: Medium
- **Platforms**: iOS, Android
- **Rulings**:
  - 2026-10-23, team chat and #22833, confirmed by owner (@sunleos), https://github.com/status-im/status-app/issues/22833: question 12. More than six images and five chats ship in 2.40; one share attaches up to 30 images, with the image limit tooltip. Earlier answers (25 September: yes; 14 October: 10 images) are replaced. Effect: text changed.
  - 2026-10-24, @alexjba, confirmed by owner, https://github.com/status-im/status-app/issues/22522#issuecomment-6380455844: question 17. 30 images to five chats is 25 messages from one Send. The network's rate limit for each user may delay them in group chats; every message arrives, and none is lost without the user seeing it fail. Effect: none.
- **Preconditions**:
  - The user shares seven to 30 images with a caption to one chat
  - Inside another chat, the user attaches seven images with a caption
- **Action**: Send the share; then send the seven images from inside the chat
- **Expected**:
  - The share arrives as one message for each six images, in the order
    shared: seven images arrive as two messages, 30 images as five
  - The first message has the caption
  - From inside the chat, the seven images arrive as two messages, the first
    with the caption

### SC-SHARE-19: A sent text shows in the chat at once
altitudes: [e2e, manual]

- **Requirement**: A text message MUST show in the chat at once, marked as sending, before status-go has saved it. This applies to every chat. Images MAY show only after they are saved.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: #21683; #22576
- **Priority**: High
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user shares text to one chat
- **Action**: Send
- **Expected**:
  - The text shows in the chat before status-go has saved it, marked as
    sending until the network confirms it
  - The text is on screen in the chat within 15 seconds of Send
  - The other member of the chat receives it

### SC-SHARE-26: After Send the user lands in the highest selected chat
altitudes: [e2e, manual]

- **Requirement**: After Send, the user MUST land in a selected chat. With several chats, it is the one highest in the list.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: PRD story 12; #21773
- **Priority**: High
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user has a 1:1 chat and a group chat
  - The user's latest message is in the 1:1 chat, so the 1:1 chat is above
    the group on the share screen
- **Action**: Share text, select the group first and then the 1:1 chat, and
  send
- **Expected**:
  - The open chat after Send is the 1:1 chat, the higher of the two in the
    list, whatever the order of selection
  - Both chats receive the text

### SC-SHARE-23: Send is disabled until a chat is selected
altitudes: [e2e, manual]

- **Requirement**: The Send button MUST stay disabled until at least one chat is selected.
- **Group**: Writing and sending
- **Release**: in 2.40
- **Sources**: Figma; #21773
- **Priority**: High
- **Platforms**: iOS, Android
- **Preconditions**:
  - The share screen is open with shared text
- **Action**: Look at Send with nothing selected, select one chat, then clear
  it
- **Expected**:
  - Send is disabled with no chat selected
  - Send is enabled once a chat is selected
  - Send is disabled again when the selection is cleared

### SC-SHARE-20: Recent Status chats in the Android share sheet
altitudes: []

- **Requirement**: On Android, up to four recent Status chats MAY show in the share sheet. Choosing one MUST open the share screen with that chat selected.
- **Group**: Status chats in the share sheet (out of scope, question 3)
- **Release**: out of 2.40: share-sheet-app-only
- **Sources**: PRD stories 13, 14; #21685
- **Priority**: Low
- **Platforms**: Android
- **Rulings**:
  - 2026-12-02, @sunleos, meaning open, https://github.com/status-im/status-app/issues/22522#issuecomment-7348108640: question 8. Product wrote: "as of this comment both #21685 and #21564 are done, hence, they will be in v2.40". The pull requests for these two rows, #21770 and #21772, closed without merging on 24 September, when product limited the share sheet to the Status app (question 3). QA asked product on the test plan which of the two holds. Until product answers, the row stays out of 2.40. Effect: none.
- **Preconditions**:
  - Out of scope for 2.40: the share sheet shows only the Status app (see
    SC-SHARE-34). Kept so the numbering matches the test plan.
- **Action**: Share text and look at the share sheet
- **Expected**:
  - No Status chat is offered as a target; only the Status app is

### SC-SHARE-21: Suggested Status contacts in the iOS share sheet
altitudes: []

- **Requirement**: On iOS, a sent message MAY let the phone suggest that contact in the share sheet. Choosing the suggestion MUST open the share screen with that contact selected.
- **Group**: Status chats in the share sheet (out of scope, question 3)
- **Release**: out of 2.40: share-sheet-app-only
- **Sources**: #21564
- **Priority**: Low
- **Platforms**: iOS
- **Rulings**:
  - 2026-12-02, @sunleos, meaning open, https://github.com/status-im/status-app/issues/22522#issuecomment-7348108640: question 8. Product wrote: "as of this comment both #21685 and #21564 are done, hence, they will be in v2.40". The pull requests for these two rows, #21770 and #21772, closed without merging on 24 September, when product limited the share sheet to the Status app (question 3). QA asked product on the test plan which of the two holds. Until product answers, the row stays out of 2.40. Effect: none.
- **Preconditions**:
  - Out of scope for 2.40: the share sheet shows only the Status app (see
    SC-SHARE-34). Kept so the numbering matches the test plan.
- **Action**: Send a message in a chat, then share text from another app
- **Expected**:
  - No Status contact is suggested in the share sheet; only the Status app is

### SC-SHARE-28: Chats and suggestions are removed on logout
altitudes: []

- **Requirement**: On logout, Status MUST remove all its chats and suggestions from the phone. On login, it MUST add them again.
- **Group**: Status chats in the share sheet (out of scope, question 3)
- **Release**: out of 2.40: share-sheet-app-only
- **Sources**: PRD stories 15, 16
- **Priority**: Low
- **Platforms**: iOS, Android
- **Preconditions**:
  - Out of scope for 2.40: the share sheet shows only the Status app (see
    SC-SHARE-34). Kept so the numbering matches the test plan.
- **Action**: Log out, inspect the share sheet, log in again
- **Expected**:
  - The share sheet shows only the Status app before and after

### SC-SHARE-22: Contact names and photos stay in Status
altitudes: []

- **Requirement**: Status MUST NOT give contact names and photos to the phone unless the user turns this on.
- **Group**: Status chats in the share sheet (out of scope, question 3)
- **Release**: out of 2.40: share-sheet-app-only
- **Sources**: call of 10 August
- **Priority**: Low
- **Platforms**: iOS, Android
- **Preconditions**:
  - Out of scope for 2.40: the share sheet shows only the Status app (see
    SC-SHARE-34). Kept so the numbering matches the test plan.
- **Action**: Use Status with contacts, then inspect the share sheet and the
  app icon menu
- **Expected**:
  - No contact name or photo from Status is given to the phone

### SC-SHARE-27: Status opens web links and keeps status.app links as deep links
altitudes: [e2e, manual]

- **Requirement**: On Android, the user MUST be able to choose Status to open http and https links. A web link MUST open as a new tab in the Status browser. A status.app link MUST keep its current deep-link behaviour.
- **Group**: Opening web links (Android)
- **Release**: in 2.40
- **Sources**: PRD stories 17 to 19; #21560
- **Priority**: High
- **Platforms**: Android
- **Preconditions**:
  - Status is installed; the user is logged in and has a 1:1 chat
- **Action**: Open an http link from another app and choose Status; then open a
  status.app profile link for the chat's contact and choose Status
- **Expected**:
  - Status is offered for http and https links
  - The http link opens as a new tab in the Status browser, with its address
    in the address bar
  - The status.app link opens the 1:1 chat with that contact, as it did before
    this feature
## Edge Cases

### EC-SHARE-42: One of several chats fails to send
altitudes: [manual]

- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user selects several chats, one of which can no longer be sent to,
    for example a community channel the user has just lost posting rights in
- **Action**: Send
- **Expected**:
  - The other chats receive the message
  - The user sees that sending to the failed chat did not work
  - The text that failed is removed from the failed chat

### EC-SHARE-43: A large iOS share times out
altitudes: [manual]

- **Priority**: Low
- **Platforms**: iOS
- **Preconditions**:
  - The user shares many large images
- **Action**: Choose Status and wait
- **Expected**:
  - After 120 seconds the share extension hands over the images it has copied
    so far; the rest are dropped
  - The share screen opens with the copied images attached
  - With about 100 images, note how many arrive before checking which 30 are
    attached

### EC-SHARE-44: Many images to several chats, a group chat among them
altitudes: [manual]

- **Priority**: Medium
- **Platforms**: iOS, Android
- **Preconditions**:
  - The user selects five chats. At least one is a group chat and one is a
    community channel, each with several members
  - The user shares 30 images with a caption
- **Action**: Send, then share and send again within a minute
- **Expected**:
  - Every chat receives all of its messages, in order, and none is lost
  - A message that the network delays still arrives
  - If a message to one chat fails, the other chats still receive theirs,
    and the failed chat behaves as in EC-SHARE-42

## Out of scope

- **share-sheet-app-only**: the share sheet shows only the Status app, decided on 24 September (question 3). Decided by @sunleos, https://github.com/status-im/status-app/pull/21770#issuecomment-5812240394
- **wider-intake**: the wider text and file intake closed without merging on 19 November (#22656, question 20). Decided by @glitchminer (the default of question 20), https://github.com/status-im/status-app/pull/22656#issuecomment-7004980987

## Platform Differences

| Behaviour | Desktop | iOS | Android | Notes |
|-----------|---------|-----|---------|-------|
| Share to Status | Not available | Share extension writes the share to a file; the app reads it when it comes to the front | The share is handed to the running app as an intent | |
| Share before login | — | Kept in the file until login; survives app restarts | Kept in memory until login; a new share replaces it | SC-SHARE-06, SC-SHARE-29 |
| Opening web links | — | Not available (rejected after research) | Status can be chosen for http and https links | SC-SHARE-27 |
| Several images in one share | — | Supported, up to 30 | Supported, up to 30 | SC-SHARE-33, SC-SHARE-40 |

## Sources

| Layer | Reference |
|-------|-----------|
| QML   | `ui/app/mainui/panels/ShareDestinationPickerPanel.qml`, `ShareDestinationList.qml`, `ShareDestinationTabBar.qml`, `ShareComposer.qml`, `ShareSelection.qml`, `ui/app/mainui/sectionLoaders/ShareFlowLoader.qml` |
| Nim   | `src/app/core/intake/share_intake_cache.nim`, `src/app/core/intake/pending_intake_slot.nim`, `src/app/modules/main/share_send.nim` |
| Go    | status-im/status-go#7855 (last-sent time per chat) |
| Platform (Android) | `mobile/android/qt6/AndroidManifest.xml`, `mobile/android/qt6/src/app/status/mobile/StatusQtActivity.java` |
| Platform (iOS) | `mobile/ios/shareExtension/ShareViewController.m` |
| Tests | `test/e2e_appium/tests/share/test_share_to_status.py` (status-im/status-app#22849) |
| Epic  | status-im/status-app#20439 (product requirements), status-im/status-app#22522 (QA test plan, requirements R1 to R41) |
| Design | Figma "Share widget" and the five-selected state, linked from the test plan |

The iOS behaviour in this spec (the share extension, the share kept in a file
until login, the 120-second limit) is taken from the test plan and the epic.
The extension code was not read, so the iOS platform row is unverified.

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-10-20 | Initial draft from the 2.40 QA test plan (status-im/status-app#22522), the merged code on `master` and the Android e2e tests in status-im/status-app#22849. Scenario numbers follow the plan's requirement numbers. |
| 2   | 2026-10-20 | Review round: Sources name the platform layer, iOS unverified; SC-SHARE-19 keeps the before-save requirement with the 15-second check as its own outcome; SC-SHARE-01 states an outcome for every content type it shares; actions name the user's intent, not the control; SC-SHARE-05 and SC-SHARE-26 preconditions tightened. |
| 3   | 2026-10-20 | SC-SHARE-15 follows the answer to question 2 of the test plan (14 October): chats are ordered by their latest message from anyone, not by the user's last send. |
| 4   | 2026-12-01 | Spec first: moved to `docs/specs/` in status-app and reconciled with the 41 live rows of #22522 (read 1 December 2026). Each scenario carries the row's Requirement, Group, Release and Sources word for word, and the answered questions as Rulings; blocks follow the plan's display order. SC-SHARE-15 follows the 2 November ruling (sent-first). SC-SHARE-01, SC-SHARE-02 and SC-SHARE-30 drop the wider intake, and SC-SHARE-36 to SC-SHARE-39 are out of 2.40 (question 20). SC-SHARE-40, SC-SHARE-41 and the many-images edge case come from an earlier draft of this spec; SC-SHARE-33 no longer claims there is no limit in a chat. Edge cases renumbered EC-SHARE-01 to EC-SHARE-42, EC-SHARE-02 to EC-SHARE-43, and the new one is EC-SHARE-44, so no number is shared with a scenario. |
| 5   | 2026-12-01 | SC-SHARE-30 says it is about the share sheet: master `75762ca7` (30 November) offers Status in "Open with" for audio and video files, which is opening files by type and not part of this feature. Its Expected no longer mentions generic data, which went with #22656. |
| 6   | 2026-12-01 | Trimmed to what only the spec holds: the short Requirements list, Regression Notes, the Sources table's Verified column and the `automation` and `last_verified` keys are gone. Bugs and test results per requirement are on the test plan. Two notes moved into blocks: chats from before 2.40 (SC-SHARE-15) and counting the images that arrive (EC-SHARE-43). |
| 7   | 2026-12-03 | Answers of 2 December on the test plan (#22522) are now recorded as Rulings: question 19 on SC-SHARE-40, question 10 on SC-SHARE-13 and SC-SHARE-31, and question 8 on SC-SHARE-20 and SC-SHARE-21, where the meaning is open. No existing requirement text changes. Answers that were read only in the code are not recorded here. |
| 8   | 2026-12-23 | Review of status-im/status-app#23798: SC-SHARE-16 has no mentions, as product decided on 3 December (#23370), and its steps now check the input's controls. SC-SHARE-36 to 39 are out of 2.40 and owe no tests. |
| 9   | 2026-12-23 | Review of status-im/status-app#23798: EC-SHARE-42, and through it EC-SHARE-44, expects the user to see that sending to the failed chat did not work, so a message lost silently fails the check, as the ruling on question 17 says. |
