"""tap_open_thread waits for the thread screen and notices Status leaving."""

import types
from unittest.mock import MagicMock

import pytest

from pages.messaging.thread_page import ThreadPage
from support.app_foreground import (
    STATUS_LEFT_FOREGROUND_BEFORE_OPEN_THREAD,
    STATUS_LEFT_FOREGROUND_WHILE_OPENING_THREAD,
)

pytestmark = [pytest.mark.gate, pytest.mark.component]

STATUS = "app.status.mobile.pr"
LAUNCHER = "com.google.android.apps.nexuslauncher"


class _Clock:
    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


class _Action:
    def __init__(self, x=40, displayed=True):
        self.rect = {"x": x, "y": 800, "width": 200, "height": 80}
        self._displayed = displayed

    def is_displayed(self):
        return self._displayed


def _page(monkeypatch, clock, package=STATUS, actions=None, arrived_after_taps=1):
    driver = MagicMock()
    driver.capabilities = {"platformName": "android", "appPackage": STATUS}
    driver.current_package = package
    driver.get_window_size.return_value = {"width": 1080, "height": 2400}
    driver.find_elements.side_effect = lambda *locator: list(actions or [])
    page = ThreadPage(driver)
    state = {"taps": 0, "arrived": False}

    def tap(element):
        state["taps"] += 1
        if state["taps"] >= arrived_after_taps:
            state["arrived"] = True
        return True

    monkeypatch.setattr(
        page,
        "is_new_thread_draft_open",
        lambda timeout=0.5: state["arrived"],
    )
    monkeypatch.setattr(page, "is_thread_open", lambda timeout=0.5: False)
    monkeypatch.setattr(page.gestures, "element_tap", tap)
    monkeypatch.setattr(
        "pages.messaging.thread_page.time",
        types.SimpleNamespace(monotonic=clock.monotonic, sleep=clock.sleep, time=clock.monotonic),
    )
    monkeypatch.setattr(
        "pages.messaging.thread_page.status_in_front",
        lambda drv: drv.current_package == STATUS,
    )
    return page, state


def test_tap_open_thread_waits_for_the_new_thread_composer(monkeypatch):
    clock = _Clock()
    page, state = _page(monkeypatch, clock, actions=[_Action()], arrived_after_taps=1)
    assert page.tap_open_thread(timeout=5) is True
    assert state["taps"] == 1


def test_tap_open_thread_ignores_an_offscreen_duplicate(monkeypatch):
    clock = _Clock()
    offscreen = _Action(x=2000)
    onscreen = _Action(x=40)
    page, state = _page(
        monkeypatch, clock, actions=[offscreen, onscreen], arrived_after_taps=1
    )
    tapped = []
    original = page.gestures.element_tap

    def record(element):
        tapped.append(element)
        return original(element)

    monkeypatch.setattr(page.gestures, "element_tap", record)
    assert page.tap_open_thread(timeout=5) is True
    assert tapped == [onscreen]


def test_tap_open_thread_retries_while_the_action_stays_on_screen(monkeypatch):
    clock = _Clock()
    page, state = _page(monkeypatch, clock, actions=[_Action()], arrived_after_taps=2)
    assert page.tap_open_thread(timeout=5) is True
    assert state["taps"] == 2


def test_tap_open_thread_fails_at_once_when_status_left(monkeypatch):
    clock = _Clock()
    page, state = _page(
        monkeypatch, clock, package=LAUNCHER, actions=[_Action()], arrived_after_taps=1
    )
    assert page.tap_open_thread(timeout=5) is False
    assert page.open_thread_step_message() == STATUS_LEFT_FOREGROUND_BEFORE_OPEN_THREAD
    assert state["taps"] == 0
    assert clock.now == 0.0


def test_tap_open_thread_fails_if_status_leaves_after_the_tap(monkeypatch):
    clock = _Clock()
    page, state = _page(monkeypatch, clock, actions=[_Action()], arrived_after_taps=99)

    def tap_and_leave(element):
        state["taps"] += 1
        page.driver.current_package = LAUNCHER
        return True

    monkeypatch.setattr(page.gestures, "element_tap", tap_and_leave)
    assert page.tap_open_thread(timeout=5) is False
    assert page.open_thread_step_message() == STATUS_LEFT_FOREGROUND_WHILE_OPENING_THREAD
    assert state["taps"] == 1
    assert clock.now < 10.0


def test_tap_open_thread_reports_navigation_failure_when_the_menu_closes_after_tap(
    monkeypatch,
):
    clock = _Clock()
    page, state = _page(monkeypatch, clock, actions=[], arrived_after_taps=99)
    action = _Action()
    returns = {"count": 0}

    def first_on_screen(_locator):
        if returns["count"] == 0:
            returns["count"] += 1
            return action
        return None

    monkeypatch.setattr(page, "first_on_screen_element", first_on_screen)

    def tap(_element):
        state["taps"] += 1
        return True

    monkeypatch.setattr(page.gestures, "element_tap", tap)
    assert page.tap_open_thread(timeout=5) is False
    assert state["taps"] == 1
    assert (
        page.open_thread_step_message()
        == "Open thread tap did not show a thread composer or an open thread"
    )
