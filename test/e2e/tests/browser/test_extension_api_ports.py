"""The app serves no browser extension: it does not open the port the extension used."""
import psutil
import pytest

from driver.aut import AUT
from gui.main_window import MainWindow

pytestmark = [pytest.mark.browser]

EXTENSION_API_PORT = 8586


def listening_ports(pid: int) -> set[int]:
    app = psutil.Process(pid)
    ports = set()
    for process in [app, *app.children(recursive=True)]:
        try:
            connections = process.net_connections(kind='tcp')
        except psutil.NoSuchProcess:
            continue
        ports.update(c.laddr.port for c in connections if c.status == psutil.CONN_LISTEN)
    return ports


def test_app_opens_no_extension_api_port(main_screen: MainWindow, aut: AUT):
    ports = listening_ports(aut.pid)

    assert aut.port in ports, 'the inspector port is not among them, so the app\'s sockets were not read'
    assert EXTENSION_API_PORT not in ports
