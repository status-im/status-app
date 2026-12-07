import allure

import configs
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.elements.text_edit import TextEdit
from gui.objects_map import names


class ZeroOnboardingPasswordPopup(QObject):

    def __init__(self):
        super().__init__(names.zeroOnboardingCreatePasswordPopup)
        self._password_input = TextEdit(names.zeroOnboardingNewPasswordInput)
        self._password_confirm_input = TextEdit(names.zeroOnboardingNewPasswordConfirmInput)
        self._biometrics_switch = QObject(names.zeroOnboardingBiometricsSwitch)
        self._confirm_button = Button(names.zeroOnboardingCreatePasswordConfirmButton)

    @allure.step('Wait until Create profile password appears')
    def wait_until_appears(self, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC):
        self._password_input.wait_until_appears(timeout_msec)
        return self

    @allure.step('Set password for the zero-onboarded profile')
    def set_password(self, password: str, timeout_msec: int = APP_LOAD_TIMEOUT_MSEC):
        self._password_input.text = password
        self._password_confirm_input.text = password
        if self._biometrics_switch.is_visible and self._biometrics_switch.is_checked:
            self._biometrics_switch.click()
        self._confirm_button.wait_until_enabled(timeout_msec)
        self._confirm_button.click()
        self.wait_until_hidden(timeout_msec)