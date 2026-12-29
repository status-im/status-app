import pytest
from allure_commons._allure import step

import driver
from ext.test_files.base64_images import BASE_64_IMAGE_JPEG
from gui.screens.messages import MessagesScreen
from helpers.onboarding_helper import profile_name_from_menu
from scripts.utils.generators import random_picker_emojis, random_text_message


@pytest.mark.messaging
def test_self_chat_keeps_emoji_image_and_link_notes(main_screen, user_account):
    emoji = random_picker_emojis()[0]
    link = f'https://status.app/{random_text_message()[:12]}'

    with step('Open the chat with yourself'):
        messages = main_screen.left_panel.open_messages_screen()
        user_account.name = profile_name_from_menu(main_screen)
        messages.left_panel.click_chat_by_name(user_account.name)

    with step('Send an emoji note'):
        messages.group_chat.send_emoji_to_chat(emoji.keyword)
        assert driver.wait_until(
            lambda: emoji.glyph in ''.join(
                message.text for message in messages.chat.messages(0)
            ),
        )
        assert messages.chat.find_message_by_text(emoji.glyph, 0)

    with step('Send an image note'):
        messages.group_chat.send_image_to_chat(BASE_64_IMAGE_JPEG)
        assert driver.wait_until(
            lambda: (
                messages.chat.messages(0)
                and messages.chat.messages(0)[0].image_message is not None
                and messages.chat.messages(0)[0].image_message.visible
            ),
        )

    with step('Send a link note'):
        messages.group_chat.send_message_to_group_chat(link)
        assert messages.chat.find_message_by_text(link, 0)
