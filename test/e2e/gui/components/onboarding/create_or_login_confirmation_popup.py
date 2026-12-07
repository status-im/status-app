import allure

import configs
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import names


class CreateOrLoginConfirmationPopup(QObject):

    def __init__(self):
        super().__init__(names.confirmationDialog)
        self.continue_button = Button(names.createOrLoginContinueButton)

    @allure.step('Wait until Create or log in confirmation appears')
    def wait_until_appears(self, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC):
        self.continue_button.wait_until_appears(timeout_msec)
        return self

    @allure.step('Confirm Create or log in')
    def confirm_continue(self):
        self.continue_button.wait_until_enabled()
        self.continue_button.click()
        self.wait_until_hidden()