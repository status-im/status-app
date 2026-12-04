import allure

import configs
import driver
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC, UI_LOAD_TIMEOUT_MSEC
from gui.components.education_popup import EducationPopup
from gui.components.enable_biometrics_popup import EnableBiometricsPopup
from gui.components.splash_screen import SplashScreen
from gui.screens.onboarding import OnboardingWelcomeToStatusView, ReturningLoginView
from helpers.chat_helper import skip_message_backup_popup_if_visible


def open_create_profile_view():
    return OnboardingWelcomeToStatusView().wait_until_appears().open_create_your_profile_view()


def open_create_password_view():
    return open_create_profile_view().open_password_view()


@allure.step('Wait until login screen is shown')
def wait_until_login_screen(timeout_msec: int = APP_LOAD_TIMEOUT_MSEC):
    ReturningLoginView().wait_until_appears(timeout_msec)


def login_with_password_on_macos(main_window, user_account) -> bool:
    # TODO: remove when proper signing is in place.
    # Ad-hoc signed macOS builds cannot use the data-protection keychain, so
    # stay-logged-in never stores a credential and startup stops at the login screen.
    if configs.system.get_platform() != 'Darwin':
        return False
    wait_until_login_screen()
    main_window.authorize_user(user_account)
    return True


@allure.step('Wait until automatic login reaches the main window')
def wait_until_auto_logged_in(main_window, timeout_msec: int = APP_LOAD_TIMEOUT_MSEC):
    login = ReturningLoginView()
    assert driver.wait_until(
        lambda: main_window.left_panel.messages_button.is_visible and not login.is_visible,
        timeout_msec,
    ), 'Automatic login did not reach the main window'
    skip_post_login_popups_if_visible()


@allure.step('Sign out from settings')
def sign_out(main_window):
    skip_post_login_popups_if_visible()
    main_window.left_panel.open_settings().left_panel.open_sign_out().sign_out()
    wait_until_login_screen()


@allure.step('Wait until user is logged in')
def wait_until_logged_in(main_window):
    SplashScreen().wait_until_appears().wait_until_hidden(APP_LOAD_TIMEOUT_MSEC)
    skip_post_login_popups_if_visible()
    main_window.left_panel.messages_button.wait_until_appears(APP_LOAD_TIMEOUT_MSEC)


def import_seed_and_log_in(create_your_profile_view, seed_phrase, user_account):
    seed_view = create_your_profile_view.open_seed_phrase_view()
    seed_view.fill_in_seed_phrase_grid(seed_phrase.split(), autocomplete=False)
    create_password_view = seed_view.continue_import()
    create_password_view.create_password(user_account.password)
    splash_screen = SplashScreen().wait_until_appears()
    splash_screen.wait_until_hidden(APP_LOAD_TIMEOUT_MSEC)


@allure.step('Skip Education popup if visible')
def skip_education_popup_if_visible(attempts=4):
    education_popup = EducationPopup()
    if not education_popup.is_visible:
        return

    for attempt in range(1, attempts + 1):
        try:
            education_popup.skip()
            return
        except Exception as e:
            if attempt < attempts:
                continue
            else:
                raise Exception(f"Failed to close education popup after {attempts} attempts: {e}")


@allure.step('Skip Enable biometrics popup if visible')
def skip_biometrics_popup_if_visible(timeout_msec: int = UI_LOAD_TIMEOUT_MSEC):
    if configs.system.get_platform() != 'Darwin':
        return
    try:
        EnableBiometricsPopup().skip(timeout_msec)
    except TimeoutError:
        return


@allure.step('Skip post-login popups if visible')
def skip_post_login_popups_if_visible():
    skip_biometrics_popup_if_visible()
    skip_education_popup_if_visible()
    skip_message_backup_popup_if_visible()
