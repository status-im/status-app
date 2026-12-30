from typing import Optional

from locators.settings.privacy_locators import PrivacyAndSecurityLocators

from ..base_page import BasePage
from .thirdparty_services_popup import ThirdpartyServicesPopup


class PrivacyAndSecurityPage(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = PrivacyAndSecurityLocators()

    def is_loaded(self, timeout: Optional[int] = 10) -> bool:
        return self.is_element_visible(
            self.locators.THIRDPARTY_SERVICES_ITEM, timeout=timeout
        ) or self.is_element_visible(
            self.locators.THIRDPARTY_SERVICES_ITEM_TEXT, timeout=2
        )

    def open_thirdparty_services_popup(self) -> Optional[ThirdpartyServicesPopup]:
        if not self.try_click(
            self.locators.THIRDPARTY_SERVICES_ITEM,
            fallback_locators=[self.locators.THIRDPARTY_SERVICES_ITEM_TEXT],
        ):
            return None
        popup = ThirdpartyServicesPopup(self.driver)
        return popup if popup.is_displayed(timeout=10) else None
