import logging
import subprocess

import allure

from driver.aut import AUT

LOG = logging.getLogger(__name__)


@allure.step('Open {link} in the running app, as the OS does')
def open_link(aut: AUT, link: str, timeout_sec: int = 60) -> None:
    """A second launch on the same data directory hands its link to the running app and exits."""
    command = [str(aut.path), f'--datadir={aut.app_data}', f'--uri={link}']
    LOG.info('Handing over a link: %s', command)
    subprocess.run(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=timeout_sec)
