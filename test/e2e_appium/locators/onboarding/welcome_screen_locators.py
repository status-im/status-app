from ..base_locators import BaseLocators

class WelcomeScreenLocators(BaseLocators):

    # Screen identification
    WELCOME_PAGE = BaseLocators.label_contains("Welcome to Status")

    CREATE_PROFILE_BUTTON = BaseLocators.tid("btnCreateProfile")
    LOGIN_BUTTON = BaseLocators.label_exact("Log in")
    LOGIN_BUTTON_BY_ID = BaseLocators.tid("btnLogin")

    ONBOARDING_LAYOUT = BaseLocators.object_name_contains("startupOnboardingLayout")
