from ..base_page import BasePage
from locators.onboarding.zero_onboarding_locators import ZeroOnboardingBannerLocators


class ZeroOnboardingBanner(BasePage):
    """The orange banner a zero profile shows until the user sets a password."""

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = ZeroOnboardingBannerLocators()
        self.IDENTITY_LOCATOR = self.locators.SET_PASSWORD_BUTTON

    def is_banner_or_sign_displayed(self, timeout: int | None = None) -> bool:
        """The banner, open or collapsed to its sign."""
        return self.is_element_visible(self.locators.BANNER_OR_COLLAPSED_SIGN, timeout=timeout)

    def banner_or_sign_appears_within(self, window: float) -> bool:
        return self.element_appears_within(self.locators.BANNER_OR_COLLAPSED_SIGN, window)

    def is_collapsed(self, timeout: int | None = None) -> bool:
        return self.is_element_visible(self.locators.COLLAPSED_SIGN, timeout=timeout)

    def click_set_password(self, timeout: int | None = None) -> bool:
        self.logger.info("Clicking 'Set password' on the zero onboarding banner")
        return self.try_click(self.locators.SET_PASSWORD_BUTTON, timeout=timeout)

    def click_create_or_login(self, timeout: int | None = None) -> bool:
        self.logger.info("Clicking 'Create / Log in' on the zero onboarding banner")
        return self.try_click(self.locators.CREATE_OR_LOGIN_BUTTON, timeout=timeout)

    def click_collapse(self, timeout: int | None = None) -> bool:
        self.logger.info("Collapsing the zero onboarding banner")
        return self.try_click(self.locators.COLLAPSE_BUTTON, timeout=timeout)

    def click_expand(self, timeout: int | None = None) -> bool:
        self.logger.info("Expanding the zero onboarding banner")
        return self.try_click(self.locators.COLLAPSED_SIGN, timeout=timeout)
