# How to write a test or a charter for this pack

Status: FIRST VERSION, agreed by QA on 5 December 2026. Written with an AI assistant. Reviewed only by AI reviewers in roles. Not tried with a tester yet. Change it after the first dry run.

This file is the short form for an author.

## Script, charter or automate

- **Automate** a check that is stable, runs every release, and that a machine can judge.
- **Script** a check that needs a person and has a fixed result: a real device, the camera, notifications, hardware, real money.
- **Write a charter** when we do not know what to expect, or the area changed.

## A scripted test: seven rules

1. **Somebody runs it before a tester sees it.** The author runs every step on the candidate, or a second person does. The best second person has intermediate English and did not write it. Until then the Status line says "Not run yet".
2. **One action and one visible result per step.** "Do" holds one thing the tester does. "Expect" holds one thing the tester can see. One exception: a *checklist step* lists up to five items of the same kind, and the tester answers for each item.
3. **Use the app's own words, and give the data.** Quote a label exactly as the screen shows it. Give the text to type, the amount and the link.
4. **Do not invent an expectation.** If nothing written says what should happen, the step is a *Record* step: the tester writes what happens. A limit that QA chose carries the words "working limit, not a requirement". A crash or a lost message is still a failure in a Record step.
5. **"If not" says what to do and whom to tell.** The tester never rates how serious a problem is. The author may rate only a failure that the step names. NO-SHIP appears only with the number of the line on the [proposed no-ship list](README.md#proposed-no-ship-results), in a sentence of its own, after the sentence that says what to do. The site hides that sentence from testers who are not in QA.
6. **Nothing is worded about the person.** No "you should be able to", no "simply", no "correctly". Asking for help is always an acceptable answer.
7. **A step keeps its ID for life; its number is only its place.** Number the steps 1, 2, 3 in table order, and renumber freely when you add, move or remove one. After the number, every step carries a hidden ID, for example `| 3 <!-- id:k7qa --> |`: results and findings follow the ID, so they stay with their step when it moves. Never type, edit or copy an ID: after adding or copying rows, delete any copied ID comment and run `python3 add-step-ids.py`. A reworded step keeps its ID, and its earlier results show as given to an older wording. A step that now checks something else is a new step: delete the row and add a new one. Bugs refer to the test case and the number, for example `TC-S1.7`, and quote the step, because the number can change.

## The header of a scripted test

| Field | What it says |
| --- | --- |
| Status | "Not run yet", or who ran it, on which build, on which date |
| Purpose | One sentence: what harm to a user this test guards against |
| Who | Which roles can run it. Whether it needs a partner at the same time |
| Time | Measured in the dry run. Before that, the word "guess" |
| You need | Devices, builds, profiles, funds, and who prepares each |
| Stop if | When to stop and tell QA |
| After you finish | What to clean up and what to send |
| Covers | The rows of the regression list |
| Checked against | What the author read and ran, and what the author did not |

## Guidance for a scripted test

A test can break one of these for a stated reason.

- **Money, addresses and secrets need a source outside the app.** The expected address or amount comes from a card QA gives, or from the explorer, as in [G2](G2-money-pass.md).
- **Platform prefix.** A step or a sentence for one platform starts with "Android:", "iOS:" or "Desktop:". "Android, iOS:" means both.
- **Dependencies.** Say when a step needs the result of an earlier step. Mark every step that needs a partner who is present at the same time.
- **Size.** At most 12 steps and 30 minutes for a tester who is not in QA. This limit is our own choice.
- **Negative cases.** Include at least one step where the app must refuse.

## What a result is worth

- A result belongs to one build, one device, one OS version, a fresh install or an upgrade, one person and one time.
- A result stops counting when a new candidate arrives.
- A "Yes" from a tester who is not in QA is a signal. It is not evidence for the gate. QA checks again a sample of the "Yes" answers on NO-SHIP steps.
- A skipped step is a gap. It is not a pass.

## A charter: nine rules

1. **The mission has three parts:** "Explore X, with Y, to find out Z." At most 300 characters.
2. **A mission is not a check.** A sentence with a fixed result belongs in a scripted step.
3. **Add a Worry.** One sentence about what could go wrong for a user.
4. **Things to touch are nouns or variations.** Up to five. They are starting points. Nobody ticks or counts them.
5. **Needs says who prepares what.** "QA only" when the charter needs funds, hardware or an owner's rights.
6. **Report first. QA compares.** The tester writes what they saw. QA looks at the same thing in 2.39.4.
7. **QA answers every session** within one working day, with one of three outcomes: a bug was filed, a follow-up charter was written, or nothing more is needed.
8. **No pass, no score.** A finished charter counts as "1 session". Nobody is ranked by the number of findings.
9. **Money, addresses and secrets.** If one of these looks wrong, the tester stops and tells QA at once.

## Language

1. At most 20 words in an instruction. Fewer is better.
2. One instruction in each sentence, unless two actions happen at the same time.
3. Active voice and the command form: "Tap Receive".
4. One word for one thing. A scenario explains at most 12 special words at the top.
5. Words on the screen win. Quote a label exactly, in quotation marks.
6. Tap is for a touch screen. Click is for a mouse. Press is for a real key or button. Choose is for an item in a list.
7. Write "do not" and "cannot", not the short forms.
8. No idioms.
9. Digits with a unit: 5 minutes, 0.001 ETH. Dates as 5 December 2026.

| Do not write | Write |
| --- | --- |
| should, should be able to | the plain fact: "The window opens." |
| correctly, properly, as expected, works | what the tester can see |
| simply, just, easily, obviously | nothing |
| verify, validate, ensure | look at, compare, or the action itself |
| a few, some, small, quickly | the number |
| navigate to | open, or go to |

## Where this pack stands

- [S1](S1-smoke.md), [R1 to R3](R-remaining-checks.md) and the [charters](CHARTERS.md) were rewritten to these rules on 5 December 2026. Nobody has run them.
- C, F, G, J and P scenarios were written before this standard. They are for QA and developers. They are not rewritten yet.
- Labels in quotation marks were not all compared with the candidate. The first dry run corrects them.
