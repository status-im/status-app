import allure

import configs
from gui.components.wallet.connect_dapp_modal import ConnectDAppModal
from gui.elements.button import Button
from gui.elements.object import QObject, set_text_property_on_object
from gui.objects_map import dapps_names, names


class DappsWorkflow:

    def __init__(self):
        self.connect_dapp_button = Button(dapps_names.connect_dapp_button)
        self.wc_uri_input = QObject(dapps_names.wc_uri_input)
        self.connect_dapp_modal = ConnectDAppModal()
        self.sign_button = Button(dapps_names.dapp_sign_button)
        self.sign_reject_button = Button(names.signSendModalRejectButton)

    @allure.step('Open WalletConnect connect dApp flow')
    def open_connect_dapp_flow(self, dapps_combo: QObject) -> 'DappsWorkflow':
        if not self.connect_dapp_button.is_visible:
            dapps_combo.click()
            self.connect_dapp_button.wait_until_appears()
        self.connect_dapp_button.click()

        self.wc_uri_input.wait_until_appears()
        return self

    @allure.step('Pair WalletConnect URI')
    def pair_with_uri(
            self,
            uri: str,
            timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
    ) -> 'DappsWorkflow':
        set_text_property_on_object(self.wc_uri_input.object, uri.strip(), timeout_msec)
        self.connect_dapp_modal.connect_button.wait_until_appears(timeout_msec)
        self.connect_dapp_modal.connect_button.wait_until_enabled(timeout_msec)
        return self

    @allure.step('Approve dApp connection')
    def approve_connection(
            self,
            timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
    ) -> 'DappsWorkflow':
        self.connect_dapp_modal.approve(timeout_msec)
        return self

    @allure.step('Approve WalletConnect connection and close popup')
    def approve_connection_and_close(
            self,
            timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
    ) -> 'DappsWorkflow':
        self.connect_dapp_modal.connect_button.wait_until_enabled(timeout_msec)
        self.connect_dapp_modal.connect_button.click()
        self.sign_button.wait_until_appears(timeout_msec)
        return self

    @allure.step('Reject dApp sign request')
    def reject_sign_request(self, timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC) -> 'DappsWorkflow':
        self.sign_reject_button.wait_until_appears(timeout_msec)
        self.sign_reject_button.click()
        return self

    @allure.step('Approve WalletConnect sign request')
    def approve_sign_request(self, timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC) -> 'DappsWorkflow':
        self.sign_button.wait_until_appears(timeout_msec)
        self.sign_button.click()
        return self