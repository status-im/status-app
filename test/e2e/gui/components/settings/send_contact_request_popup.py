import allure
import pyperclip

import configs
import driver
from constants.messaging import Messaging
from driver.objects_access import walk_children
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.elements.text_edit import TextEdit
from gui.objects_map import names
from helpers.chat_helper import skip_message_backup_popup_if_visible


def _close_popup(popup: QObject):
    driver.type_text(popup.object, '<Escape>')
    popup.wait_until_hidden()


class SendContactRequest(QObject):

    def __init__(self):
        super().__init__(names.contactRequestToChatKeyModal)
        self._chat_key_text_edit = TextEdit(names.sendContactRequestModal_ChatKey_Input_TextEdit)
        self._chat_key_paste_button = Button(names.sendContactRequestModal_ChatKey_PasteButton)
        self._message_text_edit = TextEdit(names.sendContactRequestModal_SayWhoYouAre_Input_TextEdit)
        self._send_button = Button(names.send_Contact_Request_StatusButton)

    def _object_exists(self, real_name, timeout_msec: int = 100) -> bool:
        try:
            return driver.wait_exists(real_name, timeout_msec) is not None
        except (LookupError, RuntimeError, AttributeError):
            return False

    def _send_button_enabled(self) -> bool:
        try:
            return driver.wait_exists(self._send_button.real_name, 100).enabled
        except (LookupError, RuntimeError, AttributeError):
            return False

    def _set_chat_key(self, chat_key: str):
        # Paste invokes textChanged explicitly; typing then filling the message steals focus
        # before resolveENS runs (onTextChanged requires input.edit.focus).
        pyperclip.copy(chat_key)
        self._chat_key_text_edit.click()
        self._chat_key_text_edit.clear()
        self._chat_key_paste_button.click()
        assert driver.wait_until(
            lambda: self._object_exists(names.sendContactRequestModal_ChatKey_ValidationIcon),
            configs.timeouts.MESSAGING_TIMEOUT_MSEC,
        ), 'Chat key validation did not complete after paste'

    def _fill_form(self, chat_key: str, message: str):
        self._set_chat_key(chat_key)
        self._message_text_edit.set_text_property(message)

    @staticmethod
    def _tree_contains_text(root, text: str) -> bool:
        for child in walk_children(root):
            if text in str(getattr(child, 'text', '')):
                return True
        return False

    def _overlay_contains_text(self, text: str) -> bool:
        overlay = driver.wait_exists(names.statusDesktop_mainWindow_overlay, 200)
        return self._tree_contains_text(overlay, text)

    @allure.step('Send contact request')
    def send(self, chat_key: str, message: str):
        self._fill_form(chat_key, message)
        assert driver.wait_until(
            self._send_button_enabled,
            configs.timeouts.MESSAGING_TIMEOUT_MSEC,
        ), 'Send Contact Request button stayed disabled after filling fields'
        self._send_button.click()
        self.wait_until_hidden()
        skip_message_backup_popup_if_visible()

    @allure.step('Verify resending contact request is blocked')
    def verify_resend_blocked(self, chat_key: str, message: str):
        self._fill_form(chat_key, message)
        error_message = Messaging.CONTACT_REQUEST_ALREADY_SENT.value

        def resend_is_blocked():
            try:
                return not self._send_button_enabled() and self._overlay_contains_text(error_message)
            except (LookupError, RuntimeError, AttributeError):
                return False

        assert driver.wait_until(
            resend_is_blocked,
            configs.timeouts.MESSAGING_TIMEOUT_MSEC,
        ), f'Send Contact Request should stay disabled with {error_message!r} shown'

    @allure.step('Close contact request modal')
    def close(self):
        _close_popup(self)


class SendContactRequestFromProfile(QObject):

    def __init__(self):
        super().__init__(names.sendContactRequestModal)
        self._message_text_edit = TextEdit(names.profileSendContactRequestModal_sayWhoYouAreInput_TextEdit)
        self._send_button = Button(names.send_contact_request_StatusButton_2)

    @allure.step('Wait until appears {0}')
    def wait_until_appears(self, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC):
        self._message_text_edit.wait_until_appears(timeout_msec)
        return self

    @allure.step('Send contact request')
    def send(self, message: str):
        self._message_text_edit.set_text_property(message)
        self._send_button.click()
        skip_message_backup_popup_if_visible()

    @property
    @allure.step('Get the contact request message')
    def message(self) -> str:
        return str(self._message_text_edit.object.text)

    @allure.step('Send the contact request already filled in')
    def send_prefilled(self):
        self._send_button.click()
        self.wait_until_hidden()
        skip_message_backup_popup_if_visible()

    @allure.step('Close contact request modal')
    def close(self):
        _close_popup(self)
