import pytest
from allure_commons._allure import step

from constants import UserAccount, RandomUser
from gui.main_window import MainWindow
from helpers.multiple_instances_helper import switch_to_aut
from helpers.onboarding_helper import import_profile_from_seed
from helpers.pairing_fallback_helper import (
    fail_qr_pairing_then_login_with_recovery_phrase,
    generate_and_close_sync_code,
    login_with_recovery_phrase_from_welcome,
)
from helpers.settings_helper import open_profile_settings
from scripts.utils.generators import random_mnemonic

from . import marks

pytestmark = marks

PAIRING_REQUEST_TIMEOUT_SEC = 120
NO_PAIRING_REQUEST_WAIT_SEC = 60
PROFILE_SYNC_TIMEOUT_MSEC = 120_000


def _display_name(user_account: UserAccount) -> str:
    # Display name input keeps at most 20 characters.
    return (user_account.name[:20].strip() or 'Device A')


@pytest.mark.timeout(timeout=600)
def test_recovery_phrase_pairing_fallback_after_failed_qr(multiple_instances):
    user: UserAccount = RandomUser()
    seed_phrase = random_mnemonic()
    display_name = _display_name(user)
    main_window = MainWindow()

    with multiple_instances(user_data=None) as aut_original, multiple_instances(user_data=None) as aut_restoring:
        with step('Import the profile on the original device and publish a sync code'):
            aut_original.attach()
            import_profile_from_seed(main_window, seed_phrase, user, display_name)
            sync_code = generate_and_close_sync_code(main_window, user.password)

        with step('Fail QR pairing on the second device and restore the same profile'):
            aut_restoring.attach()
            main_window.prepare()
            fail_qr_pairing_then_login_with_recovery_phrase(sync_code, seed_phrase, user.password)

        with step('Read the restoring device installation ID from Activity Center'):
            activity_center = main_window.left_panel.open_activity_center()
            installation_id = activity_center.installation_id_from_sync_notification(
                PAIRING_REQUEST_TIMEOUT_SEC)
            activity_center.close()

        with step('Accept Pair and Sync on the original device after verifying the installation ID'):
            switch_to_aut(aut_original, main_window)
            activity_center = main_window.left_panel.open_activity_center()
            pair_dialog = activity_center.open_pair_and_sync(PAIRING_REQUEST_TIMEOUT_SEC)
            assert installation_id in pair_dialog.confirmation_text, (
                f'Pair and Sync dialog does not show installation ID {installation_id!r}. '
                f'Text: {pair_dialog.confirmation_text!r}'
            )
            pair_dialog.confirm()

        with step('Verify both devices list each other as paired'):
            main_window.left_panel.open_settings().left_panel.open_syncing_settings().wait_until_paired_device_listed(
                PROFILE_SYNC_TIMEOUT_MSEC)
            switch_to_aut(aut_restoring, main_window)
            main_window.left_panel.open_settings().left_panel.open_syncing_settings().wait_until_paired_device_listed(
                PROFILE_SYNC_TIMEOUT_MSEC)

        with step('Verify the restored device received the original profile name'):
            profile = open_profile_settings(main_window)
            assert profile.get_display_name == display_name, (
                f'Restored device display name is {profile.get_display_name!r}, '
                f'expected {display_name!r}'
            )


@pytest.mark.timeout(timeout=480)
def test_pairing_fallback_not_sent_for_different_profile(multiple_instances):
    original_user: UserAccount = RandomUser()
    other_user: UserAccount = RandomUser()
    original_seed = random_mnemonic()
    other_seed = random_mnemonic()
    main_window = MainWindow()

    with multiple_instances(user_data=None) as aut_original, multiple_instances(user_data=None) as aut_restoring:
        with step('Import the original profile and publish a sync code'):
            aut_original.attach()
            import_profile_from_seed(main_window, original_seed, original_user)
            sync_code = generate_and_close_sync_code(main_window, original_user.password)

        with step('Fail QR pairing, then restore a different profile'):
            aut_restoring.attach()
            main_window.prepare()
            fail_qr_pairing_then_login_with_recovery_phrase(sync_code, other_seed, other_user.password)

        with step('Original device does not receive a pairing request'):
            switch_to_aut(aut_original, main_window)
            activity_center = main_window.left_panel.open_activity_center()
            assert not activity_center.pairing_request_visible(NO_PAIRING_REQUEST_WAIT_SEC), (
                'Fallback pairing request appeared when it should not have been sent'
            )
            activity_center.close()


@pytest.mark.timeout(timeout=480)
def test_pairing_fallback_not_sent_without_failed_qr(multiple_instances):
    user: UserAccount = RandomUser()
    seed_phrase = random_mnemonic()
    main_window = MainWindow()

    with multiple_instances(user_data=None) as aut_original, multiple_instances(user_data=None) as aut_restoring:
        with step('Import the profile on the original device without starting pairing'):
            aut_original.attach()
            import_profile_from_seed(main_window, seed_phrase, user)

        with step('Restore the same profile on the second device with the recovery phrase only'):
            aut_restoring.attach()
            main_window.prepare()
            login_with_recovery_phrase_from_welcome(seed_phrase, user.password)

        with step('Original device does not receive a pairing request'):
            switch_to_aut(aut_original, main_window)
            activity_center = main_window.left_panel.open_activity_center()
            assert not activity_center.pairing_request_visible(NO_PAIRING_REQUEST_WAIT_SEC), (
                'Fallback pairing request appeared when it should not have been sent'
            )
            activity_center.close()