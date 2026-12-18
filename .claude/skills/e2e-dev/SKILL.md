---
name: e2e-dev
description: >-
  Write, extend, or review Status desktop pytest e2e under test/e2e. Use when
  adding a desktop UI check, a screen, a locator, or a COVERAGE.md line, and
  when deciding whether the check already belongs in Nim, QML, status-go
  functional tests, or an existing e2e scenario.
---

# Desktop e2e

The suite drives the real Status desktop app through the QML inspector.
A new file in `test/e2e/tests/` is the last option. `test/e2e_appium` is a
different suite; leave it alone.

## Where the check goes

Search in this order. Stop at the first place that already checks the
result. One check lives in one layer.

1. Lower layers, in this order:
   - Nim: `test/nim/`
   - QML: `storybook/qmlTests/tests`, StatusQ QML in `ui/StatusQ/tests`
   - status-go functional: `vendor/status-go/test/functional`, and the
     protocol tests in `vendor/status-go` when the behavior lives there
   - other host unit tests, including StatusQ C++ (`make run-statusq-tests`)
2. An existing desktop e2e. If a scenario already opens this screen, add
   the step and the `assert` there. Read `test/e2e/COVERAGE.md` and the
   tests in the same `tests/` folder before opening a new file.
3. A new e2e only when the lower layers cannot see the result and no
   current scenario reaches it. That is a flow across two people, a
   restart, a link handed in the way the OS does, a public testnet, or
   the Keycard simulator.

A signal, the wording of a toast, or a popup button with no second user
and no network stays on the layer that already owns it. Leave the
internal QML module alone: no `_eval`, no page object added for that
popup.

## What a test asserts

Every test asserts a user scenario: a person takes a step and sees a
result. The assert names that result — a message arrived, a list updated,
a badge cleared, a history row appeared, a link opened the right place.

Steps walk the person to that result. The `assert` records what they
would see. A run that only clicks, a check that an object was found, or
a read of a store field is not a test. A scenario that only opens screens
stays out of the suite.

## Reuse what is already there

New code is only the part the suite does not have. Before a function, a
locator, a helper, a constant, or a screen method, search
`gui/screens`, `gui/components`, `helpers/`, `gui/objects_map`,
`constants/`, and the `objectName` in `ui/`. Call what you find.

- A step another test already takes calls that same screen method or
  helper. One login, one way to open a chat, one locator dict per
  `objectName`.
- A block that shows up twice lives in one place: a screen method for a
  user action, a helper when two tests share the sequence. A near-copy
  becomes a parameter on the method that already exists.
- The test keeps the scenario: the fixture, steps through those calls,
  and the `assert` of the new user-visible result. The click chain stays
  on the screen.

A result added to an existing test edits that test's line in
`COVERAGE.md`. It does not add a paragraph.

## Names

Name a new function and its `allure.step` with the words a person uses
for that control. The message field is the chat input, not the composer:
`add_payment_request_to_chat_input`, step `Add a payment request in the
chat input`.

Leave internal words out of new names and steps: composer, delegate,
adaptor, store, a QML type. A term defined in `CONTEXT.md` is written
as it is there. Call an existing method by the name it already has; do
not rename the suite to match.

## Layers

- `tests/` — the scenario: fixture, `allure.step`, `assert` of what the
  user sees. No locators, no `.object`, no `driver`.
- `helpers/` — a sequence a second test needs. Name it `assert_*` when it
  checks a shared visible result. A step used once stays a method on the
  screen.
- `gui/screens`, `gui/components` — one user action. A new popup is a
  `QObject` subclass, as
  `gui/components/messaging/payment_request_popup.py`.
- `gui/objects_map/<domain>_names.py` — locator dicts only. Shared window
  roots stay in `gui/objects_map/names.py`. A domain file imports those
  roots, as `messaging_names.py` does.
- `constants/` — data, not UI.

Keep the step style of the file you are editing (`allure.step`, or the
`step` alias from `allure_commons._allure`).

## Fixtures

From `fixtures/aut.py`:

- `main_screen` is the window with a `RandomUser` already logged in.
  Open screens from it.
