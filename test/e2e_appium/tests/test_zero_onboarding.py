"""Zero onboarding, tree status-im/status-app#22810 (marker code ZOB).

On the first launch after install the app creates a profile with a generated
password and opens the main app. Until the user sets a password an orange
banner offers "Set password" and "Create / Log in", Sign out and
Settings > Password are hidden, and an action that needs authentication opens
the "Create profile password" popup first.

Requirements covered here:
- Z1: first launch creates a profile and opens the app with no onboarding step.
- Z4: closing and relaunching opens the same zero profile without a prompt.
- Z8: Create / Log in asks first; Cancel returns, Continue opens Welcome, and
  the profile is still there when the user starts creating a profile and leaves.
- Z9: after a password is set the banner never shows again.
- Z13: an action that needs authentication opens the set-password popup.
- Z17: Sign out and Settings > Password are hidden until a password is set.
- Z18: both appear, and the two profile-menu actions go, once it is set.
- Z19: a device that already has a profile gets no zero profile.
- Z22: the action that opened the popup continues once the password is set.
- Z25: the "Secure your recovery phrase" banner shows only after that, also
  while the orange banner is collapsed.
- Z26: Copy address copies nothing until a password is set, on Cancel too.

Every launch here is a cold start. The build under test must honour the
STATUS_TEST_ZERO_ONBOARDING intent extra (a STATUSQ_TESTMODE build): "1" lets
this launch create the profile, "0" starts from Welcome. Each test starts on
an app with no profile: it stops the app and clears its data first.

A zero profile that sets its password here keeps "Save password on this device"
on, the popup's default, so its relaunch opens the app without the login screen.
"""

import re

import pytest

from fixtures.onboarding_fixture import OnboardingFlow
from pages.app import App
from pages.onboarding import (
    CreateOrLoginPopup,
    CreatePasswordPopup,
    CreateProfilePage,
    WelcomeBackPage,
    WelcomePage,
    ZeroOnboardingBanner,
)
from pages.settings.settings_page import SettingsPage
from pages.settings.share_profile_dialog import ShareProfileDialog
from pages.wallet.wallet_left_panel import WalletLeftPanel
from services.app_initialization_manager import AppInitializationManager
from support.multi_device_helpers import StepMixin

TEST_SWITCH = "STATUS_TEST_ZERO_ONBOARDING"
# How long a cold start may take to show its first screen.
LAUNCH_TIMEOUT = 120
# How long the app may take to react to a tap that opens or closes a popup.
UI_TIMEOUT = 20
# How long setting the password may take (the backend rewraps the data key).
SET_PASSWORD_TIMEOUT = 60
# The requirements say "never" and "MUST NOT show" without a time. The test
# watches for this long after the screen has settled.
ABSENCE_WINDOW = 10

PASSWORD = "Zero-Onboarding-2.40!"

FULL_ADDRESS = re.compile(r"^0x[0-9a-fA-F]{40}$")
CLIPBOARD_SENTINEL = "zero-onboarding-clipboard-sentinel"


