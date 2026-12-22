#!/usr/bin/env python3
"""Group nightly UI failures, reusing one issue and deduplicating run attempts."""

from datetime import datetime, timezone
import hashlib
import html
import json
import os
from pathlib import Path
import urllib.request
import xml.etree.ElementTree as ET

TITLE_PREFIX = "[Status UI tests using Logos Delivery nightly] - Failing tests"
ASSIGNEES = ["Ivansete-status"]


class GitHub:
    def __init__(self, repository, token):
        self.api = f"https://api.github.com/repos/{repository}"
        self.token = token

    def request(self, method, path, payload=None):
        request = urllib.request.Request(
            self.api + path, method=method,
            data=None if payload is None else json.dumps(payload).encode(),
            headers={"Authorization": f"Bearer {self.token}", "Accept": "application/vnd.github+json",
                     "Content-Type": "application/json", "X-GitHub-Api-Version": "2022-11-28"},
        )
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)

    def pages(self, path):
        separator = "&" if "?" in path else "?"
        page = 1
        while True:
            items = self.request("GET", f"{path}{separator}per_page=100&page={page}")
            yield from items
            if len(items) < 100:
                return
            page += 1

    def publish(self, marker, title, body):
        for issue in self.pages("/issues?state=open&sort=created&direction=asc"):
            if "pull_request" in issue or TITLE_PREFIX not in issue.get("title", ""):
                continue
            if marker in (issue.get("body") or ""):
                return "existing", issue["html_url"]
            for comment in self.pages(f"/issues/{issue['number']}/comments"):
                if marker in (comment.get("body") or ""):
                    return "existing", issue["html_url"]
            self.request("POST", f"/issues/{issue['number']}/comments", {
                "body": "Failures were detected on a newer run as well.\n\n" + body,
            })
            return "commented", issue["html_url"]
        issue = self.request("POST", "/issues", {"title": title, "body": body, "assignees": ASSIGNEES})
        if not set(ASSIGNEES).issubset({user["login"] for user in issue.get("assignees", [])}):
            print("::warning::GitHub did not assign the requested user; check " + issue["html_url"])
        return "created", issue["html_url"]


def failures_in(results):
    failures = {}
    for report in sorted(results.rglob("junit.xml")):
        for case in ET.parse(report).getroot().iter("testcase"):
            # Rerun failures and skipped tests are not final failures.
            for error in [*case.findall("failure"), *case.findall("error")]:
                failure = {
                    "test": f"{case.get('classname', '')}::{case.get('name', '')}",
                    "kind": error.tag,
                    "message": error.get("message") or (error.text or "").strip() or "No error message",
                    "details": (error.text or "").strip(),
                }
                failures[tuple(failure.values())] = failure
    return sorted(failures.values(), key=lambda item: (item["message"], item["test"]))


def failure_details(failures):
    groups = {}
    for failure in failures:
        groups.setdefault((failure["kind"], failure["message"]), []).append(failure)
    sections = []
    for (kind, message), cases in groups.items():
        names = "\n".join(f"- <code>{html.escape(case['test'])}</code>" for case in cases)
        sections.append(
            f"### {kind.capitalize()} ({len(cases)} affected tests)\n\n"
            f"<pre>{html.escape(message)}</pre>\n\n{names}\n\n"
            "<details><summary>Example traceback</summary>\n\n"
            f"<pre>{html.escape(cases[0]['details'][:2000])}</pre>\n\n</details>"
        )
    return "\n\n".join(sections)


