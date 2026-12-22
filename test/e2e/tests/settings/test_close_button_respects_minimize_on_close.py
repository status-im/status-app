import pytest
from allure_commons._allure import step

import driver
from configs.system import get_platform
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC, UI_LOAD_TIMEOUT_MSEC
from driver.aut import AUT
from gui.main_window import MainWindow
from helpers.aut_helper import close_main_window

WINDOW_HIDDEN = 0
WINDOW_MINIMIZED = 3


@pytest.mark.settings_all
def test_close_button_respects_minimize_on_close(aut: AUT, main_screen: MainWindow):
    advanced = main_screen.left_panel.open_settings().left_panel.open_advanced_settings()
    if not advanced.minimize_to_tray_on_close_button.is_visible:
        pytest.skip('Minimize to tray on close is hidden when the system tray is unavailable')

    with step('Minimize to tray on: close button keeps the app running'):
        advanced.set_minimize_to_tray_on_close(True)
        window = close_main_window(main_screen)
        expected = WINDOW_MINIMIZED if get_platform() == 'Darwin' else WINDOW_HIDDEN
        assert driver.wait_until(lambda: int(window.visibility) == expected, UI_LOAD_TIMEOUT_MSEC), (
            f'Window visibility did not become {expected}'
        )
        assert aut.session is not None and aut.session.is_running, (
            'Application exited after the close button with minimize to tray on'
        )

    with step('The window comes back from the tray or the Dock'):
        window.makeStatusAppActive()
        main_screen.wait_until_appears()

    with step('Minimize to tray off: close button quits the application'):
        advanced.set_minimize_to_tray_on_close(False)
        assert aut.session is not None and aut.session.is_running, 'AUT is not running before the close button'
        try:
            close_main_window(main_screen)
        except (RuntimeError, OSError):
            if aut.session is not None and aut.session.is_running:
                raise
        assert driver.wait_until(
            lambda: aut.session is None or not aut.session.is_running,
            APP_LOAD_TIMEOUT_MSEC,
        ), 'Application did not quit after the window close button'
