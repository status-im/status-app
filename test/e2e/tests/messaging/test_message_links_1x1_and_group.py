import pytest
from allure_commons._allure import step

import configs
import driver
from constants import RandomUser, UserAccount
from gui.main_window import MainWindow
from gui.screens.messages import MessagesScreen
from helpers.deep_link_helper import ShareLinks, open_from_wallet
from helpers.direct_chat_helper import setup_two_user_direct_chat
from helpers.group_chat_helper import open_group_chat, setup_three_user_group_chat, three_user_group_name
from helpers.multiple_instances_helper import switch_to_aut
from scripts.utils.generators import random_text_message


def _copy_and_open_message_link(
        aut,
        messages: MessagesScreen,
        switch_to_chat: str,
        message_text: str,
):
    for _ in range(12):
        filler = random_text_message()
        messages.group_chat.send_message_to_group_chat(filler)

    assert messages.chat.scroll_until_message_above_chat_input(message_text)
    message_link = messages.chat.find_message_by_text(
        message_text, scroll_to_recent=False,
    ).copy_link()
    ShareLinks(message_link).assert_status_share()

    messages.left_panel.click_chat_by_name(switch_to_chat)
    open_from_wallet(aut, message_link)
    chat = MessagesScreen().wait_until_appears().chat
    assert driver.wait_until(
        lambda: chat.message_is_above_chat_input(message_text),
        configs.timeouts.MESSAGING_TIMEOUT_MSEC,
    ), f'The link did not show {message_text!r} without scrolling'


@pytest.mark.messaging
@pytest.mark.deep_links
def test_one_to_one_message_link_opens_the_message(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    main_window = MainWindow()
    message_text = random_text_message()

    with multiple_instances(user_data=None) as aut_one, multiple_instances(user_data=None) as aut_two:
        setup_two_user_direct_chat(aut_one, aut_two, main_window, user_one, user_two)

        with step(f'User {user_one.name} sends a message'):
            switch_to_aut(aut_one, main_window)
            messages = MessagesScreen().wait_until_appears()
            messages.group_chat.send_message_to_group_chat(message_text)
            assert messages.chat.find_message_by_text(message_text, 0)

        with step(f'User {user_two.name} sees the message'):
            switch_to_aut(aut_two, main_window)
            MessagesScreen().left_panel.click_chat_by_name(user_one.name)
            MessagesScreen().chat.find_message_by_text(message_text, 0)

        with step('The message link opens that message'):
            switch_to_aut(aut_one, main_window)
            messages = MessagesScreen().wait_until_appears()
            _copy_and_open_message_link(aut_one, messages, user_one.name, message_text)


@pytest.mark.messaging
@pytest.mark.deep_links
def test_group_message_link_opens_the_message(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    user_three: UserAccount = RandomUser()
    main_window = MainWindow()
    message_text = random_text_message()
    group_name = three_user_group_name(user_two, user_three)

    with (
        multiple_instances(user_data=None) as aut_one,
        multiple_instances(user_data=None) as aut_two,
        multiple_instances(user_data=None) as aut_three,
    ):
        setup_three_user_group_chat(
            aut_one, aut_two, aut_three, main_window, user_one, user_two, user_three,
        )

        with step(f'User {user_one.name} sends a group message'):
            switch_to_aut(aut_one, main_window)
            messages = MessagesScreen().wait_until_appears()
            messages.group_chat.send_message_to_group_chat(message_text)
            assert messages.chat.find_message_by_text(message_text, 0)

        with step(f'User {user_two.name} sees the group message'):
            open_group_chat(aut_two, main_window, group_name)
            MessagesScreen().chat.find_message_by_text(message_text, 0)

        with step('The group message link opens that message'):
            switch_to_aut(aut_one, main_window)
            messages = MessagesScreen().wait_until_appears()
            _copy_and_open_message_link(aut_one, messages, user_one.name, message_text)