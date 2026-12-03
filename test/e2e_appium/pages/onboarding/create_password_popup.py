from ..base_page import BasePage
from locators.onboarding.zero_onboarding_locators import CreatePasswordPopupLocators


class CreatePasswordPopup(BasePage):
    """The popup in which a zero profile sets its password."""

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = CreatePasswordPopupLocators()
        self.IDENTITY_LOCATOR = self.locators.POPUP_WITH_DEFAULT_TITLE

    def is_copy_address_popup_displayed(self, timeout: int | None = None) -> bool:
        """The popup under the title that Copy address gives it."""
        return self.is_element_visible(
            self.locators.POPUP_WITH_COPY_ADDRESS_TITLE, timeout=timeout
        )

    def enter_password(self, password: str, timeout: int | None = None) -> bool:
        self.logger.info("Entering the new password")
        return self.qt_safe_input(self.locators.PASSWORD_INPUT, password, timeout=timeout)

    def confirm_password(self, password: str, timeout: int | None = None) -> bool:
        self.logger.info("Confirming the new password")
        return self.qt_safe_input(
            self.locators.PASSWORD_CONFIRM_INPUT, password, timeout=timeout
        )

    def click_set_password(self, timeout: int | None = None) -> bool:
        self.logger.info("Clicking 'Set password' in the popup")
        return self.try_click(self.locators.SET_PASSWORD_BUTTON, timeout=timeout)

    def click_cancel(self, timeout: int | None = None) -> bool:
        self.logger.info("Clicking 'Cancel' in the set-password popup")
        return self.try_click(self.locators.CANCEL_BUTTON, timeout=timeout)

    def wait_until_closed(self, timeout: int | None = None) -> bool:
        """Under any title."""
        return self.wait_for_invisibility(self.locators.POPUP, timeout=timeout)
