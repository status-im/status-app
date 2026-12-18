import logging
import os
import subprocess

import allure

import configs
from constants.deep_links import SHARE_LINK_PREFIX, WALLET_LINK
from driver.aut import AUT
from gui.screens.wallet import WalletScreen

LOG = logging.getLogger(__name__)


class ShareLinks:
    def __init__(self, *links: str):
        self.links = links

    def assert_status_share(self) -> None:
        for link in self.links:
            assert link.startswith(SHARE_LINK_PREFIX), f'not a share link: {link!r}'

    def assert_in(self, text: str) -> None:
        for link in self.links:
            assert link in text, f'{link!r} was not in: {text!r}'


@allure.step('Open {link} in the running app, as the OS does')
def open_link(aut: AUT, link: str, timeout_sec: int = 60) -> None:
    """A second launch on the same data directory hands its link to the running app and exits."""
    command = [str(aut.path), f'--datadir={aut.app_data}', f'--uri={link}']
    env = os.environ.copy()
    # The running app already holds the inspector port. A second process that
    # inherits the plugin tries to bind it and does not hand the link over.
    env.pop('QT_QPA_GENERIC_PLUGINS', None)
    LOG.info('Handing over a link: %s', command)
    with open(configs.AUT_LOG_FILE, 'ab') as log:
        try:
            completed = subprocess.run(
                command,
                stdout=log,
                stderr=log,
                env=env,
                timeout=timeout_sec,
                check=False,
            )
        except subprocess.TimeoutExpired:
            raise AssertionError(
                'The second Status process did not exit after handing over the link'
            ) from None
    assert completed.returncode == 0, (
        f'Second Status process exited with {completed.returncode}'
    )


@allure.step('Copy community, channel and message share links from a community')
def copy_community_channel_message_links(community_screen, messages_screen, message_text: str) -> tuple[str, str, str]:
    invite = community_screen.left_panel.open_add_members_popup()
    community_link = invite.copy_community_link()
    invite.close()
    channel_link = community_screen.tool_bar.open_more_options_dropdown().copy_channel_link()
    message_link = messages_screen.chat.find_message_by_text(message_text, 0).copy_link()
    return community_link, channel_link, message_link


@allure.step('Leave via the wallet, then open {link}')
def open_from_wallet(aut: AUT, link: str) -> None:
    """Leaves the place a link leads to before opening it, so staying there cannot pass."""
    open_link(aut, WALLET_LINK)
    WalletScreen().wait_until_appears()
    open_link(aut, link)
