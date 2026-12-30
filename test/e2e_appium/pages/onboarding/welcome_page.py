"""
Welcome Page for Status Desktop E2E Testing

Page object for the initial welcome screen in the onboarding flow.
"""

import time
import xml.etree.ElementTree as ET

from ..app import App
from ..base_page import BasePage
from locators.app_locators import AppLocators
from locators.onboarding.loading_screen_locators import LoadingScreenLocators
from locators.onboarding.push_notifications_locators import PushNotificationsLocators
from locators.onboarding.welcome_screen_locators import WelcomeScreenLocators
from locators.onboarding.zero_onboarding_locators import (
    CreateOrLoginPopupLocators,
    ZeroOnboardingBannerLocators,
)
from support.exceptions import is_session_fatal
from support.gestures import Gestures
from support.platform import is_ios
from support.screen_identity import BACKUP_MODAL, BACKUP_MODAL_SKIP

# Welcome counts once it has stayed up this long with no splash over it: the
# splash covers Welcome while the app creates its silent profile.
WELCOME_SETTLE_SECONDS = 2
# After the main app has shown this long without the popup opening (banner
# closed, or taps on it lost), leave through the profile menu; at most twice.
MENU_FALLBACK_AFTER_SECONDS = 20
MENU_ATTEMPTS = 2
# A Continue tap can close the popup without signing out (a tap outside the
# sheet). Once the main app still shows this long after it, start over.
CONTINUE_RETRY_AFTER_SECONDS = 10
# The app's screens reach the accessibility tree only after a touch; a
# wake tap is made at most this many times.
MAX_WAKES = 3
# Used when the session's capabilities do not name the app package.
STATUS_PACKAGE_PREFIX = "app.status.mobile"

FIRST_SCREEN_WELCOME = "welcome"
FIRST_SCREEN_SILENT_PROFILE = "silent_profile"


