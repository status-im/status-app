import allure

from gui.elements.button import Button
from gui.elements.object import QObject
from gui.main_window import MainWindow
from gui.objects_map import names, settings_names
from helpers.onboarding_helper import login_with_password_on_macos, wait_until_auto_logged_in

PEER_WAIT_MSEC = 60_000


@allure.step('Wait until privacy-mode relogin reaches the main window')
def wait_after_privacy_relogin(main_window: MainWindow, user_account):
    if not login_with_password_on_macos(main_window, user_account):
        wait_until_auto_logged_in(main_window)
    return main_window


@allure.step('Set third-party services to {enabled}')
def set_thirdparty_services_enabled(main_window: MainWindow, user_account, enabled: bool):
    privacy = main_window.left_panel.open_settings().left_panel.open_privacy_and_security_settings()
    popup = privacy.open_thirdparty_services_popup()
    expected = (
        'Enable services and log in again' if enabled else 'Disable services and log in again'
    )
    assert popup.confirm_button_text == expected, (
        f'Privacy mode is already {"on" if enabled else "off"}: {popup.confirm_button_text!r}'
    )
    popup.confirm()
    wait_after_privacy_relogin(main_window, user_account)
    return main_window


@allure.step('Assert Wallet shows the privacy wall')
def assert_wallet_privacy_wall_visible(main_window: MainWindow):
    # WalletScreen waits for the accounts panel, which the privacy wall replaces.
    Button(names.mainWalletButton).click()
    wall = QObject(settings_names.walletPrivacyWallInfo)
    wall.wait_until_appears()
    main_window.left_panel.open_messages_screen()


@allure.step('Wait until Settings shows at least one P2P peer')
def wait_until_settings_peers_found(main_window: MainWindow) -> int:
    p2p = main_window.left_panel.open_settings().left_panel.open_p2p_network_settings()
    return p2p.wait_until_peers_found(PEER_WAIT_MSEC)


@allure.step('Send a 1:1 message to {receiver_name}')
def send_one_to_one_message(main_window: MainWindow, receiver_name: str, text: str):
    messages = main_window.left_panel.open_messages_screen()
    chat = messages.left_panel.click_chat_by_name(receiver_name)
    messages.group_chat.send_message_to_group_chat(text)
    chat.find_message_by_text(text, 0)
    return chat


@allure.step('Receive a 1:1 message from {sender_name}')
def receive_one_to_one_message(main_window: MainWindow, sender_name: str, text: str):
    messages = main_window.left_panel.open_messages_screen()
    chat = messages.left_panel.click_chat_by_name(sender_name)
    chat.find_message_by_text(text, 0)
    return chat
