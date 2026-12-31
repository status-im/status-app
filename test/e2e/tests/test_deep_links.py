"""Links that open places in the app, handed to the running app the way the OS does."""
from urllib.parse import parse_qs, urlsplit

import allure
import pytest

import configs
import driver
from constants.community import RandomCommunity
from constants.user import RandomUser
from constants.deep_links import (
    COMMUNITY_REQUESTS_PREFIX,
    NOTIFICATIONS_LINK,
    ONE_TO_ONE_PREFIX,
    STRANGER_KEY,
    UNKNOWN_LINK,
    WALLET_LINK,
)
from gui.components.link_failed_toast import LinkFailedToast
from gui.components.profile_popup import ProfilePopup
from gui.main_window import MainWindow
from gui.screens.community import CommunityScreen
from gui.screens.community_settings import MembersView
from gui.components.messaging.thread_header_context_menu import ThreadHeaderMenu
from gui.screens.messages import MessagesScreen
from gui.screens.settings_notifications import NotificationsSettingsView
from gui.screens.wallet import WalletScreen
from helpers.deep_link_helper import (
    ShareLinks,
    copy_community_channel_message_links,
    open_from_wallet,
    open_link,
)
from helpers.multiple_instances_helper import (
    add_mutual_contact_via_activity_center,
    authorize_user_in_aut,
    switch_to_aut,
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
from scripts.utils.generators import (
    random_community_description,
    random_community_name,
    random_name_string,
)


@pytest.mark.deep_links
@allure.title('Share links open their destinations')
@allure.description(
    'Community, channel, message, join request, profile and one-to-one links '
    'copied from the app open the right place.'
)
def test_share_links_open_their_destinations(aut, main_screen):
    community = RandomCommunity()
    channel_name = random_community_name()[:24].lower()
    message_text = random_name_string()
    channel_description = random_community_description()

    with allure.step('Create a community with a second channel and a message in it'):
        community_screen = main_screen.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_id = community_screen.community_id
        community_screen.create_channel(channel_name, channel_description)
        community_screen.open_channel(channel_name)
        MessagesScreen().group_chat.send_message_to_group_chat(message_text)

    with allure.step('Copy the links the app shares'):
        community_link, channel_link, message_link = copy_community_channel_message_links(
            community_screen, MessagesScreen(), message_text,
        )
        profile_link = main_screen.left_panel.open_online_identifier().copy_link_to_profile(main_screen)
        ShareLinks(community_link, channel_link, message_link, profile_link).assert_status_share()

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


@pytest.mark.deep_links
@allure.title('Both participants can open links to received 1:1 messages')
def test_both_participants_open_received_dm_message_links(multiple_instances):
    main_window = MainWindow()
    alice, bob = RandomUser(), RandomUser()
    alice_text, bob_text = random_name_string(), random_name_string()
    alice_post, bob_post = random_name_string(), random_name_string()

    def open_chat(profile):
        screen = main_window.left_panel.open_messages_screen()
        screen.left_panel.click_chat_by_name(profile.name)
        return screen

    def open_self_chat(profile):
        screen = open_chat(profile)
        assert screen.group_chat.group_name == f'{profile.name} (You)'
        return screen

    def wait_for_target(peer, message_id):
        wait_for_chat_header(peer.name)
        assert driver.wait_until(
            lambda: MessagesScreen().chat.is_message_in_viewport(message_id),
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), f'Link did not bring message {message_id} into the viewport'

    with multiple_instances() as alice_aut, multiple_instances() as bob_aut:
        authorize_user_in_aut(alice_aut, main_window, alice)
        authorize_user_in_aut(bob_aut, main_window, bob)
        switch_to_aut(bob_aut, main_window)
        add_mutual_contact_via_activity_center(alice_aut, bob_aut, main_window, alice, bob)

        switch_to_aut(alice_aut, main_window)
        screen = open_chat(bob)
        screen.group_chat.send_message_to_group_chat(alice_text)
        main_window.minimize()

        switch_to_aut(bob_aut, main_window)
        screen = open_chat(alice)
        alice_message = screen.chat.find_message_by_text(alice_text, 0)
        alice_message_id = alice_message.message_id
        alice_link = alice_message.copy_link()
        screen.group_chat.send_message_to_group_chat(bob_text)
        screen.group_chat.send_message_to_group_chat(f'{bob_post} {alice_link}')
        main_window.minimize()

        switch_to_aut(alice_aut, main_window)
        screen = open_chat(bob)
        bob_message = screen.chat.find_message_by_text(bob_text, 0)
        bob_message_id = bob_message.message_id
        bob_link = bob_message.copy_link()
        screen.group_chat.send_message_to_group_chat(f'{alice_post} {bob_link}')

        ShareLinks(alice_link, bob_link).assert_status_share()
        alice_url, bob_url = map(urlsplit, (alice_link, bob_link))
        assert all(url.path.startswith('/m/0x') for url in (alice_url, bob_url))
        assert alice_url.path != bob_url.path
        assert alice_message_id and bob_message_id and alice_message_id != bob_message_id
        assert parse_qs(alice_url.query)['message-id'] == [alice_message_id]
        assert parse_qs(bob_url.query)['message-id'] == [bob_message_id]
        links = ((bob_post, alice_link, alice_message_id), (alice_post, bob_link, bob_message_id))

        # Check the original in-chat rendering scenario before adding history.
        for aut, peer in ((alice_aut, bob), (bob_aut, alice)):
            switch_to_aut(aut, main_window)
            screen = open_chat(peer)
            for post, _, _ in links:
                screen.chat.find_message_by_text(post, 0).wait_for_inline_chip_names(peer.name)
            main_window.minimize()

        switch_to_aut(alice_aut, main_window)
        screen = open_chat(bob)
        # Tall newer messages put both targets above the viewport at the newest position.
        for block in range(4):
            screen.group_chat.send_message_to_group_chat(
                '\n\n'.join(f'Newer chat history {block + 1}.{line + 1}' for line in range(20))
            )
        latest_text = 'End of newer chat history ' + random_name_string()
        screen.group_chat.send_message_to_group_chat(latest_text)
        main_window.minimize()

        def reset_dm_view(peer, target_id):
            chat = open_chat(peer).chat
            latest_id = chat.find_message_by_text(latest_text, 0).message_id
            assert driver.wait_until(
                lambda: chat.is_message_in_viewport(latest_id),
                configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
            ), 'The newest message is not in the viewport'
            assert not chat.is_message_in_viewport(target_id), 'Target is already in the viewport'

        for aut, profile, peer in ((alice_aut, alice, bob), (bob_aut, bob, alice)):
            switch_to_aut(aut, main_window)
            notes = open_self_chat(profile)
            for post, link, _ in links:
                notes.group_chat.send_message_to_group_chat(f'{post} {link}')

            for post, link, target_id in links:
                reset_dm_view(peer, target_id)
                message = open_self_chat(profile).chat.find_message_by_text(post, 0)
                message.wait_for_inline_chip_names(peer.name)
                message.activate_inline_link(link)
                wait_for_target(peer, target_id)

                reset_dm_view(peer, target_id)
                open_from_wallet(aut, link)
                wait_for_target(peer, target_id)
            main_window.minimize()


@pytest.mark.deep_links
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
    channel_name = random_community_name()[:24].lower()
    message_text = random_name_string()
    reply_message = random_name_string()
    prefix = random_name_string()
    channel_description = random_community_description()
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
        community_screen.create_channel(channel_name, channel_description)
        community_screen.open_channel(channel_name)
        messages_screen.group_chat.send_message_to_group_chat(message_text)
        community_link, channel_link, message_link = copy_community_channel_message_links(
            community_screen, messages_screen, message_text,
        )
        start_thread_with_reply(messages_screen, message_text, reply_message, thread_panel)
        thread_link = ThreadHeaderMenu().copy_link()
        thread_panel.close()
        share_links = ShareLinks(community_link, channel_link, message_link, thread_link)
        share_links.assert_status_share()

    with allure.step('Send the four links in another channel'):
        community_screen.open_channel('general')
        messages_screen.group_chat.send_message_to_group_chat(
            f'{prefix} {" ".join(share_links.links)}'
        )
        message = message_with_inline_chips()
        share_links.assert_in(message.unparsed_text())

    with allure.step('Copying the message yields the URLs, not only the names'):
        share_links.assert_in(message.copy_inline_selection())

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


@pytest.mark.deep_links
@allure.title('Message link opens a channel in an unknown community')
def test_message_link_opens_channel_in_unknown_community(multiple_instances):
    main_window = MainWindow()
    community = RandomCommunity()
    channel_name = random_community_name()[:24].lower()
    message_text = random_name_string()
    messages = MessagesScreen()

    with multiple_instances() as owner, multiple_instances() as viewer:
        authorize_user_in_aut(viewer, main_window, RandomUser(set_display_name=False))
        authorize_user_in_aut(owner, main_window, RandomUser(set_display_name=False))
        switch_to_aut(owner, main_window)
        community_screen = main_window.left_panel.create_community(community)
        community_screen.wait_for_content_loaded()
        community_screen.create_channel(channel_name, random_community_description())
        community_screen.open_channel(channel_name)
        messages.group_chat.send_message_to_group_chat(message_text)
        message_link = messages.chat.find_message_by_text(message_text, 0).copy_link()
        ShareLinks(message_link).assert_status_share()
        main_window.minimize()

        switch_to_aut(viewer, main_window)
        assert community.name not in main_window.left_panel.communities()
        open_from_wallet(viewer, message_link)
        community_screen = CommunityScreen()
        community_screen.left_panel.wait_for_name(community.name)
        community_screen.wait_for_channel(channel_name)


@pytest.mark.deep_links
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


@pytest.mark.deep_links
@allure.title('Unknown link says it could not be opened')
@allure.description('An unknown link shows the could-not-open toast.')
def test_unknown_link_says_it_could_not_be_opened(aut, main_screen):
    open_link(aut, UNKNOWN_LINK)
    LinkFailedToast().wait_until_appears()


@pytest.mark.deep_links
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
