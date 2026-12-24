import allure

from gui.elements.object import QObject
from gui.elements.text_edit import TextEdit
from gui.objects_map import onboarding_names


class LanguageSelector(QObject):
    def __init__(self):
        super().__init__(onboarding_names.statusDropdown)

        self.search_field = TextEdit(onboarding_names.languageSelector_search_TextEdit)
        self.language_item = QObject(onboarding_names.startupLanguageSelector_item)

    @allure.step('Select language {1}')
    def select_language(self, language_code):
        # The list creates only the rows in view
        self.search_field.search(language_code)
        self.language_item.real_name['objectName'] = 'itemDelegate_' + language_code
        self.language_item.click()
        self.wait_until_hidden()
