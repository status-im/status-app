# G2: Money pass

- **Covers:** SC-SEND-01, SC-SEND-02, SC-SEND-06, SC-SEND-07, SC-SEND-10, EC-SEND-01, SC-SWAP-01, SC-SWAP-05, SC-SWAP-06.
- **Platforms:** one mobile platform in the gate, and macOS after it if the gate runs short. Both, because the send and sign windows are shared code but laid out differently.
- **Time:** 90 minutes per platform, so 3 hours for the two, plus up to 10 minutes of waiting per send.
- **Why it has exact steps:** the send window, the sign window and the fee handling all changed in 2.40. Automation has one send smoke, and it proves only that a send completes.

## The one rule

For every send and swap, check three values in **two places**:

1. On the **sign screen**, before you sign: recipient, amount with token, network.
2. On a **block explorer**, after it confirms: recipient, amount with token, network.

The app's own activity list is not evidence. It is the thing being tested.

## Before you start

- A throwaway profile with the funded testnet account imported. Where its key is kept is in the [preparation list](README.md#needed-before-the-gate). Turn on "Testnet mode" in settings and confirm the warning. The app then shows "Testnet mode turned on" and uses testnets everywhere.
- The testnet, the token for part 2 and the explorer address, from the preparation list. Working assumption: Sepolia, the Status test token, and the Sepolia explorer.
- A second address you control, written down in full. Compare the first six and last six characters at every step.
- A **never-used** address for step 6: add a new account in a second throwaway profile just before the run. It must have no transactions on the explorer.
- For part 3 only: the mainnet wallet named in the funds runbook, within its limit. The wallet is used for this check only and never holds more than the limit. Keep debug logging off in the profile that holds it. If there is no runbook yet, do not run part 3; record it as not run.

## Part 1: native token send (testnet)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:2x5a --> | Quit the app and open the wallet from a cold start. Record the balance and the seconds from the wallet opening to the balance showing. | The balance matches the explorer. Record the time; more than 5 seconds is a finding. | File a bug. **NO-SHIP** if the balance is wrong |
| 2 <!-- id:dnba --> | Start a send of a small amount of the native token to your second address. | The send window shows the account you send from, the network and the fees. | File a bug |
| 3 <!-- id:rpj5 --> | Type an amount larger than the balance. | The app refuses, for example with "Insufficient funds for send transaction". You cannot continue. | File a bug |
| 4 <!-- id:99km --> | Use the maximum amount control, then go back to your small amount. | The maximum leaves enough for fees. The amount field then shows exactly what you typed. | File a bug |
| 5 <!-- id:8u32 --> | Continue to the sign screen. **Record** recipient, amount, token and network as shown. | The heading reads "Send (amount) to (recipient) on (network)". Recipient, amount with token, and network all match what you entered. Fees show as "Max fees". | **NO-SHIP** if any of them differs |
| 6 <!-- id:a5xa --> | Cancel. Start the same send to the **never-used** address. Stay in the **send window** and look under the fees. | A note may show: "Higher fee: this is a first transfer to this address, and the network charges for creating its account or token balance". Record whether it shows, and the fee. The note is in the send window, not on the sign screen, and it shows only on networks that charge for a new account. | Record only. Which networks show it is [question 5](README.md#open-questions); if none of the testnets does, this step cannot be run and is named as not tested |
| 7 <!-- id:pb7c --> | Sign with the password. | The window closes. A pending transaction appears. | File a bug |
| 8 <!-- id:m6xe --> | Wait for confirmation, up to 10 minutes. Open the transaction on the explorer. **Record** recipient, amount, network and fee paid. | All match the sign screen. The fee paid is at or below the maximum shown. | **NO-SHIP** if recipient, amount or network differs. File a bug if the fee paid is above the maximum shown, or if the explorer shows it confirmed while the app still shows it pending. If the explorer still shows pending after 10 minutes, record the hash and go on |
| 9 <!-- id:kyws --> | Return to the wallet. | The balance fell by the amount plus the fee. The activity entry shows the same recipient and amount. | **NO-SHIP** if the balance is wrong after a refresh |

## Part 2: token send and network change (testnet)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 10 <!-- id:d32d --> | Start a send of a small amount of the token to the second address. Reach the sign screen and **record** recipient, amount, token and network. | The token symbol is on the sign screen. The amount is in the token's own units, with the decimal point in the right place. | **NO-SHIP** if any value differs or the amount is off by a factor of ten or more |
| 11 <!-- id:4uyu --> | Sign. Wait for confirmation and check the explorer as in step 8. | As step 8. | As step 8 |
| 12 <!-- id:9rjh --> | Return to the wallet. | The token balance fell by the amount. The native balance fell by the fee only. | **NO-SHIP** if a balance is wrong after a refresh |
| 13 <!-- id:5rcp --> | Start another send. Change the network inside the send window, then change it back. | No crash, no frozen window. The balance and fees follow the selected network. | File a bug |
| 14 <!-- id:fj7y --> | Start a send, reach the sign screen, then cancel. | Nothing is sent. No pending entry appears. The balance is unchanged. | **NO-SHIP** if anything was sent |
| 15 <!-- id:5xgq --> | Start a send to a different address, then edit the recipient to the second address before signing. | The sign screen shows the **final** recipient, not the first one. | **NO-SHIP** |
| 16 <!-- id:xb93 --> | Enter the recipient by scanning or pasting, then switch to another app and back before signing. | The recipient on the sign screen is unchanged. | **NO-SHIP** |

## Part 3: swap (mainnet, QA only, within the funds limit)

Swap has no testnet on the release line. Use the smallest amount the provider accepts. Pay with a **token, not the native token**: only a token needs an approval, and the approval is what step 18 checks. The wallet also needs a little native token for fees.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 17 <!-- id:749p --> | Open swap. Choose a token to pay and a different token to receive. | A quote appears with "Pay", "Receive", "Max slippage" and "Max fees". If the app offers a choice of route, record which one you chose. | File a bug. If swap is not offered at all, record that: release builds have hidden it behind a flag before |
| 18 <!-- id:bywk --> | When asked to approve the token, read the approval amount (the app calls it a spending cap) before signing. **Record** it. | The approval is for the swap amount, not for an unlimited amount. | **Do not sign an unlimited approval.** Stop part 3, treat it as a security finding and report it privately. Whether it blocks the release is [question 4](README.md#open-questions) |
| 19 <!-- id:edyp --> | On the swap sign screen, **record** pay amount, receive amount, network and fees. | They match the quote. | **NO-SHIP** if pay token, amount or network differs |
| 20 <!-- id:tchy --> | Sign. After confirmation, check the explorer. | You received the token. The amount is within the slippage shown on the quote. | **NO-SHIP** if funds left and nothing arrived |
| 21 <!-- id:j5ur --> | Return to the wallet. | Both balances are updated. | File a bug |
| 22 <!-- id:pd25 --> | On the explorer's token approval page for the wallet, check what allowance is left for the swap contract. | Nothing is left, or only the unused part of the swap amount. Remove any allowance that is left. | File a bug if more than the swap amount was approved |

## Record

Use the [result table](README.md#how-to-record-a-result), one row per step, with the explorer link as evidence for steps 8, 11 and 20. Also record: `Network · Fee shown and fee paid per send`.

Explorer links may go in a bug report. Addresses of throwaway wallets may. Nothing else about the wallet does.

## Checked against

- **Read in the 2.40 code:** sign screen wording "Send %1 to %2 on %3", "Review all details before signing", "Max fees", the From, Network and Fees rows, "Insufficient funds for send transaction" (`ui/app/AppLayouts/Wallet/popups/simpleSend/`); that a first-transfer fee note exists (`NewRecipientFeeHint.qml`, new in 2.40); the "Testnet mode" setting and its confirmation; swap wording "Pay", "Receive", "Max slippage", "Max fees", the route choices and "Swaps on %1 are coming soon" for a network without swap.
- **From QA's 2.39 test notes:** the three-value rule, the bounded approval check, the cold-start balance time and the network change inside the send window.
- **From specs last checked against 2.32, not re-checked:** SC-SEND and SC-SWAP scenario details. Steps here are written as intent so they do not depend on those details.
- **Not checked:** which testnet and which test token the candidate offers; when exactly the first-transfer note shows; whether swap is available in the candidate; which swap provider is used; whether swap is "Not available in the testnet mode", as one message in the code suggests for some feature. Sending with a Keycard is in G1 part 4.
