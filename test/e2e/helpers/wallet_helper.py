from allure_commons._allure import step

import time

from web3 import Web3

import configs
import driver
from configs import WALLET_SEED
from gui.objects_map import wallet_names
from constants import ReturningUser
from constants.networks import TESTNET_RPC_URLS
from constants.wallet import WalletNetworkSettings
from gui.components.authenticate_popup import AuthenticatePopup
from gui.components.sign_popup import SignPopup
from gui.elements.object import QObject
from helpers.onboarding_helper import (
    import_seed_and_log_in,
    open_create_profile_view,
    skip_post_login_popups_if_visible,
)
from driver.poll import poll
from helpers.settings_helper import enable_testnet_mode, open_wallet_settings


@step('Wait for wallet balances to finish loading')
def wait_for_wallet_balances_loaded(
        wallet_left_panel,
        timeout_msec: int = configs.timeouts.WALLET_SYNC_TIMEOUT_MSEC,
):
    balance = wallet_left_panel.all_accounts_balance
    balance.wait_until_appears(timeout_msec)

    assert driver.wait_until(
        lambda: not getattr(balance.object, 'loading', False) and bool(balance.text.strip()),
        timeout_msec,
    ), f'Wallet total balance is still loading, got: {balance.text!r}'


def is_assets_tab_content_loaded(asset_item) -> bool:
    views = driver.find_all(wallet_names.assets_view)
    try:
        if not (views and getattr(views[0], 'visible', False)):
            return False
    except (RuntimeError, AttributeError):
        return False

    shells = driver.find_all(wallet_names.assets_viewTokenRowShell)
    if shells and not all(getattr(shell, 'contentReady', False) for shell in shells):
        return False

    items = driver.find_all(asset_item.real_name)
    return bool(items) and all(not getattr(item, 'balanceLoading', False) for item in items)


def find_network_option_item(network_name: str, network_options: list):
    exact = f'networkSelectorDelegate_{network_name}'
    for item in network_options:
        if str(getattr(item, 'objectName', '')) == exact:
            return item
    normalized = network_name.replace(' ', '')
    for item in network_options:
        obj_name = str(getattr(item, 'objectName', ''))
        if obj_name.endswith(network_name) or obj_name.endswith(normalized):
            return item
    available = [str(getattr(item, 'objectName', '')) for item in network_options]
    raise AssertionError(
        f'Network "{network_name}" not found in available networks: {available}'
    )


def network_selector_options(delegate_real_name, fallback_real_name=None) -> list:
    options = list(driver.find_all(delegate_real_name))
    if not options and fallback_real_name is not None:
        options = list(driver.find_all(fallback_real_name))
    return options


def _click_network_option(
        network_name: str,
        option_delegate_real_name,
        option_fallback_real_name=None,
):
    options = network_selector_options(option_delegate_real_name, option_fallback_real_name)
    QObject(find_network_option_item(network_name, options)).click()


def _network_selected(selected_label, network_name: str) -> bool:
    return selected_label.exists and selected_label.text == network_name


@step('Select network {network_name} in filter')
def select_network_in_filter(
        network_filter,
        network_name: str,
        option_delegate_real_name,
        option_fallback_real_name=None,
        selected_label=None,
        timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
):
    current = selected_label.text if selected_label is not None and selected_label.exists else ''

    if current == network_name:
        return

    retry_wait_msec = min(timeout_msec, 2000)
    for attempt in range(2):
        if attempt > 0:
            driver.type_text(network_filter.object, '<Escape>')
            time.sleep(0.1)
        network_filter.click()
        assert driver.wait_until(
            lambda: network_selector_options(option_delegate_real_name, option_fallback_real_name),
            timeout_msec,
        ), 'Network options are not displayed'
        _click_network_option(network_name, option_delegate_real_name, option_fallback_real_name)

        if selected_label is None:
            return

        wait_msec = retry_wait_msec if attempt == 0 else timeout_msec
        if driver.wait_until(lambda: _network_selected(selected_label, network_name), wait_msec):
            return

    assert False, (
        f'Expected network {network_name!r}, '
        f'combo shows {selected_label.text if selected_label.exists else ""!r}'
    )


