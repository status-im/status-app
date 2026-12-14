# F1 to F3: Fixes that exist only on the 2.39 release line

2.39.1 to 2.39.4 were built from a release branch. A fix made there does not reach 2.40 unless it was also made on master. QA compared the commit titles of the release branch with the last 900 commits on master, which go back to 30 September. Titles are a weak method; the exact method is below.

| Release-line change | Date | Same title found on master? |
| --- | --- | --- |
| Keep time sync off the main thread when iOS resumes (#22919) | 23 Oct | **No** |
| Swap on iOS: turned on 16 Oct, turned off again 23 Oct | 23 Oct | **Master has it turned on and no later change** |
| Keep full images in the news popup | 28 Oct | **No** |
| Backend updates: reply copy fix for iOS community messages, store node fix and retry, history while sleeping, proxy fix | 8 Oct to 24 Nov | **Cannot tell from titles**: master points to a different backend commit |
| Browser zoom on iOS (web view update) | 16 Oct | Master updated the same component later, on 27 Nov |
| Channel navigation before channels load | 30 Oct | Yes |
| Distrust of a compromised certificate authority in the browser | 23 Oct | Yes |
| Mention fixes, `@everyone` suggestions | 8 to 9 Oct | Yes |
| Swap token selection fixes | 5 to 6 Oct | Yes |
| News message formatting and deep links | 19 Oct | Yes |

A missing title does not prove the fix is missing: it may have been merged under another title.

**The exact check, for the developer the development lead names:**

- App: `git cherry -v master 2.39.4` lists the release-line commits. A line starting with `+` has no equal change on master. A fix that was re-done by hand after a conflict still shows `+`, so read each one.
- Backend: 2.39.4 uses backend commit `f804493a` and master uses `4378828a`. In the backend repository, `git merge-base --is-ancestor f804493a 4378828a` succeeds if master's backend contains everything 2.39.4 had. If it fails, `git cherry -v 4378828a f804493a` lists what is missing.

**Before the end of the gate, that developer runs the two commands above and writes the result beside each row of the table.** If it is missing, the release owner decides whether the team day goes ahead. The three checks below confirm the behaviour on the candidate whatever the answer, but they cannot prove the backend row.

## F1: iOS receives community messages (15 min)

Needs an iPhone on the candidate and any second device.

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:hacq --> | The second device posts 20 numbered messages in a community channel within one minute. Paste them from a prepared list; typing 20 by hand in a minute is not reliable. | The iPhone shows all 20, in order. | **NO-SHIP**: before the fix, iOS dropped most community messages |
| 2 <!-- id:224u --> | The community owner posts one message. | The iPhone shows it. | **NO-SHIP** |
| 3 <!-- id:d2us --> | Repeat step 1 with the iPhone app in the background, then open it. | All 20 appear. | File a bug |

## F2: Swap on iOS is in the state product intends (5 min)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:c585 --> | On an iPhone on the candidate, look for swap in the wallet. | **Product must say which is intended, and why it was turned off on 23 October** ([question 7](README.md#open-questions)). 2.39.4 shipped with swap turned off on iOS. Master has it turned on. | Report the state found to the release owner the same day |
| 2 <!-- id:s9pd --> | If swap is offered: open it and get a quote. Do not sign. | A quote appears. | File a bug |

## F3: iOS resume, and browser zoom (10 min)

| # | Do | Expect | If not |
| --- | --- | --- | --- |
| 1 <!-- id:bdxu --> | On an iPhone, put the app in the background for 10 minutes. Open it and tap at once. | The app responds within 2 seconds. No frozen screen. | File a bug and name #22919 |
| 2 <!-- id:mtrk --> | Repeat after turning the network off and on while in the background. | As step 1. | File a bug |
| 3 <!-- id:r48b --> | In the browser on iOS, open a page and pinch to zoom the page. Then check the address bar and toolbar. | The page zooms. The app's own bars keep their size. | File a bug |
| 4 <!-- id:e93x --> | Open the news popup on any platform with a news item that has an image. | The whole image shows. | File a bug |

## Checked against

- **Read from the repositories:** release branch commit titles from 1 October to 24 November (tag `2.39.4`), and master commit titles from 30 September to 2 December.
- **From QA's notes:** the cause and fix chain of the iOS community message loss.
- **Not checked:** whether master's backend commit contains the release line's backend commit, so QA cannot say whether the backend fixes reached 2.40. The two commit IDs above were read from the app repository. This is the most important open line in this file.
