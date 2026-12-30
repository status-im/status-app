import time
import uuid

import pytest

from pages.app import App
from pages.onboarding.loading_page import SplashScreen
from pages.onboarding.push_notifications_page import PushNotificationsPage
from pages.onboarding.welcome_back_page import WelcomeBackPage
from support.peer_chat_state import ensure_peer_chat_visible
from support.platform import is_android
from support.timeouts import CROSS_DEVICE_DELIVERY_TIMEOUT_SECONDS


@pytest.mark.messaging
@pytest.mark.backend_peer
@pytest.mark.portrait
@pytest.mark.device_count(1)
@pytest.mark.timeout(1200)
def test_quit_shows_home_reopens_same_profile_and_keeps_notifications(
    peer_chat_ready,
):
    device = peer_chat_ready.device
    driver = device.driver
    if not is_android(driver):
        pytest.skip("Quit from the profile menu is checked on Android")

    app = App(driver)
    package = app.app_lifecycle.default_package
    driver.execute_script(
        "mobile: changePermissions",
        {
            "action": "grant",
            "appPackage": package,
            "permissions": ["android.permission.POST_NOTIFICATIONS"],
        },
    )

    profile_name = app.profile_menu_display_name()
    assert profile_name, "Could not read the profile name"
    driver.press_keycode(4)

    assert app.quit_from_profile_menu(), (
        "Could not tap Quit in the profile menu"
    )
    assert app.wait_for_condition(
        lambda: (driver.current_package or "") not in ("", package),
        timeout=15,
        poll_interval=0.4,
    ), "Home screen did not show after Quit"

    incoming = f"quit-note-{uuid.uuid4().hex[:8]}"
    peer_chat_ready.peer.send_dm(peer_chat_ready.phone_key, incoming)

    def notification_arrived() -> bool:
        driver.open_notifications()
        time.sleep(0.6)
        found = incoming in (driver.page_source or "")
        driver.press_keycode(4)
        return found

    assert app.wait_for_condition(
        notification_arrived,
        timeout=CROSS_DEVICE_DELIVERY_TIMEOUT_SECONDS,
        poll_interval=8,
    ), f"Notification for {incoming!r} did not arrive after Quit"

    assert app.app_lifecycle.activate_app_with_ui_ready(), (
        "Failed to open Status after Quit"
    )
    welcome_back = WelcomeBackPage(driver)
    if welcome_back.is_welcome_back_screen_displayed(timeout=8):
        assert welcome_back.perform_login(device.user.password), (
            "Login failed after Quit"
        )
    assert SplashScreen(driver).wait_for_loading_completion(timeout=60), (
        "Status did not finish starting after Quit"
    )
    PushNotificationsPage(driver).dismiss_if_present(timeout=5)

    reopened_name = app.profile_menu_display_name()
    assert reopened_name == profile_name, (
        f"Reopened with {reopened_name!r} instead of {profile_name!r}"
    )
    driver.press_keycode(4)

    chat_page = ensure_peer_chat_visible(device, peer_chat_ready.peer)
    assert chat_page.message_exists(incoming, timeout=30), (
        f"Message {incoming!r} sent after Quit is not in the chat"
    )
