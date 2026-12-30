from types import SimpleNamespace

import pytest

from driver import query
from gui.components.changes_detected_popup import ChangesDetectedToastMessage
from gui.elements.button import Button
from gui.objects_map import names


def test_save_waits_for_interactive_button_and_completed_save(monkeypatch):
    class Toast:
        checks = 0

        @property
        def active(self):
            self.checks += 1
            return self.checks < 2

    class SaveButton:
        interactive = False
        lookups = 0
        clicked = False

        def _properties(self):
            return {'visible': True, 'enabled': True}

    toast = Toast()
    button = SaveButton()

    def matches(locator):
        if locator.get('id') == 'settingsDirtyToastMessage':
            return [toast] if locator['container'] is names.statusDesktop_mainWindow else []
        button.lookups += 1
        button.interactive = button.lookups >= 2
        properties = {'interactive': button.interactive, 'loading': False, 'loadingWithText': False}
        return [button] if all(properties.get(key) == value for key, value in locator.items()
                               if key in properties) else []

    def click(_):
        assert button.interactive
        button.clicked = True

    monkeypatch.setattr(query, '_matches', matches)
    monkeypatch.setattr(Button, 'click', click)

    ChangesDetectedToastMessage().save_changes()

    assert button.clicked
    assert toast.checks >= 2


def test_save_fails_if_changes_remain_active(monkeypatch):
    popup = ChangesDetectedToastMessage()
    popup.save_button = SimpleNamespace(real_name=names.mainWindow_Save_changes_StatusButton, click=lambda: None)
    monkeypatch.setattr('driver.wait_exists', lambda locator, timeout: SimpleNamespace(active=True))
    monkeypatch.setattr('driver.wait', lambda locator, timeout: None)
    monkeypatch.setattr('driver.wait_until', lambda condition, timeout: False)

    with pytest.raises(TimeoutError, match='Changes were not saved'):
        popup.save_changes(max_attempts=1)
