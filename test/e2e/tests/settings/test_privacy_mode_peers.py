import pytest
from allure_commons._allure import step

from constants import RandomUser, UserAccount
from driver.aut import AUT
from gui.main_window import MainWindow
from helpers.multiple_instances_helper import (
    authorize_user_in_aut,
    get_chat_key,
    send_contact_request_from_settings,
    accept_contact_request_from_settings,
    switch_to_aut,
)
from helpers.onboarding_helper import open_welcome_screen
from helpers.privacy_mode_helper import (
    assert_wallet_privacy_wall_visible,
    receive_one_to_one_message,
    send_one_to_one_message,
    set_thirdparty_services_enabled,
    wait_after_privacy_relogin,
    wait_until_settings_peers_found,
)
from scripts.utils.generators import random_text_message


def _make_contacts(aut_one, aut_two, main_window, user_one, user_two):
    switch_to_aut(aut_two, main_window)
    chat_key = get_chat_key(aut_two, main_window)
    main_window.minimize()

    switch_to_aut(aut_one, main_window)
    send_contact_request_from_settings(aut_one, main_window, chat_key, f'Hello {user_two.name}')
    main_window.minimize()

    accept_contact_request_from_settings(aut_two, main_window, user_one.name)
    main_window.minimize()


@pytest.mark.timeout(600)
@pytest.mark.settings_all
@pytest.mark.messaging
def test_privacy_mode_keeps_peers_and_chat_after_relogin(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    main_window = MainWindow()
    before_privacy = random_text_message()
    during_privacy = random_text_message()
    reply_during_privacy = random_text_message()
    after_leaving = random_text_message()

    with multiple_instances(user_data=None) as aut_one, multiple_instances(user_data=None) as aut_two:
        with step('Create two profiles and a 1:1 chat'):
            for aut, account in zip([aut_one, aut_two], [user_one, user_two]):
                authorize_user_in_aut(aut, main_window, account)
            _make_contacts(aut_one, aut_two, main_window, user_one, user_two)

            switch_to_aut(aut_one, main_window)
            send_one_to_one_message(main_window, user_two.name, before_privacy)
            switch_to_aut(aut_two, main_window)
            receive_one_to_one_message(main_window, user_one.name, before_privacy)

        with step(f'{user_one.name} disables third-party services and logs in again'):
            switch_to_aut(aut_one, main_window)
            set_thirdparty_services_enabled(main_window, user_one, enabled=False)
            assert_wallet_privacy_wall_visible(main_window)
            wait_until_settings_peers_found(main_window)

        with step('Chat still works while privacy mode is on'):
            switch_to_aut(aut_two, main_window)
            send_one_to_one_message(main_window, user_one.name, during_privacy)
            switch_to_aut(aut_one, main_window)
            receive_one_to_one_message(main_window, user_two.name, during_privacy)
            send_one_to_one_message(main_window, user_two.name, reply_during_privacy)
            switch_to_aut(aut_two, main_window)
            receive_one_to_one_message(main_window, user_one.name, reply_during_privacy)

        with step(f'{user_one.name} enables third-party services and logs in again'):
            switch_to_aut(aut_one, main_window)
            set_thirdparty_services_enabled(main_window, user_one, enabled=True)
            wait_until_settings_peers_found(main_window)
            send_one_to_one_message(main_window, user_two.name, after_leaving)
            switch_to_aut(aut_two, main_window)
            receive_one_to_one_message(main_window, user_one.name, after_leaving)


@pytest.mark.timeout(600)
@pytest.mark.settings_all
@pytest.mark.messaging
def test_privacy_mode_from_onboarding_keeps_peers_and_chat(multiple_instances):
    user_one: UserAccount = RandomUser()
    user_two: UserAccount = RandomUser()
    main_window = MainWindow()
    message = random_text_message()

    with multiple_instances(user_data=None) as aut_one, multiple_instances(user_data=None) as aut_two:
        with step(f'Create {user_one.name} from Welcome with third-party services disabled'):
            aut_one.attach()
            main_window.prepare()
            welcome = open_welcome_screen()
            welcome.disable_third_party_services()
            main_window.create_profile_from_welcome(user_one)
            main_window.minimize()

        with step(f'Create {user_two.name}'):
            authorize_user_in_aut(aut_two, main_window, user_two)

        with step('Privacy mode from onboarding still finds peers'):
            switch_to_aut(aut_one, main_window)
            assert_wallet_privacy_wall_visible(main_window)
            wait_until_settings_peers_found(main_window)

        with step('A 1:1 chat works after onboarding with privacy mode on'):
            _make_contacts(aut_one, aut_two, main_window, user_one, user_two)
            switch_to_aut(aut_one, main_window)
            send_one_to_one_message(main_window, user_two.name, message)
            switch_to_aut(aut_two, main_window)
            receive_one_to_one_message(main_window, user_one.name, message)


@pytest.mark.timeout(600)
@pytest.mark.settings_all
@pytest.mark.messaging
def test_privacy_mode_peers_survive_restart(aut: AUT, main_screen: MainWindow, user_account):
    with step('Disable third-party services and log in again'):
        set_thirdparty_services_enabled(main_screen, user_account, enabled=False)
        assert_wallet_privacy_wall_visible(main_screen)
        wait_until_settings_peers_found(main_screen)

    with step('Restart keeps privacy mode and finds peers again'):
        aut.restart()
        main_screen.prepare()
        wait_after_privacy_relogin(main_screen, user_account)
        assert_wallet_privacy_wall_visible(main_screen)
        wait_until_settings_peers_found(main_screen)
