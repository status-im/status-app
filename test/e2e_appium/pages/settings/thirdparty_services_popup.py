from typing import Optional

from locators.settings.privacy_locators import PrivacyAndSecurityLocators

from ..base_page import BasePage


class ThirdpartyServicesPopup(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = PrivacyAndSecurityLocators()

    def is_displayed(self, timeout: Optional[int] = 10) -> bool:
        return self.is_element_visible(
            self.locators.DISABLE_AND_RELOGIN_BUTTON, timeout=timeout
        ) or self.is_element_visible(
            self.locators.DISABLE_AND_RELOGIN_BUTTON_TEXT, timeout=2
        )

    def disable_and_relogin(self) -> bool:
        return self.try_click(
            self.locators.DISABLE_AND_RELOGIN_BUTTON,
            fallback_locators=[self.locators.DISABLE_AND_RELOGIN_BUTTON_TEXT],
        )
