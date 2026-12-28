import time

import pytest
from allure_commons._allure import step

import driver
from configs.timeouts import ROUTES_TIMEOUT_MSEC
from helpers.wallet_helper import (
    authenticate_with_password,
    open_wallet_account,
    wallet_send_import_user,
    wallet_send_returning_user,
)
from scripts.utils.generators import random_ens_string
from constants.networks import WalletNetworkNaming
from constants.wallet import WalletHistoryTitles
from gui.screens.settings_ens_usernames import ENSRegisteredView

ENS_AVAILABLE_NOTE = '✓ Username available!'
ENS_CHECK_FAILED_NOTE = "Couldn't check this username. Try again."
ENS_TAKEN_NOTE = 'Username already taken :('
ENS_RESULT_NOTES = (ENS_AVAILABLE_NOTE, ENS_CHECK_FAILED_NOTE, ENS_TAKEN_NOTE)


def _ens_result_note(notes):
    return next((note for note in ENS_RESULT_NOTES if note in notes), None)


def _wait_for_ens_availability_result(ens_settings):
    found = {}

    def settled():
        note = _ens_result_note(ens_settings.ens_text_notes())
        if note is None:
            return False
        found['note'] = note
        return True

    if not driver.wait_until(settled, ROUTES_TIMEOUT_MSEC):
        return None
    return found['note']


@pytest.mark.transaction
@pytest.mark.parametrize('ens_name', [pytest.param(random_ens_string())])
def test_ens_name_purchase(main_window, user_account, ens_name):
    user_account = wallet_send_returning_user()
    wallet_send_import_user(main_window, user_account)

    with step('Open ENS usernames settings and enter user name'):
        settings = main_window.left_panel.open_settings()
        ens_settings = settings.left_panel.open_ens_usernames_settings().start()
        ens_settings.type_user_name(ens_name)
        result = _wait_for_ens_availability_result(ens_settings)
        assert result, (
            f'ENS availability check did not finish, notes={ens_settings.ens_text_notes()}'
        )
        if result != ENS_AVAILABLE_NOTE:
            ens_settings.type_user_name(random_ens_string())
            result = _wait_for_ens_availability_result(ens_settings)
            assert result, (
                f'ENS availability retry did not finish, notes={ens_settings.ens_text_notes()}'
            )

    with step('Verify that user name is available'):
        assert result == ENS_AVAILABLE_NOTE, ens_settings.ens_text_notes()
        assert driver.wait_until(lambda: ens_settings.next_button_visible(), ROUTES_TIMEOUT_MSEC)

    with step('Register ens username'):
        register_ens = ens_settings.click_next_button().register_ens_name()

    with step('Confirm sending amount for purchasing ens username in send popup'):
        send_popup = register_ens
        send_popup.wait_for_review_send_ready()

    with step('Sign and send transaction to blockchain'):
        sent_at = time.time()
        sign_send_modal = send_popup.open_sign_send_modal()
        sign_send_modal.sign_send_modal_sign_button.click()

    with step('Authenticate with password'):
        authenticate_with_password(user_account)

    with step('Verify username registered view appears'):
        ENSRegisteredView().wait_until_appears()

    with step('Verify ENS transaction appears in History'):
        wallet_account = open_wallet_account(main_window)
        wallet_account.wait_for_new_history_transaction(
            titles=WalletHistoryTitles.ENS,
            network_name=WalletNetworkNaming.LAYER1_ETHEREUM_TESTNET.value,
            sent_at=sent_at,
        )
