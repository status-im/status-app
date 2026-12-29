"""Reaching the chat list from wherever Messages opened.

Messages can open on its centre panel (portrait phones do), with the chat
list behind the toolbar's back button. These tests pin how ChatPage gets to
the list without a device. Time is fake: a probe that finds nothing spends
its timeout and a tap spends its timeout for each attempt, so deadlines are
checked exactly.
"""

import types
from unittest.mock import MagicMock

import pytest

import pages.base_page as base_page_module
import pages.messaging.chat_page as chat_page_module
from locators.messaging.chat_locators import ChatLocators
from pages.messaging.chat_page import ChatPage

ADD_MENU = ChatLocators.ADD_MENU_BUTTON
BACK = ChatLocators.TOOLBAR_BACK_BUTTON


class _Clock:
    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds

    def time(self):
        return self.now


@pytest.fixture
def clock(monkeypatch):
    fake = _Clock()
    monkeypatch.setattr(
        chat_page_module,
        "time",
        types.SimpleNamespace(monotonic=fake.monotonic, sleep=fake.sleep, time=fake.time),
    )
    return fake


class _Screen(ChatPage):
    """A ChatPage whose screen is a script: `shows` maps the current panel to
    the locators on screen; a back-tap moves to `after_back` unless taps are
    still to be lost."""

    def __init__(
        self,
        clock: _Clock,
        panel: str,
        shows: dict,
        after_back: dict,
        lost_taps: int = 0,
        portrait: bool = True,
        probe_cost: float | None = None,
        in_tree: dict | None = None,
    ):
        driver = MagicMock()
        driver.get_window_size.return_value = (
            {"width": 1080, "height": 2400} if portrait else {"width": 2400, "height": 1080}
        )
        super().__init__(driver)
        self.clock = clock
        self.panel = panel
        self.shows = shows
        self.after_back = after_back
        self.lost_taps = lost_taps
        self.probe_cost = probe_cost
        # What the element tree holds, on screen or slid off it.
        self.in_tree = in_tree if in_tree is not None else shows
        self.taps = 0

    def is_on_screen(self, locator, timeout=3):
        shown = locator in self.shows.get(self.panel, ())
        if not shown:
            self.clock.now += timeout if self.probe_cost is None else self.probe_cost
        return shown

    def is_element_visible(self, locator, timeout=3):
        # Plain visibility sees the whole tree, including panes slid off screen.
        return locator in self.in_tree.get(self.panel, ())

    def try_click(
        self,
        locator,
        *,
        timeout=None,
        fallback_locators=None,
        max_attempts=3,
        capture_evidence=False,
        catch_driver_errors=False,
    ):
        assert locator == BACK
        self.clock.now += (timeout or 0) * max_attempts
        self.taps += 1
        if self.lost_taps:
            self.lost_taps -= 1
        else:
            self.panel = self.after_back.get(self.panel, self.panel)
        return True


MESSAGES = {"list": {ADD_MENU}, "centre": {BACK}}
# Qt slides the list off screen to show the centre panel; it stays in the tree.
MESSAGES_TREE = {"list": {ADD_MENU}, "centre": {BACK, ADD_MENU}}


@pytest.mark.gate
@pytest.mark.component
def test_list_already_showing_needs_no_tap(clock):
    page = _Screen(clock, "list", MESSAGES, {"centre": "list"})
    assert page.is_loaded(timeout=2)
    assert page.taps == 0


@pytest.mark.gate
@pytest.mark.component
def test_list_and_back_button_together_needs_no_tap(clock):
    page = _Screen(clock, "list", {"list": {ADD_MENU, BACK}}, {"list": "list"})
    assert page.is_loaded(timeout=2)
    assert page.taps == 0


@pytest.mark.gate
@pytest.mark.component
def test_centre_panel_taps_back_to_the_list(clock):
    page = _Screen(clock, "centre", MESSAGES, {"centre": "list"}, in_tree=MESSAGES_TREE)
    assert page.is_loaded(timeout=5)
    assert page.taps == 1


@pytest.mark.gate
@pytest.mark.component
def test_centre_panel_still_taps_back_when_liveness_is_checked(clock):
    page = _Screen(clock, "centre", MESSAGES, {"centre": "list"}, in_tree=MESSAGES_TREE)
    checks = []
    assert page.is_loaded(timeout=5, while_alive=lambda: checks.append(clock.now))
    assert page.taps == 1
    assert checks


