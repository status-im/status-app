from allure_commons._allure import step

import configs
from constants.wallet import WalletSendNotificationText
from driver.poll import poll
from gui.elements.object import QObject
from gui.objects_map import names
from helpers.wallet_helper import wait_for_shared_wallet_nonce_idle

_MAX_NONCE_RETRIES = 3
_NONCE_TAKEN_TOAST = QObject(names.ephemeralNotificationList_transactionNotSentToast)


def _send_state(send_popup, *, auth_is_visible=None) -> str | None:
    if _NONCE_TAKEN_TOAST.exists:
        return 'nonce_taken'
    if auth_is_visible is not None and auth_is_visible():
        return 'auth'
    if not send_popup.is_visible:
        return 'hidden'
    return None


def _poll_send_state(send_popup, timeout_msec: int, *, auth_is_visible=None) -> str:
    outcome = poll(
        lambda: _send_state(send_popup, auth_is_visible=auth_is_visible),
        timeout_msec,
    )
    if outcome is None:
        raise AssertionError(f'Send modal did not settle within {timeout_msec} ms')
    return outcome


def _raise_nonce_taken() -> None:
    text = WalletSendNotificationText
    raise AssertionError(
        f'{text.TRANSACTION_NOT_SENT.value}: {text.EARLIER_TRANSACTION_PENDING.value}'
    )


def _complete_send_attempt(send_popup, authenticate, auth_is_visible) -> str:
    outcome = _poll_send_state(
        send_popup,
        configs.timeouts.ROUTES_TIMEOUT_MSEC,
        auth_is_visible=auth_is_visible,
    )
    if outcome == 'auth':
        authenticate()
        outcome = _poll_send_state(
            send_popup,
            configs.timeouts.WALLET_TRANSACTION_SYNC_TIMEOUT_MSEC,
        )
    if outcome in ('hidden', 'nonce_taken'):
        return outcome
    raise AssertionError(f'Unexpected send outcome: {outcome!r}')


def _retry_after_nonce_taken(send_popup, network_name: str, wallet_address: str) -> None:
    wait_for_shared_wallet_nonce_idle(network_name, wallet_address)
    if _NONCE_TAKEN_TOAST.is_visible:
        _NONCE_TAKEN_TOAST.wait_until_hidden(configs.timeouts.ROUTES_TIMEOUT_MSEC)
    send_popup.confirm_review_and_sign()


@step('Send from the shared wallet and retry if the nonce is taken')
def send_from_shared_wallet_with_nonce_retry(
        send_popup,
        start_send,
        authenticate,
        auth_is_visible,
        network_name: str,
        wallet_address: str,
) -> None:
    wait_for_shared_wallet_nonce_idle(network_name, wallet_address)
    start_send()

    for attempt in range(_MAX_NONCE_RETRIES):
        if _complete_send_attempt(send_popup, authenticate, auth_is_visible) == 'hidden':
            return
        if attempt + 1 == _MAX_NONCE_RETRIES:
            _raise_nonce_taken()
        _retry_after_nonce_taken(send_popup, network_name, wallet_address)