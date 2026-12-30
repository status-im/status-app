import time
from typing import Optional

from locators.settings.p2p_locators import P2PNetworkLocators

from ..base_page import BasePage

PEER_WAIT_SECONDS = 60


class P2PNetworkPage(BasePage):
    def __init__(self, driver):
        super().__init__(driver)
        self.locators = P2PNetworkLocators()

    def is_loaded(self, timeout: Optional[int] = 10) -> bool:
        return self.is_element_visible(
            self.locators.PEER_COUNT, timeout=timeout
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
        element = self.find_element_safe(self.locators.PEER_COUNT, timeout=2)
        if element is None:
            return None
        for attr in ("content-desc", "text"):
            raw = (element.get_attribute(attr) or "").strip()
            if " [tid:" in raw:
                raw = raw.split(" [tid:")[0].strip()
            if raw.isdigit():
                return int(raw)
        return None

    def wait_until_peers_found(self, timeout: int = PEER_WAIT_SECONDS) -> int:
        found = {"count": None}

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

        if found["count"] is None:
            raise AssertionError(
                f"P2P peer count could not be read after {timeout}s"
            )
        raise AssertionError(
            f"P2P peer count stayed at {found['count']} after {timeout}s"
        )
