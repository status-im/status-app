"""Remember password ("Save password on this device for automatic login"), tree #22525.

Requirements (status-im/status-app#22525, marker code RPWD):
- S1: the onboarding password screen and Settings > Password show the toggle
  and its info button.
- S2 (partial): the toggle is on by default for a new profile. "Off for an
  existing profile" needs a profile from an older app version and is not run here.
- S3: with the toggle on, the next launch opens the last screen without asking
  for the password.
- S4: with the toggle off, every launch asks for the password.
- S6 (partial): after a manual logout the next launch asks for the password,
  whatever the toggle says. The UI cannot tell a deleted key from one that sign-out
  could not delete and blocked from automatic login instead.
- S7 (partial): turning the toggle off in Settings stops automatic login. The
  UI cannot show that the key itself was removed; status-go tests cover that.
- S10: device pairing still requires the typed password.
- S13: turning the toggle on or off in Settings asks for the password first, and
  the toggle does not change until the password is confirmed.

Every launch here is a cold start: the app process is force-stopped and
started again. Each test creates its own profile on a clean app: a BrowserStack
session starts on a fresh install; elsewhere the test clears the app's data.
"""

import math
import os
import time

import pytest

from core.models import DEFAULT_USER_PASSWORD
from fixtures.onboarding_fixture import OnboardingConfig
from locators.base_locators import BaseLocators, object_name_pred
from locators.onboarding.password_screen_locators import PasswordScreenLocators
from locators.onboarding.welcome_back_screen_locators import WelcomeBackScreenLocators
from pages.app import App
from pages.base_page import BasePage
from pages.onboarding import CreateProfilePage, PasswordPage, SeedPhraseInputPage, SplashScreen, WelcomePage
from pages.onboarding.biometrics_page import BiometricsPage
from pages.onboarding.push_notifications_page import PushNotificationsPage
from pages.onboarding.welcome_back_page import WelcomeBackPage
from pages.settings.password_change_page import PasswordChangePage
from pages.settings.settings_page import SettingsPage
from support.generators import generate_seed_phrase
from support.multi_device_helpers import StepMixin
from support.platform import target_platform
from support.timeouts import ONBOARDING_SCREEN_TRANSITION_TIMEOUT_SECONDS

# How long a cold start may take to show its first screen on the emulator.
LAUNCH_TIMEOUT = 90
# How long the post-login task may take to store or remove the key.
STORE_TIMEOUT = 30
# S3 is about a user who comes back later, not one who stops the app seconds after a change:
# the last screen stays open this long before Home (a quick stop is a separate check).
LAST_SCREEN_OPEN_SECONDS = 30
# The section is read this often while it stays open.
NAV_READ_INTERVAL_SECONDS = 10
# A key the app ignores. It counts as user activity, so the screen does not go off during the wait.
KEYCODE_SHIFT_LEFT = 59

STAY_LOGGED_IN_SWITCH = PasswordScreenLocators.STAY_LOGGED_IN_SWITCH
LOGIN_PASSWORD_INPUT = WelcomeBackScreenLocators.PASSWORD_INPUT
# Any main-app section, in portrait or landscape; the login screen has neither.
MAIN_APP = BaseLocators.xpath(
    f"//*[{object_name_pred('StatusSectionLayout')} or {object_name_pred('-navbar')}]"
)
SYNCING_MENU_ITEM = BaseLocators.tid("9-MenuItem")
SETUP_SYNCING_BUTTON = BaseLocators.tid("setupSyncingStatusButton")
AUTH_PASSWORD_INPUT = BaseLocators.object_name_contains("authenticationPasswordInput")
AUTH_SUBMIT_BUTTON = BaseLocators.tid("keycardPopupBaseSubmitButton")
# The "Sync a New Device" popup, in any state.
SYNC_CODE_POPUP = BaseLocators.object_name_contains("SetupSyncingPopup")
# The Copy button of its sync code, and the heading it shows instead when it fails to make a code.
SYNC_CODE_VIEW = BaseLocators.object_name_contains("syncCodeCopyButton")
SYNC_CODE_ERROR = BaseLocators.any_element_with_text("Failed to generate sync code")
# How long to wait for the rejection after a wrong password, and then how long
# the prompt must stay open with no sync code.
WRONG_PASSWORD_WINDOW = 10
# How long the prompt must stay up, with no sync code, once it has appeared.
PROMPT_HOLD_WINDOW = 5


