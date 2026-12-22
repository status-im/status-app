from locators.settings.password_change_locators import AuthenticationPopupLocators

from ..base_page import BasePage


class AuthenticationPopup(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = AuthenticationPopupLocators()

    def is_displayed(self, timeout: int = 10) -> bool:
        return self.is_element_visible(self.locators.PASSWORD_INPUT, timeout=timeout)

    def authenticate(self, password: str, timeout: int = 15) -> bool:
        if not self.is_displayed(timeout=timeout):
            self.logger.error("Authentication popup did not appear")
            self.dump_page_source("authentication_popup_missing")
            return False
        if not self.qt_safe_input(self.locators.PASSWORD_INPUT, password, verify=False):
            self.logger.error("Failed to type the password into the authentication popup")
            return False
        self.hide_keyboard()
        if not self.wait_for_element_enabled(self.locators.SUBMIT_BUTTON, timeout=5):
            self.logger.error("Authentication submit button did not become enabled")
            return False
        if not self.try_click(self.locators.SUBMIT_BUTTON, timeout=5, catch_driver_errors=True):
            self.logger.error("Failed to tap the authentication submit button")
            return False
        if not self.wait_for_invisibility(self.locators.PASSWORD_INPUT, timeout=timeout):
            self.logger.error("Authentication popup stayed open after submit")
            self.dump_page_source("authentication_popup_still_open")
            return False
        return True

    def close(self, timeout: int = 10) -> bool:
        """Close the popup without entering the password."""
        if not self.try_click(self.locators.CLOSE_BUTTON, timeout=5, catch_driver_errors=True):
            self.logger.error("Failed to tap the authentication popup's close button")
            return False
        return self.wait_for_invisibility(self.locators.PASSWORD_INPUT, timeout=timeout)
