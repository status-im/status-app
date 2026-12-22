from typing import Optional

from ..base_page import BasePage
from support.platform import is_ios
from locators.settings.password_change_locators import PasswordChangeLocators
from support.element_state_checker import ElementStateChecker
from .authentication_popup import AuthenticationPopup
from .change_password_modal import ChangePasswordModal


class PasswordChangePage(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = PasswordChangeLocators()

    def is_loaded(self, timeout: Optional[int] = 10) -> bool:
        # On iOS "Enter current password" is only the field's placeholder,
        # never an accessible label, so the input itself is the anchor.
        if is_ios(self.driver):
            return self.is_element_visible(
                self.locators.CURRENT_PASSWORD_INPUT, timeout=timeout
            )
        if not self.is_element_visible(
            self.locators.CURRENT_PASSWORD_CONTAINER, timeout=timeout
        ):
            return False
        return self.is_element_visible(
            self.locators.CURRENT_PASSWORD_INPUT, timeout=timeout
        )

    def change_password(
        self, current_password: str, new_password: str
    ) -> Optional[ChangePasswordModal]:
        if not self.is_loaded(timeout=10):
            self.logger.error("Password change page did not load")
            return None

        if not self.qt_safe_input(self.locators.CURRENT_PASSWORD_INPUT, current_password, verify=False):
            self.logger.error("Failed to populate current password field")
            return None
        self.hide_keyboard()

        if not self.qt_safe_input(self.locators.NEW_PASSWORD_INPUT, new_password, verify=False):
            self.logger.error("Failed to populate new password field")
            return None
        self.hide_keyboard()

        if not self.qt_safe_input(self.locators.CONFIRM_PASSWORD_INPUT, new_password, verify=False):
            self.logger.error("Failed to populate confirm password field")
            return None
        self.hide_keyboard()

        if not self.wait_for_element_enabled(self.locators.CHANGE_PASSWORD_BUTTON, timeout=8):
            self.logger.error("Change password button did not become enabled")
            return None

        modal = ChangePasswordModal(self.driver)
        try:
            self.click(self.locators.CHANGE_PASSWORD_BUTTON, timeout=5)
        except Exception as e:
            self.logger.error(f"Failed to click change password button: {e}")
            return None

        if modal.is_displayed(timeout=10):
            return modal

        self.logger.error("Change password modal did not appear after clicking button")
        return None

    def is_stay_logged_in_visible(self, timeout: int = 5) -> bool:
        return self.is_element_visible(self.locators.STAY_LOGGED_IN_SWITCH, timeout=timeout)

    def has_stay_logged_in_info_button(self, timeout: int = 5) -> bool:
        return self.is_element_visible(self.locators.STAY_LOGGED_IN_INFO_BUTTON, timeout=timeout)

    def is_stay_logged_in_on(self) -> Optional[bool]:
        switch = self.find_element_safe(self.locators.STAY_LOGGED_IN_SWITCH, timeout=5)
        if switch is None:
            return None
        return ElementStateChecker.is_checked(switch)

    def tap_stay_logged_in(self) -> Optional[AuthenticationPopup]:
        """Tap the switch and return the authentication popup it opens."""
        if not self.try_click(self.locators.STAY_LOGGED_IN_SWITCH, timeout=5, catch_driver_errors=True):
            self.logger.error("Failed to tap the 'Stay logged in' switch")
            return None
        popup = AuthenticationPopup(self.driver)
        return popup if popup.is_displayed(timeout=10) else None

    def set_stay_logged_in(self, enabled: bool, password: str) -> bool:
        if self.is_stay_logged_in_on() == enabled:
            return True
        popup = self.tap_stay_logged_in()
        if popup is None:
            self.logger.error("No authentication popup after tapping the switch")
            self.dump_page_source("stay_logged_in_no_auth_popup")
            return False
        if not popup.authenticate(password):
            return False
        return self.wait_for_condition(
            lambda: self.is_stay_logged_in_on() == enabled, timeout=10, poll_interval=0.3
        )
