import allure

import configs
import driver
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import settings_names

_CONFIRM_BUTTONS = (
    settings_names.thirdpartyServicesDisableAndReloginButton,
    settings_names.thirdpartyServicesEnableAndReloginButton,
    settings_names.thirdpartyServicesDisableOnboardingButton,
    settings_names.thirdpartyServicesEnableOnboardingButton,
)


class ThirdpartyServicesPopup(QObject):

    def __init__(self):
        super().__init__(settings_names.thirdpartyServicesPopup)

    def _confirm_button(self) -> Button:
        for real_name in _CONFIRM_BUTTONS:
            button = Button(real_name)
            if button.is_visible:
                return button
        raise LookupError('Third-party services confirm button was not found')

    @allure.step('Wait until Third-party services popup appears')
    def wait_until_appears(self, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC):
        super().wait_until_appears(timeout_msec)
        assert driver.wait_until(lambda: self._confirm_button_visible(), timeout_msec), (
            'Third-party services confirm button did not appear'
        )
        return self

    def _confirm_button_visible(self) -> bool:
        try:
            return self._confirm_button().is_visible
        except LookupError:
            return False

    @property
    def confirm_button_text(self) -> str:
        return self._confirm_button().text

    @allure.step('Confirm third-party services change')
    def confirm(self):
        self._confirm_button().click()
        assert driver.wait_until(lambda: not self.is_visible), (
            'Third-party services popup stayed open after confirm'
        )
