import logging
import os
import time
from support.platform import is_ios as _is_ios
from locators.base_locators import xpath_string
from datetime import datetime
from pathlib import Path
from typing import NoReturn

from selenium.common.exceptions import (
    ElementClickInterceptedException,
    InvalidElementStateException,
    NoSuchElementException,
    StaleElementReferenceException,
    TimeoutException,
    WebDriverException,
)
from selenium.webdriver.common.action_chains import ActionChains
from selenium.webdriver.remote.webelement import WebElement
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait

from config import get_config, log_element_action
from urllib3.exceptions import HTTPError as _TransportError

from support.exceptions import is_session_fatal
from support.app_lifecycle_manager import AppLifecycleManager
from support.element_state_checker import ElementStateChecker
from support.exceptions import ElementInteractionError
from support.gestures import Gestures
from support.keyboard_manager import KeyboardManager
from support.screenshot import save_page_source, save_screenshot


class BasePage:
    def __init__(self, driver):
        self.driver = driver
        self.app_lifecycle = AppLifecycleManager(driver)
        self.keyboard = KeyboardManager(driver)
        try:
            config = get_config()
            self.timeouts = config.environment.timeouts
            element_wait_timeout = self.timeouts.get("element_wait", 30)
            self._screenshots_dir = config.screenshots_dir or "screenshots"
            try:
                Path(self._screenshots_dir).mkdir(parents=True, exist_ok=True)
            except Exception:
                # Do not block tests if directory creation fails
                pass
        except Exception:
            self.timeouts = {
                "element_wait": 30,
                "element_click": 5,
                "element_find": 10,
                "default": 30,
            }
            element_wait_timeout = self.timeouts["element_wait"]
            self._screenshots_dir = "screenshots"

        self.wait = WebDriverWait(driver, element_wait_timeout)

        self.logger = logging.getLogger(
            self.__class__.__module__ + "." + self.__class__.__name__
        )
        self.gestures = Gestures(driver, self.logger)

    def is_portrait_mode(self) -> bool:
        try:
            size = self.driver.get_window_size()
            return size["height"] > size["width"]
        except Exception:
            return False

    def take_screenshot(self, name: str | None = None) -> str | None:
        try:
            return save_screenshot(self.driver, self._screenshots_dir, name)
        except Exception:
            return None

    def dump_page_source(self, name: str | None = None) -> str | None:
        try:
            return save_page_source(self.driver, self._screenshots_dir, name)
        except Exception:
            return None

    def wait_for_invisibility(self, locator: tuple, timeout: int | None = None) -> bool:
        """Wait until the element located by locator becomes invisible or detached."""
        try:
            wait = self._create_wait(timeout, "element_find")
            return wait.until(EC.invisibility_of_element_located(locator))
        except Exception:
            return False

    def _create_wait(self, timeout: int | None, config_key: str) -> WebDriverWait:
        """Create WebDriverWait with timeout from parameter or YAML config."""
        effective_timeout = timeout or self.timeouts.get(config_key, 30)
        return WebDriverWait(self.driver, effective_timeout)

    def is_screen_displayed(self, timeout: int | None = None) -> bool:
        """Check if this page/screen is currently displayed.

        Subclasses must define IDENTITY_LOCATOR as a class attribute - this is
        the locator that uniquely identifies the screen (e.g., a header element).
        """
        return self.is_element_visible(self.IDENTITY_LOCATOR, timeout=timeout)

    def find_element(self, locator: tuple, timeout: int | None = None) -> WebElement:
        """Find element with configurable timeout.

        Args:
            locator: Element locator tuple
            timeout: Override timeout (uses YAML element_wait config if None)

        Returns:
            WebElement instance

        Raises:
            TimeoutException: If element not found within timeout
        """
        start_time = datetime.now()
        locator_str = f"{locator[0]}: {locator[1]}"

        try:
            wait = self._create_wait(timeout, "element_find")
            element = wait.until(EC.presence_of_element_located(locator))
            duration_ms = int((datetime.now() - start_time).total_seconds() * 1000)
            log_element_action("find_element", locator_str, True, duration_ms)
            return element
        except Exception:
            duration_ms = int((datetime.now() - start_time).total_seconds() * 1000)
            log_element_action("find_element", locator_str, False, duration_ms)
            raise

    def is_element_visible(
        self,
        locator: tuple,
        fallback_locators: list[tuple] | None = None,
        timeout: int | None = None,
    ) -> bool:
        locators_to_try: list[tuple] = [locator]
        if fallback_locators:
            locators_to_try.extend(fallback_locators)

        if timeout is None:
            timeout = self.timeouts.get("element_find", 15)

        for loc in locators_to_try:
            try:
                wait = self._create_wait(timeout, "element_find")
                wait.until(EC.visibility_of_element_located(loc))
                return True
            except Exception:
                continue
        return False

    def click(
        self,
        locator: tuple,
        *,
        timeout: int | None = None,
        fallback_locators: list[tuple] | None = None,
        max_attempts: int = 3,
        capture_evidence: bool = True,
    ) -> bool:
        """Click element with retries and gesture fallback.

        Raises ElementInteractionError if all attempts exhausted. True means
        the input was DISPATCHED, not that the UI reacted — Qt can accept a
        tap without the target's handler firing, so anything that must land
        on a new screen still needs an arrival check (landmark/anchor).
        """
        all_locators = [locator, *(fallback_locators or [])]

        for loc in all_locators:
            for attempt in range(1, max_attempts + 1):
                element = None
                try:
                    element = self._wait_for_clickable(loc, timeout)
                    self._wait_for_settled_ios(element)
                    # Prefer a real W3C touch event over native element.click().
                    # element.click() routes through AccessibilityNodeInfo.
                    # ACTION_CLICK and silently no-ops on QML widgets that
                    # expose clickable="false" in the AT tree (e.g.
                    # StatusNavigationListItem in SettingsList) — the request
                    # returns 200 OK but no MouseArea fires.
                    if element and self._gesture_tap_fallback(element, loc):
                        return True
                    element.click()
                    self.logger.debug(f"Clicked (native): {loc[1]}")
                    return True
                except (
                    ElementClickInterceptedException,
                    StaleElementReferenceException,
                    InvalidElementStateException,
                ) as e:
                    self.logger.debug(f"Click failed ({e}); trying gesture fallback.")
                    if element and self._gesture_tap_fallback(element, loc):
                        return True
                except (TimeoutException, NoSuchElementException) as e:
                    self.logger.debug(f"Element not ready ({loc[1]}): {e}")
                except AttributeError as e:
                    # Transient Appium serialization issue — driver returns
                    # a string instead of a WebElement.  Retry on next attempt.
                    self.logger.debug(f"Driver returned invalid element ({loc[1]}): {e}")

                self.logger.debug(
                    f"Click attempt {attempt}/{max_attempts} failed: {loc[1]}"
                )
                if attempt < max_attempts:
                    self._wait_between_attempts()

            self.logger.debug(f"Exhausted all attempts for locator: {loc[1]}")

        self._raise_click_failure(all_locators, capture_evidence=capture_evidence)

    def _wait_for_settled_ios(self, element, timeout: float = 1.5) -> None:
        """Qt puts items in the iOS tree from the first frame of a page
        transition; a tap while the page still slides lands on nothing."""
        if not _is_ios(self.driver):
            return
        deadline = time.time() + timeout
        try:
            previous = element.rect
            while time.time() < deadline:
                time.sleep(0.15)
                current = element.rect
                if current == previous:
                    return
                previous = current
        except Exception:
            return

    def _wait_for_clickable(self, locator: tuple, timeout: int | None = None) -> WebElement:
        """Wait for element to be clickable and return it."""
        wait = self._create_wait(timeout, "element_click")
        return wait.until(EC.element_to_be_clickable(locator))

    def _raise_click_failure(
        self, locators: list[tuple], capture_evidence: bool = True
    ) -> NoReturn:
        """Log failure details and raise ElementInteractionError."""
        locator_desc = locators[0][1] if locators else "unknown"
        message = (
            f"Failed to click element after trying {len(locators)} locator(s). "
            f"First locator: {locators[0] if locators else 'none'}"
        )
        if capture_evidence:
            self.logger.error(message)
            self.take_screenshot(f"click_failure_{locator_desc}")
            self.dump_page_source(f"click_failure_{locator_desc}")
        else:
            self.logger.debug(message)
        raise ElementInteractionError(message, str(locators[0] if locators else ""), "click")

    def try_click(
        self,
        locator: tuple,
        *,
        timeout: int | None = None,
        fallback_locators: list[tuple] | None = None,
        max_attempts: int = 3,
        capture_evidence: bool = False,
        catch_driver_errors: bool = False,
    ) -> bool:
        """click() that returns False instead of raising on exhaustion.

        Contract: returns True when the tap was dispatched, False when the
        element could not be clicked. Never raises for interaction failures.
        Driver-level errors propagate unless catch_driver_errors=True, and
        session-fatal errors (SESSION_FATAL) ALWAYS propagate — a dead
        session must never read as "element not clickable". No failure
        artifacts by default: try_click sites are probes and optional taps
        whose False branch handles the miss — pass capture_evidence=True
        where a screenshot/page dump is wanted.
        """
        try:
            return self.click(
                locator,
                timeout=timeout,
                fallback_locators=fallback_locators,
                max_attempts=max_attempts,
                capture_evidence=capture_evidence,
            )
        except ElementInteractionError:
            self.logger.debug("try_click miss: %s", locator[1] if len(locator) > 1 else locator)
            return False
        except (WebDriverException, _TransportError) as e:
            if is_session_fatal(e) or not catch_driver_errors:
                raise
            self.logger.warning(
                "try_click swallowed non-interaction error: %s: %s",
                type(e).__name__, e,
            )
            return False

    def find_element_safe(self, locator: tuple, timeout: int | None = None) -> WebElement | None:
        """Find element and return None instead of raising on failure."""
        try:
            wait = self._create_wait(timeout, "element_find")
            result = wait.until(EC.presence_of_element_located(locator))
            # Guard against Appium serialization bug where the driver
            # returns a raw string instead of a WebElement.
            if not isinstance(result, WebElement):
                self.logger.debug(
                    "find_element_safe got %s instead of WebElement for %s",
                    type(result).__name__, locator[1],
                )
                return None
            return result
        except Exception:
            return None

    def is_element_present(self, locator: tuple) -> bool:
        """One lookup, no waiting. An empty result means absent; a driver
        error raises instead of reading as "absent"."""
        return bool(self.driver.find_elements(*locator))

    def element_appears_within(
        self, locator: tuple, window: float, poll_interval: float = 0.5
    ) -> bool:
        """Watch for ``window`` seconds; True as soon as the element is found.

        For "must not show" checks: unlike is_element_visible, a driver error
        raises, so a broken session never reads as "did not show".
        """
        deadline = time.monotonic() + window
        while True:
            if self.is_element_present(locator):
                return True
            if time.monotonic() >= deadline:
                return False
            time.sleep(poll_interval)

    def hide_keyboard(self) -> bool:
        return self.keyboard.hide_keyboard()

    def ensure_element_visible(self, locator: tuple, timeout: int = 10) -> bool:
        return self.keyboard.ensure_element_visible(
            locator, self.is_element_visible, timeout
        )

    def scroll_to_element(
        self,
        locator: tuple,
        *,
        container_locator: tuple | None = None,
        max_swipes: int = 10,
        timeout: int = 2,
    ) -> bool:
        """Scroll within a container until ``locator`` is visible.

        Uses ``driver.swipe()`` which works reliably with Qt/QML views
        (unlike ``mobile: swipeGesture`` which can be ignored by Flickables).
        If ``container_locator`` is provided, swipes are constrained to that
        element's bounds; otherwise uses the left portion of the screen.

        Returns True if the element becomes visible.
        """
        for _ in range(max_swipes):
            if self.is_element_visible(locator, timeout=timeout):
                return True
            try:
                if container_locator:
                    container = self.find_element_safe(container_locator, timeout=2)
                    if container:
                        rect = container.rect
                        cx = int(rect["x"] + rect["width"] * 0.5)
                        start_y = int(rect["y"] + rect["height"] * 0.8)
                        end_y = int(rect["y"] + rect["height"] * 0.2)
                        self.driver.swipe(cx, start_y, cx, end_y, duration=300)
                        continue
                # Fallback: swipe in the left 30% of the screen
                size = self.driver.get_window_size()
                cx = int(size["width"] * 0.2)
                start_y = int(size["height"] * 0.8)
                end_y = int(size["height"] * 0.2)
                self.driver.swipe(cx, start_y, cx, end_y, duration=300)
            except Exception as exc:
                self.logger.debug("scroll_to_element swipe failed: %s", exc)
        return self.is_element_visible(locator, timeout=timeout)

    def wait_for_painted(
        self, locator: tuple, timeout: int = 10
    ) -> WebElement | None:
        """Wait until the element exists AND reports non-zero bounds.

        Qt/QML nodes can sit in the a11y tree with bounds [0,0][0,0] before
        first paint or right after a view transition (stale tree); tapping
        them dispatches at (0,0). Returns the painted element, or None.
        """
        deadline = time.time() + timeout
        while time.time() < deadline:
            element = self.find_element_safe(locator, timeout=1)
            if element is not None:
                try:
                    rect = element.rect
                    if rect.get("width", 0) > 0 and rect.get("height", 0) > 0:
                        return element
                except Exception:
                    pass
            time.sleep(0.3)
        return None

    def qt_safe_input(
        self,
        locator: tuple,
        text: str,
        timeout: int | None = None,
        max_retries: int = 3,
        verify: bool = True,
        inter_key_delay: int = 50,
    ) -> bool:
        """Qt/QML-safe text input with proper waiting and retry logic.

        Notes:
        - max_retries represents total attempts; values <= 0 will still perform one attempt.
        - When verify=False, skips post-type verification and returns True after a single attempt.
        - inter_key_delay: milliseconds between keystrokes (default 50ms, increase for slower typing).
        """

        attempts_total = max(1, max_retries)
        for attempt in range(attempts_total):
            try:
                wait = self._create_wait(timeout, "element_click")
                element = wait.until(EC.element_to_be_clickable(locator))

                self._wait_for_settled_ios(element)
                element.click()
                self._wait_for_keyboard_ios()
                if not self._wait_for_element_focused(element):
                    #TODO: Check add account flow locators to see if this can be blocking
                    self.logger.debug(
                        f"Focus attribute not detected on attempt {attempt + 1}, proceeding anyway"
                    )

                element.clear()

                self.driver.update_settings({
                    "sendKeyStrategy": "oneByOne",
                    "interKeyDelay": inter_key_delay,
                })
                actions = ActionChains(self.driver)
                actions.send_keys(text).perform()

                if ElementStateChecker.is_password_field(element):
                    time.sleep(0.05 * len(text))
                    if not _is_ios(self.driver):
                        self.logger.debug("Password field detected - skipping verification")
                        return True
                    if self._password_field_filled(element):
                        return True
                    self.logger.warning(
                        f"Password field still empty after typing (attempt {attempt + 1})"
                    )
                    continue

                if not verify:
                    self.logger.info(
                        f"Qt input completed (no-verify, attempt {attempt + 1})"
                    )
                    return True

                if self._verify_input_success(element, text):
                    self.logger.info(f"Qt input successful (attempt {attempt + 1})")
                    return True

            except Exception as e:
                self.logger.warning(f"Qt input attempt {attempt + 1} failed: {e}")
                if attempt < max_retries - 1:
                    self._wait_between_attempts()

        self.logger.error(f"Qt input failed after {attempts_total} attempts")
        return False

    def _wait_for_keyboard_ios(self, timeout: float = 3.0) -> None:
        """On iOS, keystrokes sent before the keyboard has finished appearing are dropped."""
        if not _is_ios(self.driver):
            return
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                if self.driver.is_keyboard_shown():
                    return
            except Exception:
                return
            time.sleep(0.1)

    def _password_field_filled(self, element) -> bool:
        """Secure fields never echo text, so check that *something* landed."""
        try:
            value = element.get_attribute("value") or element.get_attribute("text") or ""
        except Exception as exc:
            self.logger.warning(f"Password field value unreadable ({exc!r}); treating as empty")
            return False
        self.logger.info(f"Password field check: {len(value)} chars")
        return len(value) > 0

    def _wait_for_element_focused(self, element, timeout: float = 2.0) -> bool:
        """Poll until element has focus attribute set to true."""
        deadline = time.time() + timeout
        while time.time() < deadline:
            if ElementStateChecker.is_focused(element):
                return True
            time.sleep(0.05)
        self.logger.debug("Element did not gain focus within timeout")
        return False

    def _wait_for_qt_field_ready(self, element, timeout: int | None = None) -> bool:
        """Wait for Qt field to be ready for input using polling using YAML element_wait timeout by default."""

        def field_is_ready(driver):
            try:
                return ElementStateChecker.is_enabled(
                    element
                ) and ElementStateChecker.is_displayed(element)
            except Exception:
                return False

        effective_timeout = (
            timeout if timeout is not None else self.timeouts.get("element_wait", 30)
        )
        try:
            wait = WebDriverWait(self.driver, effective_timeout)
            wait.until(field_is_ready)
            return True
        except Exception:
            self.logger.warning("Qt field readiness timeout")
            return False

    def _verify_input_success(self, element, expected_text: str) -> bool:
        try:
            # Android UIAutomator2 exposes entered value via 'text'
            actual_text = element.get_attribute("text")
            if actual_text is None:
                return True
            return len(actual_text) > 0
        except Exception:
            return True

    def _clear_input_field(self, locator: tuple, timeout: int = 5) -> bool:
        """Clear text from an input field using select-all + delete.

        Uses Ctrl+A to select all text, then Backspace to delete.
        More reliable than element.clear() for Qt/QML fields.

        Args:
            locator: Element locator tuple.
            timeout: Timeout for finding the element.

        Returns:
            bool: True if clearing was attempted, False if element not found.
        """
        from selenium.webdriver.common.keys import Keys

        element = self.find_element_safe(locator, timeout=timeout)
        if not element:
            return False

        if _is_ios(self.driver):
            # No Ctrl+A on iOS, and W3C key actions do not delete in a Qt
            # field. The locator may match the input's wrapper; the editable
            # element is the text field named under it, and typeText("\b")
            # on that element deletes.
            try:
                field = element
                if element.get_attribute("type") not in (
                    "XCUIElementTypeTextField", "XCUIElementTypeTextView"
                ):
                    prefix = xpath_string(element.get_attribute("name") or "")
                    field = self.driver.find_element(
                        "xpath",
                        f"//XCUIElementTypeTextField[starts-with(@name, {prefix})]"
                        f" | //XCUIElementTypeTextView[starts-with(@name, {prefix})]",
                    )
                # A centre tap puts the cursor mid-text, and backspace only
                # deletes what is before it: tap the field's right end, then
                # read the value back.
                for _ in range(2):
                    length = len(field.get_attribute("value") or "")
                    if length == 0:
                        return True
                    rect = field.rect
                    self.gestures.tap(
                        int(rect["x"] + rect["width"] - 4),
                        int(rect["y"] + rect["height"] / 2),
                    )
                    self._wait_for_keyboard_ios()
                    field.send_keys("\b" * (length + 2))
                if field.get_attribute("value"):
                    # The value read-back is not reliable on iOS; the caller's
                    # own check decides.
                    self.logger.warning("Field may not be empty after the iOS clear")
                return True
            except Exception as exc:
                self.logger.debug(f"iOS backspace clear failed: {exc}")
                return False

        try:
            element.click()

            # Select all with Ctrl+A, then delete (Ctrl is correct for Android)
            actions = ActionChains(self.driver)
            actions.key_down(Keys.CONTROL).send_keys("a").key_up(Keys.CONTROL)
            actions.send_keys(Keys.BACKSPACE)
            actions.perform()

            self.logger.debug("Cleared input field via Ctrl+A + Backspace")
            return True
        except Exception as exc:
            self.logger.debug(f"Select-all clear failed: {exc}")
            return False

    def _read_element_text(self, locator: tuple, timeout: int = 4) -> str | None:
        """Read the visible text from an element, trying multiple attributes.

        Checks text, content-desc, and value in order. Returns the first
        non-empty string found, or None if the element is missing or has
        no readable text.

        Args:
            locator: Element locator tuple.
            timeout: Timeout for finding the element.

        Returns:
            The element's text, or None.
        """
        element = self.find_element_safe(locator, timeout=timeout)
        if not element:
            return None

        for attr in ("text", "content-desc", "value"):
            try:
                raw = element.get_attribute(attr)
                if not raw or raw == "null":
                    continue
                value = raw.strip()
                # Strip [tid:...] suffix from Accessible.name values
                if " [tid:" in value:
                    value = value.split(" [tid:")[0].strip()
                if value:
                    return value
            except Exception:
                continue
        return None

    def long_press_element(self, element, duration: int = 800) -> bool:
        """Perform long-press gesture on element to trigger context menu.

        Delegates to ``gestures.element_long_press`` which uses W3C
        Actions on Android (real touch via ``pointerDown + pause(duration)
        + pointerUp``). Coordinate-based dispatch is required for QML
        widgets that expose ``clickable=false`` in the AT tree (e.g.
        wallet account rows, chat list items) — the elementId path
        routes through ``ACTION_LONG_CLICK`` and silently no-ops on
        those nodes.
        """
        if self.gestures.element_long_press(element, duration_ms=duration):
            self.logger.debug(f"Long-press performed (duration: {duration}ms)")
            return True
        return False

    def tap_coordinate_relative(self, element, x_offset: int, y_offset: int) -> bool:
        """Tap at coordinates relative to element position.

        Args:
            element: Reference element for coordinate calculation
            x_offset: X offset from element's left edge (can be negative)
            y_offset: Y offset from element's top edge (can be negative)

        Returns:
            bool: True if tap successful, False otherwise
        """
        try:
            rect = element.rect
            x = int(rect["x"] + x_offset)
            y = int(max(0, rect["y"] + y_offset))

            self.gestures.tap(x, y)
            self.logger.debug(f"Coordinate tap at ({x}, {y}) relative to element")
            return True
        except Exception as e:
            self.logger.debug(f"Coordinate tap failed: {e}")
            return False

    def is_on_screen(self, locator: tuple, timeout: float = 3) -> bool:
        """Visible, non-zero in size and horizontally inside the window. In
        portrait Qt slides panes sideways and XCUITest still reports them as
        visible; an element wholly off the display reports a zero rect at x=0."""
        width = self.driver.get_window_size()["width"]

        def inside_window() -> bool:
            for element in self.driver.find_elements(*locator):
                try:
                    rect = element.rect
                    if (
                        element.is_displayed()
                        and rect["width"] > 0
                        and rect["height"] > 0
                        and 0 <= rect["x"] < width
                    ):
                        return True
                except Exception:
                    continue
            return False

        return self.wait_for_condition(inside_window, timeout=timeout, poll_interval=0.5)

    def dismiss_popup_ios(self, locator: tuple, timeout: int = 3) -> bool:
        """iOS has no BACK key. A press outside a Qt popup closes it and is
        consumed, so it does not reach what lies under the tap point."""
        if not self.is_element_visible(locator, timeout=1):
            return True
        try:
            # Containers are not accessibility elements on iOS, so the locator
            # can match several children; stay outside all of them.
            rects = [e.rect for e in self.driver.find_elements(*locator)]
            top = min(r["y"] for r in rects)
            bottom = max(r["y"] + r["height"] for r in rects)
            height = self.driver.get_window_rect()["height"]
            if height - bottom > 80:
                y = int(bottom + (height - bottom) / 2)
            else:
                y = int(top / 2)
            self.gestures.tap(12, y)
        except Exception as exc:
            self.logger.debug("Outside tap to dismiss popup failed: %s", exc)
            return False
        return self.wait_for_invisibility(locator, timeout=timeout)

    def _gesture_tap_fallback(self, element, locator) -> bool:
        """Tap element using a real W3C touch event at its centre coords.

        QML widgets that expose ``clickable=false`` in the AT tree (e.g.
        ``StatusNavigationListItem`` in SettingsList) silently no-op the
        elementId-based tap path; coordinate dispatch fires the underlying
        MouseArea reliably.
        """
        if self.gestures.element_tap(element):
            self.logger.debug(f"Gesture tap fallback succeeded for {locator}")
            return True
        return False

    def restart_app(self, app_package: str | None = None) -> bool:
        """Restart the app within the current session."""
        return self.app_lifecycle.restart_app(app_package)

    def restart_app_with_data_cleared(self, app_package: str | None = None) -> bool:
        """Restart the app with all app data cleared (fresh app state)."""
        return self.app_lifecycle.restart_app_with_data_cleared(app_package)

    def wait_for_condition(
        self, condition_func, timeout: int | None = None, poll_interval: float = 0.1
    ) -> bool:
        effective_timeout = timeout or self.timeouts.get("element_wait", 30)
        deadline = time.time() + effective_timeout

        while time.time() < deadline:
            try:
                if condition_func():
                    return True
            except Exception:
                pass
            time.sleep(poll_interval)
        return False

    def _collect_element_text(self, root_element) -> str:
        """Collect all visible text from an element and its descendants.

        Harvests both 'text' and 'content-desc' attributes, deduplicating values.
        """
        values: list[str] = []
        self._append_element_text(root_element, values)

        try:
            descendants = root_element.find_elements("xpath", ".//*")
        except Exception:
            descendants = []

        for element in descendants:
            self._append_element_text(element, values)

        return " ".join(values).strip()

    def _append_element_text(self, element, target: list[str]) -> None:
        """Append non-empty text/content-desc values from element to target list."""
        for attr in ("text", "content-desc"):
            try:
                raw = element.get_attribute(attr)
                if not raw or raw == "null":
                    continue
                value = raw.strip()
                # Strip [tid:...] suffix from Accessible.name values
                if " [tid:" in value:
                    value = value.split(" [tid:")[0].strip()
            except Exception:
                continue
            if value and value not in target:
                target.append(value)

    def _wait_between_attempts(self, base_delay: float = 0.5) -> None:
        env_name = os.getenv("CURRENT_TEST_ENVIRONMENT", "browserstack").lower()
        if env_name in ("browserstack",):
            time.sleep(base_delay * 1.5)
        else:
            time.sleep(base_delay * 0.5)

    def _is_element_enabled(self, locator: tuple, timeout: int = 1) -> bool:
        try:
            element = self.find_element_safe(locator, timeout=timeout)
            if not element:
                return False
            return ElementStateChecker.is_enabled(element)
        except Exception:
            return False

    def _is_element_checked(self, locator: tuple) -> bool:
        try:
            element = self.find_element_safe(locator, timeout=1)
            if not element:
                return False
            return ElementStateChecker.is_checked(element)
        except Exception:
            return False

    def wait_for_element_enabled(self, locator: tuple, timeout: int | None = None) -> bool:
        """Wait until element is present and enabled."""
        effective_timeout = timeout or self.timeouts.get("element_wait", 10)

        def _is_enabled(driver):
            try:
                el = driver.find_element(*locator)
                return ElementStateChecker.is_enabled(el)
            except (NoSuchElementException, StaleElementReferenceException):
                return False

        try:
            WebDriverWait(self.driver, effective_timeout, poll_frequency=0.2).until(_is_enabled)
            return True
        except Exception:
            return False

    def wait_for_element_checked(self, locator: tuple, timeout: int | None = None) -> bool:
        """Wait until element is present and checked."""
        effective_timeout = timeout or self.timeouts.get("element_wait", 10)

        def _is_checked(driver):
            try:
                el = driver.find_element(*locator)
                return ElementStateChecker.is_checked(el)
            except (NoSuchElementException, StaleElementReferenceException):
                return False

        try:
            WebDriverWait(self.driver, effective_timeout, poll_frequency=0.2).until(_is_checked)
            return True
        except Exception:
            return False
