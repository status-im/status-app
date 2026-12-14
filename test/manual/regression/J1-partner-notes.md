# J1 and J2: notes for the QA partner

The tester gets [J1-first-time-journey.md](J1-first-time-journey.md) and nothing else. Send it the day before.

- **Time:** J1 is 60 minutes: about 40 minutes of tasks, 10 of questions, 10 spare. J2 is a separate 30 minutes, on another day if that is easier.
- **Who can be the partner:** QA, or a developer or designer who has read this page. The regression lead does not test on the team day but can be a J1 partner on another day, which is why J1 can be booked on any day of the week.

## Before the session

- **The phone.** The team is remote, so there are three ways, in order of preference: a spare phone that QA posts or hands over with the candidate installed; the tester's own phone with the candidate installed from the test track, with a profile made for today and removed afterwards; or a BrowserStack phone that the tester controls through screen sharing. Write in the record which one was used. Never the tester's real profile.
- No profile on the phone. A second device ready to answer messages. One funded test account ready to send the tester a small test amount.
- After task 1, switch on "Testnet mode" for the tester and say that you are doing it.
- Try task 3 yourself on the candidate first.
- Decide the fixed amount for task 7 and say it as a number, so the tester does no arithmetic.

## During the session

- Do not explain a screen before the tester has tried it. Help when asked, or after about two minutes of being stuck.
- Write down quietly: when each task started and ended, each long hesitation, and every word on screen the tester did not understand. Do not mention that you are timing. Planned minutes per task: 10, 5, 5, 5, 5, 5, 5.
- If time runs out, skip to the three questions. They matter more than the last task.

## J2: launch material check (30 minutes, at a desk)

Run it when the draft release notes and the store listing text exist. If they do not exist during the test week, J2 is not run and the report says so.

| # | Task | What to notice |
| --- | --- | --- |
| 1 <!-- id:fyxx --> | Read the draft release notes together. For each claim about an existing feature, find it in the app. | Does the app do what the text says? Is the name in the text the name on the screen? |
| 2 <!-- id:au7p --> | Read the store listing text the same way. | As above. |
| 3 <!-- id:cd5v --> | The tester takes the screenshots needed for launch. | Does any screen look unfinished or out of place for a public screenshot? |

Whether a mismatch between the release notes and the app changes the notes or holds the release is for the release owner to decide ([question 8](README.md#open-questions)).

## Record

`Build: · Device and how the tester used it: · Tester role: · Tasks 1–7: done / stuck / not reached · Time per task: · Words not understood: · Answers to the three questions: · Bugs filed: · J2: release note mismatches:`

File usability findings as issues only where they are a change from 2.39.4. List the rest in the record for product.

## Checked against

- **Read in the 2.40 code:** the onboarding wording and the sign screen wording used by tasks 1 and 7 (see G2 and G3).
- **Not checked:** the draft release notes do not exist yet, so J2 cannot be prepared. How a contact is added by code or link in 2.40 was not read in the code. Whether onboarding in 2.40 shows the recovery phrase at once or later.
