import allure

import configs
import driver
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import names


class PairAndSyncDialog(QObject):

    def __init__(self):
        super().__init__(names.confirmationDialog)
        self.confirm_button = Button(names.pairAndSyncConfirmButton)
        self._text_item = QObject(names.confirmationDialogText)

    @allure.step('Wait until Pair and Sync dialog appears')
    def wait_until_appears(self, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC):
        self.confirm_button.wait_until_appears(timeout_msec)
        return self

    @property
    @allure.step('Get Pair and Sync dialog text')
    def confirmation_text(self) -> str:
        texts = []
        try:
            confirmation = getattr(self.object, 'confirmationText', None)
            if confirmation:
                texts.append(str(confirmation))
        except Exception:
            pass
        for obj in driver.find_all(self._text_item.real_name):
            texts.append(str(getattr(obj, 'text', '') or ''))
        return '\n'.join(texts)

    @allure.step('Confirm Pair and Sync')
    def confirm(self):
        self.confirm_button.wait_until_enabled()
        self.confirm_button.click()
        self.wait_until_hidden(configs.timeouts.APP_LOAD_TIMEOUT_MSEC)
        return self
