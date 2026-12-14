from ..base_locators import BaseLocators


class ZeroOnboardingBannerLocators(BaseLocators):
    """The banner of a profile the app created silently, until the user sets
    a password (ZeroOnboardingBanner.qml)."""

    SET_PASSWORD_BUTTON = BaseLocators.tid("setPasswordButton")
    CREATE_OR_LOGIN_BUTTON = BaseLocators.tid("createOrLoginButton")


class CreateOrLoginPopupLocators(BaseLocators):
    """The confirmation that Create / Log in opens for that profile
    (CreateOrLoginConfirmationPopup.qml)."""

    CONTINUE_BUTTON = BaseLocators.tid("createOrLoginContinueButton")
