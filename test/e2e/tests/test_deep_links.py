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
from gui.components.messaging.thread_header_context_menu import ThreadHeaderMenu
from gui.screens.messages import MessagesScreen
from gui.screens.settings_notifications import NotificationsSettingsView
from gui.screens.wallet import WalletScreen
from helpers.deep_link_helper import (
    assert_share_links,
    enable_message_link_sharing,
    open_from_wallet,
    open_link,
)
from helpers.thread_helper import (
    ThreadPanel,
    start_thread_with_reply,
    thread_title_from_parent_message,
    wait_for_chat_header,
)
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
        enable_message_link_sharing(main_screen)

    with allure.step('Create a community with a second channel and a message in it'):
        community_screen = main_screen.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_id = community_screen.community_id
        community_screen.create_channel(channel_name, 'Channel for links')
        community_screen.open_channel(channel_name)
        MessagesScreen().group_chat.send_message_to_group_chat(message_text)

    with allure.step('Copy the links the app shares'):
        invite = community_screen.left_panel.open_add_members_popup()
        community_link = invite.copy_community_link()
        invite.close()
        channel_link = community_screen.tool_bar.open_more_options_dropdown().copy_channel_link()
        message_link = MessagesScreen().chat.find_message_by_text(message_text, 0).copy_link()
        profile_link = main_screen.left_panel.open_online_identifier().copy_link_to_profile()
        assert_share_links(community_link, channel_link, message_link, profile_link)

    with allure.step('The community link opens the community'):
        open_from_wallet(aut, community_link)
        community_screen.left_panel.wait_for_name(community.name)
        community_screen.wait_until_appears()

    with allure.step('The channel link opens the channel'):
        open_from_wallet(aut, channel_link)
        community_screen.wait_for_channel(channel_name)

    with allure.step('The message link opens the channel of the message'):
        # Leave the message channel before opening its link; no toolbar wait — UI can lag after a deep link.
        community_screen.left_panel.select_channel('general')
        open_from_wallet(aut, message_link)
        community_screen.wait_for_channel(channel_name)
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


@allure.title('Inline channel, message and thread links open from a chat message')
@allure.description(
    'A chat message shows channel, message and thread links by name. '
    'Copying that message yields the URLs, and each chip opens its place.'
)
@pytest.mark.threads
@pytest.mark.spec('SC-DLNK-03')
@pytest.mark.spec('SC-DLNK-04')
@pytest.mark.spec('SC-DLNK-06')
@pytest.mark.spec('SC-DLNK-12')
@pytest.mark.spec('SC-THRD-21')
def test_inline_channel_message_and_thread_links_open_from_chat(main_screen):
    community = RandomCommunity()
    channel_name = 'links'
    message_text = 'A message to link to'
    reply_message = 'A reply in the thread'
    prefix = 'See these places'
    thread_title = thread_title_from_parent_message(message_text)
    chip_labels = (community.name, f'# {channel_name}', thread_title)
    messages_screen = MessagesScreen()
    thread_panel = ThreadPanel()

    def message_with_inline_chips():
        community_screen.open_channel('general')
        message = messages_screen.chat.find_message_by_text(prefix, 0)
        message.wait_for_inline_chip_names(*chip_labels)
        return message

    with allure.step('Allow copying links to messages'):
        enable_message_link_sharing(main_screen)

    with allure.step('Create a community, a channel, a message and a thread'):
        community_screen = main_screen.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_screen.create_channel(channel_name, 'Channel for links')
        community_screen.open_channel(channel_name)
        messages_screen.group_chat.send_message_to_group_chat(message_text)
        channel_link = community_screen.tool_bar.open_more_options_dropdown().copy_channel_link()
        message_link = messages_screen.chat.find_message_by_text(message_text, 0).copy_link()
        start_thread_with_reply(messages_screen, message_text, reply_message, thread_panel)
        thread_link = ThreadHeaderMenu().copy_link()
        thread_panel.close()
        assert_share_links(channel_link, message_link, thread_link)
        share_links = (channel_link, message_link, thread_link)

    with allure.step('Send the three links in another channel'):
        community_screen.open_channel('general')
        messages_screen.group_chat.send_message_to_group_chat(
            f'{prefix} {channel_link} {message_link} {thread_link}'
        )
        message = message_with_inline_chips()
        sent = message.unparsed_text()
        for link in share_links:
            assert link in sent, f'{link!r} was not in the message as sent: {sent!r}'

    with allure.step('Copying the message yields the URLs, not only the names'):
        copied = message.copy_inline_selection()
        for link in share_links:
            assert link in copied, f'{link!r} was not copied; clipboard was {copied!r}'

    with allure.step('The channel chip opens the channel'):
        message.activate_inline_link(channel_link)
        community_screen.open_channel(channel_name)

    with allure.step('The message chip opens that message'):
        message = message_with_inline_chips()
        message.activate_inline_link(message_link)
        community_screen.open_channel(channel_name)
        messages_screen.chat.find_message_by_text(message_text, 0)

    with allure.step('The thread chip opens the thread'):
        message = message_with_inline_chips()
        message.activate_inline_link(thread_link)
        wait_for_chat_header(thread_title)
        messages_screen.chat.find_message_by_text(reply_message, 0)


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
