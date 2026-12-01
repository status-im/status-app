import allure
import pytest
from allure_commons._allure import step

from constants import UserAccount
from constants.dock_buttons import DockButtons
from scripts.utils.generators import random_name_string

import constants
from driver.aut import AUT
from gui.components.changes_detected_popup import ChangesDetectedToastMessage
from gui.main_window import MainWindow
from helpers.onboarding_helper import login_with_password_on_macos, wait_until_auto_logged_in

@pytest.mark.parametrize('bio, links', [pytest.param('This is my bio', constants.social_links)])
@pytest.mark.smoke
@pytest.mark.settings_all
# TODO: add clicking Preview button and check data there
def test_set_name_bio_social_links(main_screen: MainWindow, aut: AUT, user_account, bio, links):
    with step('Open profile settings and check name, bio and links'):
        profile_settings = main_screen.left_panel.open_settings().left_panel.open_profile_settings()
        assert profile_settings.get_display_name == user_account.name
        assert profile_settings.get_bio == ''
        assert len(profile_settings.get_social_links) == 0

    with (step('Set new name, bio and links')):
        new_user_name = random_name_string()
        profile_settings.set_name(new_user_name)
        profile_settings.set_bio(bio)
        ChangesDetectedToastMessage().save_changes()
        assert \
            main_screen.left_panel.open_online_identifier().open_profile_popup_from_online_identifier().user_name \
            == new_user_name, \
            f'Display name was not applied after changing'
        main_screen.left_panel.click()
        profile_settings.set_social_links(links)
        ChangesDetectedToastMessage().save_changes()
        assert len(profile_settings.get_social_links) > 0, f'No social links were added'

    with step('Restart application'):
        aut.restart()
        main_screen.prepare()
        # TODO: remove when proper signing is in place.
        if not login_with_password_on_macos(
                main_screen, UserAccount(name=new_user_name, password=user_account.password)):
            wait_until_auto_logged_in(main_screen)

    with step('Open profile settings and check new name, bio and links'):
        profile_settings = main_screen.left_panel.open_settings().left_panel.open_profile_settings()
        assert profile_settings.get_display_name == new_user_name
        assert profile_settings.get_bio == bio
        profile_settings.verify_social_links(links)
