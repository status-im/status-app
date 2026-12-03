"""Links that open places in the app, handed to the running app the way the OS does."""
import allure
import pytest

import configs
import driver
from constants.community import RandomCommunity
from constants.deep_links import (
    COMMUNITY_REQUESTS_PREFIX,
    DESTINATIONS,
    LINK_FAILED,
    NOTIFICATIONS_LINK,
    ONE_TO_ONE_PREFIX,
    STRANGER_KEY,
    UNKNOWN_LINK,
    WALLET_LINK,
)
from gui.components.activity_center import ActivityCenter
from gui.components.profile_popup import ProfilePopup
from gui.elements.object import QObject
from gui.objects_map import activity_center_names, names
from gui.screens.community_settings import MembersView
from gui.screens.messages import MessagesScreen
from gui.screens.settings_notifications import NotificationsSettingsView
from gui.screens.wallet import WalletScreen
from helpers.deep_link_helper import open_from_wallet, open_link
from helpers.onboarding_helper import (
    login_with_password_on_macos,
    sign_out,
    wait_until_auto_logged_in,
    wait_until_login_screen,
)

pytestmark = [
    pytest.mark.deep_links,
    allure.feature('Deep links'),
]


@allure.title('Navigation links open their destinations')
@allure.description('Each navigation link is handed to the running app and its screen appears.')
def test_navigation_links_open_their_destinations(aut, main_screen):
    failures = []
    for link, destination in DESTINATIONS:
        with allure.step(f'{link} opens its destination'):
            open_link(aut, link)
            try:
                QObject(destination).wait_until_appears()
            except TimeoutError as err:
                failures.append(f'{link}: {err}')
                continue
            if destination is activity_center_names.activityCenterPanel:
                # it stays open across links, which would let the next one pass for nothing
                ActivityCenter().close().wait_until_hidden()

    assert not failures, '\n'.join(failures)


@allure.title('Share links open their destinations')
@allure.description(
    'Community, channel, message, join request, profile and one-to-one links '
    'copied from the app open the right place.'
)
def test_share_links_open_their_destinations(aut, main_screen):
    community = RandomCommunity()
    channel_name = 'links'
    message_text = 'A message to link to'

    with allure.step('Allow copying links to messages'):
        main_screen.left_panel.open_settings().left_panel.open_advanced_settings().enable_copy_message_links()

    with allure.step('Create a community with a second channel and a message in it'):
        community_screen = main_screen.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_id = community_screen.community_id
        community_screen.create_channel(channel_name, 'Channel for links')
        community_screen.left_panel.select_channel(channel_name)
        assert driver.wait_until(
            lambda: community_screen.tool_bar.channel_name == channel_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )
        MessagesScreen().group_chat.send_message_to_group_chat(message_text)

    with allure.step('Copy the links the app shares'):
        invite = community_screen.left_panel.open_add_members_popup()
        community_link = invite.copy_community_link()
        invite.close()
        channel_link = community_screen.tool_bar.open_more_options_dropdown().copy_channel_link()
        message_link = MessagesScreen().chat.find_message_by_text(message_text, 0).copy_link()
        profile_link = main_screen.left_panel.open_online_identifier().copy_link_to_profile()
        for link in (community_link, channel_link, message_link, profile_link):
            assert link.startswith('https://status.app/'), f'not a share link: {link!r}'

    with allure.step('The community link opens the community'):
        open_from_wallet(aut, community_link)
        community_screen.left_panel.wait_for_name(community.name)
        community_screen.wait_until_appears()

    with allure.step('The channel link opens the channel'):
        open_from_wallet(aut, channel_link)
        assert driver.wait_until(
            lambda: community_screen.tool_bar.channel_name == channel_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )

    with allure.step('The message link opens the channel of the message'):
        community_screen.left_panel.select_channel('general')
        open_from_wallet(aut, message_link)
        assert driver.wait_until(
            lambda: community_screen.tool_bar.channel_name == channel_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )
        MessagesScreen().chat.find_message_by_text(message_text, 0)

    with allure.step('The join request link opens the membership requests of an owner'):
        open_from_wallet(aut, f'{COMMUNITY_REQUESTS_PREFIX}{community_id}')
        MembersView().wait_until_appears()

    with allure.step('The profile link opens the profile'):
        open_from_wallet(aut, profile_link)
        ProfilePopup().wait_until_appears()

    with allure.step('The chat link opens a chat with that user'):
        open_from_wallet(aut, f'{ONE_TO_ONE_PREFIX}{STRANGER_KEY}')
        MessagesScreen().chat.wait_until_appears()


@allure.title('Join request link opens requests of a community not shown yet')
@allure.description(
    'After a restart the wallet is still open, and the join request link opens that community\'s requests.'
)
def test_join_request_link_opens_the_requests_of_a_community_not_shown_yet(aut, main_screen, user_account):
    with allure.step('Create a community and leave it'):
        community_screen = main_screen.left_panel.create_community(RandomCommunity())
        community_screen.wait_for_content_loaded()
        community_id = community_screen.community_id
        open_link(aut, WALLET_LINK)
        WalletScreen().wait_until_appears()

    with allure.step('Restart and log in'):
        aut.restart()
        main_screen.prepare()
        # TODO: remove when proper signing is in place.
        if not login_with_password_on_macos(main_screen, user_account):
            wait_until_auto_logged_in(main_screen)
        WalletScreen().wait_until_appears()

    open_link(aut, f'{COMMUNITY_REQUESTS_PREFIX}{community_id}')

    MembersView().wait_until_appears(configs.timeouts.COMMUNITY_LOAD_TIMEOUT_MSEC * 2)


@allure.title('Unknown link says it could not be opened')
@allure.description('An unknown link shows the could-not-open toast.')
def test_unknown_link_says_it_could_not_be_opened(aut, main_screen):
    open_link(aut, UNKNOWN_LINK)

    toast = QObject({**names.ephemeralNotificationList_StatusToastMessage, 'primaryText': LINK_FAILED})
    toast.wait_until_appears()


@allure.title('Link received while logged out opens after login')
@allure.description('A link handed over on the login screen opens its destination after the password login.')
def test_link_received_while_logged_out_opens_after_login(aut, main_screen, user_account):
    with allure.step('Sign out and restart so the next start asks for the password'):
        sign_out(main_screen)
        aut.restart()
        main_screen.prepare()
        wait_until_login_screen()

    with allure.step('Hand over a link while logged out'):
        open_link(aut, NOTIFICATIONS_LINK)

    with allure.step('Log in'):
        main_screen.returning_log_in(user_account)

    NotificationsSettingsView().wait_until_appears()
