import pytest
from allure_commons._allure import step

import driver
from configs.timeouts import ROUTES_TIMEOUT_MSEC
from helpers.onboarding_helper import skip_post_login_popups_if_visible


INVALID_CASES = [
    ('a-bcd', "Status usernames can only use lowercase Latin letters and numbers."),
    ('ab', 'At least'),
    ('0xabcdef123456', "Status usernames can't look like an address."),
]


@pytest.mark.settings_all
def test_ens_search_rejects_invalid_status_usernames(main_screen):
    skip_post_login_popups_if_visible()

    with step('Open ENS username search'):
        settings = main_screen.left_panel.open_settings()
        ens_search = settings.left_panel.open_ens_usernames_settings().start()

    for username, expected_note in INVALID_CASES:
        with step(f'Type the invalid username {username}'):
            ens_search.type_user_name(username)

        with step('The error is shown and Next stays hidden'):
            assert driver.wait_until(
                lambda: any(expected_note in note for note in ens_search.ens_text_notes()),
                ROUTES_TIMEOUT_MSEC,
            ), f'Expected ENS error containing {expected_note!r}, got {ens_search.ens_text_notes()}'
            assert not ens_search.next_button_visible(), 'Next stayed available for an invalid username'
