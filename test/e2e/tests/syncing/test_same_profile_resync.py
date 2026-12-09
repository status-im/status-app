import pytest
from allure_commons._allure import step

import driver
from gui.main_window import MainWindow
from gui.screens.messages import ChatView
from gui.screens.onboarding import OnboardingWelcomeToStatusView, SyncResultView
from helpers.chat_helper import get_visible_message_texts, skip_message_backup_popup_if_visible
from helpers.multiple_instances_helper import switch_to_aut
from helpers.onboarding_helper import import_seed_and_log_in, open_create_profile_view, skip_post_login_popups_if_visible
from helpers.settings_helper import open_profile_settings
from scripts.utils.generators import random_mnemonic, random_text_message

from . import marks

pytestmark = marks

MESSAGE_SYNC_TIMEOUT_MSEC = 120_000


def _import_profile(main_window, seed_phrase, user_account):
    main_window.prepare()
    import_seed_and_log_in(open_create_profile_view(), seed_phrase, user_account)
    skip_post_login_popups_if_visible()


def _set_display_name(main_window, name: str):
    profile = open_profile_settings(main_window)
    profile.set_name(name)
    profile.save_changes_button.click()
    return profile


@pytest.mark.timeout(timeout=360)
def test_resync_logged_in_device_of_the_same_profile(multiple_instances, user_account):
    seed_phrase = random_mnemonic()
    # Display name input keeps at most 20 characters.
    display_name = (user_account.name[:20].strip() or 'Device A')
    paired_name = display_name[:-1] + ('2' if not display_name.endswith('2') else '3')
    main_window = MainWindow()
    note = random_text_message()

    with multiple_instances() as aut_primary:
        with step('Import the profile on the device that will show the sync code'):
            aut_primary.attach()
            _import_profile(main_window, seed_phrase, user_account)
            _set_display_name(main_window, display_name)

        with step('Generate a sync code with message sync enabled'):
            sync_settings = main_window.left_panel.open_settings().left_panel.open_syncing_settings()
            setup_syncing = sync_settings.open_sync_new_device_popup(
                user_account.password, message_sync=True)
            setup_syncing.wait_until_enabled()
            sync_code = setup_syncing.syncing_code

        with multiple_instances() as aut_paired:
            with step('Import the same profile on a device that is already logged in'):
                aut_paired.attach()
                _import_profile(main_window, seed_phrase, user_account)
                _set_display_name(main_window, paired_name)

            with step('Resync from Settings without leaving the profile'):
                sync_settings = main_window.left_panel.open_settings().left_panel.open_syncing_settings()
                resync = sync_settings.open_resync_from_device_popup()
                resync.enter_sync_code(sync_code)
                resync.wait_until_done_enabled(MESSAGE_SYNC_TIMEOUT_MSEC)
                assert not OnboardingWelcomeToStatusView().create_profile_button.is_visible
                assert main_window.left_panel.messages_button.is_visible
                resync.done()

                profile = open_profile_settings(main_window)
                assert profile.get_display_name == paired_name, (
                    'Resync replaced the display name of the device that was already logged in'
                )

            with step('Confirm pairing on the device that showed the code'):
                switch_to_aut(aut_primary, main_window)
                sync_device_found = SyncResultView()
                assert driver.wait_until(
                    lambda: 'Device synced!' in sync_device_found.device_synced_notifications,
                    23000)
                sync_device_found.done_button.click()

            with step('A note sent after pairing arrives on the already logged-in device'):
                messages = main_window.left_panel.open_messages_screen()
                skip_message_backup_popup_if_visible()
                messages.left_panel.start_chat().open_self_chat()
                # The backup prompt can appear after the chat opens and swallow the send click.
                skip_message_backup_popup_if_visible(appear_timeout_msec=3000)
                messages.group_chat.send_message_to_group_chat(note)
                chat = ChatView()
                if not driver.wait_until(lambda: note in get_visible_message_texts(chat), 5000):
                    skip_message_backup_popup_if_visible(appear_timeout_msec=2000)
                    messages.group_chat.send_message_to_group_chat(note)
                assert driver.wait_until(
                    lambda: note in get_visible_message_texts(chat),
                    10000), (
                    f'Note was not sent. Visible: {get_visible_message_texts(chat)!r}'
                )

                switch_to_aut(aut_paired, main_window)
                messages = main_window.left_panel.open_messages_screen()
                skip_message_backup_popup_if_visible()
                messages.left_panel.start_chat().open_self_chat()
                skip_message_backup_popup_if_visible()
                chat = ChatView()
                assert driver.wait_until(
                    lambda: note in get_visible_message_texts(chat),
                    MESSAGE_SYNC_TIMEOUT_MSEC), (
                    f'Note {note!r} was not synced. Visible: {get_visible_message_texts(chat)!r}'
                )
