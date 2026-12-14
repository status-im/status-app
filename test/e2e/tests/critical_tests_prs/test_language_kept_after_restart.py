import random

import pytest
from allure_commons._allure import step

from constants.onboarding import LanguageCodes
from driver.aut import AUT
from gui.main_window import MainWindow
from helpers.onboarding_helper import login_with_password_on_macos, wait_until_auto_logged_in


@pytest.mark.critical
@pytest.mark.settings_language
@pytest.mark.settings_all
def test_language_kept_after_settings_restart(aut: AUT, main_screen: MainWindow, user_account):
    new_language = random.choice([LanguageCodes.KOREAN.value, LanguageCodes.CZECH.value])
    with step(f'Open language settings and select {new_language}'):
        language_settings = main_screen.left_panel.open_settings().left_panel.open_language_settings()
        assert language_settings.language_selector.text == LanguageCodes.ENGLISH.value, \
            'English should be the default language'
        language_settings.select_language(new_language.lower())
        language_settings.confirm_language_change()

    with step('Automatic login in the same process'):
        # TODO: remove when proper signing is in place.
        if not login_with_password_on_macos(main_screen, user_account):
            wait_until_auto_logged_in(main_screen)

    with step(f'Language is {new_language} after logging in again'):
        language_settings = main_screen.left_panel.open_settings().left_panel.open_language_settings()
        assert language_settings.language_selector.text == new_language, \
            'Language was not applied after logging in again'

    with step('Restart application'):
        aut.restart()
        main_screen.prepare()
        # TODO: remove when proper signing is in place.
        if not login_with_password_on_macos(main_screen, user_account):
            wait_until_auto_logged_in(main_screen)

    with step(f'Language is still {new_language}'):
        language_settings = main_screen.left_panel.open_settings().left_panel.open_language_settings()
        assert language_settings.language_selector.text == new_language, \
            'Language was not kept after restart'
