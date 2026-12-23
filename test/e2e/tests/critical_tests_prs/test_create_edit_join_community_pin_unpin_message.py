import pytest
from allure_commons._allure import step

import driver
from constants.community import Channel
from gui.main_window import MainWindow
from helpers.chat_helper import latest_message_text, message_plain_text, skip_message_backup_popup_if_visible
from helpers.multiple_instances_helper import (
    authorize_user_in_aut, get_chat_key, send_contact_request_from_settings, 
    accept_contact_request_from_settings, switch_to_aut
)
from scripts.utils.validators import verify_community_link_format
from scripts.utils.generators import (
    random_community_description,
    random_community_introduction,
    random_community_leave_message,
    random_community_name,
    random_name_string,
    random_text_message,
)
import configs
from constants import ColorCodes, UserAccount, RandomCommunity, RandomUser
from gui.components.changes_detected_popup import ChangesDetectedToastMessage
from gui.screens.community_settings import CommunitySettingsScreen
from gui.screens.messages import MessagesScreen

@pytest.mark.communities
@pytest.mark.smoke
@pytest.mark.critical
def test_create_edit_join_community_pin_unpin_message(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    main_screen = MainWindow()
    messages_screen = MessagesScreen()
    live_profile_timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000

    with multiple_instances() as aut_one, multiple_instances() as aut_two:
        with step(f'Launch multiple instances with authorized users {user_one.name} and {user_two.name}'):
            for aut, account in zip([aut_one, aut_two], [user_one, user_two]):
                authorize_user_in_aut(aut, main_screen, account)

        with step(f'User {user_two.name}, get chat key'):
            chat_key = get_chat_key(aut_two, main_screen)
            main_screen.minimize()

        with step(f'User {user_one.name}, send contact request to {user_two.name}'):
            send_contact_request_from_settings(aut_one, main_screen, chat_key, f'Hello {user_two.name}')
            main_screen.minimize()

        with step(f'User {user_two.name}, accept contact request from {user_one.name}'):
            accept_contact_request_from_settings(aut_two, main_screen, user_one.name)

        with step(f'User {user_two.name}, create community and invite {user_one.name}'):
            with step('Create community and select it'):
                community = RandomCommunity()
                main_screen.left_panel.create_community(community_data=community)

            with step('Verify community parameters in community overview'):
                community_screen = main_screen.left_panel.open_community(community.name)
                assert community_screen.left_panel.name == community.name
                assert '1' in community_screen.left_panel.members

            with step('Verify General channel is present for recently created community'):
                community_screen.open_channel(Channel.DEFAULT_CHANNEL_NAME.value)
                community_screen.verify_channel(
                    Channel.DEFAULT_CHANNEL_NAME.value,
                    Channel.DEFAULT_CHANNEL_DESC.value,
                    None
                )
            with step('Edit community'):
                community_setting = community_screen.left_panel.open_community_settings()
                edit_community_form = community_setting.left_panel.open_overview().open_edit_community_view()
                new_name = random_community_name()
                new_description = random_community_description()
                new_logo = {'fp': configs.testpath.TEST_FILES / 'banner.png', 'zoom': None, 'shift': None}['fp']
                new_banner = {'fp': configs.testpath.TEST_FILES / 'tv_signal.png', 'zoom': None, 'shift': None}['fp']
                new_introduction = random_community_introduction()
                new_leaving_message = random_community_leave_message()
                edit_community_form.edit(new_name, new_description,
                                         new_introduction, new_leaving_message,
                                         new_logo, new_banner)

            with step('Copy community link and verify that it is valid and accessible'):
                invite_modal = main_screen.left_panel.open_community_context_menu(
                    name=new_name).select_invite_people()
                community_link = invite_modal.copy_community_link()
                verify_community_link_format(community_link)
                invite_modal.close_button.click()

            with step('Verify community parameters on settings overview'):
                overview_setting = community_setting.left_panel.open_overview()
                assert overview_setting.name == new_name
                assert overview_setting.description == new_description

            with step('Verify community parameters in community screen'):
                community_setting.left_panel.back_to_community()
                assert community_screen.left_panel.name == new_name

            with step('Verify community parameters in community settings screen'):
                settings_screen = main_screen.left_panel.open_settings()
                community_settings = settings_screen.left_panel.open_communities_settings()
                community_info = community_settings.communities[0]
                assert community_info.name == new_name
                assert community_info.description == new_description
                assert '1' in community_info.members

            assert new_name in main_screen.left_panel.communities(), \
                f'Community {new_name} should be present in the list of communities but it is not'
            context_menu = main_screen.left_panel.open_community_context_menu(new_name)
            assert not context_menu.leave_community_option.is_visible, f'Leave option should not be present'
            main_screen.left_panel.click()

            with step(f'Invite {user_one.name}'):
                community_screen = main_screen.left_panel.open_community(new_name)
                add_members = community_screen.left_panel.open_add_members_popup()
                add_members.invite([user_one.name], message=random_text_message())

        with step(f'User {user_one.name}, accept invitation from {user_two.name}'):
            switch_to_aut(aut_one, main_screen)
            messages_view = main_screen.left_panel.open_messages_screen()
            chat = messages_view.left_panel.click_chat_by_name(user_two.name)
            skip_message_backup_popup_if_visible()
            community_screen = chat.click_community_invite_message(
                0,
                expected_link=community_link,
            )
            community_screen.left_panel.wait_for_name(
                new_name,
                configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
            )

        with step(f'User {user_one.name}, verify welcome community popup'):
            welcome_popup = community_screen.left_panel.open_welcome_community_popup()
            assert new_name in welcome_popup.title
            assert driver.wait_until(
                lambda: welcome_popup.intro == new_introduction,
                configs.timeouts.LOADING_LIST_TIMEOUT_MSEC,
            ), f'Welcome popup should show updated intro {new_introduction!r}'
            welcome_popup.join().authenticate(user_one.password)
            assert driver.wait_until(lambda: not community_screen.left_panel.is_join_community_visible,
                                  configs.timeouts.APP_LOAD_TIMEOUT_MSEC), 'Join community button not hidden'

        with step(f'User {user_one.name}, see two members in community members list'):
            assert driver.wait_until(lambda: user_two.name in community_screen.right_panel.members, 10000)
            assert driver.wait_until(lambda: '2' in community_screen.left_panel.members)
            main_screen.minimize()

        with step(f'User {user_two.name}, see two members in community members list'):
            switch_to_aut(aut_two, main_screen)
            assert driver.wait_until(lambda: user_one.name in community_screen.right_panel.members, 10000)
            assert '2' in community_screen.left_panel.members

        owner_display_name = random_name_string()
        with step(f'User {user_two.name}, rename to {owner_display_name} and post in #general'):
            profile = main_screen.left_panel.open_settings().left_panel.open_profile_settings()
            profile.set_name(owner_display_name)
            ChangesDetectedToastMessage().save_changes()
            community_screen = main_screen.left_panel.open_community(new_name)
            community_screen.open_channel(Channel.DEFAULT_CHANNEL_NAME.value)
            messages_screen.group_chat.send_message_to_group_chat(random_text_message())
            main_screen.minimize()

        with step(f'User {user_one.name}, see {owner_display_name} in the community members list'):
            switch_to_aut(aut_one, main_screen)
            community_screen = main_screen.left_panel.open_community(new_name)
            community_screen.open_channel(Channel.DEFAULT_CHANNEL_NAME.value)

            def owner_display_name_live() -> bool:
                members = community_screen.right_panel.members
                return owner_display_name in members and user_two.name not in members

            assert driver.wait_until(owner_display_name_live, live_profile_timeout_msec), (
                f'Expected {owner_display_name} instead of {user_two.name} in members: '
                f'{community_screen.right_panel.members}'
            )

        with step(f'User {user_one.name}, mention {owner_display_name} in #general'):
            messages_screen.group_chat.send_message_mentioning(owner_display_name)
            assert driver.wait_until(
                lambda: owner_display_name in latest_message_text(messages_screen.chat)
                and '0x' not in latest_message_text(messages_screen.chat),
                live_profile_timeout_msec,
            ), (
                f'Mention of {owner_display_name} not resolved for {user_one.name}: '
                f'{latest_message_text(messages_screen.chat)!r}'
            )
            main_screen.minimize()

        with step(f'Go to edit community for {owner_display_name} and check that pin message checkbox is not checked'):
            switch_to_aut(aut_two, main_screen)
            community_screen = main_screen.left_panel.open_community(new_name)
            community_setting = community_screen.left_panel.open_community_settings()
            edit_community_form = community_setting.left_panel.open_overview().open_edit_community_view()
            assert not edit_community_form.pin_message_checkbox_state

        with step('Go back to community and send a couple of message in general channel'):
            CommunitySettingsScreen().left_panel.back_to_community()
            messages_screen = MessagesScreen()
            message_text = random_text_message()
            messages_screen.group_chat.send_message_to_group_chat(message_text)
            second_message_text = random_text_message()
            messages_screen.group_chat.send_message_to_group_chat(second_message_text)
            assert driver.wait_until(
                lambda: any(
                    second_message_text in message_plain_text(message)
                    for message in messages_screen.chat.messages(0)
                ),
                configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
            ), f'Message {second_message_text} is not visible'

        with step(f'Open context menu for {second_message_text} and pin it'):
            message = messages_screen.chat.find_message_by_text(second_message_text, 0)
            message.open_context_menu().pin_message()


        with step(f'User {user_one.name} see the {second_message_text} as pinned'):
            switch_to_aut(aut_one, main_screen)
            message = messages_screen.chat.wait_for_message_pinned(
                second_message_text,
                True,
                index=1,
            )
            pinned_info, pinned_by, background_color = message.pinned_details
            assert pinned_info + pinned_by == 'Pinned by' + owner_display_name
            assert background_color == ColorCodes.ORANGE.value


        with step(f'User {user_two.name} unpin message from pinned messages panel'):
            switch_to_aut(aut_two, main_screen)
            pinned_msgs = messages_screen.tool_bar.open_pinned_messages_panel()
            pinned_msgs.unpin_message().close()
            main_screen.minimize()

        with step(f'User {user_one.name} see the {second_message_text} as unpinned'):
            switch_to_aut(aut_one, main_screen)
            message = messages_screen.chat.wait_for_message_pinned(
                second_message_text,
                False,
                index=1,
            )
            assert message.user_name_in_pinned_message == ''
            assert not messages_screen.tool_bar.pinned_message_tooltip.is_visible

        with step(f'User {user_two.name}, send sticker in #general'):
            switch_to_aut(aut_two, main_screen)
            messages_screen = MessagesScreen()
            messages_screen.group_chat.send_sticker_to_chat()

        with step(f'User {user_one.name}, see sticker from {user_two.name} in chat'):
            switch_to_aut(aut_one, main_screen)
            messages_screen = MessagesScreen()
            sticker_message = messages_screen.chat.wait_until_sticker_message()
            assert sticker_message.is_sticker_message
