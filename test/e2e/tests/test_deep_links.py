"""Links that open places in the app, handed to the running app the way the OS does."""
import json
import time

import pytest
from allure_commons._allure import step

import configs
import driver
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC
from constants.community import RandomCommunity
from gui.components.activity_center import ActivityCenter
from gui.elements.object import QObject
from gui.objects_map import (
    activity_center_names, browser_names, communities_names, home_names, keycard_names, messaging_names, names,
    settings_names, wallet_names,
)
from gui.screens.messages import MessagesScreen
from gui.screens.onboarding import ReturningLoginView
from helpers.deep_link_helper import open_link

pytestmark = pytest.mark.deep_links

LINK_FAILED = "Couldn't open this link. It may be unavailable or you may not have access."

# A valid public key nobody uses: the one of private key 1.
STRANGER_KEY = ('0x0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798'
                '483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8')

# (link, what it must show); neighbours differ, so one cannot pass for the other
DESTINATIONS = [
    ('status-app://market', names.marketScreen),
    ('status-app://wallet', wallet_names.mainWindow_WalletLayout),
    ('status-app://home-page', home_names.home_container),
    ('status-app://browser', browser_names.browserLayout),
    ('status-app://communities-portal', communities_names.communityPortal),
    ('status-app://chats', messaging_names.contactsColumnView_chatList),
    ('status-app://settings', settings_names.mainWindow_ProfileLayout),
    ('status-app://settings/password', settings_names.mainWindow_PasswordView),
    ('status-app://settings/keycard', keycard_names.mainWindow_KeycardView),
    ('status-app://settings/notifications', settings_names.mainWindow_NotificationsView),
    ('status-app://settings/profile', settings_names.mainWindow_MyProfileView),
    ('status-app://send', names.simpleSendModal),
    ('status-app://swap', names.swapPopup),
    ('status-app://buy', names.buyCryptoModal),
    ('status-app://receive', wallet_names.receiveModal),
    ('status-app://profile', names.ProfileDialogView),
    ('status-app://ac', activity_center_names.activityCenterPanel),
    ('status-app://contact-requests', activity_center_names.activityCenterPanel),
    ('https://status.app/market', names.marketScreen),
    ('status-app://Wallet', wallet_names.mainWindow_WalletLayout),
    ('https://status.app/settings/password', settings_names.mainWindow_PasswordView),
]


def test_navigation_links_open_their_destinations(aut, main_screen):
    failures = []
    for link, destination in DESTINATIONS:
        with step(f'{link} opens its destination'):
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


def _app(main_screen, expression: str):
    """Evaluates QML JavaScript in the app."""
    return main_screen.object._eval(expression)


def _active_section(main_screen) -> str:
    return str(_app(main_screen, 'mainModule.activeSection.id'))


def _active_channel(main_screen, community_id: str) -> str:
    _app(main_screen, f'mainModule.prepareCommunitySectionModuleForCommunityId({json.dumps(community_id)})')
    return str(_app(main_screen, 'mainModule.getCommunitySectionModule().activeItem.id'))


def _open_from_wallet(aut, link: str):
    """Leaves the place a link leads to before opening it, so staying there cannot pass."""
    open_link(aut, 'status-app://wallet')
    QObject(wallet_names.mainWindow_WalletLayout).wait_until_appears()
    open_link(aut, link)


def _wait_for(condition, what: str):
    assert driver.wait_until(condition, configs.timeouts.UI_LOAD_TIMEOUT_MSEC * 2), what


