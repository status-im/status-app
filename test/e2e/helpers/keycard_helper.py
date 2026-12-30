import time

import allure
from web3 import Web3

import configs
from constants import DEFAULT_PIN, KEYCARD_EMPTY_TITLE
from constants.wallet import WalletTransactions
from gui.components.sign_popup import SignPopup
from gui.elements.object import QObject
from gui.objects_map import names
from gui.screens.keycard_settings import KeycardSettingsView
from helpers.onboarding_helper import open_create_profile_view, skip_biometrics_popup_if_visible, wait_until_logged_in
from helpers.wallet_helper import get_status_account_address
from scripts.utils.generators import get_wallet_address_from_mnemonic, keycard_card_id


def _pending_send_nonce_toast_visible() -> bool:
    return QObject({
        **names.ephemeralNotificationList_StatusToastMessage,
        'primaryText': WalletTransactions.TRANSACTION_NOT_SENT_TOAST_MESSAGE.value,
    }).is_visible


@allure.step('Sign with Keycard PIN')
def sign_with_keycard_pin(pin: str, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC, send_popup=None):
    if send_popup is None:
        SignPopup().enter_pin(pin, timeout_msec)
        return

    sign_popup = SignPopup()
    deadline = time.monotonic() + timeout_msec / 1000
    while time.monotonic() < deadline:
        remaining_msec = int((deadline - time.monotonic()) * 1000)
        if sign_popup.is_pin_visible:
            sign_popup.enter_pin(pin, remaining_msec)
            return
        if _pending_send_nonce_toast_visible():
            send_popup.wait_for_review_send_ready(timeout_msec=remaining_msec)
            send_popup.open_sign_send_modal().sign_send_modal_sign_button.click()
            continue
        time.sleep(min(0.2, remaining_msec / 1000))
    raise TimeoutError(f'Keycard PIN did not appear within {timeout_msec} ms')


@allure.step('Create Keycard profile from recovery phrase')
def create_keycard_profile_from_seed(
        keycard_simulator,
        main_window,
        seed_phrase: str,
        pin: str = DEFAULT_PIN,
):
    card_id = keycard_card_id()
    keycard_simulator.create_empty_card(card_id=card_id)
    keycard_simulator.plug_reader()
    management_popup = open_create_profile_view().open_create_profile_with_keycard()
    keycard_simulator.select_card(card_id).insert_card()
    details_view = management_popup.enter_keycard_pin(pin=pin)
    assert details_view.keycard_view_title.text == KEYCARD_EMPTY_TITLE

    management_popup = details_view.import_from_recovery_phrase()
    management_popup.enter_new_pin_and_confirm(pin=pin, expect_reveal_seed=False)
    management_popup.enter_recovery_phrase(seed_phrase.split())
    management_popup.continue_after_key_pair_imported()
    wait_until_logged_in(main_window)
    return card_id


@allure.step('Create password profile and open Keycard settings')
def open_keycard_settings_for_password_profile(main_window, user_account) -> KeycardSettingsView:
    main_window.create_profile(user_account)
    skip_biometrics_popup_if_visible()
    return main_window.left_panel.open_settings().left_panel.open_keycard_settings()


@allure.step('Read Keycard in settings and wait for {title}')
def read_keycard_details(main_window, pin: str, title: str) -> KeycardSettingsView:
    keycard_settings = main_window.left_panel.open_settings().left_panel.open_keycard_settings()
    assert keycard_settings.is_read_keycard_button_visible
    keycard_settings.open_read_keycard().enter_keycard_pin_and_close(pin)
    keycard_settings.wait_until_details_appears(title)
    return keycard_settings


@allure.step('Assert Status account address matches seed')
def assert_status_account_matches_seed(main_window, seed_phrase: str | list[str]) -> str:
    if not isinstance(seed_phrase, str):
        seed_phrase = ' '.join(seed_phrase)
    address = get_status_account_address(main_window)
    expected_address = Web3.to_checksum_address(get_wallet_address_from_mnemonic(seed_phrase))
    assert address == expected_address, (
        f'Expected address {expected_address}, got {address}'
    )
    return expected_address
