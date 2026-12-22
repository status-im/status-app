"""Device-free checks for the Android nightly: which APK it tests and how it calls the lane."""

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest
import yaml

pytestmark = pytest.mark.component

ROOT = Path(__file__).resolve().parents[3]
WORKFLOW = ROOT / ".github" / "workflows" / "e2e-nightly-android.yml"
SHA = "0123456789abcdef" * 2 + "01234567"
OLDER_SHA = "f" * 40
RUN = {
    "id": 42,
    "head_sha": SHA,
    "created_at": "2026-12-03T00:00:00Z",
    "html_url": "https://github.com/o/r/actions/runs/42",
    "head_branch": "master",
    "event": "push",
    "path": ".github/workflows/ci-android.yml",
}
OLDER_RUN = {**RUN, "id": 41, "head_sha": OLDER_SHA, "html_url": "https://github.com/o/r/actions/runs/41"}
# 2026-12-03T03:00:00Z
NOW = "1796266800"
APK = "Status-master-0123456-android-arm64.apk"
JOB_URL = "https://github.com/o/r/actions/runs/42/job/7"


@pytest.fixture(scope="module")
def workflow():
    return yaml.safe_load(WORKFLOW.read_text())


def find_step(workflow):
    return next(step["run"] for step in workflow["jobs"]["apk"]["steps"] if step.get("name") == "Find the APK")


def fake_gh(tmp_path, responses):
    """A gh on PATH that answers each API path with canned JSON and applies --jq with jq."""
    data = tmp_path / "responses.json"
    data.write_text(json.dumps(responses))
    calls = tmp_path / "calls"
    script = tmp_path / "bin" / "gh"
    script.parent.mkdir()
    script.write_text(
        "#!/usr/bin/env python3\n"
        "import json, subprocess, sys\n"
        f"responses = json.load(open({str(data)!r}))\n"
        "args = sys.argv[1:]\n"
        "path = args[1]\n"
        "jq = args[args.index('--jq') + 1]\n"
        f"open({str(calls)!r}, 'a').write(path + '\\n')\n"
        "base, _, query = path.partition('?')\n"
        "body = responses.get(base)\n"
        "if body is None:\n"
        "    sys.exit('no canned answer for ' + path)\n"
        "if base.endswith('/artifacts'):\n"
        "    names = [p[5:] for p in query.split('&') if p.startswith('name=')]\n"
        "    body = {'artifacts': [a for a in body['artifacts'] if a['name'] in names]}\n"
        "if base.endswith('/jobs') and 'filter=all' not in query:\n"
        "    newest = max((j['run_attempt'] for j in body['jobs']), default=0)\n"
        "    body = {'jobs': [j for j in body['jobs'] if j['run_attempt'] == newest]}\n"
        "sys.exit(subprocess.run(['jq', '-r', jq], input=json.dumps(body), text=True).returncode)\n"
    )
    script.chmod(0o755)
    return script.parent, calls


def run_find(tmp_path, workflow, responses, run_id_input=""):
    bin_dir, calls = fake_gh(tmp_path, responses)
    if not shutil.which("jq", path=f"{bin_dir}:{os.defpath}:/usr/bin:/bin"):
        pytest.fail("jq is required: the workflow step pipes every gh call through it")
    output = tmp_path / "output"
    summary = tmp_path / "summary"
    output.touch()
    summary.touch()
    result = subprocess.run(
        ["bash", "--noprofile", "--norc", "-eo", "pipefail", "-c", find_step(workflow)],
        cwd=ROOT,
        env={
            "PATH": f"{bin_dir}:{os.defpath}:/usr/bin:/bin",
            "GITHUB_OUTPUT": str(output),
            "GITHUB_STEP_SUMMARY": str(summary),
            "GITHUB_REPOSITORY": "o/r",
            "RUN_ID_INPUT": run_id_input,
            "NOW": NOW,
        },
        capture_output=True,
        text=True,
        check=False,
    )
    called = calls.read_text().splitlines() if calls.exists() else []
    return result, dict(line.split("=", 1) for line in output.read_text().splitlines()), summary.read_text(), called


def android(conclusion, attempt=1):
    return {"name": "android", "conclusion": conclusion, "run_attempt": attempt, "html_url": JOB_URL}


def answers(runs=(RUN, OLDER_RUN), jobs=None, artifacts=None):
    if jobs is None:
        jobs = [{"name": "linux", "conclusion": "failure", "run_attempt": 1, "html_url": "l"}, android("success")]
    if artifacts is None:
        artifacts = [
            {"id": 6, "name": "Status-master-0123456-linux-x86_64.tar.gz", "expired": False},
            {"id": 7, "name": APK, "expired": False},
        ]
    canned = {"repos/o/r/actions/workflows/ci-android.yml/runs": {"workflow_runs": list(runs)}}
    for run in runs:
        apk = f"Status-master-{run['head_sha'][:7]}-android-arm64.apk"
        canned[f"repos/o/r/actions/runs/{run['id']}"] = run
        canned[f"repos/o/r/actions/runs/{run['id']}/jobs"] = {"jobs": jobs}
        canned[f"repos/o/r/actions/runs/{run['id']}/artifacts"] = {
            "artifacts": [{**a, "name": apk if a["name"] == APK else a["name"]} for a in artifacts]
        }
    return canned


def test_the_newest_master_run_is_chosen_whatever_other_jobs_did(tmp_path, workflow):
    result, outputs, summary, called = run_find(tmp_path, workflow, answers())
    assert result.returncode == 0, result.stdout + result.stderr
    assert outputs == {"run-id": "42", "sha": SHA, "name": APK}
    assert "built 3 h before" in summary
    assert "branch=master&event=push&status=completed&per_page=1" in called[0]
    assert "filter=all" in called[1]
    assert f"artifacts?name={APK}&" in called[2]


