import pytest
from allure_commons._allure import step

import configs
from gui.screens.messages import ChatView
from helpers.chat_helper import skip_message_backup_popup_if_visible
from scripts.utils.generators import random_text_message


@pytest.mark.critical
@pytest.mark.messaging
def test_self_chat_round_trip(main_screen, user_account):
    you = f'{user_account.name} (You)'
    text = random_text_message()

    with step('Open Start chat and the own profile row'):
        messages = main_screen.left_panel.open_messages_screen()
        skip_message_backup_popup_if_visible()
        create_chat = messages.left_panel.start_chat()
        assert create_chat.self_contact_name == you
        create_chat.open_self_chat()
        skip_message_backup_popup_if_visible(
            appear_timeout_msec=configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )

    with step('The header names the own profile'):
        assert messages.group_chat.group_name == you

    with step('Send a note to the own profile'):
        messages.group_chat.send_message_to_group_chat(text)
        assert ChatView().find_message_by_text(text, 0)

    with step('The chat list keeps the note after the row is opened again'):
        assert messages.left_panel.visible_name(user_account.name) == you
        messages.left_panel.click_chat_by_name(user_account.name)
        assert ChatView().find_message_by_text(text, 0)