def test_share_links_open_their_destinations(aut, main_screen):
    channel_name = 'links'
    message_text = 'A message to link to'

    with step('Create a community with a second channel and a message in it'):
        community_screen = main_screen.left_panel.create_community(RandomCommunity())
        community_screen.wait_for_content_loaded()
        community_id = _active_section(main_screen)
        general_id = _active_channel(main_screen, community_id)

        community_screen.create_channel(channel_name, 'Channel for links')
        community_screen.left_panel.select_channel(channel_name)
        _wait_for(lambda: _active_channel(main_screen, community_id) != general_id, 'the new channel is not active')
        channel_id = _active_channel(main_screen, community_id)

        messages_screen = MessagesScreen()
        messages_screen.group_chat.send_message_to_group_chat(message_text)
        message_id = messages_screen.chat.find_message_by_text(message_text, 0).message_id
        assert message_id, 'the message has no id'

    with step('Ask the app for the links'):
        community_link = str(_app(
            main_screen, f'communitiesModule.shareCommunityUrlWithData({json.dumps(community_id)})'))
        channel_link = str(_app(
            main_screen,
            f'communitiesModule.shareCommunityChannelUrlWithData({json.dumps(community_id)}, '
            f'{json.dumps(channel_id[len(community_id):])})'))
        message_link = str(_app(
            main_screen, f'sharedUrlsModule.createMessageUrl({json.dumps(channel_id)}, {json.dumps(message_id)})'))
        profile_link = str(_app(
            main_screen, 'profileSectionModule.contactsModule.shareUserUrlWithData(userProfile.pubKey)'))
        for link in (community_link, channel_link, message_link, profile_link):
            assert link.startswith('https://status.app/'), f'not a share link: {link!r}'

    with step('The community link opens the community'):
        community_screen.left_panel.select_channel('general')
        _open_from_wallet(aut, community_link)
        _wait_for(lambda: _active_section(main_screen) == community_id, f'{community_link} did not open the community')
        community_screen.wait_until_appears()

    with step('The channel link opens the channel'):
        _open_from_wallet(aut, channel_link)
        _wait_for(lambda: _active_section(main_screen) == community_id
                  and _active_channel(main_screen, community_id) == channel_id,
                  f'{channel_link} did not open the channel')

    with step('The message link opens the channel of the message'):
        community_screen.left_panel.select_channel('general')
        _open_from_wallet(aut, message_link)
        _wait_for(lambda: _active_section(main_screen) == community_id
                  and _active_channel(main_screen, community_id) == channel_id,
                  f'{message_link} did not open the channel of the message')
        MessagesScreen().chat.find_message_by_text(message_text, 0)

    with step('The join request link opens the membership requests of an owner'):
        _open_from_wallet(aut, f'status-app://cr/{community_id}')
        QObject(communities_names.manageCommunityMembersTab).wait_until_appears()

    with step('The profile link opens the profile'):
        _open_from_wallet(aut, profile_link)
        QObject(names.ProfileDialogView).wait_until_appears()

    with step('The chat link opens a chat with that user'):
        _open_from_wallet(aut, f'status-app://p/{STRANGER_KEY}')
        _wait_for(lambda: str(_app(main_screen, 'mainModule.getChatSectionModule().activeItem.id')) == STRANGER_KEY,
                  'the chat link did not open a chat with that user')
        QObject(messaging_names.mainWindow_ChatColumnView).wait_until_appears()


def test_join_request_link_opens_the_requests_of_a_community_not_shown_yet(aut, main_screen, user_account):
    with step('Create a community and leave it'):
        community_screen = main_screen.left_panel.create_community(RandomCommunity())
        community_screen.wait_for_content_loaded()
        community_id = _active_section(main_screen)
        open_link(aut, 'status-app://wallet')
        QObject(wallet_names.mainWindow_WalletLayout).wait_until_appears()
        time.sleep(2)  # the active section is saved shortly after it changes

    with step('Restart and log in'):
        aut.restart()
        main_screen.prepare()
        ReturningLoginView().wait_until_appears(APP_LOAD_TIMEOUT_MSEC)
        main_screen.returning_log_in(user_account)
        assert _active_section(main_screen) != community_id, 'the community is already shown'

    open_link(aut, f'status-app://cr/{community_id}')

    QObject(communities_names.manageCommunityMembersTab).wait_until_appears(configs.timeouts.COMMUNITY_LOAD_TIMEOUT_MSEC * 2)


@pytest.mark.parametrize('link', ['status-app://nowhere', 'status-app://wallet/send'])
def test_unknown_link_says_it_could_not_be_opened(aut, main_screen, link):
    open_link(aut, link)

    toast = QObject({**names.ephemeralNotificationList_StatusToastMessage, 'primaryText': LINK_FAILED})
    toast.wait_until_appears()


def test_status_web_page_activated_in_the_app_asks_before_opening(aut, main_screen):
    _app(main_screen, "mainModule.activateStatusDeepLink('https://status.app/help')")

    QObject(names.confirmExternalLinkPopup).wait_until_appears()


def test_link_received_while_logged_out_opens_after_login(aut, main_screen, user_account):
    with step('Restart to the login screen'):
        aut.restart()
        main_screen.prepare()
        ReturningLoginView().wait_until_appears(APP_LOAD_TIMEOUT_MSEC)

    with step('Hand over a link while logged out'):
        open_link(aut, 'status-app://settings/notifications')

    with step('Log in'):
        main_screen.returning_log_in(user_account)

    QObject(settings_names.mainWindow_NotificationsView).wait_until_appears()