def write_test_summary(results, failures, env):
    if not env.get("GITHUB_STEP_SUMMARY"):
        return
    cases = []
    for path in sorted(results.rglob("junit.xml")):
        try:
            cases.extend(ET.parse(path).getroot().iter("testcase"))
        except ET.ParseError:
            continue
    lines = ["## Logos Delivery nightly UI tests", ""]
    if cases:
        skipped = sum(case.find("skipped") is not None for case in cases)
        failed = sum(case.find("failure") is not None or case.find("error") is not None for case in cases)
        duration = 0.0
        for case in cases:
            try:
                duration += float(case.get("time", "0"))
            except ValueError:
                pass
        lines += [
            "| Total | Passed | Failed / errors | Skipped | Duration |",
            "| ---: | ---: | ---: | ---: | ---: |",
            f"| {len(cases)} | {len(cases) - failed - skipped} | {failed} | {skipped} | {duration:.1f}s |", "",
        ]
        if failures:
            lines += [failure_details(failures[:20]), ""]
            if len(failures) > 20:
                lines += ["Showing the first 20 failures; full details are in the report artifact.", ""]
    else:
        lines += ["No complete JUnit results were produced. Check the setup/test logs.", ""]
    with Path(env["GITHUB_STEP_SUMMARY"]).open("a") as summary:
        summary.write("\n".join(lines) + "\n")


def report(results, env=os.environ):
    summary = {"action": "error", "issue_url": None}
    try:
        run_url = (f"{env.get('GITHUB_SERVER_URL', 'https://github.com')}/{env['GITHUB_REPOSITORY']}"
                   f"/actions/runs/{env['GITHUB_RUN_ID']}/attempts/{env.get('GITHUB_RUN_ATTEMPT', '1')}")
        app_url = (f"{env.get('GITHUB_SERVER_URL', 'https://github.com')}/{env['GITHUB_REPOSITORY']}"
                   f"/actions/runs/{env['APP_RUN_ID']}") if env.get("APP_RUN_ID") else "not selected"
        try:
            failures = failures_in(results)
        except ET.ParseError:
            # A hard timeout can leave an incomplete XML file. Treat it as
            # missing results rather than losing the interruption report.
            failures = []
            summary["junit_error"] = "JUnit was incomplete or malformed; inspect the run logs."
        write_test_summary(results, failures, env)
        failed = (env.get("RESOLVE_RESULT") != "success" or env.get("TEST_RESULT") != "success"
                  or bool(summary.get("junit_error")))
        if not failures and not failed:
            summary["action"] = "no-failures"
            return summary
        release = next(results.rglob("release.txt"), None)
        provenance = release.read_text() if release else "Nightly node release details were not recorded."
        marker = f"<!-- logos-delivery-nightly:run:{hashlib.sha256(run_url.encode()).hexdigest()} -->"
        title = f"{TITLE_PREFIX} {datetime.now(timezone.utc):%d.%m.%Y}"
        body = (
            "Failures observed while testing the local Logos Delivery nightly fleet. "
            "These results alone do not establish that Delivery caused a regression.\n\n"
            f"{marker}\n\nActions run (logs and artifacts): {run_url}\n\n"
            f"App build run: {app_url}\n\n"
            f"App package: `{env.get('APP_ARTEFACT', '')}`\n\n"
            f"App commit: `{env.get('APP_SHA', '')}`\n\n"
            f"Test commit: `{env.get('GITHUB_SHA', '')}`\n\n"
            "App messaging backend: `logos-delivery`\n\n"
            f"Delivery node release:\n<pre>{html.escape(provenance)}</pre>\n\n"
            f"Package selection: {env.get('RESOLVE_RESULT')}; tests: {env.get('TEST_RESULT')}\n\n"
            + (summary["junit_error"] + "\n\n" if summary.get("junit_error") else "")
            + (failure_details(failures) if failures else
               "### Setup failure or interruption\n\nThe run failed or timed out without recorded test failures. "
               "Inspect the Actions logs and artifacts linked above.\n")
        )
        if len(body) > 60000:
            body = body[:59000] + f"\n\nTruncated. Full results are in the test artifacts: {run_url}\n"
        action, url = GitHub(env["GITHUB_REPOSITORY"], env["GH_TOKEN"]).publish(marker, title, body)
        summary.update(action=action, issue_url=url)
        return summary
    finally:
        if env.get("GITHUB_STEP_SUMMARY"):
            with Path(env["GITHUB_STEP_SUMMARY"]).open("a") as step:
                step.write(f"Delivery nightly reporting: **{summary['action']}**\n\n")
                if summary.get("issue_url"):
                    step.write(summary["issue_url"] + "\n")


if __name__ == "__main__":
    print(json.dumps(report(Path("delivery-results")), indent=2))
