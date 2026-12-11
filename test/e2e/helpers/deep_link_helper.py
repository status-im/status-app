import logging
import os
import subprocess

import allure

import configs
from constants.deep_links import WALLET_LINK
from driver.aut import AUT
from gui.screens.wallet import WalletScreen

LOG = logging.getLogger(__name__)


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


def assert_share_links(*links: str) -> None:
    for link in links:
        assert link.startswith('https://status.app/'), f'not a share link: {link!r}'


@allure.step('Turn on copying links to messages in Advanced settings')
def enable_message_link_sharing(main_screen) -> None:
    main_screen.left_panel.open_settings().left_panel.open_advanced_settings().enable_copy_message_links()


@allure.step('Leave via the wallet, then open {link}')
def open_from_wallet(aut: AUT, link: str) -> None:
    """Leaves the place a link leads to before opening it, so staying there cannot pass."""
    open_link(aut, WALLET_LINK)
    WalletScreen().wait_until_appears()
    open_link(aut, link)