# Module-level autouse fixtures run before StepMixin's, so a skip here comes before any device is provisioned.
@pytest.fixture(autouse=True)
def _android_only(request, monkeypatch):
    # Sessions here are provisioned without TEST_DEVICE_TAGS (the module has no device_tags marker).
    with monkeypatch.context() as env:
        env.delenv("TEST_DEVICE_TAGS", raising=False)
        platform = target_platform(request.config.getoption("--env"))
    if platform != "android":
        pytest.skip(
            "Android only: a cold launch presses the Android Home key, "
            "and a local run clears the app with UiAutomator2"
        )


class TestRememberPassword(StepMixin):

    # ---- helpers -------------------------------------------------------

    async def _start_clean(self) -> None:
        if os.getenv("CURRENT_TEST_ENVIRONMENT", "browserstack").lower() == "browserstack":
            return
        async with self.step(self.device, "Start on a clean app"):
            lifecycle = BasePage(self.device.driver).app_lifecycle
            package = lifecycle.default_package
            assert package, "App package unknown"
            assert lifecycle.terminate_app(), "Failed to stop the app"
            self.device.driver.execute_script("mobile: clearApp", {"appId": package})
            assert lifecycle.activate_app_with_ui_ready(), "Failed to start the app"

    async def _onboard(self, stay_logged_in: bool) -> None:
        await self._start_clean()
        async with self.step(self.device, f"Create a profile, toggle {'on' if stay_logged_in else 'off'}"):
            await self.device.onboard_user(
                config=OnboardingConfig(stay_logged_in=stay_logged_in)
            )

    def _open_password_settings(self, page: BasePage) -> PasswordChangePage:
        app = App(self.device.driver)
        assert app.click_settings_left_nav(), "Failed to open Settings"
        settings = SettingsPage(self.device.driver)
        assert settings.is_loaded(timeout=20), "Settings not shown"
        password_settings = settings.open_password_settings()
        assert password_settings, "Settings > Password not shown"
        return password_settings

    @staticmethod
    def _switch_state(page: BasePage) -> bool | None:
        """The switch's checked state from one lookup; None when it is not shown or cannot be read."""
        switch = page.find_element_safe(STAY_LOGGED_IN_SWITCH, timeout=1)
        if switch is None:
            return None
        try:
            checked = switch.get_attribute("checked")
        except Exception:
            return None
        return {"true": True, "false": False}.get(str(checked).lower())

    @staticmethod
    def _submit_enabled(page: BasePage) -> bool | None:
        """The Authenticate button's enabled state from one lookup; None when it is not shown or cannot be read."""
        button = page.find_element_safe(AUTH_SUBMIT_BUTTON, timeout=1)
        if button is None:
            return None
        try:
            enabled = button.get_attribute("enabled")
        except Exception:
            return None
        return {"true": True, "false": False}.get(str(enabled).lower())

    def _wait_for_switch(self, page: BasePage, expected: bool, timeout: int) -> bool:
        return page.wait_for_condition(
            lambda: self._switch_state(page) is expected,
            timeout=timeout,
            poll_interval=0.5,
        )

    async def _wait_until_stored(self, expected: bool) -> None:
        """Settings > Password shows the toggle on only after the key was stored,
        and off only after it was removed (dek-encryption-and-biometrics.md)."""
        async with self.step(self.device, f"Wait for Settings > Password to show the toggle {'on' if expected else 'off'}"):
            page = BasePage(self.device.driver)
            self._open_password_settings(page)
            assert self._wait_for_switch(page, expected, STORE_TIMEOUT), (
                f"Settings > Password toggle did not show {'on' if expected else 'off'} "
                f"within {STORE_TIMEOUT} s"
            )

    async def _go_to_messages(self) -> None:
        async with self.step(self.device, "Open Messages"):
            assert App(self.device.driver).click_messages_button(), "Failed to open Messages"
            # The same nav read the S3 check uses: it also proves that lookup can see
            # "messaging" when Messages is the section shown.
            section = self._active_section()
            assert section == "messaging", f"Messages not shown before the launch: '{section}'"

    async def _go_to_wallet(self) -> None:
        async with self.step(self.device, "Open Wallet"):
            assert App(self.device.driver).click_wallet_button(), "Failed to open Wallet"
            section = self._active_section()
            assert section == "wallet", f"Wallet not shown before the launch: '{section}'"

    async def _cold_launch(self, label: str) -> None:
        """Leave the app as a user does (Home), then stop its process and start it again."""
        async with self.step(self.device, f"Cold launch: {label}"):
            page = BasePage(self.device.driver)
            lifecycle = page.app_lifecycle
            package = lifecycle.default_package
            self.device.driver.press_keycode(3)  # KEYCODE_HOME
            # 3 = running in the background (Appium queryAppState)
            assert page.wait_for_condition(
                lambda: self.device.driver.query_app_state(package) == 3,
                timeout=15,
                poll_interval=0.5,
            ), "App did not go to the background after Home"
            assert lifecycle.terminate_app(), "Failed to stop the app"
            assert lifecycle.wait_for_app_not_running(timeout=30), "App still running"
            assert lifecycle.activate_app_with_ui_ready(activation_timeout=LAUNCH_TIMEOUT), (
                "Failed to start the app"
            )

    def _login_screen_shown(self, timeout: int = LAUNCH_TIMEOUT) -> bool:
        return BasePage(self.device.driver).is_element_visible(
            LOGIN_PASSWORD_INPUT, timeout=timeout
        )

    def _main_app_shown(self, timeout: int = LAUNCH_TIMEOUT) -> bool:
        return BasePage(self.device.driver).is_element_visible(MAIN_APP, timeout=timeout)

    def _active_section(self) -> str:
        """The section whose nav item is checked, read from the opened nav."""
        app = App(self.device.driver)
        assert app._ensure_main_nav_visible(), "Navigation not shown"
        return app.active_section()

    def _prompt_breaks_within(self, window: int) -> str | None:
        """Watch the password prompt for `window` seconds. Returns what went wrong
        first ("sync code shown" or "prompt closed"), or None if the prompt stayed up
        and no sync code appeared. Lookups use find_elements, so an empty result means
        absent and any other driver error raises instead of reading as "absent"."""
        driver = self.device.driver
        deadline = time.monotonic() + window
        while True:
            if driver.find_elements(*SYNC_CODE_POPUP):
                return "sync code shown"
            if not driver.find_elements(*AUTH_PASSWORD_INPUT):
                return "prompt closed"
            if time.monotonic() >= deadline:
                return None
            time.sleep(0.5)  # poll interval inside the window

    async def _log_in(self) -> None:
        async with self.step(self.device, "Log in with the password"):
            welcome_back = WelcomeBackPage(self.device.driver)
            assert welcome_back.perform_login(self.device.user.password), "Login failed"
            assert self._main_app_shown(), "App not shown after login"

    # ---- tests ---------------------------------------------------------

    @pytest.mark.raw_devices
    @pytest.mark.gate
    @pytest.mark.spec("SC-RPWD-03")
    async def test_toggle_on_next_launch_opens_last_screen_without_password(self):
        await self._onboard(stay_logged_in=True)
        await self._wait_until_stored(True)
        # Wallet, not Messages: a start with no saved section, or with Settings saved (the screen
        # before this one), opens Messages, so only a restored last screen can show Wallet.
        await self._go_to_wallet()
        async with self.step(self.device, f"Wallet stays open for {LAST_SCREEN_OPEN_SECONDS} s"):
            for _ in range(math.ceil(LAST_SCREEN_OPEN_SECONDS / NAV_READ_INTERVAL_SECONDS)):
                time.sleep(NAV_READ_INTERVAL_SECONDS)
                self.device.driver.press_keycode(KEYCODE_SHIFT_LEFT)
                section = self._active_section()
                assert section == "wallet", f"Wallet not shown before Home: '{section}'"
        await self._cold_launch("toggle on, last screen Wallet")

        async with self.step(self.device, "The app opens without the password"):
            # The test types nothing: reaching the app proves no password was asked.
            assert self._main_app_shown(), (
                f"App not shown within {LAUNCH_TIMEOUT} s of launch without a password "
                f"(login screen shown: {self._login_screen_shown(timeout=1)})"
            )

        async with self.step(self.device, "The app opens on the last screen"):
            section = self._active_section()
            assert section == "wallet", (
                f"Launch did not open the last screen: Wallet expected, '{section}' shown"
            )

    @pytest.mark.raw_devices
    @pytest.mark.gate
    @pytest.mark.spec("SC-RPWD-04")
    async def test_toggle_off_every_launch_asks_for_password(self):
        # The onboarding step checks that the switch is off before it continues.
        await self._onboard(stay_logged_in=False)
        await self._go_to_messages()

        await self._cold_launch("first launch, toggle off")
        async with self.step(self.device, "First launch asks for the password"):
            assert self._login_screen_shown(), (
                f"First launch did not ask for the password within {LAUNCH_TIMEOUT} s"
            )

        await self._log_in()

        await self._cold_launch("second launch, toggle off")
        async with self.step(self.device, "Second launch asks for the password"):
            assert self._login_screen_shown(), (
                f"Second launch, after a password login, did not ask for the password "
                f"within {LAUNCH_TIMEOUT} s"
            )

    @pytest.mark.raw_devices
    @pytest.mark.gate
    @pytest.mark.spec("SC-RPWD-06")
    async def test_logout_stops_automatic_login(self):
        await self._onboard(stay_logged_in=True)
        await self._wait_until_stored(True)
        await self._go_to_messages()

        # Control: the key is stored, so a launch opens the app without the password.
        await self._cold_launch("before logout, toggle on")
        async with self.step(self.device, "Before logout, launch opens the app without the password"):
            assert self._main_app_shown(), (
                "Before logout the app did not open without the password; "
                "the stored key the test needs is missing"
            )

        async with self.step(self.device, "Sign out"):
            assert App(self.device.driver).click_settings_left_nav(), "Failed to open Settings"
            settings = SettingsPage(self.device.driver)
            assert settings.is_loaded(timeout=20), "Settings not shown"
            assert settings.scroll_to_element(settings.locators.SIGN_OUT_MENU_ITEM), (
                "'Sign out' not found in Settings"
            )
            assert settings.open_sign_out(), "Failed to open 'Sign out'"
            assert settings.confirm_sign_out(), "Failed to confirm sign out"
            assert self._login_screen_shown(), "Login screen not shown after sign out"

        await self._cold_launch("after logout")
        async with self.step(self.device, "After logout, launch asks for the password"):
            assert self._login_screen_shown(), (
                f"Launch after logout did not ask for the password within "
                f"{LAUNCH_TIMEOUT} s: automatic login was not stopped"
            )

        async with self.step(self.device, "The toggle still says on"):
            page = BasePage(self.device.driver)
            assert self._wait_for_switch(page, True, 10), (
                "Login screen toggle is not on after logout; "
                "the test needs it on to show 'whatever the toggle says'"
            )

    @pytest.mark.raw_devices
    @pytest.mark.gate
    @pytest.mark.spec("SC-RPWD-10")
    async def test_pairing_requires_the_typed_password_with_toggle_on(self):
        await self._onboard(stay_logged_in=True)
        await self._wait_until_stored(True)
        await self._go_to_messages()

        # Control: the key is stored and works, so pairing could use it.
        await self._cold_launch("toggle on")
        async with self.step(self.device, "Launch opens the app without the password"):
            assert self._main_app_shown(), (
                "The app did not open without the password; the stored key the test needs is missing"
            )

        page = BasePage(self.device.driver)
        async with self.step(self.device, "Open Settings > Syncing > Setup syncing"):
            assert App(self.device.driver).click_settings_left_nav(), "Failed to open Settings"
            assert SettingsPage(self.device.driver).is_loaded(timeout=20), "Settings not shown"
            assert page.try_click(SYNCING_MENU_ITEM, timeout=10, catch_driver_errors=True), (
                "Failed to open Settings > Syncing"
            )
            assert page.try_click(SETUP_SYNCING_BUTTON, timeout=10, catch_driver_errors=True), (
                "Failed to tap Setup syncing"
            )

        async with self.step(self.device, "Pairing asks for the password"):
            assert page.is_element_visible(AUTH_PASSWORD_INPUT, timeout=20), (
                "Setup syncing did not ask for the password"
            )
            broke = self._prompt_breaks_within(PROMPT_HOLD_WINDOW)
            assert broke is None, (
                f"Setup syncing did not wait for the password: {broke} within "
                f"{PROMPT_HOLD_WINDOW} s of the prompt appearing"
            )

        async with self.step(self.device, "A wrong password gives no sync code"):
            wrong = self.device.user.password + "x"
            assert page.qt_safe_input(AUTH_PASSWORD_INPUT, wrong, verify=False), (
                "Failed to type into the password field"
            )
            page.hide_keyboard()
            # Authenticate is enabled only with text in the field, so the submit below is not of an empty field.
            assert page.wait_for_condition(lambda: self._submit_enabled(page) is True, timeout=10, poll_interval=0.5), (
                "Authenticate is not enabled: no text reached the password field"
            )
            assert page.try_click(AUTH_SUBMIT_BUTTON, timeout=10, catch_driver_errors=True), (
                "Failed to submit the password"
            )
            # The "Password incorrect" line is not in the accessibility tree. With text in the field,
            # Authenticate is disabled only while the popup marks the password wrong
            # (EnterPassword.qml passwordValid), which a rejected submit sets.
            rejected = page.wait_for_condition(
                lambda: self._submit_enabled(page) is False,
                timeout=WRONG_PASSWORD_WINDOW,
                poll_interval=0.5,
            )
            driver = self.device.driver
            prompt_open = bool(driver.find_elements(*AUTH_PASSWORD_INPUT))
            sync_popup = bool(driver.find_elements(*SYNC_CODE_POPUP))
            assert rejected and prompt_open and not sync_popup, (
                "Wrong-password submit not shown as rejected: "
                f"Authenticate disabled {rejected}, prompt open {prompt_open}, sync code popup {sync_popup}"
            )
            broke = self._prompt_breaks_within(WRONG_PASSWORD_WINDOW)
            assert broke is None, (
                f"After the wrong password was rejected: {broke} within {WRONG_PASSWORD_WINDOW} s"
            )

        async with self.step(self.device, "The typed password gives the sync code"):
            assert page._clear_input_field(AUTH_PASSWORD_INPUT), "Failed to clear the password field"
            assert page.qt_safe_input(AUTH_PASSWORD_INPUT, self.device.user.password, verify=False), (
                "Failed to type into the password field"
            )
            page.hide_keyboard()
            submitted = time.monotonic()
            assert page.try_click(AUTH_SUBMIT_BUTTON, timeout=10, catch_driver_errors=True), (
                "Failed to submit the password"
            )
            # Control for the wrong-password check: the same locator finds the sync code
            # popup once the right password is typed. The time it takes is logged to
            # justify WRONG_PASSWORD_WINDOW.
            assert page.is_element_visible(SYNC_CODE_POPUP, timeout=30), (
                "The typed password did not open the sync popup"
            )
            if not page.is_element_visible(SYNC_CODE_VIEW, timeout=10):
                assert not page.is_element_visible(SYNC_CODE_ERROR, timeout=1), (
                    "The sync popup reports that it failed to make a sync code"
                )
                pytest.fail("The sync popup shows no sync code")
            page.logger.info(
                "sync code popup %.1f s after submitting the right password",
                time.monotonic() - submitted,
            )

        async with self.step(self.device, "The sync code is not empty"):
            driver = self.device.driver
            driver.set_clipboard_text("")
            assert page.try_click(SYNC_CODE_VIEW, timeout=10, catch_driver_errors=True), (
                "Failed to tap Copy on the sync code"
            )
            assert page.wait_for_condition(
                lambda: bool((driver.get_clipboard_text() or "").strip()), timeout=10
            ), "The sync code copied from the popup is empty"

    @pytest.mark.raw_devices
    @pytest.mark.gate
    @pytest.mark.spec("SC-RPWD-01")
    @pytest.mark.spec("SC-RPWD-02")
    async def test_new_profile_shows_toggle_on_by_default(self):
        await self._start_clean()
        driver = self.device.driver

        async with self.step(self.device, "Reach the onboarding password screen"):
            # A new install opens on the app's silent profile; reach() goes from there to Welcome.
            welcome = WelcomePage(driver)
            assert welcome.reach(), f"Welcome screen not reached: {welcome.reach_failure}"
            assert welcome.click_create_profile(), "Failed to tap Create profile"
            create = CreateProfilePage(driver)
            assert create.is_screen_displayed(timeout=ONBOARDING_SCREEN_TRANSITION_TIMEOUT_SECONDS), (
                "Create profile screen not shown"
            )
            assert create.click_use_recovery_phrase(), "Failed to tap Use a recovery phrase"
            seed_page = SeedPhraseInputPage(driver, flow_type="create")
            assert seed_page.is_screen_displayed(timeout=ONBOARDING_SCREEN_TRANSITION_TIMEOUT_SECONDS), (
                "Recovery phrase input not shown"
            )
            assert seed_page.import_seed_phrase(generate_seed_phrase()), "Failed to enter the recovery phrase"
            password_page = PasswordPage(driver)
            assert password_page.is_screen_displayed(timeout=ONBOARDING_SCREEN_TRANSITION_TIMEOUT_SECONDS), (
                "Password screen not shown"
            )

        async with self.step(self.device, "The password screen shows the toggle, on by default"):
            assert password_page.is_stay_logged_in_visible(), "Toggle not shown on the password screen"
            assert password_page.has_stay_logged_in_info_button(), "Info button not shown on the password screen"
            assert password_page.is_stay_logged_in_on() is True, "Toggle is not on by default for a new profile"

        async with self.step(self.device, "Settings > Password shows the toggle and its info button"):
            # Finish onboarding with the toggle untouched, then read Settings.
            assert password_page.create_password(DEFAULT_USER_PASSWORD, stay_logged_in=True), (
                "Failed to create the password"
            )
            biometrics = BiometricsPage(driver)
            if biometrics.is_screen_displayed(timeout=15):
                assert biometrics.select_maybe_later(), "Failed to dismiss the biometrics prompt"
            assert SplashScreen(driver).wait_for_loading_completion(), "The app did not finish loading"
            push = PushNotificationsPage(driver)
            if push.is_screen_displayed(timeout=15):
                assert push.select_maybe_later(), "Failed to dismiss the notifications prompt"
            assert self._main_app_shown(), "App not shown after onboarding"
            settings_page = self._open_password_settings(BasePage(driver))
            assert settings_page.is_stay_logged_in_visible(), "Toggle not shown in Settings > Password"
            assert settings_page.has_stay_logged_in_info_button(), "Info button not shown in Settings > Password"

    @pytest.mark.raw_devices
    @pytest.mark.gate
    @pytest.mark.spec("SC-RPWD-13")
    @pytest.mark.spec("SC-RPWD-07")
    async def test_settings_toggle_asks_password_before_it_changes(self):
        await self._onboard(stay_logged_in=False)
        page = self._open_password_settings(BasePage(self.device.driver))

        async with self.step(self.device, "Turning the toggle on asks for the password first"):
            assert self._wait_for_switch(page, False, timeout=10), "Toggle is not off for a profile made with it off"
            popup = page.tap_stay_logged_in()
            assert popup is not None, "Tapping the toggle did not ask for the password"
            # The popup hides the switch from the accessibility tree: close it unanswered, then read.
            assert popup.close(), "The password popup did not close"
            assert self._wait_for_switch(page, False, timeout=10), "Toggle turned on without the password"
            popup = page.tap_stay_logged_in()
            assert popup is not None, "Tapping the toggle again did not ask for the password"
            assert popup.authenticate(self.device.user.password), "The password was not accepted"
        await self._wait_until_stored(True)

        await self._go_to_messages()
        await self._cold_launch("toggle turned on in Settings")
        async with self.step(self.device, "The app opens without the password"):
            assert self._main_app_shown(), (
                f"App not shown within {LAUNCH_TIMEOUT} s of launch without a password "
                f"(login screen shown: {self._login_screen_shown(timeout=1)})"
            )

        page = self._open_password_settings(BasePage(self.device.driver))
        async with self.step(self.device, "Turning the toggle off asks for the password first"):
            popup = page.tap_stay_logged_in()
            assert popup is not None, "Tapping the toggle did not ask for the password"
            # The popup hides the switch from the accessibility tree: close it unanswered, then read.
            assert popup.close(), "The password popup did not close"
            assert self._wait_for_switch(page, True, timeout=10), "Toggle turned off without the password"
            popup = page.tap_stay_logged_in()
            assert popup is not None, "Tapping the toggle again did not ask for the password"
            assert popup.authenticate(self.device.user.password), "The password was not accepted"
        await self._wait_until_stored(False)

        await self._cold_launch("toggle turned off in Settings")
        async with self.step(self.device, "Launch asks for the password"):
            assert self._login_screen_shown(), (
                f"Launch after turning the toggle off did not ask for the password within {LAUNCH_TIMEOUT} s"
            )
