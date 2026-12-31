"""A dead Appium session must surface as a driver error, not a missing element."""

import pytest
from selenium.common.exceptions import (
    InvalidSessionIdException,
    NoSuchElementException,
    WebDriverException,
)

from pages.base_page import BasePage
from support.exceptions import is_session_fatal

pytestmark = [pytest.mark.gate, pytest.mark.component]

LOCATOR = ("xpath", "//*[@resource-id='messageInputField']")
SESSION_GONE = "Session not started or terminated"


class _Driver:
    def __init__(self, error=None, elements=None):
        self.capabilities = {"platformName": "Android"}
        self.error = error
        self.elements = list(elements or [])

    def _raise_if_dead(self):
        if self.error is not None:
            raise self.error

    def get_window_size(self):
        self._raise_if_dead()
        return {"width": 1080, "height": 2400}

    def find_elements(self, *locator):
        self._raise_if_dead()
        return list(self.elements)

    def find_element(self, *locator):
        self._raise_if_dead()
        if not self.elements:
            raise NoSuchElementException("missing")
        return self.elements[0]


def _page(error=None, elements=None) -> BasePage:
    return BasePage(_Driver(error=error, elements=elements))


@pytest.mark.parametrize(
    "exc,expected",
    [
        (WebDriverException("Unable to communicate to node"), True),
        (WebDriverException(SESSION_GONE), True),
        (InvalidSessionIdException("invalid session id"), True),
        (WebDriverException("no such element"), False),
    ],
)
def test_is_session_fatal(exc, expected):
    assert is_session_fatal(exc) is expected


def test_wait_for_condition_raises_when_the_session_dies():
    page = _page()

    def boom():
        raise WebDriverException(SESSION_GONE)

    with pytest.raises(WebDriverException, match=SESSION_GONE):
        page.wait_for_condition(boom, timeout=1, poll_interval=0.01)


def test_wait_for_condition_still_returns_false_on_a_transient_error():
    page = _page()

    def boom():
        raise RuntimeError("stale tree")

    assert page.wait_for_condition(boom, timeout=0.05, poll_interval=0.01) is False


@pytest.mark.parametrize(
    "probe",
    [
        lambda page: page.is_on_screen(LOCATOR, timeout=1),
        lambda page: page.find_element_safe(LOCATOR, timeout=1),
        lambda page: page.is_element_visible(LOCATOR, timeout=1),
    ],
)
def test_helpers_raise_when_the_session_is_gone(probe):
    page = _page(error=WebDriverException(SESSION_GONE))
    with pytest.raises(WebDriverException, match=SESSION_GONE):
        probe(page)


def test_is_on_screen_returns_false_when_the_composer_is_absent():
    page = _page()
    assert page.is_on_screen(LOCATOR, timeout=0.05) is False


def test_find_element_safe_returns_none_when_the_element_is_missing():
    page = _page()
    assert page.find_element_safe(LOCATOR, timeout=0.05) is None