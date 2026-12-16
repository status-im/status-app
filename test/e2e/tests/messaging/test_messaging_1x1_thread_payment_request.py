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
from helpers.thread_helper import (
    thread_title_from_parent_message,
    wait_for_thread_card_on_message,
)
from scripts.utils.generators import random_text_message


@pytest.mark.threads
@pytest.mark.spec('SC-THRD-02')
@pytest.mark.spec('SC-THRD-06')
@pytest.mark.spec('SC-THRD-24')
def test_messaging_1x1_payment_request_starts_thread(multiple_instances):
    requester: UserAccount = RandomUser()
    payer: UserAccount = RandomUser()
    main_window = MainWindow()
    amount = Messaging.PAYMENT_REQUEST_AMOUNT.value
    symbol = WalletTokenSymbols.ETH.value
    message_text = f'Thread pay {random_text_message()[:24]}'
    thread_title = thread_title_from_parent_message(message_text)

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

        with step(f'{requester.name} sends {amount} {symbol} as a new thread to {payer.name}'):
            switch_to_aut(aut_requester, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(payer.name)
            composer = messages_screen.group_chat
            composer.type_message(message_text)
            composer.start_new_thread_from_composer()
            receiver_address = add_payment_request_to_composer(composer, amount, symbol)
            composer.confirm_sending_message()

            wait_for_thread_card_on_message(messages_screen.chat, message_text, thread_title)
            assert_payment_request_card_in_chat(messages_screen.chat, amount, symbol)
            main_window.minimize()

        with step(f'{payer.name} sees the payment request on the thread and opens Send'):
            switch_to_aut(aut_payer, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            chat = messages_screen.left_panel.click_chat_by_name(requester.name)
            wait_for_thread_card_on_message(chat, message_text, thread_title)
            assert_receiver_sees_payment_request_and_opens_send(
                chat, amount, symbol, receiver_address)