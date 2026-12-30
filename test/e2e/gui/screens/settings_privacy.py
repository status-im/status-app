import allure

from gui.components.settings.thirdparty_services_popup import ThirdpartyServicesPopup
from gui.elements.object import QObject
from gui.objects_map import settings_names


class PrivacyAndSecurityView(QObject):

    def __init__(self):
        super().__init__(settings_names.privacyAndSecurityView)
        self.thirdparty_services = QObject(settings_names.thirdpartyServicesListItem)

    @allure.step('Open Third-party services popup')
    def open_thirdparty_services_popup(self) -> ThirdpartyServicesPopup:
        self.wait_until_appears()
        self.thirdparty_services.wait_until_appears().click()
        return ThirdpartyServicesPopup().wait_until_appears()
