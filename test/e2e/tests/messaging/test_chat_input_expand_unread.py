import pytest
from allure_commons._allure import step

from constants import RandomUser, UserAccount
from gui.main_window import MainWindow
from gui.screens.messages import ChatView, MessagesScreen
from helpers.direct_chat_helper import setup_two_user_direct_chat
from helpers.multiple_instances_helper import switch_to_aut
from helpers.thread_helper import ThreadPanel
from scripts.utils.generators import random_text_message


@pytest.mark.messaging
@pytest.mark.threads
@pytest.mark.timeout(900)
def test_expanded_chat_input_keeps_new_messages_reachable(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    main_window = MainWindow()
    messages_screen = MessagesScreen()
    chat = messages_screen.group_chat

    with multiple_instances(user_data=None) as aut_one, multiple_instances(user_data=None) as aut_two:
        setup_two_user_direct_chat(aut_one, aut_two, main_window, user_one, user_two)

        with step(f'Start chat for {user_two.name} shows the expand handle'):
            switch_to_aut(aut_two, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            create_chat = messages_screen.left_panel.start_chat()
            create_chat.select_contact(user_one.name)
            assert create_chat.chat_input_handle_visible, (
                'Start chat has no expand handle after a contact is chosen'
            )
            messages_screen.left_panel.click_chat_by_name(user_one.name)
            chat.wait_until_appears()

        draft = random_text_message()
        with step(f'{user_two.name} keeps a draft after switching chats'):
            collapsed_height = chat.chat_input_height
            chat.type_message(draft)
            chat.tap_chat_input_handle()
            messages_screen.left_panel.click_chat_by_name(user_two.name)
            chat.wait_until_appears()
            messages_screen.left_panel.click_chat_by_name(user_one.name)
            chat.wait_until_appears()
            assert draft in chat.chat_input_text
            chat.wait_until_chat_input_near_height(collapsed_height)
            chat.type_message('')

        with step(f'{user_two.name} mentions {user_one.name} while the chat input is expanded'):
            chat.tap_chat_input_handle()
            chat.choose_mention(user_one.name)
            chat.confirm_sending_message()
            assert ChatView().find_message_by_text(user_one.name, 0)
            chat.wait_until_chat_input_near_height(collapsed_height)

        with step('Fill the chat so the newest notes sit at the bottom'):
            notes = [random_text_message() for _ in range(10)]
            switch_to_aut(aut_one, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(user_two.name)
            chat.wait_until_appears()
            for text in notes:
                chat.send_message_to_group_chat(text)
                assert ChatView().find_message_by_text(text, 0)
            main_window.minimize()

            switch_to_aut(aut_two, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(user_one.name)
            chat.wait_until_appears()
            assert ChatView().find_message_by_text(notes[-1], 0)

        with step(f'{user_two.name} expands the chat input over the newest notes'):
            collapsed_height = chat.chat_input_height
            chat.tap_chat_input_handle()
            assert chat.chat_input_height > collapsed_height + 20

        incoming = [random_text_message() for _ in range(4)]
        with step(f'{user_one.name} sends new notes while the input covers the bottom'):
            switch_to_aut(aut_one, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(user_two.name)
            chat.wait_until_appears()
            for text in incoming:
                chat.send_message_to_group_chat(text)
                assert ChatView().find_message_by_text(text, 0)
            main_window.minimize()

        with step(f'{user_two.name} can still reach the new notes'):
            switch_to_aut(aut_two, main_window)
            chat.wait_until_appears()
            newest = incoming[-1]
            assert ChatView().find_message_by_text(newest, 0)
            messages_screen.chat.wait_until_new_messages_reachable(newest)
            covered = not messages_screen.chat.message_is_above_chat_input(newest)
            assert (not covered) or messages_screen.chat.recent_messages_button_visible, (
                f'New note {newest!r} is covered by the expanded chat input '
                f'and the recent-messages button is hidden'
            )
            if messages_screen.chat.recent_messages_button_visible:
                messages_screen.chat.open_recent_messages()
            chat.collapse_chat_input(collapsed_height)
            assert messages_screen.chat.scroll_until_message_above_chat_input(newest), (
                f'New note {newest!r} did not become visible above the chat input'
            )
            assert not messages_screen.chat.recent_messages_button_visible

        with step('New thread shows the expand handle and still sends the first reply'):
            parent = random_text_message()
            reply = random_text_message()
            chat.send_message_to_group_chat(parent)
            assert ChatView().find_message_by_text(parent, 0)
            messages_screen.chat.find_message_by_text(parent, 0).open_context_menu().create_thread()
            thread_panel = ThreadPanel()
            assert thread_panel.is_open, 'New thread panel did not open'
            assert thread_panel.chat_input_handle_visible, (
                'New thread chat input has no expand handle'
            )
            thread_panel.send_message(reply)
            thread_panel.find_message(reply)
