import allure

import driver
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import settings_names


class ResyncFromDevicePopup(QObject):

    def __init__(self):
        super().__init__(settings_names.resyncFromDevicePopup)
        self._enter_code_tab = Button(settings_names.resyncEnterCodeTab)
        self._paste_button = Button(settings_names.resyncPasteButton)
        self._continue_button = Button(settings_names.resyncContinueButton)
        self._done_button = Button(settings_names.resyncDoneButton)

    @allure.step('Enter a sync code from another device of this profile')
    def enter_sync_code(self, sync_code: str):
        import pyperclip
        self._enter_code_tab.click()
        pyperclip.copy(sync_code)
        self._paste_button.click()

        def continue_enabled() -> bool:
            try:
                return bool(driver.wait_exists(self._continue_button.real_name, 500).enabled)
            except Exception:
                return False

        assert driver.wait_until(continue_enabled, 10000), 'Sync code was not accepted'
        self._continue_button.click()
        return self

    @allure.step('Wait until resync can be closed')
    def wait_until_done_enabled(self, timeout_msec: int):
        def done_enabled() -> bool:
            try:
                return bool(driver.wait_exists(self._done_button.real_name, 500).enabled)
            except Exception:
                return False

        assert driver.wait_until(done_enabled, timeout_msec), 'Resync did not finish'
        return self

    @allure.step('Close the resync popup')
    def done(self):
        self._done_button.click()
        self.wait_until_hidden()
