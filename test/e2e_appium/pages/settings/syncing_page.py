from typing import Optional

from ..base_page import BasePage
from locators.settings.syncing_locators import SyncingSettingsLocators


class SyncingSettingsPage(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = SyncingSettingsLocators()

    def is_loaded(self, timeout: Optional[int] = 10) -> bool:
        return self.is_element_visible(self.locators.SETUP_SYNCING_BUTTON, timeout=timeout)

    def click_setup_syncing(self, timeout: Optional[int] = None) -> bool:
        self.logger.info("Clicking 'Setup Syncing'")
        return self.try_click(self.locators.SETUP_SYNCING_BUTTON, timeout=timeout)

    def is_setup_syncing_popup_displayed(self, timeout: Optional[int] = None) -> bool:
        return self.is_element_visible(self.locators.SETUP_SYNCING_POPUP, timeout=timeout)

    def is_setup_syncing_popup_present(self) -> bool:
        return self.is_element_present(self.locators.SETUP_SYNCING_POPUP)

    def setup_syncing_popup_appears_within(self, window: float) -> bool:
        return self.element_appears_within(self.locators.SETUP_SYNCING_POPUP, window)

    def is_sync_code_displayed(self, timeout: Optional[int] = None) -> bool:
        """The popup's code view, which it shows only when pairing started."""
        return self.is_element_visible(self.locators.SYNC_CODE_COPY_BUTTON, timeout=timeout)