class WelcomePage(BasePage):
    """Page object for the Welcome screen"""

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = WelcomeScreenLocators()
        self.IDENTITY_LOCATOR = self.locators.WELCOME_PAGE
        self.reach_failure = ""

    def click_create_profile(self) -> bool:
        self.logger.info("Clicking 'Create profile' button")
        return self.try_click(self.locators.CREATE_PROFILE_BUTTON)

    def click_login(self) -> bool:
        self.logger.info("Clicking 'Log in' button")
        return self.try_click(self.locators.LOGIN_BUTTON)

    def is_silent_profile_banner_shown(self, timeout: float = 3) -> bool:
        """The main app's banner for a profile the app created silently."""
        return self.is_on_screen(ZeroOnboardingBannerLocators.SET_PASSWORD_BUTTON, timeout=timeout)

    def reach(self, timeout: float = 120) -> str | None:
        """Show Welcome from whatever a cold start shows.

        With no profile on the device and working secure storage, the app
        creates a profile silently and opens the main app instead of Welcome.
        That profile is left through Create / Log in and Continue, which signs
        out to Welcome.

        Returns FIRST_SCREEN_WELCOME or FIRST_SCREEN_SILENT_PROFILE, or None
        when Welcome was not reached; ``reach_failure`` then says why. The
        last round can run past ``timeout`` by its own probes, and by one
        profile-menu attempt.
        """
        deadline = time.monotonic() + timeout
        welcome_since = None
        main_since = None
        main_seen = False
        continued_at = None
        continue_tapped = False
        menu_attempts = 0
        wakes = 0
        self.reach_failure = ""
        while True:
            now = time.monotonic()
            if self._welcome_settled():
                welcome_since = welcome_since if welcome_since is not None else now
                if now - welcome_since >= WELCOME_SETTLE_SECONDS:
                    if not continue_tapped and not main_seen:
                        self.logger.info("Welcome is the first screen")
                        return FIRST_SCREEN_WELCOME
                    self.logger.info("Welcome shown after leaving the silent profile")
                    return FIRST_SCREEN_SILENT_PROFILE
            else:
                welcome_since = None
                # One quick probe and one tap per round: the suite's dismiss
                # helpers wait and retry, which would stall this loop.
                if self._is_on(CreateOrLoginPopupLocators.CONTINUE_BUTTON):
                    if self.try_click(CreateOrLoginPopupLocators.CONTINUE_BUTTON, timeout=2, max_attempts=1):
                        self.logger.info("Continue tapped; waiting for Welcome")
                        continued_at = time.monotonic()
                        continue_tapped = True
                        main_since = None
                elif self._is_on(PushNotificationsLocators.MAYBE_LATER_BUTTON):
                    self.try_click(PushNotificationsLocators.MAYBE_LATER_BUTTON, timeout=2, max_attempts=1)
                elif self._is_on(BACKUP_MODAL_SKIP) and self._is_present(BACKUP_MODAL):
                    self.try_click(BACKUP_MODAL_SKIP, timeout=2, max_attempts=1)
                elif self._is_on(AppLocators.INVITE_TO_STATUS_DIALOG):
                    # A wake tap on empty Messages hits Invite to Status and
                    # hides the main-app landmarks until the sheet is closed.
                    self.logger.info("Invite to Status is open; closing it")
                    if not self.try_click(
                        AppLocators.INVITE_TO_STATUS_CLOSE_BUTTON,
                        timeout=2,
                        max_attempts=1,
                    ):
                        self._close_invite_to_status()
                elif (banner := self._is_on(ZeroOnboardingBannerLocators.CREATE_OR_LOGIN_BUTTON)) or self._is_on(
                    AppLocators.MAIN_APP_ANY
                ):
                    seen = time.monotonic()
                    main_seen = True
                    if continued_at is not None and seen - continued_at >= CONTINUE_RETRY_AFTER_SECONDS:
                        self.logger.warning("Still on the main app after Continue; leaving it again")
                        continued_at = None
                    if continued_at is None:
                        main_since = main_since if main_since is not None else seen
                        if menu_attempts < MENU_ATTEMPTS and seen - main_since >= MENU_FALLBACK_AFTER_SECONDS:
                            menu_attempts += 1
                            main_since = None
                            self.logger.warning("No Create / Log in popup from the banner; using the profile menu")
                            if not self._try_create_or_login_from_profile_menu():
                                self.reach_failure = (
                                    "The main app showed, and its profile menu has no Create / Log in: "
                                    "a profile with its own password may be logged in"
                                )
                                self.dump_page_source("reach_welcome_failure")
                                return None
                        elif banner:
                            self.logger.info("Silent profile shown; tapping Create / Log in on its banner")
                            self.try_click(
                                ZeroOnboardingBannerLocators.CREATE_OR_LOGIN_BUTTON, timeout=2, max_attempts=1
                            )
                elif continued_at is None and wakes < MAX_WAKES and self._app_tree_closed():
                    wakes += 1
                    self._wake(wakes)
            if time.monotonic() >= deadline:
                self.reach_failure = self._describe_failure(timeout, main_seen, continue_tapped)
                if wakes:
                    self.reach_failure += f" ({wakes} wake tap(s) made)"
                self.dump_page_source("reach_welcome_failure")
                return None

    def _welcome_settled(self) -> bool:
        return self._is_on(self.locators.CREATE_PROFILE_BUTTON) and not self._is_present(
            LoadingScreenLocators.SPLASH_SCREEN_PARTIAL
        )

    def _is_on(self, locator: tuple) -> bool:
        return self.is_on_screen(locator, timeout=1)

    def _is_present(self, locator: tuple) -> bool:
        return bool(self.driver.find_elements(*locator))

    def _app_tree_closed(self) -> bool:
        """True when the app's own window is in front but none of its QML
        items are in the tree yet. A screen from another package (the
        launcher, a system dialog) or an unreadable page is not closed."""
        if is_ios(self.driver):
            return False
        try:
            root = ET.fromstring(self.driver.page_source.encode("utf-8"))
        except Exception as exc:
            if is_session_fatal(exc):
                raise
            self.logger.warning("Could not read the page source to check the app's tree: %s", exc)
            return False
        package = self._app_package()
        app_window = False
        for node in root.iter():
            node_package = node.get("package") or ""
            if not ((node_package == package) if package else node_package.startswith(STATUS_PACKAGE_PREFIX)):
                continue
            app_window = True
            # A QML item has an objectName as its resource-id (the object
            # tree path, or the bare name) on current Android, or a [tid:]
            # content-desc on older Android; the host views have none, or
            # an android:id one.
            resource_id = node.get("resource-id") or ""
            if resource_id and not resource_id.startswith("android:id/"):
                return False
            if "[tid:" in (node.get("content-desc") or ""):
                return False
        return app_window

    def _app_package(self) -> str:
        caps = getattr(self.driver, "capabilities", None) or {}
        return caps.get("appium:appPackage") or caps.get("appPackage") or ""

    def _try_create_or_login_from_profile_menu(self) -> bool:
        """False only when the open profile menu has no Create / Log in."""
        app = App(self.driver)
        if not self._is_present(AppLocators.PROFILE_MENU_CONTAINER) and not app.open_profile_menu():
            self.logger.warning("Profile menu did not open")
            return True
        if not app.wait_for_profile_menu(timeout=5):
            self.logger.warning("Profile menu did not open")
            return True
        # The menu scrolls, and on a short phone Create / Log in sits below its fold.
        self.scroll_to_element(
            AppLocators.CREATE_OR_LOGIN_ACTION,
            container_locator=AppLocators.PROFILE_MENU_CONTAINER,
            max_swipes=3,
            timeout=1,
        )
        if not self.is_on_screen(AppLocators.CREATE_OR_LOGIN_ACTION, timeout=2):
            if not self._is_present(AppLocators.CREATE_OR_LOGIN_ACTION):
                return False
            self.logger.warning("Create / Log in is in the profile menu but not on screen; closing the menu")
            self._close_profile_menu()
            return True
        self.try_click(AppLocators.CREATE_OR_LOGIN_ACTION, timeout=2, max_attempts=1)
        if not self.is_on_screen(CreateOrLoginPopupLocators.CONTINUE_BUTTON, timeout=5) and self._is_present(
            AppLocators.PROFILE_MENU_CONTAINER
        ):
            self.logger.warning("Create / Log in in the profile menu not taken; closing the menu")
            self._close_profile_menu()
        return True

    def _close_profile_menu(self) -> None:
        if is_ios(self.driver):
            self.dismiss_popup_ios(AppLocators.PROFILE_MENU_CONTAINER)
        else:
            self.driver.back()

    def _close_invite_to_status(self) -> None:
        if is_ios(self.driver):
            self.dismiss_popup_ios(AppLocators.INVITE_TO_STATUS_DIALOG)
        else:
            self.driver.back()

    def _wake(self, number: int) -> None:
        """Touch the screen centre, as the suite's activation tap does, so the
        app's tree opens; only called while it is closed."""
        if is_ios(self.driver):
            return
        size = self.driver.get_window_size()
        tapped = Gestures(self.driver).activation_tap()
        log = self.logger.info if tapped else self.logger.warning
        log(
            "Wake tap %d of %d at the centre of a %sx%s window: %s",
            number,
            MAX_WAKES,
            size.get("width"),
            size.get("height"),
            "made" if tapped else "failed",
        )

    @staticmethod
    def _describe_failure(timeout: float, main_seen: bool, continue_tapped: bool) -> str:
        if continue_tapped:
            return f"Welcome not shown within {timeout:.0f} s: Continue was tapped on the Create / Log in popup"
        if main_seen:
            return (
                f"Welcome not shown within {timeout:.0f} s: the main app showed, "
                "but leaving it through Create / Log in did not reach the popup's Continue"
            )
        return f"Neither Welcome nor the main app appeared within {timeout:.0f} s"
