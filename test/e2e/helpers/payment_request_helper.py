import allure

import configs
import driver
from gui.components.wallet.send_popup import SendPopup


@allure.step('Add payment request of {amount} {symbol} to the composer')
def add_payment_request_to_composer(composer, amount: str, symbol: str) -> str:
    receiver_address = composer.open_payment_request_modal().add_to_message(amount, symbol)
    preview = composer.wait_for_payment_request_preview()
    assert driver.wait_until(
        lambda: str(preview.object.symbol) == symbol,
        configs.timeouts.ROUTES_TIMEOUT_MSEC,
    ), f'Payment request preview symbol is not {symbol}: {preview.object.symbol!r}'
    assert driver.wait_until(
        lambda: str(preview.object.amount) == amount,
        configs.timeouts.ROUTES_TIMEOUT_MSEC,
    ), f'Payment request preview amount is not {amount}: {preview.object.amount!r}'
    return receiver_address


@allure.step('Payment request card in chat shows {amount} {symbol}')
def assert_payment_request_card_in_chat(chat, amount: str, symbol: str, index: int = 0):
    card = chat.payment_request_card(index)
    assert str(card.object.symbol) == symbol
    assert str(card.object.amount) == amount
    return card


@allure.step('Receiver opens Send from payment request without signing')
def open_send_from_payment_request_without_signing(
        chat, amount: str, receiver_address: str) -> SendPopup:
    send_modal = chat.open_send_modal_from_payment_request()
    assert send_modal.selected_recipient_address.lower() == receiver_address.lower()
    assert driver.wait_until(
        lambda: send_modal.send_modal_amount_field.text == amount,
        configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
    ), f'Send amount is not {amount}: {send_modal.send_modal_amount_field.text!r}'
    send_modal.close_without_signing()
    return send_modal


@allure.step('Receiver sees payment request and opens Send prefilled')
def assert_receiver_sees_payment_request_and_opens_send(
        chat, amount: str, symbol: str, receiver_address: str):
    card = assert_payment_request_card_in_chat(chat, amount, symbol)
    assert str(card.object.address).lower() == receiver_address.lower()
    open_send_from_payment_request_without_signing(chat, amount, receiver_address)