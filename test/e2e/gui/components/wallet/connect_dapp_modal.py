import allure

import configs
import driver
from constants.browser import DappConnectModalButton
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import dapps_names, names


class ConnectDAppModal(QObject):

    def __init__(self):
        super().__init__(names.basePopupItem)
        self.connect_button = Button(dapps_names.connect_dapp_primary_button)

    @allure.step('Approve dApp connection')
    def approve(
            self,
            timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
    ) -> 'ConnectDAppModal':
        self.connect_button.wait_until_appears(timeout_msec)
        self.connect_button.wait_until_enabled(timeout_msec)
        self.connect_button.click()
        assert driver.wait_until(
            lambda: not self.connect_button.exists
            or not self.connect_button.is_visible
            or self.connect_button.text == DappConnectModalButton.CLOSE.value,
            timeout_msec,
        ), 'Connection request did not finish'
        if self.connect_button.exists and self.connect_button.is_visible:
            self.connect_button.click()
            self.connect_button.wait_until_hidden(timeout_msec)
        return self