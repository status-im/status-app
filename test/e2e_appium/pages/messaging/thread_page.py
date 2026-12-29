import time

from selenium.common.exceptions import StaleElementReferenceException, TimeoutException
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait

from locators.messaging.message_context_menu_locators import MessageContextMenuLocators
from locators.messaging.thread_locators import ThreadLocators
from support.app_foreground import (
    OPEN_THREAD_BEFORE,
    OPEN_THREAD_WHILE,
    status_in_front,
    status_left_foreground,
)

_OPEN_THREAD_NO_MENU_ACTION = "The message menu offers no thread action"
_OPEN_THREAD_UI_NOT_SHOWN = (
    "Open thread tap did not show a thread composer or an open thread"
)
_OPEN_THREAD_FAILED = "Open thread failed"

from ..base_page import BasePage
from .chat_page import ChatPage


class ThreadPage(BasePage):
    """A thread opened full screen from a message in a 1:1 chat."""

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = ThreadLocators()
        self._open_thread_failure: str | None = None

    def shown(self, locator: tuple, timeout: float) -> bool:
        """Whether ``locator`` is displayed within ``timeout``. Only "not found in
        time" is False: any other lookup error is raised, so an absence check
        cannot pass on a broken lookup."""
        try:
            WebDriverWait(
                self.driver, timeout, poll_frequency=0.5,
                ignored_exceptions=(StaleElementReferenceException,),
            ).until(EC.visibility_of_element_located(locator))
            return True
        except TimeoutException:
            return False

    def menu_offers(self, timeout: float = 3) -> dict:
        """Which thread-related actions the open message menu shows."""
        return {
            "thread": self.shown(self.locators.OPEN_THREAD_ACTION, timeout),
            "pin": self.shown(MessageContextMenuLocators.PIN_MESSAGE, timeout),
        }

    def is_menu_expanded(self, timeout: float = 5) -> bool:
        """The expanded message menu has rendered; only it shows the reactions row."""
        return self.shown(self.locators.EXPANDED_MENU_MARKER, timeout)

    def tap_open_thread(self, timeout: int = 5) -> bool:
        """Tap Open thread and wait until a thread composer or thread page is up."""
        self._open_thread_failure = None
        if not self._require_status_in_front(OPEN_THREAD_BEFORE):
            return False

        deadline = time.monotonic() + float(timeout)
        tapped_open_thread = False
        while time.monotonic() < deadline:
            if not self._require_status_in_front(OPEN_THREAD_WHILE):
                return False
            if self.is_new_thread_draft_open(timeout=0.5) or self.is_thread_open(timeout=0.5):
                return True
            action = self.first_on_screen_element(self.locators.OPEN_THREAD_ACTION)
            if action is not None:
                self.gestures.element_tap(action)
                tapped_open_thread = True
            time.sleep(0.5)

        if not self._require_status_in_front(OPEN_THREAD_WHILE):
            return False
        if self.is_new_thread_draft_open(timeout=0.5) or self.is_thread_open(timeout=0.5):
            return True
        if tapped_open_thread:
            self._open_thread_failure = _OPEN_THREAD_UI_NOT_SHOWN
        elif self.first_on_screen_element(self.locators.OPEN_THREAD_ACTION) is None:
            self._open_thread_failure = _OPEN_THREAD_NO_MENU_ACTION
        else:
            self._open_thread_failure = _OPEN_THREAD_UI_NOT_SHOWN
        self.logger.error("%s", self._open_thread_failure)
        return False

    def open_thread_step_message(self) -> str:
        """Why ``tap_open_thread`` last returned False, for ``RuntimeError`` text."""
        return self._open_thread_failure or _OPEN_THREAD_FAILED

    def _require_status_in_front(self, when: str) -> bool:
        if status_in_front(self.driver):
            return True
        self._open_thread_failure = status_left_foreground(when)
        self.logger.error("%s", self._open_thread_failure)
        return False

    def is_new_thread_draft_open(self, timeout: int = 10) -> bool:
        return self.shown(self.locators.NEW_THREAD_INPUT, timeout)

    def is_thread_open(self, timeout: int = 30) -> bool:
        """The thread page fills the screen: its menu is in the toolbar and the
        parent chat's info button is gone."""
        if not self.shown(self.locators.HEADER_MENU_BUTTON, timeout):
            return False
        return not self.shown(self.locators.CHAT_INFO_BUTTON, 1)

    def in_viewport(self, locator: tuple, timeout: float) -> bool:
        """Whether a match of ``locator`` lies inside the message list's viewport
        within ``timeout``, by ChatPage's rule (``rect_within_list``). Appium's
        displayed flag is also true for rows the list caches off screen."""
        chat = ChatPage(self.driver)
        bounds = []

        def inside() -> bool:
            if not bounds:
                found = chat.chat_bounds()
                if found is None:
                    return False
                bounds.append(found)
            for element in self.driver.find_elements(*locator):
                try:
                    rect = element.rect
                except StaleElementReferenceException:
                    continue
                if ChatPage.rect_within_list(rect, *bounds[0]):
                    return True
            return False

        return self.wait_for_condition(inside, timeout=timeout, poll_interval=0.5)

    def shows_message(self, text: str, timeout: float = 30) -> bool:
        """A message body with exactly ``text`` is on screen, inside the list's viewport."""
        return self.in_viewport(self.locators.message_text(text), timeout)

    def shows_message_containing(self, text: str, timeout: float = 30) -> bool:
        """A message body including ``text`` (an edited body adds a suffix) is on
        screen, inside the list's viewport."""
        return self.in_viewport(self.locators.message_text_containing(text), timeout)

    def has_message(self, text: str, timeout: float = 2) -> bool:
        """For absence checks: a message body with exactly ``text`` is in the
        accessibility tree at all, on screen or in the list's cache."""
        return self.shown(self.locators.message_text(text), timeout)

    def has_message_containing(self, text: str, timeout: float = 2) -> bool:
        """As ``has_message``, for a body including ``text``. Also the positive
        control of such an absence check, so both use one lookup."""
        return self.shown(self.locators.message_text_containing(text), timeout)

    def reach_message_containing(self, text: str, timeout: float = 30) -> bool:
        """``has_message_containing`` after swiping the chat towards its newest
        messages, for a chat that did not follow them (status-app#23748). A row
        far below the view is not built, so it is not in the tree until then."""
        chat = ChatPage(self.driver)
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if self.has_message_containing(text, timeout=2):
                return True
            bounds = chat.chat_bounds()
            if bounds is None:
                continue
            toolbar_bottom, composer_top, _ = bounds
            list_height = composer_top - toolbar_bottom
            x = self.driver.get_window_size()["width"] // 2
            start_y = composer_top - int(list_height * 0.1)
            self.driver.swipe(x, start_y, x, start_y - int(list_height * 0.5), duration=300)
        return False

    def thread_card_of(self, parent_text: str, timeout: float = 30):
        """The thread card of the message ``parent_text``, or None."""
        return self.find_element_safe(self.locators.thread_card_of(parent_text), timeout=timeout)

    def open_thread_card(self, parent_text: str, timeout: float = 30) -> bool:
        """Tap the thread card below ``parent_text``; False if there is none."""
        card = self.thread_card_of(parent_text, timeout=timeout)
        return card is not None and self.gestures.element_tap(card)

    def thread_card_height(self, parent_text: str) -> int:
        card = self.thread_card_of(parent_text, timeout=5)
        return card.rect["height"] if card is not None else 0

    def composer_placeholder(self, timeout: int = 10) -> str:
        """The composer's hint, which names the thread ("Reply in <name>")."""
        element = self.find_element_safe(self.locators.MESSAGE_INPUT, timeout=timeout)
        if element is None:
            return ""
        return element.get_attribute("content-desc") or ""

    def tap_back(self, timeout: int = 5) -> bool:
        return self.try_click(self.locators.BACK_BUTTON, timeout=timeout)

    def is_parent_chat_open(self, timeout: int = 15) -> bool:
        return self.shown(self.locators.CHAT_INFO_BUTTON, timeout)

    def tap_header_menu(self, timeout: int = 5) -> bool:
        return self.try_click(self.locators.HEADER_MENU_BUTTON, timeout=timeout)

    def tap_share_link(self, timeout: int = 5) -> bool:
        return self.try_click(self.locators.THREAD_MENU_SHARE, timeout=timeout)

    def shared_text(self, app_package: str, timeout: float = 15) -> str:
        """The text the share sheet is about to send, or "" if no sheet came up.
        The sheet is whatever app is in front once the app is not: its package
        differs between vendors."""
        if not self.wait_for_condition(
            lambda: self.driver.current_package != app_package, timeout=timeout,
        ):
            return ""
        shared = [""]

        def preview_filled() -> bool:
            element = (self.find_element_safe(self.locators.CHOOSER_SHARED_TEXT, timeout=1)
                       or self.find_element_safe(self.locators.CHOOSER_ANY_LINK, timeout=1))
            shared[0] = (element.get_attribute("text") or "") if element is not None else ""
            return bool(shared[0])

        self.wait_for_condition(preview_filled, timeout=timeout)
        return shared[0]

    def close_share_sheet(self, app_package: str) -> bool:
        """Close the share sheet with Back; a sheet that ignores Back is closed by a tap above it."""
        def in_app() -> bool:
            return self.driver.current_package == app_package

        for _ in range(3):  # the sheet can take a second Back to close
            self.driver.back()
            if self.wait_for_condition(in_app, timeout=5):
                return True
        if self.driver.current_package != app_package:
            size = self.driver.get_window_size()
            self.gestures.tap(size["width"] // 2, size["height"] // 4)
        return self.wait_for_condition(in_app, timeout=5)

    def is_link_failure_shown(self, timeout: float = 30) -> bool:
        return self.shown(self.locators.LINK_FAILED_TOAST, timeout)
