# G4: Messaging between 2.39.4 and 2.40

- **Covers:** SC-DM-02, SC-DM-03, SC-DM-04, SC-MEM-01, and delivery between versions, which no spec covers.
- **Platforms:** three devices. Device **OLD** stays on 2.39.4. Device **NEW** runs the candidate. A third device on 2.39.4 is used in step 12. Mobile QA runs it with one Android and one iPhone. Desktop QA runs it once more with macOS as NEW, if time allows.
- **Time:** 90 minutes, of which about 25 are waiting. Swapping the roles of the two devices is a second run of 60 minutes: do it if time allows and say in the report whether it was done.
- **Why it has exact steps:** users do not all update on the same day. Delivery code changed in 2.40, and a failure here is silent: the sender sees "sent" and the receiver sees nothing.

## Before you start

- Two throwaway profiles, one per device, that are mutual contacts **before** NEW is upgraded.
- A third throwaway profile on 2.39.4, on any third device, for step 12.
- A community both have joined. Its owner is named in the [preparation list](README.md#needed-before-the-gate).
- A group chat with both profiles and the third one.
- A clock with seconds. Send each test message with its number in it: `G4-01`, `G4-02`, and so on.

**Delivery times.** For every numbered message, record the seconds from sending to showing on the other device. A slow delivery is a bug only above these limits, which are QA's working values until the owner of delivery confirms or replaces them ([question 6](README.md#open-questions)): 60 seconds when both devices are online, 5 minutes after a device comes back online. A message that never arrives is always a failure.

## Steps

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:wg49 --> | NEW sends `G4-01` to OLD in the 1:1 chat. | OLD shows it. NEW shows it as delivered. Record the delivery marks you see. | **NO-SHIP** if it never arrives |
| 2 <!-- id:ab23 --> | OLD sends `G4-02` to NEW. | NEW shows it. | **NO-SHIP** if it never arrives |
| 3 <!-- id:chxm --> | NEW posts `G4-03` in the community. OLD posts `G4-04`. | Each side shows both. | **NO-SHIP** if either direction fails |
| 4 <!-- id:5a3a --> | In the group chat, NEW posts `G4-05` and OLD posts `G4-06`. | Each side shows both. | **NO-SHIP** if either direction fails |
| 5 <!-- id:asmu --> | In the 1:1 chat, NEW sends `G4-RICH` with an emoji, a mention of OLD and a link. NEW sends one image. | OLD shows all of them readably. A 2.40-only feature may look plainer on OLD, but nothing is missing or broken. | File a bug |
| 6 <!-- id:mpta --> | In the 1:1 chat, NEW replies to `G4-02` with the text `G4-REPLY`, edits `G4-01` to read `G4-01 edited`, sends `G4-DEL` and then deletes it. | OLD shows the reply attached to `G4-02`, the text `G4-01 edited`, and no `G4-DEL`. | File a bug |
| 7 <!-- id:tmrb --> | OLD reacts to `G4-01 edited`. NEW reacts to `G4-02`. | Both sides show both reactions. | File a bug |
| 8 <!-- id:u7pc --> | Turn off the network on NEW for 5 minutes. OLD sends `G4-07` in the 1:1 chat and `G4-08` in the community. Turn the network on. | NEW receives both without a restart. | File a bug above the limit. **NO-SHIP** if they never arrive after a restart either |
| 9 <!-- id:bekp --> | The other way round: OLD offline for 5 minutes, NEW sends `G4-09` in the 1:1 chat and `G4-10` in the community. | OLD receives both. | As step 8 |
| 10 <!-- id:9gsj --> | Mobile: put NEW in the background for 10 minutes with the screen off. Desktop: minimise the window for 10 minutes. OLD sends `G4-11` in the 1:1 chat. | NEW shows a notification. Opening it lands in the 1:1 chat. | File a bug |
| 11 <!-- id:4x7u --> | Quit NEW. OLD sends `G4-12` in the 1:1 chat. Open NEW and log in. | `G4-12` is there. | File a bug |
| 12 <!-- id:vj8r --> | The third profile sends a contact request to NEW. NEW accepts. The third profile sends `G4-13`. NEW answers `G4-14`. | The request arrives and both messages are delivered. | File a bug |
| 13 <!-- id:7ham --> | Count the messages on **both** devices, chat by chat, against the table below. | Each chat holds exactly the listed messages, once each, in this order. | File a bug for a duplicate or a wrong order. **NO-SHIP** for a missing message |

| Chat | Expected at step 13, in order |
| --- | --- |
| 1:1 chat | `G4-01 edited`, `G4-02`, `G4-RICH`, the image, `G4-REPLY` (attached to `G4-02`), `G4-07`, `G4-09`, `G4-11`, `G4-12`. No `G4-DEL`. |
| Community channel | `G4-03`, `G4-04`, `G4-08`, `G4-10` |
| Group chat | `G4-05`, `G4-06` |
| 1:1 chat with the third profile | `G4-13`, `G4-14` |

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step, with the delivery time in seconds as the value. Also record: `OLD: build, device, OS · NEW: build, device, OS · Network of each device (wifi, mobile data, VPN) · Longest delivery time · Missing or duplicated numbers · Roles swapped: yes / no`.

## Checked against

- **Read in the 2.40 code:** only that the areas changed: message services (11 files), the Android link between the app and its background service (`IpcPayload` replaces `RpcResponse`), and notification reply.
- **From QA's 2.39 test notes:** the two directions for community messages, the offline gap and the background wake.
- **Not checked, and cannot be from the app's code:** what delivery behaviour is intended between versions, and what the delivery marks mean in 2.40. The limits above are QA's, not a requirement from any spec.
- **One named risk:** an iOS fix for receiving community messages exists on the 2.39 release line. See F1 for the check that it reached 2.40.
