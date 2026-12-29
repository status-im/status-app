import pytest
from allure_commons._allure import step

from constants import RandomUser
from gui.main_window import MainWindow
from helpers.group_chat_helper import open_group_chat, setup_three_user_group_chat, three_user_group_name
from helpers.multiple_instances_helper import switch_to_aut
from scripts.utils.generators import random_text_message


@pytest.mark.critical
@pytest.mark.messaging
def test_private_group_member_can_pin_and_unpin(multiple_instances):
    admin = RandomUser()
    member = RandomUser()
    other_member = RandomUser()
    main_window = MainWindow()

    with (
        multiple_instances(user_data=None) as admin_aut,
        multiple_instances(user_data=None) as member_aut,
        multiple_instances(user_data=None) as other_member_aut,
    ):
        admin_messages = setup_three_user_group_chat(
            admin_aut, member_aut, other_member_aut, main_window, admin, member, other_member,
        )
        group_name = three_user_group_name(member, other_member)

        with step('A regular group member pins a message sent by the group admin'):
            message_text = random_text_message()
            admin_messages.group_chat.send_message_to_group_chat(message_text)
            main_window.minimize()

            member_messages = open_group_chat(member_aut, main_window, group_name)
            message = member_messages.chat.find_message_by_text(message_text)
            message.open_context_menu().pin_message()
            member_messages.chat.wait_for_message_pinned(message_text, True)
            main_window.minimize()

        with step('The admin sees the pin in the transcript and Pins panel'):
            switch_to_aut(admin_aut, main_window)
            admin_messages.chat.wait_for_message_pinned(message_text, True)
            pins_panel = admin_messages.tool_bar.open_pinned_messages_panel()
            pins_panel.wait_for_message(message_text).close()
            main_window.minimize()

        with step('The member unpins from the Pins panel and the change reaches the admin'):
            switch_to_aut(member_aut, main_window)
            pins_panel = member_messages.tool_bar.open_pinned_messages_panel()
            pins_panel.wait_for_message(message_text).unpin_message().close()
            member_messages.chat.wait_for_message_pinned(message_text, False)
            main_window.minimize()

            switch_to_aut(admin_aut, main_window)
            admin_messages.chat.wait_for_message_pinned(message_text, False)
