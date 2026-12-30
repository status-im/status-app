import time
from typing import Optional
from xml.etree import ElementTree

from locators.settings.p2p_locators import P2PNetworkLocators

from ..base_page import BasePage

PEER_WAIT_SECONDS = 60


class P2PNetworkPage(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = P2PNetworkLocators()

    def is_loaded(self, timeout: Optional[int] = 10) -> bool:
        return self.is_element_visible(
            self.locators.CONNECTED_PEERS_LABEL, timeout=timeout
        ) or self.is_element_visible(
            self.locators.REFRESH_PEERS_BUTTON, timeout=2
        ) or self.is_element_visible(
            self.locators.REFRESH_PEERS_BUTTON_NAME, timeout=2
        )

    def refresh_peers(self) -> bool:
        return self.try_click(
            self.locators.REFRESH_PEERS_BUTTON,
            fallback_locators=[self.locators.REFRESH_PEERS_BUTTON_NAME],
            max_attempts=1,
            catch_driver_errors=True,
        )

    def peer_count(self) -> Optional[int]:
        texts = self._visible_texts()
        for index, text in enumerate(texts):
            if text in ("Peer", "Peers") and index > 0 and texts[index - 1].isdigit():
                return int(texts[index - 1])
        return None

    def wait_until_peers_found(self, timeout: int = PEER_WAIT_SECONDS) -> int:
        found = {"count": 0}

        def peers_ready() -> bool:
            if not self.refresh_peers():
                self.logger.debug("Refresh peers tap missed; using the current count")
            count = self.peer_count()
            if count is None:
                return False
            found["count"] = count
            return count > 0

        deadline = time.time() + timeout
        while time.time() < deadline:
            if peers_ready():
                return found["count"]
            time.sleep(2)
        raise AssertionError(
            f"P2P peer count stayed at {found['count']} after {timeout}s"
        )

    def _visible_texts(self) -> list[str]:
        texts: list[str] = []
        try:
            root = ElementTree.fromstring(self.driver.page_source)
        except Exception:
            return texts
        for node in root.iter():
            if node.get("displayed") == "false":
                continue
            for attr in ("text", "content-desc"):
                value = (node.get(attr) or "").strip()
                if " [tid:" in value:
                    value = value.split(" [tid:")[0].strip()
                if value and (not texts or texts[-1] != value):
                    texts.append(value)
        return texts
