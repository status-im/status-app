import time

import allure
import pytest
from allure_commons._allure import step

import configs
from constants import DEFAULT_PIN, KEYCARD_APPLET_VERSIONS
from constants.networks import WalletNetworkNaming
from constants.wallet import (
    WalletAddress,
    WalletHistoryTitles,
    WalletNetworkSettings,
)
from gui.components.sign_popup import SignPopup
from helpers.keycard_helper import (
    assert_status_account_matches_seed,
    create_keycard_profile_from_seed,
    sign_with_keycard_pin,
)
from helpers.onboarding_helper import skip_post_login_popups_if_visible
from helpers.settings_helper import enable_testnet_mode
from helpers.wallet_helper import (
    open_wallet_account,
    wait_for_account_assets_loaded,
    wallet_send_returning_user,
)
from helpers.wallet_send_helper import send_from_shared_wallet_with_nonce_retry
from scripts.utils.generators import get_wallet_address_from_mnemonic

FUNDED_WALLET_ADDRESS = wallet_send_returning_user().status_address


pytestmark = [
    pytest.mark.keycard,
    pytest.mark.transaction,
    pytest.mark.spec('SC-APLT-13'),
]


@pytest.mark.timeout(600)
@pytest.mark.parametrize('keycard_simulator', KEYCARD_APPLET_VERSIONS, indirect=True)
@allure.title('Wallet — send 0 ETH from keycard account (sign with PIN)')
@allure.description(
    'Create keycard profile by importing funded WALLET_TEST_USER_SEED, enable testnet, '
    'send 0 ETH on Sepolia and sign the transaction with Keycard PIN.'
)
@pytest.mark.parametrize('receiver_account_address, amount, network_name', [
    pytest.param(
        WalletAddress.RECEIVER_ADDRESS.value,
        '0',
        WalletNetworkNaming.LAYER1_ETHEREUM_TESTNET.value,
    ),
])
def test_wallet_send_0_eth_from_keycard(
        keycard_simulator,
        main_window,
        receiver_account_address,
        amount,
        network_name,
):
    seed_phrase = (configs.WALLET_SEED or '').strip()
    assert seed_phrase, (
        'Set WALLET_TEST_USER_SEED to the funded test profile seed '
        f'({FUNDED_WALLET_ADDRESS})'
    )

    derived_address = get_wallet_address_from_mnemonic(seed_phrase)
    assert derived_address.lower() == FUNDED_WALLET_ADDRESS.lower(), (
        f'WALLET_TEST_USER_SEED derives {derived_address!r}, expected funded test address '
        f'{FUNDED_WALLET_ADDRESS!r}'
    )

    create_keycard_profile_from_seed(keycard_simulator, main_window, seed_phrase)

    assert_status_account_matches_seed(main_window, seed_phrase)

    enable_testnet_mode(main_window)
    skip_post_login_popups_if_visible()

    wallet_account = open_wallet_account(main_window)
    wait_for_account_assets_loaded(
        wallet_account,
        timeout_msec=configs.timeouts.WALLET_TRANSACTION_SYNC_TIMEOUT_MSEC,
    )
    send_popup = wallet_account.open_send_popup()

    with step('Select network'):
        send_popup.select_network(network_name)

    with step('Sign and send ETH transaction to blockchain'):
        sent_at = time.time()
        send_from_shared_wallet_with_nonce_retry(
            send_popup,
            start_send=lambda: send_popup.sign_and_send(receiver_account_address, amount, 'ETH'),
            authenticate=lambda: sign_with_keycard_pin(DEFAULT_PIN),
            auth_is_visible=lambda: SignPopup().is_pin_visible,
            network_name=network_name,
            wallet_address=FUNDED_WALLET_ADDRESS,
        )

    with step('Verify ETH transaction appears in History'):
        wallet_account.wait_for_new_history_transaction(
            titles=WalletHistoryTitles.SEND,
            network_name=network_name,
            sent_at=sent_at,
            to_address=WalletNetworkSettings.STATUS_ACCOUNT_DEFAULT_NAME.value,
            amount=amount,
        )
