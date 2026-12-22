import os
import xml.etree.ElementTree as ET
from pathlib import Path

summary = Path(os.environ["GITHUB_STEP_SUMMARY"])
path = Path(__file__).resolve().parents[2] / "junit.xml"


def md_cell(text):
    return text.replace("|", "\\|").replace("<", "&lt;").replace(">", "&gt;")[:300]


def workflow_escape(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def error_annotation(test, message):
    title = workflow_escape(test).replace(":", "%3A").replace(",", "%2C")
    return f"::error title={title}::{workflow_escape(message)}"


if not path.is_file():
    summary.write_text("No junit report.\n")
    raise SystemExit

rows = []
for case in ET.parse(path).getroot().iter("testcase"):
    failed = case.find("failure")
    if failed is None:
        failed = case.find("error")
    if failed is None:
        continue
    name = case.get("classname", "") + "::" + case.get("name", "")
    text = (failed.get("message") or failed.text or "").strip().splitlines()
    rows.append((name, text[0] if text else ""))

if not rows:
    summary.write_text("No failed tests.\n")
    raise SystemExit

lines = [f"## E2E: {len(rows)} failed", "", "| Test | Error |", "| --- | --- |"]
for name, line in rows:
    lines.append(f"| `{md_cell(name)}` | {md_cell(line)} |")
    print(error_annotation(name, line))
summary.write_text("\n".join(lines) + "\n")