class TestZeroOnboarding(StepMixin):

    # ---- launching -----------------------------------------------------

    def _cold_start(self, switch: str | None, clear_data: bool = False) -> None:
        """Stop the app and start it again, with the test switch as an intent
        extra if given."""
        driver = self.device.driver
        lifecycle = App(driver).app_lifecycle
        assert lifecycle.terminate_app(), "Failed to stop the app"
        assert lifecycle.wait_for_app_not_running(timeout=30), "App still running after stop"
        if clear_data:
            assert lifecycle.clear_app_data(), "Failed to clear the app's data"
        extras = [["s", TEST_SWITCH, switch]] if switch is not None else None
        assert lifecycle.start_app_with_extras(extras), "Failed to start the app"
        # The suite's usual activation tap lands on the zero profile's banners.
        assert AppInitializationManager(driver).activate_from_navigation_bar(
            timeout=LAUNCH_TIMEOUT
        ), f"No screen of the app shown within {LAUNCH_TIMEOUT} s of the start"

    async def _launch_without_profile(self, switch: str) -> None:
        """Cold start of an app that has no profile, with the switch on or off."""
        async with self.step(self.device, f"Launch the app with no profile, switch {switch}"):
            self._cold_start(switch, clear_data=True)

    async def _first_launch(self) -> None:
        """The first launch after install: the app creates the profile itself."""
        await self._launch_without_profile("1")
        async with self.step(self.device, "The app opens"):
            assert App(self.device.driver).is_main_app_displayed(timeout=LAUNCH_TIMEOUT), (
                f"App not shown within {LAUNCH_TIMEOUT} s of the first launch"
            )
            # A new profile gets "Enable notifications" and then "To open app
            # menu" on top of the app, after normal onboarding too.
            OnboardingFlow(
                self.device.driver, logger=self.logger
            ).dismiss_post_onboarding_overlays()

    async def _cold_launch(self, label: str, switch: str | None = None) -> None:
        """Leave the app as a user does (Home), stop its process, start it again."""
        async with self.step(self.device, f"Cold launch: {label}"):
            assert App(self.device.driver).app_lifecycle.send_app_to_background(timeout=15), (
                "App did not go to the background after Home"
            )
            self._cold_start(switch)

    # ---- steps more than one test takes ----------------------------------

    def _profile_link(self) -> str:
        """The profile's own link, which carries its public key (profile menu >
        Invite contacts)."""
        app = self._open_profile_menu()
        assert app.click_invite_contacts_action(timeout=UI_TIMEOUT), "Failed to tap Invite contacts"
        dialog = ShareProfileDialog(self.device.driver)
        assert dialog.is_displayed(timeout=UI_TIMEOUT), "Profile link not shown"
        link = dialog.get_profile_link()
        assert link is not None and link.startswith("https://status.app/u"), (
            f"Not a profile link: '{link}'"
        )
        assert dialog.close(timeout=UI_TIMEOUT), "Profile link still shown after Back"
        return link

    def _open_profile_menu(self) -> App:
        driver = self.device.driver
        OnboardingFlow(driver, logger=self.logger).dismiss_post_onboarding_overlays(
            expected=False
        )
        app = App(driver)
        assert app.open_profile_menu(), "Failed to open the profile menu"
        # Waits for the sheet to finish sliding in before anything is tapped.
        assert app.wait_for_profile_menu(timeout=UI_TIMEOUT), "Profile menu not shown"
        return app

    def _open_settings(self) -> SettingsPage:
        assert App(self.device.driver).click_settings_button(), "Failed to open Settings"
        settings = SettingsPage(self.device.driver)
        assert settings.is_loaded(timeout=UI_TIMEOUT), "Settings not shown"
        return settings

    def _fill_password_popup_and_submit(self) -> None:
        popup = CreatePasswordPopup(self.device.driver)
        assert popup.enter_password(PASSWORD, timeout=UI_TIMEOUT), (
            "Failed to type the new password"
        )
        assert popup.confirm_password(PASSWORD, timeout=UI_TIMEOUT), (
            "Failed to type the password confirmation"
        )
        popup.hide_keyboard()
        assert popup.click_set_password(timeout=UI_TIMEOUT), (
            "Failed to tap Set password in the popup"
        )
        assert popup.wait_until_closed(timeout=SET_PASSWORD_TIMEOUT), (
            f"Set-password popup still shown {SET_PASSWORD_TIMEOUT} s after Set password"
        )

    async def _set_password_from_banner(self) -> None:
        async with self.step(self.device, "Set a password from the banner"):
            driver = self.device.driver
            assert ZeroOnboardingBanner(driver).click_set_password(timeout=UI_TIMEOUT), (
                "Failed to tap Set password on the banner"
            )
            assert CreatePasswordPopup(driver).is_screen_displayed(timeout=UI_TIMEOUT), (
                "Set-password popup not shown"
            )
            self._fill_password_popup_and_submit()

    # ---- tests -----------------------------------------------------------

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-01")
    async def test_first_launch_opens_the_app_without_onboarding(self):
        await self._launch_without_profile("1")
        driver = self.device.driver

        async with self.step(self.device, "The app opens with no onboarding step"):
            # The test taps nothing on Welcome and types nothing: reaching the
            # app proves that no onboarding step was needed.
            assert App(driver).is_main_app_displayed(timeout=LAUNCH_TIMEOUT), (
                f"App not shown within {LAUNCH_TIMEOUT} s of the first launch with no "
                f"onboarding step taken (Welcome shown: "
                f"{WelcomePage(driver).is_create_profile_button_present()})"
            )

        async with self.step(self.device, "The profile has a generated password"):
            # Only a profile whose password the app generated is offered Set password.
            assert ZeroOnboardingBanner(driver).is_screen_displayed(timeout=UI_TIMEOUT), (
                "The app does not offer Set password: the profile was not created "
                "with a generated password"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-04")
    async def test_relaunch_opens_the_same_profile_without_a_prompt(self):
        await self._first_launch()
        driver = self.device.driver
        async with self.step(self.device, "Read the profile before the relaunch"):
            before = self._profile_link()

        await self._cold_launch("zero profile")

        async with self.step(self.device, "The app opens without a prompt"):
            # The test types nothing: reaching the app proves nothing was asked.
            assert App(driver).is_main_app_displayed(timeout=LAUNCH_TIMEOUT), (
                f"App not shown within {LAUNCH_TIMEOUT} s of the relaunch without a prompt "
                f"(login shown: {WelcomeBackPage(driver).is_password_input_present()}, "
                f"Welcome shown: {WelcomePage(driver).is_create_profile_button_present()})"
            )

        async with self.step(self.device, "It is the same profile"):
            after = self._profile_link()
            assert after == before, (
                f"Relaunch opened another profile: '{after}' after, '{before}' before"
            )

        async with self.step(self.device, "It is still a zero profile"):
            assert ZeroOnboardingBanner(driver).is_screen_displayed(timeout=UI_TIMEOUT), (
                "The reopened profile is not offered Set password: it is no longer a zero profile"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-09")
    async def test_banner_never_shows_again_after_password_is_set(self):
        await self._first_launch()
        driver = self.device.driver
        banner = ZeroOnboardingBanner(driver)
        async with self.step(self.device, "The banner shows before a password is set"):
            assert banner.is_banner_or_sign_displayed(timeout=UI_TIMEOUT), (
                "Banner not shown on the zero profile"
            )

        await self._set_password_from_banner()

        async with self.step(self.device, "The banner is gone, and so is its sign"):
            assert not banner.banner_or_sign_appears_within(ABSENCE_WINDOW), (
                f"Banner or its sign shown within {ABSENCE_WINDOW} s after the password was set"
            )

        await self._cold_launch("after the password was set")

        async with self.step(self.device, "The banner stays gone after a relaunch"):
            assert App(driver).is_main_app_displayed(timeout=LAUNCH_TIMEOUT), (
                f"App not shown within {LAUNCH_TIMEOUT} s of the relaunch "
                f"(login shown: {WelcomeBackPage(driver).is_password_input_present()})"
            )
            assert not banner.banner_or_sign_appears_within(ABSENCE_WINDOW), (
                f"Banner or its sign shown again within {ABSENCE_WINDOW} s of the relaunch"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-17")
    @pytest.mark.spec("SC-ZOB-18")
    async def test_sign_out_and_password_are_hidden_until_password_is_set(self):
        await self._first_launch()

        async with self.step(self.device, "Zero profile: the profile menu has no Sign out"):
            app = self._open_profile_menu()
            assert app.is_set_password_action_visible(timeout=UI_TIMEOUT), (
                "Profile menu does not offer Set password for this profile"
            )
            assert app.is_create_or_login_action_visible(timeout=UI_TIMEOUT), (
                "Profile menu does not offer Create / Log in"
            )
            assert not app.is_sign_out_action_present(), "Sign out shown in the profile menu"
            assert app.close_profile_menu(timeout=UI_TIMEOUT), (
                "Profile menu still shown after Back"
            )

        async with self.step(self.device, "Zero profile: Settings has no Password"):
            settings = self._open_settings()
            assert not settings.is_password_entry_present(), "Password shown in Settings"

        await self._set_password_from_banner()

        async with self.step(self.device, "Password set: Settings has Password"):
            settings = self._open_settings()
            assert settings.is_password_entry_visible(timeout=UI_TIMEOUT), (
                "Password not shown in Settings after the password was set"
            )

        async with self.step(self.device, "Password set: the profile menu has Sign out"):
            app = self._open_profile_menu()
            assert app.is_sign_out_action_visible(timeout=UI_TIMEOUT), (
                "Sign out not shown in the profile menu after the password was set"
            )
            still_offered = [
                name
                for name, present in (
                    ("Set password for this profile", app.is_set_password_action_present()),
                    ("Create / Log in", app.is_create_or_login_action_present()),
                )
                if present
            ]
            assert not still_offered, f"Still in the profile menu: {still_offered}"

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-13")
    @pytest.mark.spec("SC-ZOB-22")
    async def test_setup_syncing_asks_for_a_password_then_continues(self):
        await self._first_launch()
        popup = CreatePasswordPopup(self.device.driver)

        async with self.step(self.device, "Setup Syncing opens the set-password popup"):
            # Settings > Syncing > Setup Syncing: pairing a device needs authentication.
            syncing = self._open_settings().open_syncing_settings(timeout=UI_TIMEOUT)
            assert syncing is not None, "Failed to open Settings > Syncing"
            assert syncing.click_setup_syncing(timeout=UI_TIMEOUT), "Failed to tap Setup Syncing"
            assert popup.is_screen_displayed(timeout=UI_TIMEOUT), (
                f"Setup Syncing did not open the '{popup.locators.DEFAULT_TITLE}' popup"
            )
            assert not syncing.is_setup_syncing_popup_present(), (
                "Sync code shown before a password was set"
            )

        async with self.step(self.device, "Cancel: the action is not done"):
            assert popup.click_cancel(timeout=UI_TIMEOUT), "Failed to tap Cancel in the popup"
            assert popup.wait_until_closed(timeout=UI_TIMEOUT), (
                "Set-password popup still shown after Cancel"
            )
            assert not syncing.setup_syncing_popup_appears_within(ABSENCE_WINDOW), (
                f"Sync code shown within {ABSENCE_WINDOW} s after Cancel"
            )

        async with self.step(self.device, "The next try opens the popup again"):
            assert syncing.click_setup_syncing(timeout=UI_TIMEOUT), "Failed to tap Setup Syncing"
            assert popup.is_screen_displayed(timeout=UI_TIMEOUT), (
                "Setup Syncing did not open the set-password popup the second time"
            )

        async with self.step(self.device, "Setting the password continues the action"):
            self._fill_password_popup_and_submit()
            # The test does not tap Setup Syncing again.
            assert syncing.is_setup_syncing_popup_displayed(timeout=SET_PASSWORD_TIMEOUT), (
                "Sync popup not shown after the password was set: the action did not continue"
            )
            assert syncing.is_sync_code_displayed(timeout=UI_TIMEOUT), (
                "Sync popup shows no code after the password was set: the action failed"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-25")
    async def test_recovery_phrase_banner_shows_only_after_password_is_set(self):
        await self._first_launch()
        app = App(self.device.driver)
        banner = ZeroOnboardingBanner(self.device.driver)

        async with self.step(self.device, "Zero profile: no recovery phrase banner"):
            assert banner.is_screen_displayed(timeout=UI_TIMEOUT), (
                "Banner not shown on the zero profile"
            )
            assert not app.backup_recovery_phrase_banner_appears_within(ABSENCE_WINDOW), (
                f"Secure your recovery phrase banner shown within {ABSENCE_WINDOW} s "
                "on a profile with a generated password"
            )
            # Offline, "Internet connection lost" would be there instead and the
            # check above could not tell whether the recovery phrase banner is held back.
            assert not app.is_closable_banner_present(), (
                "Another banner is in the recovery phrase banner's place "
                "(the device may be offline): its absence proves nothing"
            )

        async with self.step(self.device, "Banner collapsed: still no recovery phrase banner"):
            assert banner.click_collapse(timeout=UI_TIMEOUT), (
                "Failed to tap Collapse on the banner"
            )
            assert banner.is_collapsed(timeout=UI_TIMEOUT), "Banner did not collapse to its sign"
            assert not app.backup_recovery_phrase_banner_appears_within(ABSENCE_WINDOW), (
                f"Secure your recovery phrase banner shown within {ABSENCE_WINDOW} s "
                "of collapsing the banner"
            )
            assert banner.click_expand(timeout=UI_TIMEOUT), "Failed to tap the banner's sign"

        await self._set_password_from_banner()

        async with self.step(self.device, "Password set: the recovery phrase banner shows"):
            assert app.is_backup_recovery_phrase_banner_visible(timeout=UI_TIMEOUT), (
                "Secure your recovery phrase banner not shown after the password was set "
                f"(another banner in its place: {app.is_closable_banner_present()})"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-08")
    async def test_create_or_log_in_asks_first_and_keeps_the_profile(self):
        await self._first_launch()
        driver = self.device.driver
        banner = ZeroOnboardingBanner(driver)
        popup = CreateOrLoginPopup(driver)
        welcome = WelcomePage(driver)
        async with self.step(self.device, "Read the profile"):
            before = self._profile_link()

        async with self.step(self.device, "Create / Log in asks first"):
            assert banner.click_create_or_login(timeout=UI_TIMEOUT), (
                "Failed to tap Create / Log in on the banner"
            )
            assert popup.is_screen_displayed(timeout=UI_TIMEOUT), (
                f"Popup '{popup.locators.TITLE}' not shown"
            )
            offered = {
                "Cancel": popup.is_cancel_button_present(),
                "Continue": popup.is_continue_button_present(),
            }
            assert all(offered.values()), f"Popup does not offer Cancel and Continue: {offered}"

        async with self.step(self.device, "Cancel returns to the zero profile"):
            assert popup.click_cancel(timeout=UI_TIMEOUT), "Failed to tap Cancel"
            assert popup.wait_until_closed(timeout=UI_TIMEOUT), "Popup still shown after Cancel"
            # The orange banner is only on the zero profile's app.
            assert banner.is_screen_displayed(timeout=UI_TIMEOUT), (
                "Zero profile not shown after Cancel"
            )

        async with self.step(self.device, "Continue opens Welcome with Create and Log in"):
            assert banner.click_create_or_login(timeout=UI_TIMEOUT), (
                "Failed to tap Create / Log in on the banner"
            )
            assert popup.click_continue(timeout=UI_TIMEOUT), "Failed to tap Continue"
            create_shown = welcome.is_create_profile_button_visible(timeout=LAUNCH_TIMEOUT)
            log_in_shown = welcome.is_login_button_visible(timeout=UI_TIMEOUT)
            assert create_shown and log_in_shown, (
                "First onboarding screen not shown after Continue "
                f"(Create profile: {create_shown}, Log in: {log_in_shown})"
            )

        async with self.step(self.device, "Start creating a profile, then leave"):
            assert welcome.click_create_profile(), "Failed to tap Create profile"
            assert CreateProfilePage(driver).is_lets_go_button_visible(timeout=UI_TIMEOUT), (
                "Create profile screen not shown"
            )

        await self._cold_launch("closed while creating a profile, none created")

        async with self.step(self.device, "The zero profile is still there"):
            assert App(driver).is_main_app_displayed(timeout=LAUNCH_TIMEOUT), (
                f"App not shown within {LAUNCH_TIMEOUT} s: the zero profile did not reopen"
            )
            assert banner.is_screen_displayed(timeout=UI_TIMEOUT), (
                "The reopened profile is not offered Set password: it is not the zero profile"
            )
            after = self._profile_link()
            assert after == before, (
                f"Another profile after leaving onboarding: '{after}' after, '{before}' before"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-19")
    async def test_device_with_a_profile_gets_no_zero_profile(self):
        await self._launch_without_profile("0")
        driver = self.device.driver
        welcome = WelcomePage(driver)
        async with self.step(self.device, "Create a regular profile"):
            assert welcome.is_create_profile_button_visible(timeout=LAUNCH_TIMEOUT), (
                "Welcome not shown on a launch with the switch off"
            )
            await self.device.onboard_user()

        await self._cold_launch("a profile exists, switch on", switch="1")

        async with self.step(self.device, "The normal login shows, not a new profile"):
            # The suite's onboarding leaves "Save password on this device" off,
            # so a regular profile's relaunch asks for its password.
            assert WelcomeBackPage(driver).is_password_input_visible(timeout=LAUNCH_TIMEOUT), (
                f"Login not shown within {LAUNCH_TIMEOUT} s of the relaunch "
                f"(app shown: {App(driver).is_main_app_present()}, Welcome shown: "
                f"{welcome.is_create_profile_button_present()})"
            )

    @pytest.mark.gate
    @pytest.mark.raw_devices
    @pytest.mark.spec("SC-ZOB-26")
    async def test_copy_address_copies_nothing_until_password_is_set(self):
        await self._first_launch()
        driver = self.device.driver
        popup = CreatePasswordPopup(driver)

        async with self.step(self.device, "Copy address in the wallet account menu"):
            assert App(driver).click_wallet_button(), "Failed to open Wallet"
            wallet = WalletLeftPanel(driver)
            assert wallet.is_loaded(), "Wallet accounts not shown"
            wallet.set_clipboard(CLIPBOARD_SENTINEL)
            assert wallet.open_context_menu_for_row(index=0), "Account menu not opened"
            assert wallet.click_copy_address_in_context_menu(timeout=UI_TIMEOUT), (
                "Failed to tap Copy address"
            )

        async with self.step(self.device, "It asks for a password and copies nothing"):
            assert popup.is_copy_address_popup_displayed(timeout=UI_TIMEOUT), (
                f"Copy address did not open '{popup.locators.COPY_ADDRESS_TITLE}'"
            )
            copied = wallet.clipboard_other_than(CLIPBOARD_SENTINEL, ABSENCE_WINDOW)
            assert copied is None, (
                f"Copy address changed the clipboard before a password was set: '{copied}'"
            )

        async with self.step(self.device, "Cancel copies nothing either"):
            assert popup.click_cancel(timeout=UI_TIMEOUT), "Failed to tap Cancel in the popup"
            assert popup.wait_until_closed(timeout=UI_TIMEOUT), (
                "Set-password popup still shown after Cancel"
            )
            copied = wallet.clipboard_other_than(CLIPBOARD_SENTINEL, ABSENCE_WINDOW)
            assert copied is None, f"Cancel changed the clipboard: '{copied}'"

        async with self.step(self.device, "After the password is set the address is copied"):
            assert wallet.open_context_menu_for_row(index=0), "Account menu not opened again"
            assert wallet.click_copy_address_in_context_menu(timeout=UI_TIMEOUT), (
                "Failed to tap Copy address"
            )
            assert popup.is_copy_address_popup_displayed(timeout=UI_TIMEOUT), (
                f"Copy address did not open '{popup.locators.COPY_ADDRESS_TITLE}' the second time"
            )
            self._fill_password_popup_and_submit()
            copied = wallet.clipboard_other_than(CLIPBOARD_SENTINEL, UI_TIMEOUT)
            assert copied is not None and FULL_ADDRESS.match(copied), (
                f"Clipboard holds no full address after the password was set: '{copied}'"
            )
