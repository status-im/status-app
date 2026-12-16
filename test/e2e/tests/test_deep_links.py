"""Links that open places in the app, handed to the running app the way the OS does."""
import json
import os
from time import monotonic

import allure
import pytest

import configs
import driver
from constants.community import RandomCommunity
from constants.user import RandomUser
from constants.deep_links import (
    COMMUNITY_REQUESTS_PREFIX,
    LINK_FAILED,
    NOTIFICATIONS_LINK,
    ONE_TO_ONE_PREFIX,
    STRANGER_KEY,
    UNKNOWN_LINK,
    WALLET_LINK,
)
from gui.components.profile_popup import ProfilePopup
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.main_window import MainWindow
from gui.objects_map import messaging_names, names
from gui.screens.community import CommunityScreen
from gui.screens.community_settings import MembersView
from gui.components.messaging.thread_header_context_menu import ThreadHeaderMenu
from gui.screens.messages import MessagesScreen
from gui.screens.settings_notifications import NotificationsSettingsView
from gui.screens.wallet import WalletScreen
from helpers.deep_link_helper import (
    copy_community_channel_message_links,
    open_from_wallet,
    open_link,
)
from helpers.multiple_instances_helper import authorize_user_in_aut, switch_to_aut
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

_SHARE_LINK_PREFIX = 'https://status.app/'
MESSAGE_UNAVAILABLE = "Couldn't open this message. It may be unavailable or you may not have access."


def _assert_share_urls(*links: str) -> None:
    for link in links:
        assert link.startswith(_SHARE_LINK_PREFIX), f'not a share link: {link!r}'


def _assert_urls_in_text(text: str, *links: str) -> None:
    for link in links:
        assert link in text, f'{link!r} was not in: {text!r}'


@allure.title('Share links open their destinations')
@allure.description(
    'Community, channel, message, join request, profile and one-to-one links '
    'copied from the app open the right place.'
)
@pytest.mark.parametrize('user_account', [RandomUser(set_display_name=False)], indirect=True)
def test_share_links_open_their_destinations(aut, main_screen):
    switch_to_aut(aut, main_screen)
    community = RandomCommunity()
    channel_name = 'links'
    message_text = 'A message to link to'

    with allure.step('Create a community with a second channel and a message in it'):
        community_screen = main_screen.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_id = community_screen.community_id
        community_screen.create_channel(channel_name, 'Channel for links')
        community_screen.open_channel(channel_name)
        MessagesScreen().group_chat.send_message_to_group_chat(message_text)

    with allure.step('Copy the links the app shares'):
        community_link, channel_link, message_link = copy_community_channel_message_links(
            community_screen, MessagesScreen(), message_text,
        )
        profile_link = main_screen.left_panel.open_online_identifier().copy_link_to_profile()
        _assert_share_urls(community_link, channel_link, message_link, profile_link)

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


