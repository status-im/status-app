from ..base_locators import BaseLocators


class P2PNetworkLocators(BaseLocators):
    CONNECTED_PEERS_LABEL = BaseLocators.text_contains("Connected network peers")
    REFRESH_PEERS_BUTTON = BaseLocators.tid("refreshLogosNetworkPeersButton")
    REFRESH_PEERS_BUTTON_NAME = BaseLocators.content_desc_contains("Refresh network peers")
