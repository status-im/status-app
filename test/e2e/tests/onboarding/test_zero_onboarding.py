import pytest
from allure_commons._allure import step

from configs.system import get_platform
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC
from driver.aut import AUT
from gui.main_window import MainWindow
from gui.screens.onboarding import ReturningLoginView
from helpers.onboarding_helper import (
    assert_zero_profile_menu,
    continue_create_or_login_from_zero_profile,
    profile_key_uids_on_disk,
    profile_name_from_menu,
    set_zero_profile_password_from_menu,
    sign_out,
    wait_until_zero_profile_main_window,
)
from scripts.utils.generators import random_password_string

from . import marks

pytestmark = [
    marks,
    pytest.mark.skipif(
        get_platform() == 'Darwin',
        reason='Ad-hoc macOS builds have no keychain; zero-onboarding is unavailable',
    ),
]


@pytest.mark.spec('SC-ZOB-01')
def test_first_launch_opens_the_app_without_onboarding(aut: AUT, main_window: MainWindow):
    with step('A fresh data dir opens the app'):
        wait_until_zero_profile_main_window(main_window)

    with step('The profile menu offers to set a password'):
        assert_zero_profile_menu(main_window)


@pytest.mark.spec('SC-ZOB-04')
def test_relaunch_opens_the_same_profile_without_a_prompt(aut: AUT, main_window: MainWindow):
    wait_until_zero_profile_main_window(main_window)
    with step('Read the profile'):
        before = profile_name_from_menu(main_window)

    with step('Restart'):
        aut.restart()
        main_window.prepare()
        wait_until_zero_profile_main_window(main_window)

    with step('The same profile is open, still without its own password'):
        assert profile_name_from_menu(main_window) == before
        assert_zero_profile_menu(main_window)
        assert not ReturningLoginView().login_password_input.is_visible, (
            'Restart asked for a password'
        )


@pytest.mark.spec('SC-ZOB-09')
def test_set_password_then_relaunch_is_a_regular_profile(aut: AUT, main_window: MainWindow):
    wait_until_zero_profile_main_window(main_window)
    with step('Set a password from the profile menu'):
        set_zero_profile_password_from_menu(main_window, random_password_string())

    with step('Restart opens the app with that password saved'):
        aut.restart()
        main_window.prepare()
        wait_until_zero_profile_main_window(main_window)

    with step('The profile menu no longer offers Set password'):
        menu = main_window.left_panel.open_online_identifier()
        assert menu.settings_button.is_visible, 'Profile menu did not open'
        assert not menu.set_password_button.is_visible, (
            'Set password is still in the profile menu after a restart'
        )
        menu.close(main_window)


@pytest.mark.spec('SC-ZOB-08')
def test_leaving_create_profile_keeps_the_zero_profile(aut: AUT, main_window: MainWindow):
    wait_until_zero_profile_main_window(main_window)
    with step('Read the profile'):
        before = profile_name_from_menu(main_window)

    with step('Continue into onboarding and stop on the create-profile screen'):
        continue_create_or_login_from_zero_profile(main_window).open_create_your_profile_view()

    with step('Restart'):
        aut.restart()
        main_window.prepare()
        wait_until_zero_profile_main_window(main_window)

    with step('The zero profile is still the one that opens'):
        assert profile_name_from_menu(main_window) == before
        assert_zero_profile_menu(main_window)


@pytest.mark.spec('SC-ZOB-20')
@pytest.mark.timeout(600)
def test_creating_another_profile_removes_the_zero_profile(
        aut: AUT, main_window: MainWindow, user_account):
    wait_until_zero_profile_main_window(main_window)
    with step('Read the zero profile and the files it left'):
        zero_name = profile_name_from_menu(main_window)
        before = profile_key_uids_on_disk(aut.app_data)
        assert before, f'No profile files under {aut.app_data}'

    with step('Create another profile'):
        continue_create_or_login_from_zero_profile(main_window)
        main_window.create_profile_from_welcome(user_account)

    with step('The zero profile files are gone'):
        left = before & profile_key_uids_on_disk(aut.app_data)
        assert not left, f'Zero profile files are still on disk: {left}'

    with step('Sign out: the login screen does not offer the zero profile'):
        sign_out(main_window)
        login = ReturningLoginView()
        login.user_selector_button.wait_until_appears(APP_LOAD_TIMEOUT_MSEC)
        shown = str(login.user_selector_button.object.label)
        assert shown != zero_name, f'Login still offers the zero profile {zero_name!r}'