- Onboarding and any screen before login use `main_window` without
  `main_screen`.
- Two apps use `multiple_instances` with `authorize_user_in_aut` and
  `switch_to_aut` from `helpers/multiple_instances_helper.py`.

Names and messages come from `RandomUser`, `RandomCommunity`, and
`scripts/utils/generators.py`.

## Where the file goes

- Every pull request: `tests/critical_tests_prs/` with
  `@pytest.mark.critical` and the domain marker, and only when a failure
  must block the PR. The critical set stays the size `COVERAGE.md`
  describes.
- Nightly: `tests/<domain>/` with the marker from `pytest.ini`
  (`messaging`, `threads`, `wallet`, and the others listed there).
  Nightly scenarios carry no `critical` mark.
- `@pytest.mark.spec('SC-…')` only for a known requirement id, one marker
  per id.
- Keycard: `@pytest.mark.keycard` and the in-app simulator.
- Wallet sends use a public testnet. When the scenario ends on an open
  form, leave it unsigned.

## Locators

A locator is a dict, matched as `driver/lookup.py` describes:

```python
{"container": statusDesktop_mainWindow, "objectName": "chatViewComponent",
 "type": "ChatView", "visible": True}
```

`objectName` is the one in production QML. When the control has none, add
`objectName` there. Match that name, not the `qsTr` text, and drive the
control through the screen method. `re.compile` is for a dynamic name.
`unnamed`, `occurrence`, and `text` are for a control that has no
`objectName`.

Wait with `wait_until_appears` or `driver.wait_until` and a timeout from
`configs/timeouts.py`. New waits poll that way. When a lookup misses, set
`E2E_LOOKUP_LOG` to a file; each line shows how many objects each rule
left.

## COVERAGE.md

Edit `test/e2e/COVERAGE.md` only when the e2e suite changes. An added
step edits the existing line. A new test adds one paragraph in the same
section: what the user sees, and which run covers it (critical, smoke,
nightly). A check that stayed in Nim, QML, or status-go gets no line.

## Shape

Same shape as `tests/critical_tests_prs/test_self_chat.py` and
`test_request_payment_in_chat.py`. Abridged:

```python
import pytest
from allure_commons._allure import step

from gui.screens.messages import ChatView
from scripts.utils.generators import random_text_message


@pytest.mark.critical
@pytest.mark.messaging
def test_self_chat_round_trip(main_screen, user_account):
    text = random_text_message()

    with step('Send a note to the own profile'):
        messages = main_screen.left_panel.open_messages_screen()
        messages.group_chat.send_message_to_group_chat(text)
        assert ChatView().find_message_by_text(text, 0)
```

The assert is the note sitting in the chat.

## Run one test locally

From `test/e2e`, with the venv active. Setup and the app path are in
`test/e2e/README.md`. A local pass does not finish the task.

```bash
pytest tests/critical_tests_prs/test_self_chat.py -v --maxfail=1
```

## Prove it on the PR build

A new or changed test is unfinished until `e2e manual` is green on the
latest CI packages of that same PR. The pull request job runs
`-m critical` only, so any other test stays unseen until nightly.

Workflow: `.github/workflows/e2e-manual.yml`. `branch` is the PR branch,
so the run checks out these tests. `artefact` is the exact name of a
current package from this PR, `Status-pr<N>-<sha7>-linux-x86_64.tar.gz`,
the Windows `.7z`, and the macOS `.dmg`. Read the names from the PR
comment that starts with `CI builds`, or from the artifacts of the latest
successful CI run on this head. The package must contain the app change
the test drives. Wait for that CI when it is still running. The `.exe`
installer is not a test build. A keycard test uses the keycard package
and `-f marker=keycard`.

`test` is the path of the new or changed test. An empty `test` runs the
whole suite.

```bash
gh workflow run "e2e manual" --ref "$BRANCH" \
  -f artefact="Status-pr1400-abc1234-linux-x86_64.tar.gz" \
  -f branch="$BRANCH" \
  -f test="tests/messaging/test_example.py"
```

Repeat for the latest Windows and macOS packages of this PR. Watch each
run. A red run is fixed and started again. The test is not reported as
working before all three are green.
