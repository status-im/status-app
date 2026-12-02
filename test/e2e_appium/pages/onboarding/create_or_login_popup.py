from ..base_page import BasePage
from locators.onboarding.zero_onboarding_locators import CreateOrLoginPopupLocators


class CreateOrLoginPopup(BasePage):
    """The confirmation a zero profile gets before it leaves for Welcome."""

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = CreateOrLoginPopupLocators()
        self.IDENTITY_LOCATOR = self.locators.POPUP

    def is_cancel_button_present(self) -> bool:
        return self.is_element_present(self.locators.CANCEL_BUTTON)

    def is_continue_button_present(self) -> bool:
        return self.is_element_present(self.locators.CONTINUE_BUTTON)

    def click_cancel(self, timeout: int | None = None) -> bool:
        self.logger.info("Clicking 'Cancel' in the Create / Log in confirmation")
        return self.try_click(self.locators.CANCEL_BUTTON, timeout=timeout)

    def click_continue(self, timeout: int | None = None) -> bool:
        self.logger.info("Clicking 'Continue' in the Create / Log in confirmation")
        return self.try_click(self.locators.CONTINUE_BUTTON, timeout=timeout)

    def wait_until_closed(self, timeout: int | None = None) -> bool:
        return self.wait_for_invisibility(self.locators.POPUP, timeout=timeout)