@pytest.mark.gate
@pytest.mark.component
def test_landscape_also_taps_back_to_the_list(clock):
    # Guards against an orientation gate on the back-tap coming back.
    page = _Screen(clock, "centre", MESSAGES, {"centre": "list"}, portrait=False)
    assert page.is_loaded(timeout=5)
    assert page.taps == 1


@pytest.mark.gate
@pytest.mark.component
def test_two_lost_taps_are_retried_within_the_timeout(clock):
    # Each round spends 1 s on the list probe and 2 s on the tap.
    page = _Screen(clock, "centre", MESSAGES, {"centre": "list"}, lost_taps=2)
    assert page.is_loaded(timeout=10)
    assert (page.taps, clock.now) == (3, 9)


@pytest.mark.gate
@pytest.mark.component
def test_taps_that_never_land_give_up_on_the_first_probe_past_the_timeout(clock):
    page = _Screen(clock, "centre", MESSAGES, {"centre": "list"}, lost_taps=99)
    assert not page.is_loaded(timeout=5)
    # Probe 1 s + tap 2 s per round: rounds end at 3 and 6; the probe at 7 is past 5.
    assert (page.taps, clock.now) == (2, 7)


@pytest.mark.gate
@pytest.mark.component
def test_without_a_timeout_the_helper_gives_up_after_five_seconds(clock):
    # Half-second probes: a 5 s default ends at 5.5, a 4 s one at 4.5.
    page = _Screen(clock, "blank", {}, {}, probe_cost=0.5)
    assert not page._ensure_chat_list_visible()
    assert clock.now == 5.5


@pytest.mark.gate
@pytest.mark.component
def test_timeout_none_also_falls_back_to_five_seconds(clock):
    page = _Screen(clock, "blank", {}, {}, probe_cost=0.5)
    assert not page.is_loaded(timeout=None)
    assert clock.now == 5.5


@pytest.mark.gate
@pytest.mark.component
def test_is_loaded_without_a_timeout_waits_fifteen_seconds(clock):
    page = _Screen(clock, "blank", {}, {}, probe_cost=0.5)
    assert not page.is_loaded()
    assert clock.now == 15.5


@pytest.mark.gate
@pytest.mark.component
def test_another_section_is_not_messages(clock):
    # The wallet's centre panel also has a back button; behind it is the
    # wallet's own list, which has no Add menu button.
    wallet = {"centre": {BACK}, "list": set()}
    page = _Screen(clock, "centre", wallet, {"centre": "list"})
    assert not page.is_loaded(timeout=3)
    # The back button alone cannot tell sections apart, so it taps once.
    assert (page.taps, clock.now) == (1, 4)


@pytest.mark.gate
@pytest.mark.component
def test_a_text_input_elsewhere_is_not_the_list(clock):
    # Any StatusInput carries objectName statusBaseInput; it must not count.
    settings = {"form": {ChatLocators.CHAT_SEARCH_BOX}}
    page = _Screen(clock, "form", settings, {})
    assert not page.is_loaded(timeout=3)
    assert clock.now == 3
    assert page.taps == 0


def _real_page_with_add_menu_at(x, monkeypatch):
    clock = _Clock()
    monkeypatch.setattr(
        base_page_module,
        "time",
        types.SimpleNamespace(monotonic=clock.monotonic, sleep=clock.sleep, time=clock.time),
    )
    driver = MagicMock()
    driver.get_window_size.return_value = {"width": 1080, "height": 2400}
    element = MagicMock()
    element.is_displayed.return_value = True
    element.rect = {"x": x, "y": 200, "width": 1080, "height": 120}
    driver.find_elements.side_effect = lambda *locator: [element] if locator == ADD_MENU else []
    return ChatPage(driver), element


@pytest.mark.gate
@pytest.mark.component
def test_a_list_slid_off_screen_does_not_count(monkeypatch):
    # The page's own list check over the real on-screen test, not the script
    # above: Qt keeps the slid-off list in the tree, displayed, left of the window.
    page, element = _real_page_with_add_menu_at(-1080, monkeypatch)
    assert not page._is_chat_list_visible(timeout=1)
    # It said no after looking at the Add menu button, not for want of one.
    page.driver.find_elements.assert_any_call(*ADD_MENU)
    assert element.is_displayed.called


@pytest.mark.gate
@pytest.mark.component
def test_a_list_inside_the_window_counts(monkeypatch):
    page, _ = _real_page_with_add_menu_at(0, monkeypatch)
    assert page._is_chat_list_visible(timeout=1)
