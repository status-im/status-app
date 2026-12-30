from ..base_locators import BaseLocators


class PrivacyAndSecurityLocators(BaseLocators):
    THIRDPARTY_SERVICES_ITEM = BaseLocators.content_desc_contains("Third-party services")
    THIRDPARTY_SERVICES_ITEM_TEXT = BaseLocators.text_contains("Third-party services")
    DISABLE_AND_RELOGIN_BUTTON = BaseLocators.content_desc_contains(
        "Disable services and log in again"
    )
    DISABLE_AND_RELOGIN_BUTTON_TEXT = BaseLocators.text_contains(
        "Disable services and log in again"
    )