def is_activity_tab_content_loaded() -> bool:
    views = driver.find_all(wallet_names.activity_history_view)
    try:
        return bool(views) and bool(getattr(views[0], 'contentLoaded', False))
    except (RuntimeError, AttributeError):
        return False


@step('Wait for account assets to finish loading')
def wait_for_account_assets_loaded(
        wallet_account_view,
        timeout_msec: int = configs.timeouts.WALLET_SYNC_TIMEOUT_MSEC,
):
    wallet_account_view.open_assets_tab(wait_until_loaded=True, loading_timeout_msec=timeout_msec)


def authenticate_with_password(user_account):
    AuthenticatePopup().wait_until_appears().authenticate(user_account.password)


@step('Sign with profile password')
def sign_with_password(user_account):
    SignPopup().enter_password(user_account.password)


@step('Verify authentication popup does not appear')
def assert_authenticate_popup_not_appears(timeout_msec: int = 2000):
    AuthenticatePopup().assert_does_not_appear(timeout_msec)


@step('Open wallet account after balances are loaded')
def open_wallet_account(main_window, account_name=None):
    account_name = account_name or WalletNetworkSettings.STATUS_ACCOUNT_DEFAULT_NAME.value
    wallet = main_window.left_panel.open_wallet()
    wait_for_wallet_balances_loaded(wallet.left_panel)
    return wallet.left_panel.select_account(account_name)


@step('Get default Status account address')
def get_status_account_address(main_window) -> str:
    account_view = open_wallet_settings(main_window).open_account_in_settings(
        WalletNetworkSettings.STATUS_ACCOUNT_DEFAULT_NAME.value,
        0,
    )
    return account_view.get_account_address_value()


def wallet_send_returning_user():
    return ReturningUser(
        seed_phrase=WALLET_SEED,
        status_address='0x44ddd47a0c7681a5b0fa080a56cbb7701db4bb43')


@step('Wait until {wallet_address} has no pending nonce on {network_name}')
def wait_for_shared_wallet_nonce_idle(
        network_name: str,
        wallet_address: str,
        timeout_msec: int = configs.timeouts.WALLET_HISTORY_TX_TIMEOUT_MSEC,
):
    rpc_url = TESTNET_RPC_URLS.get(network_name)
    assert rpc_url, f'No RPC URL for network {network_name!r}'

    checksum_address = Web3.to_checksum_address(wallet_address)
    web3 = Web3(Web3.HTTPProvider(rpc_url, request_kwargs={'timeout': 20}))
    last_state = 'unknown'
    poll_interval_sec = configs.timeouts.WALLET_NONCE_RPC_POLL_INTERVAL_MSEC / 1000

    def nonce_idle() -> bool:
        nonlocal last_state
        try:
            latest = web3.eth.get_transaction_count(checksum_address, 'latest')
            pending = web3.eth.get_transaction_count(checksum_address, 'pending')
            last_state = f'latest={latest}, pending={pending}'
            return pending == latest
        except Exception as exc:
            last_state = str(exc)
            return False

    if poll(nonce_idle, timeout_msec, interval=poll_interval_sec):
        return

    raise AssertionError(
        f'Shared wallet {checksum_address} still has a pending nonce on {network_name} '
        f'after {timeout_msec} ms ({last_state})'
    )


def wallet_send_import_user(main_window, user_account):
    with step('Import seed and log in'):
        import_seed_and_log_in(
            open_create_profile_view(),
            user_account.seed_phrase,
            user_account,
        )
        skip_post_login_popups_if_visible()

    with step('Enable testnet mode'):
        enable_testnet_mode(main_window)
        skip_post_login_popups_if_visible()
