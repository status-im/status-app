import pytest
from allure_commons._allure import step

from gui.main_window import MainWindow

from constants import UserAccount
from scripts.utils.generators import random_password_string
from constants.onboarding import OnboardingMessages
from gui.screens.onboarding import ReturningLoginView
from helpers.onboarding_helper import sign_out


@pytest.mark.critical
@pytest.mark.onboarding
@pytest.mark.parametrize('error', [OnboardingMessages.PASSWORD_INCORRECT.value
                                   ])
def test_login_with_wrong_password(main_screen: MainWindow, user_account, error: str):

    with step('Verify that the user logged in correctly'):
        user_image = main_screen.left_panel.open_online_identifier()
        profile_popup = user_image.open_profile_popup_from_online_identifier()
        assert profile_popup.user_name == user_account.name
        main_screen.left_panel.click()

    with step('Sign out and input wrong password'):
        sign_out(main_screen)
        login_view = ReturningLoginView().wait_until_appears()
        login_view.log_in(UserAccount(
            name=user_account.name,
            password=random_password_string()
        ))

    with step('Verify that user cannot log in and the error appears'):
        assert error in login_view.password_validation_error
