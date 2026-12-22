import pytest
from allure_commons._allure import step

from driver.aut import AUT
from gui.main_window import MainWindow
from helpers.aut_helper import quit_app
from helpers.onboarding_helper import login_with_password_on_macos, wait_until_auto_logged_in


@pytest.mark.settings_all
def test_quit_shortcut_ignores_minimize_on_close(aut: AUT, main_screen: MainWindow, user_account):
    advanced = main_screen.left_panel.open_settings().left_panel.open_advanced_settings()
    if not advanced.minimize_to_tray_on_close_button.is_visible:
        pytest.skip('Minimize to tray on close is hidden when the system tray is unavailable')

    with step('Minimize to tray on: quit shortcut closes the application'):
        advanced.set_minimize_to_tray_on_close(True)
        quit_app(main_screen, aut)

    with step('Minimize to tray off: quit shortcut closes the application'):
        aut.restart()
        main_screen.prepare()
        # TODO: remove when proper signing is in place.
        if not login_with_password_on_macos(main_screen, user_account):
            wait_until_auto_logged_in(main_screen)
        advanced = main_screen.left_panel.open_settings().left_panel.open_advanced_settings()
        advanced.set_minimize_to_tray_on_close(False)
        quit_app(main_screen, aut)