import pytest
from allure_commons._allure import step

from gui.screens.messages import ChatView, MessagesScreen
from helpers.chat_helper import skip_message_backup_popup_if_visible
from helpers.onboarding_helper import profile_name_from_menu
from scripts.utils.generators import random_text_message


@pytest.mark.messaging
@pytest.mark.timeout(600)
def test_chat_input_expands_from_the_handle(main_screen, user_account):
    messages = MessagesScreen()
    chat = messages.group_chat
    note = random_text_message()
    draft = random_text_message()
    long_note = random_text_message()

    with step('Open the chat with the own profile'):
        messages = main_screen.left_panel.open_messages_screen()
        skip_message_backup_popup_if_visible()
        display_name = profile_name_from_menu(main_screen)
        user_account.name = display_name
        messages.left_panel.click_chat_by_name(user_account.name)
        chat.wait_until_appears()
        collapsed_height = chat.chat_input_height
        assert chat.chat_input_handle_visible, 'The chat input has no expand handle'

    with step('Tap the handle and the chat input grows'):
        chat.tap_chat_input_handle()
        assert chat.chat_input_height > collapsed_height + 20
        chat.tap_chat_input_handle()
        chat.wait_until_chat_input_near_height(collapsed_height)

    with step('Drag the handle up and the chat input stays taller'):
        before_drag = chat.chat_input_height
        chat.drag_chat_input_handle_up()
        assert chat.chat_input_height > before_drag + 20

    with step('Drag across the chat input text and the height stays'):
        chat.type_message(note)
        height_before_text_drag = chat.chat_input_height
        chat.drag_across_chat_input_text()
        assert abs(chat.chat_input_height - height_before_text_drag) < 20, (
            f'Mouse drag on the chat input text resized it from '
            f'{height_before_text_drag} to {chat.chat_input_height}'
        )
        chat.collapse_chat_input(collapsed_height)

    with step('A long note grows the chat input, then send collapses it'):
        chat.type_long_message(long_note)
        assert chat.chat_input_height > collapsed_height + 20
        chat.confirm_sending_message()
        assert ChatView().find_message_by_text(long_note, 0)
        chat.wait_until_chat_input_near_height(collapsed_height)

    with step('A draft stays after expanding, leaving Messages, and coming back'):
        chat.type_message(draft)
        chat.tap_chat_input_handle()
        main_screen.left_panel.open_home_screen()
        messages = main_screen.left_panel.open_messages_screen()
        messages.left_panel.click_chat_by_name(user_account.name)
        chat.wait_until_appears()
        assert draft in chat.chat_input_text
        chat.type_message('')
        chat.collapse_chat_input(collapsed_height)

    with step('The newest note can be scrolled above the expanded chat input'):
        filler = [random_text_message() for _ in range(12)]
        for text in filler:
            chat.send_message_to_group_chat(text)
            assert ChatView().find_message_by_text(text, 0)
        last_note = filler[-1]
        # A tap opens the input over the whole chat, so drag only far enough to cover the newest note.
        chat.drag_chat_input_handle_up()
        assert messages.chat.scroll_until_message_above_chat_input(last_note), (
            f'The newest note {last_note!r} stayed covered by the expanded chat input'
        )
