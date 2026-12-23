import allure
import pyperclip

from gui.components.profile_popup import ProfilePopup
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.elements.text_label import TextLabel
from gui.objects_map import names


class OnlineIdentifier(QObject):

    def __init__(self):
        super().__init__(names.onlineIdentifier)
        self.online_identifier = QObject(names.onlineIdentifier)
        self.always_active_button = Button(names.userContextmenu_AlwaysActiveButton)
        self.inactive_button = Button(names.userContextmenu_InActiveButton)
        self.automatic_button = Button(names.userContextmenu_AutomaticButton)
        self.view_my_profile_button = Button(names.userContextMenu_ViewMyProfileAction)
        self.copy_link_to_profile_button = Button(names.userContextMenu_CopyLinkToProfile)
        self.settings_button = Button(names.userContextMenu_SettingsAction)
        self.set_password_button = Button(names.userContextMenu_SetPasswordAction)
        self.create_or_login_button = Button(names.userContextMenu_CreateOrLoginAction)
        self.sign_out_button = Button(names.userContextMenu_SignOutAction)
        self.user_name_text_label = TextLabel(names.userStatusDisplayName)

    @property
    @allure.step('Get user name')
    def get_user_name(self) -> str:
        return self.user_name_text_label.text

    @allure.step('Open Profile popup from online identifier')
    def open_profile_popup_from_online_identifier(self) -> ProfilePopup:
        self.view_my_profile_button.click()
        return ProfilePopup().wait_until_appears()

    @allure.step('Copy link to profile from online identifier')
    def copy_link_to_profile(self, main_window) -> str:
        self.copy_link_to_profile_button.click()
        link = str(pyperclip.paste())
        self.close(main_window)
        return link

    @allure.step('Close profile menu')
    def close(self, main_window):
        if self.is_visible:
            main_window.left_panel.profile_button.click()
            self.wait_until_hidden()

    @allure.step('Open Set password from profile menu')
    def open_set_password(self):
        self.set_password_button.click()

    @allure.step('Open Create or log in from profile menu')
    def open_create_or_login(self):
        self.create_or_login_button.click()
