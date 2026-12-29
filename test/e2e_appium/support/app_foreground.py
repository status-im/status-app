"""Whether Status is the app on screen, and how to bring it back."""

from __future__ import annotations

import time
import xml.etree.ElementTree as ET

from config.logging_config import get_logger
from support.exceptions import is_session_fatal
from support.gestures import Gestures
from support.platform import is_ios

logger = get_logger("app_foreground")

# Used when the session's capabilities do not name the app package.
STATUS_PACKAGE_PREFIX = "app.status.mobile"

STATUS_LEFT_FOREGROUND = "Status left the foreground"
OPEN_THREAD_BEFORE = "before opening a thread"
OPEN_THREAD_WHILE = "while opening a thread"


def status_left_foreground(when: str) -> str:
    """``Status left the foreground`` plus a flow-specific suffix."""
    return f"{STATUS_LEFT_FOREGROUND} {when}"


STATUS_LEFT_FOREGROUND_BEFORE_OPEN_THREAD = status_left_foreground(OPEN_THREAD_BEFORE)
STATUS_LEFT_FOREGROUND_WHILE_OPENING_THREAD = status_left_foreground(OPEN_THREAD_WHILE)
_ACTIVATE_SETTLE_SECONDS = 1.0
_WAKE_SETTLE_SECONDS = 0.5
_MAX_WAKES = 3


def app_package(driver) -> str:
    """The Status package (Android) or bundle id (iOS) from capabilities."""
    caps = getattr(driver, "capabilities", None) or {}
    return (
        caps.get("appium:appPackage")
        or caps.get("appPackage")
        or caps.get("appium:bundleId")
        or caps.get("bundleId")
        or ""
    )


def foreground_package(driver) -> str:
    """The package currently on screen. Empty when it cannot be read."""
    if is_ios(driver):
        return app_package(driver)
    try:
        package = getattr(driver, "current_package", None) or ""
        if package:
            return package
    except Exception as exc:
        if is_session_fatal(exc):
            raise
        logger.debug("current_package unavailable: %s", exc)
    return _package_from_page_source(driver)


def status_in_front(driver) -> bool:
    """True when Status is the foreground app. Always True on iOS."""
    if is_ios(driver):
        return True
    current = foreground_package(driver)
    expected = app_package(driver)
    if expected:
        return current == expected
    return current.startswith(STATUS_PACKAGE_PREFIX)


def app_tree_closed(driver) -> bool:
    """True when Status is in front but none of its QML items are in the tree.

    A screen from another package (the launcher, a system dialog) or an
    unreadable page is not closed.
    """
    if is_ios(driver):
        return False
    try:
        root = ET.fromstring(driver.page_source.encode("utf-8"))
    except Exception as exc:
        if is_session_fatal(exc):
            raise
        logger.warning("Could not read the page source to check the app's tree: %s", exc)
        return False
    package = app_package(driver)
    app_window = False
    for node in root.iter():
        node_package = node.get("package") or ""
        if not ((node_package == package) if package else node_package.startswith(STATUS_PACKAGE_PREFIX)):
            continue
        app_window = True
        resource_id = node.get("resource-id") or ""
        if resource_id and not resource_id.startswith("android:id/"):
            return False
        if "[tid:" in (node.get("content-desc") or ""):
            return False
    return app_window


def status_unavailable_reason(driver) -> str | None:
    """Why Status cannot be used: a crash, or another app in front. None if OK."""
    from support.android_logcat import status_crash_reason

    crash = status_crash_reason(driver)
    if crash:
        return crash
    if not status_in_front(driver):
        package = foreground_package(driver) or "unknown"
        return f"{STATUS_LEFT_FOREGROUND} (current_package={package})"
    return None


def restore_status(driver) -> bool:
    """Bring Status back to the foreground and wake an empty Qt tree.

    Does not send BACK. Returns whether Status is in front afterwards.
    """
    if is_ios(driver):
        return True
    package = app_package(driver) or STATUS_PACKAGE_PREFIX
    if not status_in_front(driver):
        logger.warning(
            "Status is not in front (package=%s); activating %s",
            foreground_package(driver) or "unknown",
            package,
        )
        try:
            driver.activate_app(package)
        except Exception as exc:
            if is_session_fatal(exc):
                raise
            logger.warning("activate_app(%s) failed: %s", package, exc)
            return False
        time.sleep(_ACTIVATE_SETTLE_SECONDS)
    if not status_in_front(driver):
        return False
    wakes = 0
    while wakes < _MAX_WAKES and app_tree_closed(driver):
        wakes += 1
        tapped = Gestures(driver).activation_tap()
        logger.info(
            "Wake tap %d of %d on a closed Status tree: %s",
            wakes,
            _MAX_WAKES,
            "made" if tapped else "failed",
        )
        time.sleep(_WAKE_SETTLE_SECONDS)
    return status_in_front(driver)


def _package_from_page_source(driver) -> str:
    try:
        root = ET.fromstring(driver.page_source.encode("utf-8"))
    except Exception as exc:
        if is_session_fatal(exc):
            raise
        return ""
    for node in root.iter():
        package = node.get("package") or ""
        if package:
            return package
    return ""
