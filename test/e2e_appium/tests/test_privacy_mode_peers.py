import pytest

from pages.app import App
from pages.onboarding.loading_page import SplashScreen
from pages.onboarding.push_notifications_page import PushNotificationsPage
from pages.onboarding.welcome_back_page import WelcomeBackPage
from pages.settings.settings_page import SettingsPage
from support.multi_device_helpers import StepMixin
from support.platform import is_android


@pytest.mark.e2e
@pytest.mark.portrait
@pytest.mark.device_count(1)
@pytest.mark.timeout(600)
class TestPrivacyModePeers(StepMixin):
    async def test_privacy_mode_keeps_peers_after_relogin(self):
        if not is_android(self.driver):
            pytest.skip("Reads the Android accessibility tree")

        app = App(self.driver)
        settings = SettingsPage(self.driver)

        async with self.step(self.device, "Open Privacy and security"):
            assert app.click_settings_left_nav(), "Failed to open Settings"
            assert settings.is_loaded(timeout=20), "Settings did not load"
            privacy = settings.open_privacy_and_security()
            assert privacy is not None, "Privacy and security did not load"

        async with self.step(self.device, "Disable third-party services and log in again"):
            popup = privacy.open_thirdparty_services_popup()
            assert popup is not None, "Third-party services popup did not open"
            assert popup.disable_and_relogin(), "Failed to disable third-party services"
            welcome_back = WelcomeBackPage(self.driver)
            assert welcome_back.is_welcome_back_screen_displayed(timeout=60), (
                "Welcome back screen did not appear after Privacy Mode relogin"
            )
            assert welcome_back.perform_login(self.device.user.password), (
                "Failed to log in after Privacy Mode relogin"
            )
            assert SplashScreen(self.driver).wait_for_loading_completion(timeout=60), (
                "App did not finish loading after Privacy Mode relogin"
            )
            PushNotificationsPage(self.driver).dismiss_if_present(timeout=5)

        async with self.step(self.device, "Open P2P network and wait for peers"):
            assert app.click_settings_left_nav(), "Failed to open Settings after relogin"
            assert settings.is_loaded(timeout=20), "Settings did not load after relogin"
            p2p = settings.open_p2p_network()
            assert p2p is not None, "P2P network did not load"
            peers = p2p.wait_until_peers_found()
            assert peers > 0, f"Privacy Mode left the phone with {peers} P2P peers"
