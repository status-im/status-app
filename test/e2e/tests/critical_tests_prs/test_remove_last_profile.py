import pytest
from allure_commons._allure import step

from gui.main_window import MainWindow

from configs.system import get_platform
from driver.aut import AUT
from gui.screens.onboarding import ReturningLoginView
from helpers.onboarding_helper import open_welcome_screen, sign_out, wait_until_zero_profile_main_window


def _assert_welcome_screen():
    welcome = open_welcome_screen()
    assert welcome.log_in_button.is_visible
    assert not ReturningLoginView().is_visible


@pytest.mark.critical
@pytest.mark.onboarding
def test_remove_last_profile_shows_welcome(aut: AUT, main_screen: MainWindow, user_account):
    with step('Sign out to the login screen'):
        sign_out(main_screen)
        ReturningLoginView().wait_until_appears()

    with step('Remove the only profile from Manage profiles'):
        ReturningLoginView().open_manage_profiles().delete_profile_by_name(user_account.name)

    with step('Welcome screen is shown after the last profile is removed'):
        _assert_welcome_screen()

    with step('Restart with an empty data dir'):
        aut.restart()
        main_screen.prepare()
        # Ad-hoc macOS builds have no keychain, so a silent profile is not created.
        if get_platform() == 'Darwin':
            _assert_welcome_screen()
        else:
            wait_until_zero_profile_main_window(main_screen)