@allure.title('Inline community, channel, message and thread links open from a chat message')
@allure.description(
    'A chat message shows community, channel, message and thread links by name. '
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

    with allure.step('Create a community, a channel, a message and a thread'):
        community_screen = main_screen.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_screen.create_channel(channel_name, 'Channel for links')
        community_screen.open_channel(channel_name)
        messages_screen.group_chat.send_message_to_group_chat(message_text)
        community_link, channel_link, message_link = copy_community_channel_message_links(
            community_screen, messages_screen, message_text,
        )
        start_thread_with_reply(messages_screen, message_text, reply_message, thread_panel)
        thread_link = ThreadHeaderMenu().copy_link()
        thread_panel.close()
        share_links = (community_link, channel_link, message_link, thread_link)
        _assert_share_urls(*share_links)

    with allure.step('Send the four links in another channel'):
        community_screen.open_channel('general')
        messages_screen.group_chat.send_message_to_group_chat(
            f'{prefix} {" ".join(share_links)}'
        )
        message = message_with_inline_chips()
        _assert_urls_in_text(message.unparsed_text(), *share_links)

    with allure.step('Copying the message yields the URLs, not only the names'):
        _assert_urls_in_text(message.copy_inline_selection(), *share_links)

    with allure.step('The community chip opens the community'):
        message.activate_inline_link(community_link)
        community_screen.left_panel.wait_for_name(community.name)
        community_screen.wait_until_appears()

    with allure.step('The channel chip opens the channel'):
        message = message_with_inline_chips()
        message.activate_inline_link(channel_link)
        community_screen.wait_for_channel(channel_name)

    with allure.step('The message chip opens that message'):
        message = message_with_inline_chips()
        message.activate_inline_link(message_link)
        community_screen.wait_for_channel(channel_name)
        messages_screen.chat.find_message_by_text(message_text, 0)

    with allure.step('The thread chip opens the thread'):
        message = message_with_inline_chips()
        message.activate_inline_link(thread_link)
        wait_for_chat_header(thread_title)
        messages_screen.chat.find_message_by_text(reply_message, 0)


@allure.title('A community message link scrolls to the target or reports it unavailable')
@pytest.mark.parametrize('user_account', [RandomUser(set_display_name=False)], indirect=True)
def test_missing_community_message_link_times_out(aut, main_screen):
    switch_to_aut(aut, main_screen)
    community_screen = main_screen.left_panel.create_community(RandomCommunity())
    community_screen.wait_for_content_loaded()
    messages = MessagesScreen()
    message_text = 'A message to verify the link target'
    messages.group_chat.send_message_to_group_chat(message_text)
    message = messages.chat.find_message_by_text(message_text, 0)
    message_link = message.object.getMessageLinkUrl()
    assert message_link.startswith('https://status.app/m/')

    for index in range(20):
        messages.group_chat.send_message_to_group_chat(
            f'Newer message {index}: ' + 'Text to fill the chat viewport. ' * 10
        )
    assert messages.chat.wait_until_outgoing_visible('Newer message 19:')
    driver.find(messaging_names.mainWindow_chatLogView_StatusListView).positionViewAtBeginning()
    assert driver.wait_until(
        lambda: messages.chat.is_message_in_viewport('Newer message 19:')
        and not messages.chat.is_message_in_viewport(message_text),
        configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
    )

    open_from_wallet(aut, message_link)
    assert driver.wait_until(
        lambda: MessagesScreen().chat.is_message_in_viewport(message_text),
        configs.timeouts.COMMUNITY_LOAD_TIMEOUT_MSEC,
    )

    missing_message_link = message_link.partition('message-id=')[0] + 'message-id=0x' + '0' * 64
    started = monotonic()
    open_from_wallet(aut, missing_message_link)
    QObject({
        **names.ephemeralNotificationList_StatusToastMessage,
        'primaryText': MESSAGE_UNAVAILABLE,
    }).wait_until_appears(configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000)
    assert monotonic() - started >= 29
    assert community_screen.tool_bar.channel_name == 'general'


@allure.title('Message link opens a channel in an unknown community')
def test_message_link_opens_channel_in_unknown_community(multiple_instances):
    main_window = MainWindow()
    community = RandomCommunity()
    channel_name = 'linked-channel'
    message_text = 'A message in an unknown community'

    with multiple_instances() as owner, multiple_instances() as viewer:
        authorize_user_in_aut(viewer, main_window, RandomUser(set_display_name=False))
        authorize_user_in_aut(owner, main_window, RandomUser(set_display_name=False))
        switch_to_aut(owner, main_window)
        community_screen = main_window.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_screen.create_channel(channel_name, 'Channel for message links')
        community_screen.left_panel.select_channel(channel_name)
        assert driver.wait_until(
            lambda: community_screen.tool_bar.channel_name == channel_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )
        MessagesScreen().group_chat.send_message_to_group_chat(message_text)
        message = MessagesScreen().chat.find_message_by_text(message_text, 0)
        message_link = message.object.getMessageLinkUrl()
        assert message_link.startswith('https://status.app/m/')
        main_window.minimize()

        switch_to_aut(viewer, main_window)
        assert community.name not in main_window.left_panel.communities()
        open_from_wallet(viewer, message_link)
        community_screen = CommunityScreen()
        community_screen.left_panel.wait_for_name(community.name)
        assert driver.wait_until(
            lambda: community_screen.tool_bar.channel_name == channel_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )

        chat = MessagesScreen().chat
        message_unavailable = QObject({
            **names.ephemeralNotificationList_StatusToastMessage,
            'primaryText': MESSAGE_UNAVAILABLE,
        })
        # A fresh spectator may not receive the owner's earlier message from the store node.
        # Either outcome confirms the link target was handled after navigation.
        assert driver.wait_until(
            lambda: chat.is_message_in_viewport(message_text) or message_unavailable.is_visible,
            configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000,
        )


@allure.title('Failed community message link can be handled with {action}')
@pytest.mark.skipif(
    os.environ.get('E2E_LOCAL_WAKU_FLEET', '').lower() not in ('1', 'true', 'yes'),
    reason='The local Waku store makes the original message available to the new spectator',
)
@pytest.mark.parametrize('action', ['retry', 'dismiss'])
def test_failed_community_message_link(multiple_instances, action):
    main_window = MainWindow()
    community = RandomCommunity()
    message_text = 'Original message link target after retry'

    with multiple_instances() as owner, multiple_instances() as viewer:
        authorize_user_in_aut(viewer, main_window, RandomUser(set_display_name=False))
        authorize_user_in_aut(owner, main_window, RandomUser(set_display_name=False))
        switch_to_aut(owner, main_window)
        community_screen = main_window.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_id = community_screen.community_id
        messages = MessagesScreen()
        messages.group_chat.send_message_to_group_chat(message_text)
        message = messages.chat.find_message_by_text(message_text, 0)
        message_link = message.object.getMessageLinkUrl()
        assert message_link.startswith('https://status.app/m/')

        switch_to_aut(viewer, main_window)
        assert community.name not in main_window.left_panel.communities()
        open_link(viewer, WALLET_LINK)
        WalletScreen().wait_until_appears()

        # Expire the first attempt in the same GUI event, before the fetch can complete.
        main_window.object._eval(
            f'(() => {{ mainModule.activateStatusDeepLink({json.dumps(message_link)}); '
            'communitiesModule.timeoutPendingCommunityFetch(); })()'
        )
        retry_button = Button({'type': 'StatusButton', 'text': 'Retry', 'visible': True})
        retry_button.wait_until_appears()
        assert WalletScreen().is_visible

        if action == 'dismiss':
            Button({
                'container': names.statusDesktop_mainWindow_overlay,
                'type': 'StatusFlatRoundButton',
                'id': 'closeButton',
                'visible': True,
            }).click()
            retry_button.wait_until_hidden()
            # Wait for the in-flight fetch to succeed before checking that it never opened the link.
            assert driver.wait_until(
                lambda: main_window.object._eval(
                    f'communitiesModule.getCommunityDetails({json.dumps(community_id)})'
                ),
                configs.timeouts.COMMUNITY_LOAD_TIMEOUT_MSEC,
            )
            assert WalletScreen().is_visible
            assert community.name not in main_window.left_panel.communities()
            return

        retry_button.click()

        community_screen = CommunityScreen()
        community_screen.left_panel.wait_for_name(community.name)
        assert driver.wait_until(
            lambda: community_screen.tool_bar.channel_name == 'general',
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        )
        assert driver.wait_until(
            lambda: MessagesScreen().chat.is_message_in_viewport(message_text),
            configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000,
        )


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
