# Feature specs

One file per marker code: `docs/specs/<area>/<feature>.md`. A spec is QA's master copy of a
feature's requirement text. A QA test plan (a tree issue labelled `qa-team`) shows a generated copy of
its requirements table and Out of scope list, between marker comments, and names the spec
commit it was rendered from. Discussion stays on the issue; QA changes the spec.

| Code | Feature | Area | Test plan | Status |
|---|---|---|---|---|
| APLT | [Keycard applet 4.x](keycard/keycard-applet-4.md) | keycard | #23000 | draft |
| DLNK | [Deep link prettifying](links/deep-link-prettifying.md) | links | #22528 | draft |
| KSHL | [Keycard Shell integration](keycard/keycard-shell.md) | keycard | #22529 | draft |
| RPWD | [Remember password](login/remember-password.md) | login | #22525 | draft |
| SELF | [Self chat](chat/self-chat.md) | chat | #22530 | draft |
| SHARE | [Share to Status](share/share-to-status.md) | share | #22522 | draft |
| SPEL | [Spell check](chat/spell-check.md) | chat | #22967 | draft |
| TCAT | [Nim token catalogue](wallet/token-catalogue.md) | wallet | #22773 | draft |
| THRD | [Threads](chat/threads.md) | chat | #22527 | draft |
| ZOB | [Zero onboarding](onboarding/zero-onboarding.md) | onboarding | #22810 | draft |

## How a spec is made

1. QA sees a new epic, or a feature planned for a release, and decides whether it needs a test plan.
2. If it does, QA drafts the spec from the epic, its stories, its pull requests and the designs, on a
   draft branch. Anything unclear becomes a question with an owner and a default.
3. The spec is reviewed as a whole and merged here once approved.
4. The test plan is posted, with its requirements table generated from the spec.

## How a decision on the issue reaches the spec

Product, design, developers and QA all answer questions on the test plan and its sub-issues. QA
reads every comment and every edit to the issue body, and records each decision here:

- An answer that matches the default counts at once.
- Any other answer counts once it is recorded and the people it affects are @-mentioned in a
  revision comment on the test plan.
- Scope, release timing, security, privacy and data loss need product, or the owner the question
  names, in writing.

A decision that settles meaning becomes a Ruling on its block. While a spec is a draft, as all of
these are, a change of behaviour also changes the block's text in place, with a Ruling that says
`Effect: text changed`. Once a spec is active, a change of behaviour becomes a new block with a new
number that supersedes the old one. QA then refreshes the issue from the spec and
posts a revision comment saying what changed, who decided it and which tests to re-check. An edit
to the generated table on the issue is read as a proposal and decided the same way.

## Reading a Ruling

A Ruling is one line: the date, who answered, a state, a link, the question number on the test plan,
what was decided, and the effect on the requirement's words. The state is one of four:

- `confirmed by owner`: the person the question names answered it.
- `answered by someone else, not confirmed (@x)`: someone else answered, or QA read the answer in a
  document or a merged pull request. @x owns the question and has not confirmed yet; a comment from
  @x on the test plan changes the ruling.
- `default applied`: nobody answered, and QA uses the default written on the question.
- `meaning open`: the answers disagree, and QA has asked on the test plan.

`Effect: none` means the requirement's words did not change. `Effect: text changed` means they did,
or that the row is new.

## Format and numbers

The Status spec template, extended with `Requirement`, `Group`, `Release`, `Sources` and `Rulings`
lines per `### SC-<CODE>-NN` block. Each block is checked for these lines, and the two blocks on the
test plan are generated from them. Numbers are permanent: a number used once, by a scenario,
an edge case or a row since removed from the issue, is never used again. The next number for a code
is one above the highest it has ever used.

Each block's `altitudes:` line lists the test levels that owe the requirement a test: `unit` (Go,
Nim or C++ tests by developers), `component` (QML tests), `backend` (status-backend tests), `e2e`
(Appium tests) and `manual` (exploratory, compatibility or security sessions). They come from the
test plan: the Covers lines on its level sub-issues, the requirements its Test levels list names,
and tests already written for the requirement. `blocked:<reason>` beside a level says what tooling
stops it being automated. An out-of-scope requirement owes nothing: `altitudes: []`.
