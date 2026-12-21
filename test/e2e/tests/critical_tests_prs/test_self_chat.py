import pytest
from allure_commons._allure import step

import configs
from gui.elements.object import QObject
from gui.objects_map import messaging_names
from gui.screens.messages import ChatView, MessagesScreen
from helpers.chat_helper import skip_message_backup_popup_if_visible
from helpers.onboarding_helper import (
    login_with_password_on_macos,
    profile_name_from_menu,
    wait_until_auto_logged_in,
)
from scripts.utils.generators import random_text_message


@pytest.mark.critical
@pytest.mark.messaging
def test_self_chat_round_trip(aut, main_window, user_account):
    user_account.set_display_name = False
    main_screen = main_window.authorize_user(user_account)
    text = random_text_message()

    with step('The first chat screen shows the landing page tiles and self-chat is already listed'):
        messages = MessagesScreen().wait_until_appears()
        for tile, title in (
            (messaging_names.inviteToStatusTile, 'Invite to Status'),
            (messaging_names.chatToBotTile, 'Chat to Status team bot'),
        ):
            assert str(QObject(tile).wait_until_appears().object.text) == title
        user_account.name = profile_name_from_menu(main_screen)
        you = f'{user_account.name} (You)'
        assert messages.left_panel.visible_name(user_account.name) == you

    with step('Open the self-chat from the chat list'):
        messages.left_panel.click_chat_by_name(user_account.name)
        assert messages.group_chat.group_name == you
        for object_name, expected in (
            ('channelIdentifierNameText', you),
            ('channelIdentifierDescriptionText',
             'This is a private chat with yourself. Only you can read the messages you send here.'),
        ):
            label = QObject({
                'container': messaging_names.mainWindow_ChatColumnView,
                'objectName': object_name,
                'visible': True,
            }).wait_until_appears()
            assert str(label.object.text) == expected

    with step('Send a note to the own profile'):
        messages.group_chat.send_message_to_group_chat(text)
        assert ChatView().find_message_by_text(text, 0)

    with step('Start chat opens the same conversation'):
        create_chat = messages.left_panel.start_chat()
        assert create_chat.self_contact_name == you
        create_chat.open_self_chat()
        skip_message_backup_popup_if_visible(
            appear_timeout_msec=configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )

        assert messages.group_chat.group_name == you
        assert ChatView().find_message_by_text(text, 0)

    with step('Restart restores the self-chat and its note'):
        aut.restart()
        main_screen.prepare()
        if not login_with_password_on_macos(main_screen, user_account):
            wait_until_auto_logged_in(main_screen)
        messages = MessagesScreen().wait_until_appears()
        assert messages.left_panel.visible_name(user_account.name) == you
        assert messages.group_chat.group_name == you
        assert ChatView().find_message_by_text(text, 0)
