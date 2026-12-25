import time

import pytest
from allure_commons._allure import step

from constants.networks import WalletNetworkNaming
from constants.wallet import (
    WalletAddress,
    WalletHistoryTitles,
    WalletNetworkSettings,
)
from gui.components.authenticate_popup import AuthenticatePopup
from helpers.wallet_helper import (
    authenticate_with_password,
    open_wallet_account,
    wait_for_account_assets_loaded,
    wallet_send_import_user,
    wallet_send_returning_user,
)
from helpers.wallet_send_helper import send_from_shared_wallet_with_nonce_retry


@pytest.mark.transaction
@pytest.mark.smoke
@pytest.mark.parametrize('receiver_account_address, amount, network_name', [
    pytest.param(
        WalletAddress.RECEIVER_ADDRESS.value,
        '0',
        WalletNetworkNaming.LAYER1_ETHEREUM_TESTNET.value,
    ),
])
def test_wallet_send_0_eth(main_window, user_account, receiver_account_address, amount, network_name):
    user_account = wallet_send_returning_user()

    wallet_send_import_user(main_window, user_account)
    wallet_account = open_wallet_account(main_window)
    wait_for_account_assets_loaded(wallet_account)
    send_popup = wallet_account.open_send_popup()

    with step('Select network'):
        send_popup.select_network(network_name)

    with step('Sign and send ETH transaction to blockchain'):
        sent_at = time.time()
        send_from_shared_wallet_with_nonce_retry(
            send_popup,
            start_send=lambda: send_popup.sign_and_send(receiver_account_address, amount, 'ETH'),
            authenticate=lambda: authenticate_with_password(user_account),
            auth_is_visible=lambda: AuthenticatePopup().is_visible,
            network_name=network_name,
            wallet_address=user_account.status_address,
        )

    with step('Verify ETH transaction appears in History'):
        wallet_account.wait_for_new_history_transaction(
            titles=WalletHistoryTitles.SEND,
            network_name=network_name,
            sent_at=sent_at,
            to_address=WalletNetworkSettings.STATUS_ACCOUNT_DEFAULT_NAME.value,
            amount=amount,
        )
