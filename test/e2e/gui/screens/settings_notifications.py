from gui.elements.object import QObject
from gui.objects_map import settings_names


class NotificationsSettingsView(QObject):

    def __init__(self):
        super().__init__(settings_names.mainWindow_NotificationsView)
