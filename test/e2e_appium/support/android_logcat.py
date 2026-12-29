"""Android logcat helpers for crash detection and failure dumps."""

from __future__ import annotations

import re

from config.logging_config import get_logger
from support.app_foreground import app_package
from support.exceptions import is_session_fatal
from support.platform import is_ios

logger = get_logger("android_logcat")

_LOGCAT_CACHE_ATTR = "_e2e_appium_logcat_cache"

_FATAL_SIGNAL = re.compile(
    r"(?:Fatal signal|handler for signal)\s+\d+"
    r"|signal \d+ \(SIG[A-Z]+\)"
    r"|\bSIG(?:SEGV|ABRT|BUS|ILL|FPE)\b"
)
_QML_SIGNATURE = "Cannot find member data"


def fetch_logcat_entries(driver) -> list:
    """Logcat entries for this session, including ones already consumed."""
    if is_ios(driver):
        return []
    cached = list(getattr(driver, _LOGCAT_CACHE_ATTR, None) or [])
    try:
        log_types = set(getattr(driver, "log_types", []) or [])
    except Exception as exc:
        if is_session_fatal(exc):
            raise
        log_types = set()
    if log_types and "logcat" not in log_types:
        return cached
    try:
        entries = driver.get_log("logcat") or []
    except Exception as exc:
        if is_session_fatal(exc):
            raise
        logger.debug("Could not read logcat: %s", exc)
        return cached
    if entries:
        cached = cached + list(entries)
        setattr(driver, _LOGCAT_CACHE_ATTR, cached)
    return cached


def keep_logcat_entry(entry) -> bool:
    """False for the Qt A11Y flood that fills the 10k-line Appium buffer."""
    message = _entry_message(entry)
    return not ("Qt A11Y" in message and "empty contentDescription" in message)


def filtered_logcat_entries(driver) -> list:
    """Cached logcat with Qt A11Y noise removed."""
    return [entry for entry in fetch_logcat_entries(driver) if keep_logcat_entry(entry)]


def format_logcat_entry(entry) -> str:
    if isinstance(entry, dict):
        timestamp = entry.get("timestamp") or entry.get("time") or ""
        level = entry.get("level") or ""
        message = entry.get("message") or ""
        return f"{timestamp}\t{level}\t{message}"
    return str(entry)


def status_crash_reason(driver) -> str | None:
    """A failure reason when Status died of a fatal signal, or None."""
    if is_ios(driver):
        return None
    entries = fetch_logcat_entries(driver)
    if not entries:
        return None
    package = app_package(driver)
    if not package:
        return None
    messages = [_entry_message(entry) for entry in entries]
    from support.app_foreground import status_in_front

    died, crashed = _status_crash_evidence(
        messages, package, status_in_front=status_in_front(driver)
    )
    if not died and not crashed:
        return None
    qml = [msg for msg in messages if _QML_SIGNATURE in msg][-6:]
    parts = ["Status crashed"]
    if crashed:
        parts.append(crashed[-1].strip())
    if died:
        parts.append(died[-1].strip())
    if qml:
        parts.append("QML warnings before the crash: " + " | ".join(qml))
    return "; ".join(parts)


def clear_logcat_cache(driver=None) -> None:
    """Drop cached logcat for ``driver``. Tests only; sessions end with the process."""
    if driver is None:
        return
    setattr(driver, _LOGCAT_CACHE_ATTR, [])


def _status_crash_evidence(
    messages: list[str], package: str, *, status_in_front: bool
) -> tuple[list[str], list[str]]:
    """Process-death and fatal-signal lines for the Status process under test."""
    died_re = re.compile(
        rf"Process\s+{re.escape(package)}\s+\(pid\s+(\d+)\)\s+has died"
    )
    start_re = re.compile(
        rf"Start proc\s+(\d+):{re.escape(package)}(?:/|\s|$)"
    )
    package_token = re.compile(rf"(?<![\w.]){re.escape(package)}(?![\w.])")

    last_start_at = -1
    last_death_at = -1
    died: list[str] = []
    death_pids: set[str] = set()
    for index, msg in enumerate(messages):
        if start_re.search(msg):
            last_start_at = index
        match = died_re.search(msg)
        if not match:
            continue
        died.append(msg)
        death_pids.add(match.group(1))
        last_death_at = index

    death_is_current = last_death_at >= 0 and last_death_at > last_start_at
    if not death_is_current:
        died = []
        death_pids = set()

    crashed: list[str] = []
    crash_pids: set[str] = set()
    for msg in messages:
        if not _FATAL_SIGNAL.search(msg):
            continue
        pids = _pids_in_message(msg)
        named = bool(package_token.search(msg))
        if named or (death_pids and pids & death_pids):
            crashed.append(msg)
            crash_pids |= pids

    if last_start_at > last_death_at:
        crashed = []
        crash_pids = set()
    elif crash_pids and death_pids and not (crash_pids & death_pids):
        crashed = [
            msg for msg in crashed
            if not _pids_in_message(msg) or (_pids_in_message(msg) & death_pids)
        ]

    if died and not crashed and status_in_front:
        died = []
    return died, crashed


def _pids_in_message(message: str) -> set[str]:
    pids: set[str] = set()
    for match in re.finditer(r"\((\d+)\):", message):
        pids.add(match.group(1))
    for match in re.finditer(r"\bpid\s+(\d+)\b", message):
        pids.add(match.group(1))
    return pids


def _entry_message(entry) -> str:
    if isinstance(entry, dict):
        return str(entry.get("message") or "")
    return str(entry)