def test_a_rerun_without_android_still_finds_its_build(tmp_path, workflow):
    jobs = [{"name": "linux", "conclusion": "success", "run_attempt": 2, "html_url": "l"}, android("success", 1)]
    result, outputs, _, called = run_find(tmp_path, workflow, answers(jobs=jobs))
    assert result.returncode == 0, result.stdout + result.stderr
    assert outputs["name"] == APK
    assert "filter=all" in called[1]


def test_the_newest_android_attempt_decides(tmp_path, workflow):
    jobs = [android("success", 1), android("failure", 2)]
    result, outputs, summary, _ = run_find(tmp_path, workflow, answers(jobs=jobs))
    assert result.returncode == 1
    assert not outputs
    assert "ended 'failure'" in summary


@pytest.mark.parametrize("conclusion", ["failure", "cancelled", "skipped"])
def test_a_failed_android_build_is_not_tested(tmp_path, workflow, conclusion):
    result, outputs, summary, _ = run_find(tmp_path, workflow, answers(jobs=[android(conclusion)]))
    assert result.returncode == 1
    assert not outputs
    assert f"NOT RUN: CI's Android build on this commit ended '{conclusion}'" in summary
    assert JOB_URL in summary
    assert "no APK to test" in result.stdout


def test_a_run_without_an_android_job_links_the_run(tmp_path, workflow):
    result, outputs, summary, _ = run_find(tmp_path, workflow, answers(jobs=[]))
    assert result.returncode == 1
    assert not outputs
    assert f"ended 'missing'.** {RUN['html_url']}" in summary


@pytest.mark.parametrize(
    "artifacts",
    [
        [],
        [{"id": 7, "name": APK, "expired": True}],
        [{"id": 6, "name": "Status-master-0123456-linux-x86_64.tar.gz", "expired": False}],
    ],
    ids=["none", "expired", "only another build"],
)
def test_a_missing_or_expired_apk(tmp_path, workflow, artifacts):
    result, outputs, summary, _ = run_find(tmp_path, workflow, answers(artifacts=artifacts))
    assert result.returncode == 1
    assert not outputs
    assert "expired or is missing" in summary


def test_no_completed_run(tmp_path, workflow):
    result, outputs, _, _ = run_find(tmp_path, workflow, answers(runs=()))
    assert result.returncode == 1
    assert not outputs
    assert "No completed CI android run" in result.stdout


def test_an_older_run_chosen_by_hand(tmp_path, workflow):
    result, outputs, _, called = run_find(tmp_path, workflow, answers(), run_id_input="41")
    assert result.returncode == 0, result.stdout + result.stderr
    assert outputs == {"run-id": "41", "sha": OLDER_SHA, "name": "Status-master-fffffff-android-arm64.apk"}
    assert called[0] == "repos/o/r/actions/runs/41"


@pytest.mark.parametrize(
    ("field", "value"),
    [("head_branch", "feature"), ("event", "pull_request"), ("path", ".github/workflows/e2e.yml")],
)
def test_a_run_chosen_by_hand_must_be_ci_on_master(tmp_path, workflow, field, value):
    responses = answers(runs=({**RUN, field: value},))
    result, outputs, _, called = run_find(tmp_path, workflow, responses, run_id_input="42")
    assert result.returncode == 1
    assert not outputs
    assert "is not a CI android (ci-android.yml) run of a push to master" in result.stdout
    assert called == ["repos/o/r/actions/runs/42"]


@pytest.mark.parametrize("run_id", ["abc", "42; rm -rf /", "-1"])
def test_a_bad_run_id(tmp_path, workflow, run_id):
    result, outputs, _, called = run_find(tmp_path, workflow, answers(), run_id_input=run_id)
    assert result.returncode == 1
    assert not outputs
    assert not called
    assert "ci-run-id must be a run number" in result.stdout


def test_the_gate_gets_the_apk_and_must_run(workflow):
    job = workflow["jobs"]["gate"]
    assert job["uses"] == "./.github/workflows/e2e-android.yml"
    assert job["with"] == {
        "apk-artifact": "${{ needs.apk.outputs.artifact }}",
        "apk-producer-sha": "${{ needs.apk.outputs.producer-sha }}",
        "selection": "gate",
        "require-credentials": True,
    }
    assert job["secrets"] == {
        name: f"${{{{ secrets.{name} }}}}"
        for name in ("BROWSERSTACK_USERNAME", "BROWSERSTACK_ACCESS_KEY", "BROWSERSTACK_USERNAME_2", "BROWSERSTACK_ACCESS_KEY_2")
    }
    assert workflow["jobs"]["apk"]["outputs"] == {
        "artifact": "${{ steps.upload.outputs.artifact }}",
        "producer-sha": "${{ steps.find.outputs.sha }}",
    }


def test_the_schedule_does_not_run_on_forks(workflow):
    assert workflow["jobs"]["apk"]["if"] == (
        "github.event_name != 'schedule' || github.repository == 'status-im/status-app'"
    )


def test_the_desktop_nightly_has_no_android(workflow):
    desktop = (WORKFLOW.parent / "e2e-nightly.yml").read_text()
    assert "android" not in desktop.lower()
    assert workflow["concurrency"]["group"] == "e2e-nightly-android"
    assert yaml.safe_load(desktop)["concurrency"]["group"] == "e2e-nightly-${{ github.ref }}"
