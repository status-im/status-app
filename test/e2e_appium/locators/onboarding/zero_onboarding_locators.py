from ..base_locators import BaseLocators
from .password_screen_locators import PasswordScreenLocators


class ZeroOnboardingBannerLocators(BaseLocators):
    """The orange banner of a profile whose password the app generated
    (ZeroOnboardingBanner.qml inside a collapsible ModuleWarning)."""

    SET_PASSWORD_BUTTON = BaseLocators.tid("setPasswordButton")
    CREATE_OR_LOGIN_BUTTON = BaseLocators.tid("createOrLoginButton")
    # ModuleWarning's closeButton has one object name for both of its roles;
    # only its accessible name says whether it collapses or closes the banner.
    COLLAPSE_BUTTON = BaseLocators.label_exact("Collapse warning")
    # Collapsed, the banner is a small sign with this name and no buttons.
    COLLAPSED_SIGN = BaseLocators.label_exact("Expand warning")
    BANNER_OR_COLLAPSED_SIGN = BaseLocators.xpath(
        f"{SET_PASSWORD_BUTTON[1]} | {COLLAPSED_SIGN[1]}"
    )


class CreatePasswordPopupLocators(BaseLocators):
    """The set-password popup of a zero profile (CreatePasswordPopup.qml).
    Its accessible name is its title, and the title says what opened it."""

    DEFAULT_TITLE = "Create profile password"
    COPY_ADDRESS_TITLE = "Set password to copy address"

    POPUP = BaseLocators.object_name_contains("CreatePasswordPopup")
    POPUP_WITH_DEFAULT_TITLE = BaseLocators.label_exact(DEFAULT_TITLE)
    POPUP_WITH_COPY_ADDRESS_TITLE = BaseLocators.label_exact(COPY_ADDRESS_TITLE)

    # The popup embeds the PasswordView that onboarding's password screen uses.
    PASSWORD_INPUT = PasswordScreenLocators.PASSWORD_INPUT
    PASSWORD_CONFIRM_INPUT = PasswordScreenLocators.PASSWORD_CONFIRM_INPUT
    SET_PASSWORD_BUTTON = BaseLocators.tid("createPasswordConfirmButton")
    CANCEL_BUTTON = BaseLocators.tid("createPasswordCancelButton")


class CreateOrLoginPopupLocators(BaseLocators):
    """The confirmation that Create / Log in opens for a zero profile
    (CreateOrLoginConfirmationPopup.qml)."""

    TITLE = "Create or log in to another profile?"

    POPUP = BaseLocators.label_exact(TITLE)
    CANCEL_BUTTON = BaseLocators.tid("confirmationDialogCancelButton")
    CONTINUE_BUTTON = BaseLocators.tid("createOrLoginContinueButton")
