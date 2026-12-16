import pytest
from allure_commons._allure import step

import configs
import driver
from constants import RandomUser, UserAccount
from ext.test_files.base64_images import BASE_64_IMAGE_JPEG
from gui.main_window import MainWindow
from helpers.direct_chat_helper import setup_two_user_direct_chat
from helpers.multiple_instances_helper import switch_to_aut
from helpers.thread_helper import (
    ThreadPanel,
    open_thread_from_list,
    start_thread_from_message,
    thread_parent_message_literal,
    thread_title_from_parent_message,
    verify_new_thread_album_via_card,
    wait_for_chat_header,
    wait_for_new_thread_root_in_main_chat,
    wait_for_thread_card_on_message,
    wait_for_thread_list_row,
)
from scripts.utils.generators import random_text_message

_TWO_IMAGE_ALBUM = (BASE_64_IMAGE_JPEG, configs.testpath.TEST_FILES / 'banner.png')
_THREE_IMAGE_ALBUM = (*_TWO_IMAGE_ALBUM, configs.testpath.TEST_FILES / 'tv_signal.png')


@pytest.mark.critical
@pytest.mark.smoke
@pytest.mark.threads
@pytest.mark.spec('SC-THRD-01')
@pytest.mark.spec('SC-THRD-06')
@pytest.mark.spec('SC-THRD-08')
@pytest.mark.spec('SC-THRD-11')
@pytest.mark.spec('SC-THRD-12')
@pytest.mark.spec('SC-THRD-24')
def test_messaging_1x1_thread_side_panel_list_and_image(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    parent_message = thread_parent_message_literal()
    reply_message = random_text_message()
    thread_title = thread_title_from_parent_message(parent_message)
    main_window = MainWindow()
    thread_panel = ThreadPanel()
    with multiple_instances() as aut_one, multiple_instances() as aut_two:
        messages_screen = setup_two_user_direct_chat(
            aut_one, aut_two, main_window, user_one, user_two,
        )

        with step('Start thread from message and reply in side panel'):
            messages_screen.group_chat.send_message_to_group_chat(parent_message)
            start_thread_from_message(messages_screen, parent_message, reply_message, thread_panel)
            wait_for_thread_card_on_message(
                messages_screen.chat,
                parent_message,
                thread_title,
                preview=reply_message,
                count_contains='2',
            )
            follow_up = random_text_message()
            messages_screen.group_chat.send_message_to_group_chat(follow_up)
            messages_screen.chat.find_message_by_text(follow_up, 0)

        with step('Thread row under contact opens thread in main panel'):
            wait_for_thread_list_row(messages_screen, thread_title, True)
            open_thread_from_list(messages_screen, thread_title)
            messages_screen.chat.find_message_by_text(reply_message, 0)

        with step('Image in thread main panel stays out of contact chat'):
            thread_panel.send_image(str(BASE_64_IMAGE_JPEG))
            assert driver.wait_until(
                lambda: (
                    messages_screen.chat.messages(0)[0].image_message is not None
                    and messages_screen.chat.messages(0)[0].image_message.visible
                ),
                configs.timeouts.MESSAGING_TIMEOUT_MSEC,
            ), 'Image not found in thread main panel'
            messages_screen.left_panel.click_chat_by_name(user_two.name)
            wait_for_chat_header(user_two.name)
            assert driver.wait_until(
                lambda: all(
                    message.image_message is None or not message.image_message.visible
                    for message in messages_screen.chat.messages(0)
                ),
                configs.timeouts.MESSAGING_TIMEOUT_MSEC,
            ), 'Image from thread appeared in contact chat transcript'

        caption = random_text_message()
        captioned_album_title = thread_title_from_parent_message(random_text_message())
        album_thread_reply = random_text_message()

        with step('Start a new thread with a captioned image album'):
            messages_screen.group_chat.start_thread(caption, captioned_album_title, _TWO_IMAGE_ALBUM)
            verify_new_thread_album_via_card(
                messages_screen.chat,
                thread_panel,
                caption,
                captioned_album_title,
                caption,
                image_count=len(_TWO_IMAGE_ALBUM),
                send_reply=True,
                reply_text=album_thread_reply,
            )

        with step('Image-only, single-image, and text-only starts keep their parent headers and summaries'):
            three_image_thread_title = thread_title_from_parent_message(random_text_message())
            messages_screen.group_chat.start_thread('', three_image_thread_title, _THREE_IMAGE_ALBUM)
            wait_for_new_thread_root_in_main_chat(messages_screen.chat, three_image_thread_title)

            contact_chat_message = random_text_message()
            messages_screen.group_chat.send_message_to_group_chat(contact_chat_message)
            messages_screen.chat.find_message_by_text(contact_chat_message, 0)

            single_image_caption = random_text_message()
            single_image_thread_title = thread_title_from_parent_message(random_text_message())
            messages_screen.group_chat.start_thread(
                single_image_caption, single_image_thread_title, _TWO_IMAGE_ALBUM[:1],
            )
            wait_for_new_thread_root_in_main_chat(
                messages_screen.chat, single_image_thread_title, root_text=single_image_caption,
            )

            text_only_opening = random_text_message()
            text_only_thread_title = thread_title_from_parent_message(random_text_message())
            messages_screen.group_chat.start_thread(text_only_opening, text_only_thread_title)
            wait_for_new_thread_root_in_main_chat(
                messages_screen.chat, text_only_thread_title, root_text=text_only_opening,
            )

        with step('The recipient sees the latest reply and the complete root album'):
            switch_to_aut(aut_two, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(user_one.name)
            verify_new_thread_album_via_card(
                messages_screen.chat,
                thread_panel,
                caption,
                captioned_album_title,
                album_thread_reply,
                image_count=len(_TWO_IMAGE_ALBUM),
            )