#!/usr/bin/env python3
"""Find a retained Linux package from the desktop nightly workflow on master."""

import json
import os
from pathlib import Path
import re
import subprocess


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", path], text=True))


def resolve(repository, run_id=""):
    base = f"repos/{repository}/actions"
    workflow = api(f"{base}/workflows/e2e-nightly.yml")
    if run_id:
        if not run_id.isdecimal():
            raise ValueError("The app run ID must be a number")
        runs = [api(f"{base}/runs/{run_id}")]
    else:
        # Do not require overall success: the Linux package can exist when
        # another platform, or the baseline tests, failed.
        runs = api(f"{base}/workflows/{workflow['id']}/runs?branch=master&status=completed&per_page=30")["workflow_runs"]
    for run in runs:
        if (run["workflow_id"] != workflow["id"] or run["head_branch"] != "master"
                or run["status"] != "completed"):
            if run_id:
                raise ValueError("Select a completed e2e nightly run on master")
            continue
        artifacts = api(f"{base}/runs/{run['id']}/artifacts?per_page=100")["artifacts"]
        expected = f"Status-master-{run['head_sha'][:7]}-linux-x86_64.tar.gz"
        for artifact in artifacts:
            if artifact["name"] == expected and not artifact["expired"]:
                return {"run-id": str(run["id"]), "artefact": expected, "app-sha": run["head_sha"]}
    raise ValueError("No retained Linux package in the selected/latest 30 completed desktop nightly runs")


def main():
    selected = resolve(os.environ["GITHUB_REPOSITORY"], os.environ.get("APP_RUN_ID", ""))
    # Only GitHub's numeric IDs, SHA and our exact artifact name reach outputs.
    if not re.fullmatch(r"[0-9a-f]{40}", selected["app-sha"]):
        raise ValueError("Invalid app commit SHA")
    with Path(os.environ["GITHUB_OUTPUT"]).open("a") as output:
        output.write("".join(f"{key}={value}\n" for key, value in selected.items()))
    with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a") as summary:
        url = f"{os.environ.get('GITHUB_SERVER_URL', 'https://github.com')}/{os.environ['GITHUB_REPOSITORY']}"
        summary.write(f"App package: `{selected['artefact']}`\n\nApp run: {url}/actions/runs/{selected['run-id']}\n")
    print(json.dumps(selected, indent=2))


if __name__ == "__main__":
    main()
