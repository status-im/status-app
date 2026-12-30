import allure

import driver
from driver.objects_access import walk_children
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import settings_names


def _visible_texts(root) -> list[str]:
    texts = []
    for child in walk_children(root):
        try:
            if not getattr(child, 'visible', True):
                continue
            text = getattr(child, 'text', None)
        except (RuntimeError, AttributeError):
            continue
        if text is None:
            continue
        texts.append(str(text))
    return texts


class P2PNetworkSettingsView(QObject):

    def __init__(self):
        super().__init__(settings_names.logosNetworkView)
        self.refresh_button = Button(settings_names.refreshLogosNetworkPeersButton)

    @allure.step('Refresh peer count')
    def refresh_peers(self):
        self.refresh_button.wait_until_appears().click()
        return self

    def peer_count(self) -> int:
        self.wait_until_appears()
        texts = _visible_texts(self.object)
        for index, text in enumerate(texts):
            if text in ('Peer', 'Peers') and index > 0:
                previous = texts[index - 1]
                if previous.isdigit():
                    return int(previous)
        raise LookupError(f'Peer count was not found on the P2P network screen: {texts!r}')

    @allure.step('Wait until peer count is greater than zero')
    def wait_until_peers_found(self, timeout_msec: int = 60_000) -> int:
        found = {'count': 0}

        def peers_ready() -> bool:
            try:
                self.refresh_peers()
                count = self.peer_count()
            except (LookupError, RuntimeError, AttributeError, ValueError):
                return False
            found['count'] = count
            return count > 0

        assert driver.wait_until(peers_ready, timeout_msec), (
            f'P2P peer count stayed at {found["count"]} after {timeout_msec} ms'
        )
        return found['count']
