import allure

import configs
import driver
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC, UI_LOAD_TIMEOUT_MSEC
from gui.components.community.enable_message_backup_popup import EnableMessageBackupPopup
from gui.components.enable_biometrics_popup import EnableBiometricsPopup
from gui.components.onboarding.create_or_login_confirmation_popup import CreateOrLoginConfirmationPopup
from gui.components.onboarding.zero_onboarding_password_popup import ZeroOnboardingPasswordPopup
from gui.components.online_identifier import OnlineIdentifier
from gui.components.splash_screen import SplashScreen
from gui.elements.button import Button
from gui.objects_map import names
from gui.screens.onboarding import OnboardingWelcomeToStatusView, ReturningLoginView
from helpers.chat_helper import skip_message_backup_popup_if_visible
from helpers.settings_helper import open_profile_settings
from scripts.utils.system_path import SystemPath


def _confirm_leave_to_welcome() -> OnboardingWelcomeToStatusView:
    CreateOrLoginConfirmationPopup().wait_until_appears().confirm_continue()
    return OnboardingWelcomeToStatusView().wait_until_appears(120_000)


def _leave_zero_profile_for_welcome() -> OnboardingWelcomeToStatusView:
    backup_popup = EnableMessageBackupPopup()
    if backup_popup.is_visible:
        skip_message_backup_popup_if_visible()
    Button(names.onlineIdentifierButton).click()
    OnlineIdentifier().wait_until_appears().open_create_or_login()
    return _confirm_leave_to_welcome()


def _startup_screen(timeout_msec: int = APP_LOAD_TIMEOUT_MSEC) -> str:
    welcome = OnboardingWelcomeToStatusView()
    messages = Button(names.chatButton)
    splash = SplashScreen()

    def screen_ready() -> bool:
        if splash.is_visible:
            return False
        return welcome.create_profile_button.is_visible or messages.is_visible

    assert driver.wait_until(screen_ready, timeout_msec), (
        f'Neither Welcome nor the main window appeared within {timeout_msec} ms'
    )
    if welcome.create_profile_button.is_visible:
        return 'welcome'
    return 'main'


@allure.step('Open Welcome, leaving a zero profile when the main window is already open')
def open_welcome_screen(timeout_msec: int = APP_LOAD_TIMEOUT_MSEC) -> OnboardingWelcomeToStatusView:
    if _startup_screen(timeout_msec) == 'welcome':
        return OnboardingWelcomeToStatusView()
    return _leave_zero_profile_for_welcome()


def open_create_profile_view():
    return open_welcome_screen().open_create_your_profile_view()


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


@allure.step('Import a profile from a seed phrase on the current instance')
def import_profile_from_seed(main_window, seed_phrase, user_account, display_name: str = None):
    main_window.prepare()
    import_seed_and_log_in(open_create_profile_view(), seed_phrase, user_account)
    skip_post_login_popups_if_visible()
    if display_name:
        profile = open_profile_settings(main_window)
        profile.set_name(display_name)
        profile.save_changes_button.click()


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
    skip_message_backup_popup_if_visible()


@allure.step('Wait until a zero-onboarded profile reaches the main window')
def wait_until_zero_profile_main_window(main_window, timeout_msec: int = APP_LOAD_TIMEOUT_MSEC):
    welcome = OnboardingWelcomeToStatusView()
    login = ReturningLoginView()
    splash = SplashScreen()

    def main_window_visible() -> bool:
        if splash.is_visible:
            return False
        return main_window.left_panel.messages_button.is_visible

    assert driver.wait_until(
        lambda: main_window_visible() or welcome.create_profile_button.is_visible or login.is_visible,
        timeout_msec,
    ), f'No screen of the app appeared within {timeout_msec} ms'

    assert not welcome.create_profile_button.is_visible, 'Welcome is shown, so no zero profile was created'
    assert not login.is_visible, 'The app stopped on the login screen and asked for a password'

    skip_post_login_popups_if_visible()
    main_window.left_panel.messages_button.wait_until_appears(timeout_msec)


@allure.step('Read display name from profile menu')
def profile_name_from_menu(main_window) -> str:
    menu = main_window.left_panel.open_online_identifier()
    name = menu.get_user_name.strip()
    assert name, 'Profile menu has no display name'
    menu.close(main_window)
    return name


@allure.step('Check zero profile actions in profile menu')
def assert_zero_profile_menu(main_window):
    menu = main_window.left_panel.open_online_identifier()
    assert menu.set_password_button.is_visible, 'Profile menu has no Set password action'
    assert menu.create_or_login_button.is_visible, 'Profile menu has no Create / Log in action'
    menu.close(main_window)


@allure.step('Set password for zero-onboarded profile from profile menu')
def set_zero_profile_password_from_menu(main_window, password: str):
    main_window.left_panel.open_online_identifier().open_set_password()
    ZeroOnboardingPasswordPopup().wait_until_appears().set_password(password)
    main_window.left_panel.messages_button.wait_until_appears(APP_LOAD_TIMEOUT_MSEC)


@allure.step('Continue to Welcome to leave the zero profile for another')
def continue_create_or_login_from_zero_profile(main_window) -> OnboardingWelcomeToStatusView:
    main_window.left_panel.open_online_identifier().open_create_or_login()
    return _confirm_leave_to_welcome()


def profile_key_uids_on_disk(app_data: SystemPath) -> set[str]:
    """Key UIDs that left keystore, qt settings, or status-go database files."""
    root = app_data
    found: set[str] = set()
    keystore = root / 'data' / 'keystore'
    if keystore.is_dir():
        found.update(child.name for child in keystore.iterdir() if child.is_dir())
    qt_dir = root / 'qt'
    if qt_dir.is_dir():
        found.update(child.name for child in qt_dir.iterdir() if child.is_file())
    data_dir = root / 'data'
    if data_dir.is_dir():
        for child in data_dir.glob('0x*'):
            if child.is_dir():
                found.add(child.name)
            elif child.suffix == '.db':
                found.add(child.name.removesuffix('.db'))
    return {name for name in found if name.startswith('0x')}
