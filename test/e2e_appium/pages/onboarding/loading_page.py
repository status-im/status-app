"""
Loading Page for Status Desktop E2E Testing

Page object for splash during onboarding.
"""

from selenium.webdriver.support.ui import WebDriverWait
from selenium.webdriver.support import expected_conditions as EC
from selenium.common.exceptions import (
    TimeoutException,
    WebDriverException,
    NoSuchWindowException,
    InvalidSessionIdException,
)

from ..base_page import BasePage
from locators.messaging.chat_locators import ChatLocators
from locators.onboarding.loading_screen_locators import LoadingScreenLocators
from locators.wallet.accounts_locators import WalletAccountsLocators
from support.app_foreground import status_unavailable_reason
from support.gestures import Gestures


class SplashScreen(BasePage):
    """Page object for the Loading/Splash screen during onboarding"""

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = LoadingScreenLocators()
        self.IDENTITY_LOCATOR = self.locators.SPLASH_SCREEN_PARTIAL

    def is_progress_bar_visible(self) -> bool:
        return self.is_element_visible(self.locators.PROGRESS_BAR)

    def wait_for_loading_completion(self, timeout: int = 120) -> bool:
        """Wait for loading to complete using explicit invisibility wait."""
        self.logger.info(f"Waiting for loading completion (timeout: {timeout}s)")
        try:
            wait = WebDriverWait(self.driver, timeout)
            wait.until(
                EC.invisibility_of_element_located(self.locators.SPLASH_SCREEN_PARTIAL)
            )
            self.logger.info("Loading completed - screen disappeared")
            return self._status_ready_after_loading()
        except (NoSuchWindowException, InvalidSessionIdException) as e:
            self.logger.error(
                f"WebDriver session ended during loading wait: {type(e).__name__}: {e}"
            )
            return False
        except WebDriverException as e:
            # Qt's a11y tree is empty until the first input after the splash, so
            # a stale error here means loading is completing, not a dead session.
            # Wake the tree with a tap, then re-confirm the splash is gone.
            self.logger.warning(
                f"WebDriver error during loading wait: {type(e).__name__}: {e}"
            )
            try:
                Gestures(self.driver).activation_tap()
            except Exception as tap_exc:
                self.logger.warning("activation tap after stale event failed: %s", tap_exc)
            try:
                WebDriverWait(self.driver, 30).until(
                    EC.invisibility_of_element_located(self.locators.SPLASH_SCREEN_PARTIAL)
                )
                self.logger.info("Loading completed (a11y tree woken by tap; splash gone)")
                return self._status_ready_after_loading()
            except (NoSuchWindowException, InvalidSessionIdException):
                self.logger.error("WebDriver session genuinely ended during loading wait")
                return False
            except WebDriverException:
                self.logger.warning("Splash still present after activation tap; loading not confirmed")
                return False
        except TimeoutException:
            self.logger.warning(
                f"Loading did not complete within {timeout} seconds; checking main app state"
            )
            try:
                if (
                    self.is_element_visible(ChatLocators.ADD_MENU_BUTTON, timeout=5)
                    or self.is_element_visible(WalletAccountsLocators.ADD_ACCOUNT_BUTTON, timeout=5)
                ):
                    self.logger.info(
                        "Main app landmark visible despite splash locator; continuing"
                    )
                    return self._status_ready_after_loading()
            except Exception:
                pass
            return False
        except Exception:
            self.logger.warning(
                "Unexpected error while waiting for loading completion", exc_info=True
            )
            return False

    def _status_ready_after_loading(self) -> bool:
        reason = status_unavailable_reason(self.driver)
        if reason:
            self.logger.error("Loading wait ended without Status in front: %s", reason)
        return reason is None
