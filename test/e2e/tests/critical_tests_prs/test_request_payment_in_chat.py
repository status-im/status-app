import pytest
from allure_commons._allure import step

from constants import RandomUser, UserAccount
from constants.messaging import Messaging
from constants.wallet import WalletTokenSymbols
from gui.main_window import MainWindow
from helpers.multiple_instances_helper import (
    add_mutual_contact_via_activity_center,
    authorize_user_in_aut,
    switch_to_aut,
)
from helpers.payment_request_helper import (
    add_payment_request_to_composer,
    assert_payment_request_card_in_chat,
    assert_receiver_sees_payment_request_and_opens_send,
)


@pytest.mark.critical
@pytest.mark.messaging
def test_request_payment_in_chat(multiple_instances):
    requester: UserAccount = RandomUser()
    payer: UserAccount = RandomUser()
    main_window = MainWindow()
    amount = Messaging.PAYMENT_REQUEST_AMOUNT.value
    symbol = WalletTokenSymbols.ETH.value

    with (multiple_instances(user_data=None) as aut_requester,
          multiple_instances(user_data=None) as aut_payer):
        with step(f'Launch instances for {requester.name} and {payer.name}'):
            for aut, account in zip([aut_requester, aut_payer], [requester, payer]):
                authorize_user_in_aut(aut, main_window, account)

        add_mutual_contact_via_activity_center(
            aut_requester,
            aut_payer,
            main_window,
            requester,
            payer,
        )

        with step(f'{requester.name} requests {amount} {symbol} in chat with {payer.name}'):
            switch_to_aut(aut_requester, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(payer.name)
            receiver_address = add_payment_request_to_composer(
                messages_screen.group_chat, amount, symbol)
            messages_screen.group_chat.confirm_sending_message()
            assert_payment_request_card_in_chat(messages_screen.chat, amount, symbol)
            main_window.minimize()

        with step(f'{payer.name} sees the payment request and opens Send'):
            switch_to_aut(aut_payer, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            chat = messages_screen.left_panel.click_chat_by_name(requester.name)
            assert_receiver_sees_payment_request_and_opens_send(
                chat, amount, symbol, receiver_address)