from pathlib import Path

import pytest
from allure_commons._allure import step

import configs
import driver
from constants import RandomUser, UserAccount
from driver.objects_access import find_descendant_by_object_name
from ext.test_files.base64_images import BASE_64_IMAGE_JPEG
from gui.main_window import MainWindow
from helpers.chat_helper import skip_message_backup_popup_if_visible
from helpers.multiple_instances_helper import (
    accept_contact_request_from_settings,
    authorize_user_in_aut,
    get_chat_key,
    send_contact_request_from_settings,
    switch_to_aut,
)
from helpers.thread_helper import (
    ThreadPanel,
    thread_parent_message_literal,
    thread_title_from_parent_message,
    wait_for_chat_header,
    wait_for_thread_list_row,
)
from scripts.utils.generators import random_text_message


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
        with step(f'Launch instances for {user_one.name} and {user_two.name}'):
            for aut, account in zip([aut_one, aut_two], [user_one, user_two]):
                authorize_user_in_aut(aut, main_window, account)

        with step(f'{user_two.name} gets chat key'):
            chat_key = get_chat_key(aut_two, main_window)
            main_window.minimize()

        with step(f'{user_one.name} sends a contact request'):
            send_contact_request_from_settings(
                aut_one, main_window, chat_key, f'Hello {user_two.name}',
            )
            main_window.minimize()

        with step(f'{user_two.name} accepts the contact request'):
            accept_contact_request_from_settings(aut_two, main_window, user_one.name)
            skip_message_backup_popup_if_visible()
            main_window.minimize()

        with step(f'{user_one.name} opens the 1:1 chat'):
            switch_to_aut(aut_one, main_window)
            skip_message_backup_popup_if_visible()
            assert driver.wait_until(
                lambda: main_window.left_panel.messages_button.exists,
                configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
            ), 'Messages nav button did not appear'
            messages_screen = main_window.left_panel.open_messages_screen()
            assert driver.wait_until(
                lambda: user_two.name in messages_screen.left_panel.get_chats_names,
                configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
            ), f'Chat with {user_two.name!r} not found'
            messages_screen.left_panel.click_chat_by_name(user_two.name)

        with step('Start thread from message and reply in side panel'):
            messages_screen.group_chat.send_message_to_group_chat(parent_message)
            parent = messages_screen.chat.find_message_by_text(parent_message, 0)
            parent.open_context_menu().create_thread()
            assert thread_panel.is_open
            thread_panel.send_message(reply_message)
            thread_panel.find_message(reply_message)
            thread_panel.close()
            parent = messages_screen.chat.find_message_by_text(parent_message, 0)
            assert parent.thread_card_title() == thread_title
            parent_text = find_descendant_by_object_name(parent.object, 'StatusTextMessage_chatText')
            assert parent_text is not None and parent_text.visible
            assert '2' in parent.thread_card_count(), (
                f'Thread card count was {parent.thread_card_count()!r}'
            )
            assert parent.thread_card_preview() == reply_message
            follow_up = random_text_message()
            messages_screen.group_chat.send_message_to_group_chat(follow_up)
            messages_screen.chat.find_message_by_text(follow_up, 0)

        with step('Thread row under contact opens thread in main panel'):
            wait_for_thread_list_row(messages_screen, thread_title, True)
            messages_screen.left_panel.click_chat_by_name(thread_title)
            wait_for_chat_header(thread_title)
            messages_screen.chat.find_message_by_text(reply_message, 0)

        with step('Image in thread main panel stays out of contact chat'):
            timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000
            thread_panel.send_image(str(BASE_64_IMAGE_JPEG))
            assert driver.wait_until(
                lambda: (
                    messages_screen.chat.messages(0)[0].image_message is not None
                    and messages_screen.chat.messages(0)[0].image_message.visible
                ),
                timeout_msec,
            ), 'Image not found in thread main panel'
            messages_screen.left_panel.click_chat_by_name(user_two.name)
            wait_for_chat_header(user_two.name)

            def contact_chat_has_no_image() -> bool:
                for message in messages_screen.chat.messages(0):
                    image = message.image_message
                    if image is not None and image.visible:
                        return False
                return True

            assert driver.wait_until(contact_chat_has_no_image, timeout_msec), (
                'Image from thread appeared in contact chat transcript'
            )

        with step('Start a new thread with a captioned image album'):
            caption = random_text_message()
            album_title = 'Captioned album'
            album_reply = 'A newer reply in the album thread'
            attachments = Path(__file__).resolve().parents[2] / 'ext' / 'test_files'
            album = [BASE_64_IMAGE_JPEG, attachments / 'banner.png']
            messages_screen.group_chat.start_thread(caption, album_title, album)

            def assert_parent_root(text, title, preview):
                root = messages_screen.chat.find_message_by_text(text, 0)
                assert driver.wait_until(
                    root.has_thread_card,
                    timeout_msec,
                ), 'Thread card did not appear'
                assert root.thread_card_title() == title
                assert driver.wait_until(lambda: root.thread_card_preview() == preview, timeout_msec)
                header = find_descendant_by_object_name(root.object, 'StatusMessage_header')
                assert header is not None and header.visible
                body = find_descendant_by_object_name(root.object, 'StatusTextMessage_chatText')
                assert body is not None and body.visible and text in str(body.text)
                image_album = find_descendant_by_object_name(root.object, 'StatusMessage_imageAlbum')
                assert image_album is None
                return root

            def assert_album_root(preview, send_reply=False):
                root = assert_parent_root(caption, album_title, preview)
                root.open_thread_from_card()
                assert thread_panel.is_open
                thread_root = thread_panel.find_message(caption)

                def album_images_ready():
                    for index in range(2):
                        slot = find_descendant_by_object_name(thread_root.object, f'album_image_loader_{index}')
                        if slot is None or not slot.imageLoaded:
                            return False
                        image = getattr(slot.item, 'imageAlias', None)
                        if image is None or image.status != 1:  # QML Image.Ready
                            return False
                    return True

                assert driver.wait_until(album_images_ready, timeout_msec), 'Both thread root images did not load'
                if send_reply:
                    thread_panel.send_message(album_reply)
                    thread_panel.find_message(album_reply)
                thread_panel.close()
                if send_reply:
                    assert_parent_root(caption, album_title, album_reply)

            assert_album_root(caption, send_reply=True)

        with step('Image-only, single-image, and text-only starts keep their parent headers and summaries'):
            messages_screen.group_chat.start_thread('', 'Three images', [*album, attachments / 'tv_signal.png'])
            assert_parent_root('3 images', 'Three images', '3 images')

            messages_screen.group_chat.send_message_to_group_chat('lol')
            messages_screen.chat.find_message_by_text('lol', 0)

            messages_screen.group_chat.start_thread('One image caption', 'Single image', album[:1])
            assert_parent_root('One image caption', 'Single image', 'One image caption')

            messages_screen.group_chat.start_thread('Text-only opening message', 'Text thread')
            assert_parent_root('Text-only opening message', 'Text thread', 'Text-only opening message')

        with step('The recipient sees the latest reply and the complete root album'):
            switch_to_aut(aut_two, main_window)
            messages_screen = main_window.left_panel.open_messages_screen()
            messages_screen.left_panel.click_chat_by_name(user_one.name)
            assert_album_root(album_reply)
