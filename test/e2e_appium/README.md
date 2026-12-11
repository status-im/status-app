# E2E Testing Framework

Automated end-to-end testing for the Status mobile app using Appium, on BrowserStack or a local device.

## Quick Start

### 1. Setup
```bash
cd test/e2e_appium
pip install -r requirements.txt
```

### 2. Run on BrowserStack from GitHub Actions
See [GitHub Actions](#github-actions) below.

## A headless status-backend as a chat participant

`core/backend_peer.py` drives a headless `status-backend` through status-go's own
test client, as a chat participant that is not a phone. It runs as a container
the client starts and stops, from an image named after the status-go commit this
checkout vendors; `core/peer_containers.py` refuses an image built from any other
commit. The tests marked `backend_peer` need only Docker: two peers exchange a
message on the real fleet, and five peers run side by side.

```bash
# from the repo root, with docker running
export STATUS_BACKEND_DOCKER_PROJECT=peer-local
IMAGE=$(test/e2e_appium/scripts/peer_image.sh "$STATUS_BACKEND_DOCKER_PROJECT")

cd test/e2e_appium
pip install -r requirements.txt -r requirements-backend-peer.txt
STATUS_BACKEND_IMAGE="$IMAGE" pytest -m backend_peer tests
```

The first build takes several minutes; after that the image is already on the
host and the script only looks it up. Without `STATUS_BACKEND_IMAGE` the tests
are skipped. On Docker Desktop the script finds the daemon through the docker
context but the test client reads only `DOCKER_HOST`, so set it first:

```bash
export DOCKER_HOST=$(docker context inspect -f '{{.Endpoints.docker.Host}}')
```

Peer container logs are written to `logs/backend_peer/` for CI artifact
collection. All peers created in one pytest process must use the same fleet
because the status-go client's `Config` is process-global.

## Test Selection

**By markers:**
```bash
pytest -m smoke          # Core functionality
pytest -m onboarding     # User registration flow
pytest -m critical       # Essential features
pytest -m performance    # Performance validation tests
```

**Specific tests:**
```bash
# Run onboarding tests with fixture
pytest tests/test_onboarding_flow.py::TestOnboardingFlow::test_complete_onboarding_flow_with_fixture

# (Legacy examples removed for v1)

# Run tests that depend on onboarding
pytest tests/test_onboarding_dependent_features.py
```

## Local Testing

```bash
# Setup local environment
python scripts/local_setup.py

# Run tests with local APK
export LOCAL_APP_PATH="/path/to/Status.apk"
pytest -m onboarding --env=local -v
```

## GitHub Actions

`.github/workflows/e2e-android.yml` runs the lane on BrowserStack with a
status-backend peer. It is advisory and QA-owned: do not make its check
required, because a run in a repository without BrowserStack secrets ends as
skipped (its summary says NOT RUN), unless its caller sets `require-credentials`.

**By hand:** Actions > E2E Android > Run workflow, with a `bs://` app id that a
user in the account's BrowserStack group uploaded. Pick a branch whose
`test/e2e_appium` matches the APK: an app id can be up to 30 days older or
newer than the branch, and the summary warns when the APK was not built from
the tested commit.

**From a workflow that built an APK:**

```yaml
e2e:
  needs: apk
  permissions:
    contents: read
    packages: read
  # A new push to the same pull request cancels its older e2e run.
  concurrency:
    group: e2e-android-pr-${{ github.event.pull_request.number || github.run_id }}
    cancel-in-progress: true
  uses: ./.github/workflows/e2e-android.yml
  with: { apk-artifact: <artifact with one APK>, apk-producer-sha: "${{ needs.apk.outputs.producer-sha }}", account: auto }
  secrets:
    BROWSERSTACK_USERNAME: ${{ secrets.BROWSERSTACK_USERNAME }}
    BROWSERSTACK_ACCESS_KEY: ${{ secrets.BROWSERSTACK_ACCESS_KEY }}
    BROWSERSTACK_USERNAME_2: ${{ secrets.BROWSERSTACK_USERNAME_2 }}
    BROWSERSTACK_ACCESS_KEY_2: ${{ secrets.BROWSERSTACK_ACCESS_KEY_2 }}
```

Pass the four secrets by name. `secrets: inherit` also works, but it hands
every secret of the repository to the called workflow.

The called jobs need `contents: read` and `packages: read`. A called workflow
cannot get more than its caller has, so a caller with narrower permissions
fails at startup.

Expose the output of `git rev-parse HEAD` from the build checkout as the
`apk` job's `producer-sha` output. On a pull request, the build checkout
can be the merge commit even if the APK name contains the PR head.
The tests and backend peer use the producer commit, and the run checks both
checkouts before it uploads the APK.

The APK must be built with `STATUSQ_TESTMODE=true`, or the e2e hooks are
compiled out. Release APKs cannot run the suite.

**On pull requests, opt in with a label.** The PR workflow that builds the APK
runs this one only when the PR has the `e2e-android` label:

```yaml
on:
  pull_request:
    types: [opened, synchronize, reopened, labeled]

concurrency:
  # A run for any other label gets a group of its own, so it cancels nothing.
  group: ${{ github.event.action == 'labeled' && github.event.label.name != 'e2e-android' && github.run_id || format('android-{0}', github.ref) }}
  cancel-in-progress: true

jobs:
  apk:
    # Any label sends a labeled event. Only this one needs a new build.
    if: github.event.action != 'labeled' || github.event.label.name == 'e2e-android'
    # builds the APK, exposes producer-sha, and uploads the artifact "apk"
  e2e:
    needs: apk
    if: contains(github.event.pull_request.labels.*.name, 'e2e-android')
    permissions:
      contents: read
      packages: read
    uses: ./.github/workflows/e2e-android.yml
    with: { apk-artifact: apk, apk-producer-sha: "${{ needs.apk.outputs.producer-sha }}", account: auto }
    secrets:
      BROWSERSTACK_USERNAME: ${{ secrets.BROWSERSTACK_USERNAME }}
      BROWSERSTACK_ACCESS_KEY: ${{ secrets.BROWSERSTACK_ACCESS_KEY }}
      BROWSERSTACK_USERNAME_2: ${{ secrets.BROWSERSTACK_USERNAME_2 }}
      BROWSERSTACK_ACCESS_KEY_2: ${{ secrets.BROWSERSTACK_ACCESS_KEY_2 }}
```

- Without the label, the e2e job is skipped and nothing reaches BrowserStack.
- Other labels skip every job and do not cancel a build in progress.
- Adding the label reruns the PR workflow, so the tests run against an APK
  built from that PR. Every later push runs them again until the label is
  removed.
- To get the same run without the label, start CI by hand on a branch:
  `gh workflow run ci-android.yml --ref <branch> -f e2e-android=true`. A manual run
  has no pull request number, so it uses account 1, or account 2 when only
  account 2 has secrets.
- PRs from forks get no secrets, so their run ends as NOT RUN.
- In a stack of PRs, put the label on the top PR only. It contains the
  changes of the PRs below it, and every labelled PR in the stack queues its
  own run after a rebase.
- Odd pull requests run on account 1 and even ones on account 2. Runs on
  the same account wait in a queue, one at a time.
- If the PR workflow sets `cancel-in-progress: true`, a push cancels the e2e
  run in progress along with the rest of that workflow. Its leftover
  BrowserStack sessions are still stopped.

**Inputs:** `selection` (`gate` or `smoke`), or `tests` (node ids under
`tests/`), or `markers` (an expression of marker names from `pytest.ini`);
`device` (Android ids from `config/environments/browserstack.yaml`); `workers`
(`auto` is 4 for the gate, which leaves one of the account's 5 sessions spare,
and 2 when multi-phone tests can be selected); `account` (`1`, `2` or `auto`).
The Android workflow excludes tests marked `ios` in all selection modes.

Separate node IDs with spaces. If an ID contains spaces, quote the whole ID.
For example, enter this in the `tests` field:

```text
'tests/test_message_visibility_guards.py::test_the_rect_rule[rect0-True-inside the list]'
```

**Accounts:** each BrowserStack account has its own 5 sessions, and an app
exists only on the account that uploaded it. A run with `app-id` must name
that account. With `apk-artifact` the run uploads the APK itself, so
`account: auto` can choose: odd pull requests on account 1, even ones on
account 2. `auto` uses the other account when the chosen one has no secrets,
and account 1 when there is no pull request number.

**Queueing:** one run per BrowserStack account per repository at a time. The
others wait in line (`queue: max`, up to 100) and none is cancelled by the
queue. GitHub starts them in the order they began to wait, but does not
guarantee that order. A calling workflow's own `cancel-in-progress` can still
cancel a run. Queues are per repository, so runs from two repositories on the
same account do not see each other.

**Secrets:** `BROWSERSTACK_USERNAME` and `BROWSERSTACK_ACCESS_KEY` for account
1, and the same names with `_2` for account 2. The wallet seed is not passed,
so `smoke` skips the wallet send test and the summary lists it as skipped.

**Peer image:** `.github/workflows/e2e-peer-image.yml` publishes
`ghcr.io/<owner>/status-app-e2e-peer:<status-go commit>` from the default
branch. An e2e run pulls it, or builds it (about 7 to 10 minutes) when the
vendored status-go has no published image yet or GHCR cannot be reached. A
built image is handed to the e2e job as an artifact kept for 4 days.

**Results:** the job summary names the APK, its upload date, the tested
commit and how far it is behind its base branch, every failed test with its
message, every test that passed only on a rerun and every skipped test with
its reason. Each failure is an error annotation. Reports, logs and screenshots are in the `e2e-android-reports-*`
artifact for 14 days.

**Nightly:** `.github/workflows/e2e-nightly-android.yml` runs `gate` at
01:30 UTC. It builds nothing: it takes the APK from the latest completed CI run
on master. If CI's Android build failed on that commit, the run fails with a
link to the build and runs no tests. It sets `require-credentials`, so a run
without BrowserStack credentials fails instead of ending as NOT RUN. The `apk`
job summary names the CI run, the commit and how old the APK is. To run it by
hand, optionally on an older CI run:
`gh workflow run e2e-nightly-android.yml -f ci-run-id=<run id>`.

## Onboarding Fixture

The framework includes a reusable onboarding fixture that eliminates code duplication:

```python
# Simple usage - fixture handles complete onboarding
def test_my_feature(self, onboarded_user):
    user_data = onboarded_user['user_data']
    assert onboarded_user['success']
    # Test your feature here

# Advanced usage with custom configuration  
@pytest.mark.onboarding_config(custom_display_name="MyUser")
def test_with_custom_onboarding(self, onboarded_user):
    assert onboarded_user['user_data']['display_name'] == "MyUser"
```

📖 **[Quick Guide: Using Onboarding Fixtures](docs/USING_ONBOARDING_FIXTURES.md)**  
📖 **[Complete Onboarding Fixture Documentation](docs/ONBOARDING_FIXTURE.md)**

## Environment Configuration

### For BrowserStack
```bash
export BROWSERSTACK_USERNAME=...
export BROWSERSTACK_ACCESS_KEY=...
export BROWSERSTACK_APP_ID=bs://...
pytest -m gate --env=browserstack
```

### For Local Testing
```bash
export LOCAL_APP_PATH="/path/to/Status.apk"
export CURRENT_TEST_ENVIRONMENT="local"
```

## Troubleshooting

**BrowserStack runs:**
- "not in BrowserStack account N's group": the app was deleted after 30 days or uploaded to another group. Upload it again.
- Many "message not visible" or login failures at once: check the summary's APK warning; the tests probably do not match the APK.
- "Re-run failed jobs" fails to download the peer image: the artifact expired after 4 days. Re-run all jobs.
- "incomplete" in the summary heading: the test step was cancelled. "error" with no failed tests: the step timed out, or pytest exited with an error outside the tests.

**Local Testing Issues:**
- Ensure Appium server running: `appium`
- Verify Android emulator running with correct device name
- Check LOCAL_APP_PATH points to valid APK file

## Framework Structure

```
test/e2e_appium/
├── tests/              # Test files
├── pages/              # Page object models
├── config/             # Configuration files
├── scripts/            # Automation and setup scripts
├── docs/               # Documentation
└── .github/actions/    # Reusable workflow actions
```

## Contributing

- **[Contributing Guide](CONTRIBUTING.md)** - Complete guide for new contributors
- **[Framework Architecture](docs/FRAMEWORK_ARCHITECTURE.md)** - Technical design and patterns
- **[Code Guidelines](docs/CODE_GUIDELINES.md)** - Coding standards and best practices

## Documentation

### Getting Started
- **[Quick Start Guide](docs/QUICK_START.md)** - 5-minute setup
- **[Local Setup Guide](docs/LOCAL_SETUP.md)** - Detailed development setup
- **[Environment Management](docs/ENVIRONMENT_MANAGEMENT.md)** - Configuration system

### Workflow & CI/CD
- **[Workflow Quick Reference](docs/WORKFLOW_QUICKREF.md)** - GitHub Actions reference
- **[GitHub Actions Guide](docs/github-actions.md)** - CI/CD workflows
- **[Test Reporting](docs/REPORTING_RESULTS.md)** - Understanding results

### Framework Usage
- **[Using Onboarding Fixtures](docs/USING_ONBOARDING_FIXTURES.md)** - Fixture patterns
- **[Onboarding Fixture Documentation](docs/ONBOARDING_FIXTURE.md)** - Detailed fixture guide
- **[Logging Guide](docs/LOGGING.md)** - Logging system

### Reference
- **[Framework Architecture](docs/FRAMEWORK_ARCHITECTURE.md)** - Technical architecture
- **[Code Guidelines](docs/CODE_GUIDELINES.md)** - Development standards 