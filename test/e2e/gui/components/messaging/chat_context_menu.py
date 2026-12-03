import allure
import pyperclip

from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import communities_names


class ChatContextMenu(QObject):
    def __init__(self):
        super().__init__(communities_names.chatContextMenu)

        self.delete_channel_context_item = QObject(communities_names.delete_or_leave_Channel_StatusMenuItem)
        self.edit_channel_from_context = QObject(communities_names.edit_Channel_StatusMenuItem)
        self._copy_channel_link_item = Button(communities_names.copy_channel_link_StatusMenuItem)

    @allure.step('Copy channel link')
    def copy_channel_link(self) -> str:
        self._copy_channel_link_item.click()
        return str(pyperclip.paste())