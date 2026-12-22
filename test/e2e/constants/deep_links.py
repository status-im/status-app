from enum import Enum

from gui.objects_map import (
    activity_center_names, browser_names, communities_names, home_names, keycard_names, messaging_names, names,
    settings_names, wallet_names,
)

# Same string as WebPrefix in src/app/core/custom_urls/deep_link.nim.
SHARE_LINK_PREFIX = 'https://status.app/'


class DeepLinkText(Enum):
    COULD_NOT_OPEN = "Couldn't open this link. It may be unavailable or you may not have access."


class StatusAppLink(Enum):
    SCHEME = 'status-app://'
    UNKNOWN_PATH = 'nowhere'

# A valid public key nobody uses: the one of private key 1.
STRANGER_KEY = (
    '0x0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798'
    '483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8'
)

WALLET_LINK = f'{StatusAppLink.SCHEME.value}wallet'
UNKNOWN_LINK = f'{StatusAppLink.SCHEME.value}{StatusAppLink.UNKNOWN_PATH.value}'
NOTIFICATIONS_LINK = f'{StatusAppLink.SCHEME.value}settings/notifications'
COMMUNITY_REQUESTS_PREFIX = f'{StatusAppLink.SCHEME.value}cr/'
ONE_TO_ONE_PREFIX = f'{StatusAppLink.SCHEME.value}p/'

# Neighbours differ, so one link cannot pass for another.
DESTINATIONS = [
    ('status-app://market', names.marketScreen),
    (WALLET_LINK, wallet_names.mainWindow_WalletLayout),
    ('status-app://home-page', home_names.home_container),
    ('status-app://browser', browser_names.browserLayout),
    ('status-app://communities-portal', communities_names.communityPortal),
    ('status-app://chats', messaging_names.contactsColumnView_chatList),
    ('status-app://settings', settings_names.mainWindow_ProfileLayout),
    ('status-app://settings/password', settings_names.mainWindow_PasswordView),
    ('status-app://settings/keycard', keycard_names.mainWindow_KeycardView),
    (NOTIFICATIONS_LINK, settings_names.mainWindow_NotificationsView),
    ('status-app://settings/profile', settings_names.mainWindow_MyProfileView),
    ('status-app://send', names.simpleSendModal),
    ('status-app://swap', names.swapPopup),
    ('status-app://buy', names.buyCryptoModal),
    ('status-app://receive', wallet_names.receiveModal),
    ('status-app://profile', names.ProfileDialogView),
    ('status-app://ac', activity_center_names.activityCenterPanel),
    ('status-app://contact-requests', activity_center_names.activityCenterPanel),
    (f'{SHARE_LINK_PREFIX}wallet', wallet_names.mainWindow_WalletLayout),
]
