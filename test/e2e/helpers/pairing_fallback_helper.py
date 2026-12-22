import allure

import driver
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC
from gui.components.splash_screen import SplashScreen
from gui.screens.onboarding import (
    OnboardingImportLocalBackupView,
    OnboardingImportSeedPhraseView,
    OnboardingSyncFailedView,
)
from helpers.onboarding_helper import open_welcome_screen, skip_post_login_popups_if_visible

# Bitcoin / btcsuite base58 alphabet used by status-go connection strings.
_BASE58_ALPHABET = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'
_UNREACHABLE_IPV4 = bytes((192, 0, 2, 1))  # TEST-NET-1, not on the local network


def _b58decode(value: str) -> bytes:
    number = 0
    for char in value:
        number = number * 58 + _BASE58_ALPHABET.index(char)
    raw = number.to_bytes((number.bit_length() + 7) // 8, 'big') if number else b''
    pad = 0
    for char in value:
        if char != '1':
            break
        pad += 1
    return b'\x00' * pad + raw


def _b58encode(data: bytes) -> str:
    number = int.from_bytes(data, 'big')
    encoded = ''
    while number:
        number, remainder = divmod(number, 58)
        encoded = _BASE58_ALPHABET[remainder] + encoded
    pad = 0
    for byte in data:
        if byte != 0:
            break
        pad += 1
    return '1' * pad + encoded


@allure.step('Rewrite sync code so the original device is unreachable on the local network')
def make_sync_code_unreachable(sync_code: str) -> str:
    fields = sync_code.split(':')
    assert len(fields) >= 7, f'Unexpected sync code format: {sync_code!r}'
    # Keep installation ID and keyUID so a failed pairing can still start the fallback.
    unreachable_ips = bytes((1,)) + _UNREACHABLE_IPV4 + bytes((0,))
    fields[1] = _b58encode(unreachable_ips)
    rewritten = ':'.join(fields)
    assert _b58decode(fields[1]) == unreachable_ips
    return rewritten


@allure.step('Generate a sync code and close the pairing popup')
def generate_and_close_sync_code(main_window, password: str) -> str:
    sync_settings = main_window.left_panel.open_settings().left_panel.open_syncing_settings()
    setup_syncing = sync_settings.open_sync_new_device_popup(password)
    setup_syncing.wait_until_enabled()
    sync_code = setup_syncing.syncing_code
    setup_syncing.close()
    return sync_code


@allure.step('Enter a sync code that cannot reach the original device')
def fail_qr_pairing_with_sync_code(sync_code: str) -> OnboardingSyncFailedView:
    welcome_screen = open_welcome_screen()
    sync_view = welcome_screen.sync_existing_user()
    sync_view.open_enter_sync_code_form()
    sync_view.paste_sync_code_and_continue(make_sync_code_unreachable(sync_code))
    failed_view = OnboardingSyncFailedView().wait_until_appears()
    assert any(OnboardingSyncFailedView.FAILED_TITLE in text for text in failed_view.visible_texts), (
        f'Failed pairing title not shown. Visible: {failed_view.visible_texts!r}'
    )
    return failed_view


@allure.step('Skip local backup import when the login flow asks for it')
def skip_local_backup_if_shown(timeout_msec: int = APP_LOAD_TIMEOUT_MSEC):
    skip_button = OnboardingImportLocalBackupView().skip_button
    splash = SplashScreen()

    def backup_or_splash() -> bool:
        return skip_button.is_visible or splash.is_visible

    assert driver.wait_until(backup_or_splash, timeout_msec), (
        'Neither local backup skip nor splash appeared after recovery phrase login'
    )
    if skip_button.is_visible:
        OnboardingImportLocalBackupView().skip()


@allure.step('Finish recovery phrase login with password {password}')
def finish_recovery_phrase_login(seed_view: OnboardingImportSeedPhraseView, seed_phrase: str, password: str):
    seed_view.fill_in_seed_phrase_grid(seed_phrase.split(), autocomplete=False)
    create_password_view = seed_view.continue_import()
    create_password_view.create_password(password)
    skip_local_backup_if_shown()
    SplashScreen().wait_until_appears().wait_until_hidden(APP_LOAD_TIMEOUT_MSEC)
    skip_post_login_popups_if_visible()


@allure.step('Fail QR pairing, then log in with recovery phrase')
def fail_qr_pairing_then_login_with_recovery_phrase(sync_code: str, seed_phrase: str, password: str):
    failed_view = fail_qr_pairing_with_sync_code(sync_code)
    seed_view = failed_view.login_with_recovery_phrase()
    finish_recovery_phrase_login(seed_view, seed_phrase, password)


@allure.step('Log in with recovery phrase from Welcome')
def login_with_recovery_phrase_from_welcome(seed_phrase: str, password: str):
    welcome_screen = open_welcome_screen()
    seed_view = welcome_screen.open_login_page().open_recovery_phrase_view()
    finish_recovery_phrase_login(seed_view, seed_phrase, password)