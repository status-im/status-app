---
id: spell-check
code: SPEL
title: Spell check
area: chat
keywords: [spell, check]
platforms: [android, ios, desktop]
risk: medium
tier: proposed
status: draft
app_version: "2.40"
tree_letter: S
code_paths:
  qml: []
  nim: []
  go: []
  platform: []
refs:
  epic: ""
  figma: ""
  qa_tree: "https://github.com/status-im/status-app/issues/22967"
---

# Spell check

## Summary

While composing or editing a message, completed words that are not in an enabled dictionary are underlined, and on Desktop a right-click offers suggestions. Checking runs on the device: no text leaves the app. Settings → Languages & Currency gets a Spell Check section: a toggle to turn checking off, a toggle to skip capitalized words and acronyms, and a list of dictionaries to enable, English always on. Out of scope by product (#20333): grammar and style checking, and checking inside code blocks or URLs.

Words used in this issue: **the checker** is Status's own Hunspell-based spell check (#22866); **the device keyboard** is the phone's keyboard with its own correction; **a completed word** is one followed by a space, punctuation or a line break.

This spec is the master copy of the requirements of the QA test plan for this feature, status-im/status-app#22967. The plan's requirements table and its Out of scope list are generated from it: SC-SPEL-01 is requirement S1 there. To change a requirement, comment on the plan; QA changes this file. Numbers are permanent.

## Reading the requirements

MUST is required. SHOULD is expected unless there is a good reason. MAY is allowed. Each row names its source: an issue section, or a pull request where the pull request is the only place the behaviour is written down.

## Scenarios

### SC-SPEL-01: Settings → Languages & Currency MUST have a Spell Check section with the three controls be
altitudes: [component, manual]

- **Requirement**: Settings → Languages & Currency MUST have a Spell Check section with the three controls below, matching the design.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 0; Figma

### SC-SPEL-02: A "Check spelling" toggle MUST exist, on by default, with the description "On Desktop, spe
altitudes: [component, manual]

- **Requirement**: A "Check spelling" toggle MUST exist, on by default, with the description "On Desktop, spell check uses only local app dictionaries. On Mobile, it uses your device's keyboard, so privacy depends on its settings".
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 1
- **Rulings**:
  - 2026-11-04, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22967: question 1. On Mobile the Check spelling toggle turns off only the Status underline, and the device keyboard's own correction keeps working, as the default said. Effect: none.

### SC-SPEL-03: Turning Check spelling off MUST stop checking and remove existing underlines at once; turn
altitudes: [component, manual]

- **Requirement**: Turning Check spelling off MUST stop checking and remove existing underlines at once; turning it on MUST start checking again, with no restart.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 1, 4; #20333 7

### SC-SPEL-04: A "Skip capitalized words and acronyms" toggle MUST exist, on by default
altitudes: [component, manual]

- **Requirement**: A "Skip capitalized words and acronyms" toggle MUST exist, on by default. On: capitalized words and acronyms are not flagged. Off: they are checked against the enabled dictionaries.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 2

### SC-SPEL-05: A "Dictionaries" multi-select MUST let the user enable up to five dictionaries
altitudes: [component, manual]

- **Requirement**: A "Dictionaries" multi-select MUST let the user enable up to five dictionaries. English MUST always be enabled and MUST NOT be deselectable. The control MUST show which are enabled. See question 4.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 3

### SC-SPEL-06: By default English is enabled, plus the dictionary of the app language
altitudes: [unit, manual]

- **Requirement**: By default English is enabled, plus the dictionary of the app language. Changing the app language MUST swap that second dictionary for the new language's.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 3
- **Rulings**:
  - 2026-11-04, @sunleos, answered by someone else, not confirmed (@caybro), https://github.com/status-im/status-app/issues/22967: question 2. 2.40 ships the dictionaries for all supported languages. QA takes product's answer as final (2 December 2026): every language the app can be set to has a dictionary. Effect: text changed.

### SC-SPEL-07: Every enabled dictionary MUST be used at the same time: a word in any of them is not flagg
altitudes: [component, manual]

- **Requirement**: Every enabled dictionary MUST be used at the same time: a word in any of them is not flagged.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 3
- **Rulings**:
  - 2026-11-04, @sunleos, answered by someone else, not confirmed (@caybro), https://github.com/status-im/status-app/issues/22967: question 2. 2.40 ships the dictionaries for all supported languages. QA takes product's answer as final (2 December 2026): S7 is tested with any mix of them. Effect: none.

### SC-SPEL-08: There MUST be a dictionary for every language the app can be set to
altitudes: [unit, manual]

- **Requirement**: There MUST be a dictionary for every language the app can be set to.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 3
- **Rulings**:
  - 2026-11-04, @sunleos, answered by someone else, not confirmed (@caybro), https://github.com/status-im/status-app/issues/22967: question 2. 2.40 ships the dictionaries for all supported languages. QA takes product's answer as final (2 December 2026): every language the app can be set to has a dictionary. Effect: text changed.

### SC-SPEL-09: The three preferences MUST persist across restarts and MUST be per profile: two profiles o
altitudes: [e2e, manual]

- **Requirement**: The three preferences MUST persist across restarts and MUST be per profile: two profiles on one device keep their own settings.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 4; #22866

### SC-SPEL-10: On Desktop, checking MUST make no network request: it works with the app offline
altitudes: [manual]

- **Requirement**: On Desktop, checking MUST make no network request: it works with the app offline.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 4; #20333 1
- **Platforms**: Desktop

### SC-SPEL-11: On Mobile, the Status underline and the device keyboard's own correction MUST both work; t
altitudes: [manual]

- **Requirement**: On Mobile, the Status underline and the device keyboard's own correction MUST both work; the Check spelling toggle controls the Status underline only. See question 1.
- **Group**: Settings
- **Release**: in 2.40
- **Sources**: #22899 4; #22866; question 1
- **Platforms**: Android, iOS
- **Rulings**:
  - 2026-11-04, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22967: question 1. On Mobile the Check spelling toggle turns off only the Status underline, and the device keyboard's own correction keeps working, as the default said. Effect: none.

### SC-SPEL-12: A completed misspelled word MUST be underlined within 200 ms of completion, while composin
altitudes: [component, manual]

- **Requirement**: A completed misspelled word MUST be underlined within 200 ms of completion, while composing and while editing a message. Correct words get no mark.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 1
- **Rulings**:
  - 2026-11-04, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22967: question 3. 200 ms and 50 MB are requirements, tested as written (the default). Effect: none.

### SC-SPEL-13: Only completed words are checked: the word being typed MUST NOT be flagged until a space
altitudes: [component, manual]

- **Requirement**: Only completed words are checked: the word being typed MUST NOT be flagged until a space, punctuation or line break follows it.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 2

### SC-SPEL-14: Two consecutive identical words MUST be flagged
altitudes: [component, manual]

- **Requirement**: Two consecutive identical words MUST be flagged.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 2

### SC-SPEL-15: Words containing digits, code blocks, URLs and mentions MUST NOT be checked
altitudes: [component, manual]

- **Requirement**: Words containing digits, code blocks, URLs and mentions MUST NOT be checked.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 2, Out of scope; #22866

### SC-SPEL-16: On Desktop, right-clicking a flagged word MUST open the edit menu with up to five suggesti
altitudes: [manual]

- **Requirement**: On Desktop, right-clicking a flagged word MUST open the edit menu with up to five suggestions ranked by closeness; choosing one replaces the word in place and keeps the surrounding text and the cursor position; the menu closes. With no suggestions the menu MUST say "No suggestions".
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 3
- **Platforms**: Desktop

### SC-SPEL-17: A replacement MUST be undoable; undo and redo MUST re-check the text
altitudes: [component, manual]

- **Requirement**: A replacement MUST be undoable; undo and redo MUST re-check the text.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #22866

### SC-SPEL-18: Underlines MUST NOT break Markdown formatting (bold, italic, code) in the input
altitudes: [component, manual]

- **Requirement**: Underlines MUST NOT break Markdown formatting (bold, italic, code) in the input.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #22866

### SC-SPEL-19: When a dictionary's files are missing, checking MUST be silently off for that language: no
altitudes: [component]

- **Requirement**: When a dictionary's files are missing, checking MUST be silently off for that language: no false positives, no error.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 5; #22866
- **Rulings**:
  - 2026-12-23, QA, answered by someone else, not confirmed (@caybro), https://github.com/status-im/status-app/issues/22967: question 2. Every language the app can be set to has a dictionary (SC-SPEL-08) and English is always enabled (SC-SPEL-05), so "no dictionary for the app language" cannot happen. The row now covers the case that can: a dictionary whose files are missing, which the spell checker skips for that language only. A dictionary that is present but fails to load is a different case: the spell checker then reports an error and turns every dictionary off. That case cannot be set up from the app, so the row owes a component test only. Effect: text changed.

### SC-SPEL-20: Checking MUST NOT block the UI: a 2000-word message is checked without perceptible slowdow
altitudes: [component, manual]

- **Requirement**: Checking MUST NOT block the UI: a 2000-word message is checked without perceptible slowdown, and a loaded dictionary uses at most 50 MB. See question 3.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #20333 6
- **Rulings**:
  - 2026-11-04, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22967: question 3. 200 ms and 50 MB are requirements, tested as written (the default). Effect: none.

### SC-SPEL-21: On Mobile, the native edit menu MUST stay as it is; Status does not add suggestions to it
altitudes: [manual]

- **Requirement**: On Mobile, the native edit menu MUST stay as it is; Status does not add suggestions to it.
- **Group**: Chat input
- **Release**: in 2.40
- **Sources**: #22866
- **Platforms**: Android, iOS
- **Rulings**:
  - 2026-11-04, @sunleos, confirmed by owner, https://github.com/status-im/status-app/issues/22967: question 1. On Mobile the Check spelling toggle turns off only the Status underline, and the device keyboard's own correction keeps working, as the default said. Effect: none.

### SC-SPEL-22: On Mobile, the Languages screen MUST drop the icon and the "learn more" link and show "Wan
altitudes: [component, manual]

- **Requirement**: On Mobile, the Languages screen MUST drop the icon and the "learn more" link and show "Want to improve a translation, help add a new language, or request one? Let us know in #translation", with #translation linking to the Status community channel.
- **Group**: Languages screen, Mobile
- **Release**: in 2.40
- **Sources**: #22899 5
- **Platforms**: Android, iOS

## Changelog

| Rev | Date       | Change |
|-----|------------|--------|
| 1   | 2026-12-01 | Spec first: drafted from the 22 live rows of #22967 (read 1 December 2026), word for word. Answered questions are Rulings on the rows they affect; answers no row depends on, and comments not yet recorded on the plan, stay on the plan. Scenario numbers are the plan's requirement numbers. |
| 2   | 2026-12-02 | Question 2: product's answer (all supported languages ship a dictionary) taken as final. S6 drops "when one exists"; S8 becomes a MUST for every app language. S5 points to the new question 4. |
| 3   | 2026-12-23 | Review of status-im/status-app#23798: SC-SPEL-19 covered a state the other rows rule out (no dictionary for the app language). It now covers a dictionary whose files are missing, and owes a component test only. |
