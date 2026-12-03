"""
Onboarding Flow Fixture for E2E Tests

This module provides reusable fixtures for onboarding functionality that can be
used across multiple test suites. It follows the Page Object Model pattern and
provides flexible configuration options.
"""

import time
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Any

import pytest

from config import get_config
from config.logging_config import get_logger
from core.models import DEFAULT_USER_PASSWORD
from locators.onboarding.push_notifications_locators import (
    PushNotificationsLocators,
)
from locators.wallet.accounts_locators import WalletAccountsLocators
from models.user_model import User, UserProfile
from pages.app import App
from pages.onboarding import (
    BiometricsPage,
    CreateProfilePage,
    PasswordPage,
    PushNotificationsPage,
    SeedPhraseInputPage,
    SplashScreen,
    WelcomePage,
)
from services.app_initialization_manager import AppInitializationManager
from support.generators import generate_seed_phrase
from support.platform import ios_bundle_id, is_ios
from support.screen_identity import dismiss_stacked_overlays, overlay_locator

NAV_EDUCATION_ID = "NavigationEducationDialog"


@dataclass
class OnboardingConfig:
    """Configuration options for onboarding flow execution"""

    skip_profile_creation: bool = False
    custom_user_data: dict[str, Any] | None = None
    timeout_per_step: int = 30
    take_screenshots: bool = False
    screenshot_path: str | None = None
    validate_each_step: bool = True

    # Advanced options
    custom_password: str | None = None
    custom_display_name: str | None = None
    wait_for_complete_loading: bool = True
    verify_main_app: bool = True

    # Seed phrase import options
    use_seed_phrase: bool = False
    seed_phrase: str | None = None
    seed_phrase_autocomplete: bool = False

    # Test context
    test_environment: str = "e2e_test"
    test_metadata: dict[str, Any] = field(default_factory=dict)


class OnboardingFlow:
    """
    Encapsulates the complete onboarding flow with reusable methods.

    This class provides a clean interface for executing onboarding steps
    and can be configured for different test scenarios.
    """

    def __init__(self, driver, config: OnboardingConfig = None, logger=None):
        self.driver = driver
        self.config = config or OnboardingConfig()
        self.logger = logger or get_logger("onboarding_flow")

        if self.config.take_screenshots and not self.config.screenshot_path:
            try:
                resolved_dir = get_config().screenshots_dir
                if resolved_dir:
                    Path(resolved_dir).mkdir(parents=True, exist_ok=True)
                    self.config.screenshot_path = resolved_dir
            except Exception as exc:
                self.logger.debug("Screenshot config unavailable: %s", exc)

        # Initialize page objects
        self.welcome_page = WelcomePage(self.driver)
        self.create_profile_page = CreateProfilePage(self.driver)
        self.seed_phrase_page = SeedPhraseInputPage(self.driver)
        self.password_page = PasswordPage(self.driver)
        self.biometrics_page = BiometricsPage(self.driver)
        self.push_notifications_page = PushNotificationsPage(self.driver)
        self.loading_page = SplashScreen(self.driver)
        self.app = App(self.driver)

        # Track execution state
        self.current_step = "initialization"
        self.start_time = datetime.now()
        self.step_results = {}

        # Generate test user if not provided
        self.test_user = self._create_test_user()

    def _create_test_user(self) -> User:
        """Create a test user with appropriate data for the environment"""

        if self.config.custom_user_data:
            return User.from_test_data(self.config.custom_user_data)

        # Create user with custom overrides
        display_name = (
            self.config.custom_display_name
            or f"E2E_User_{datetime.now().strftime('%H%M%S')}"
        )

        password = self.config.custom_password or DEFAULT_USER_PASSWORD

        profile = UserProfile(
            display_name=display_name,
            bio=f"Created during E2E test at {datetime.now().isoformat()}",
        )

        return User(
            profile=profile,
            password=password,
            environment=self.config.test_environment,
            test_context=self.config.test_metadata,
        )

    def execute_complete_flow(self) -> dict[str, Any]:
        """
        Execute the complete onboarding flow.

        Returns:
            Dict containing execution results and metadata
        """
        flow_type = (
            "seed phrase import"
            if self.config.use_seed_phrase
            else "new profile creation"
        )
        self.logger.info(
            f"🚀 Starting complete onboarding flow execution ({flow_type})"
        )

        try:
            if self._login_existing_profile_if_present():
                self._dismiss_push_notifications()
                # The app resumes the last section it showed, so a test that
                # ended elsewhere leaves the next session off the wallet.
                if not self.app.click_wallet_button():
                    raise AssertionError(
                        "Logged in to the reused profile but could not return to the wallet"
                    )
                if self.config.verify_main_app:
                    self._execute_main_app_verification()
                execution_result = self._build_success_result()
                execution_result["reused_profile"] = True
                execution_result["user_data"] = {"password": self.test_user.password}
                self.logger.warning(
                    "Reused profile: its identity is unknown, only the password is"
                )
                self.logger.info(
                    "✅ Existing profile logged in; onboarding skipped"
                )
                return execution_result
            # Step 1: Welcome Screen
            self._execute_welcome_step()

            if self.config.use_seed_phrase:
                self._execute_seed_phrase_import_step()
            else:
                if not self.config.skip_profile_creation:
                    self._execute_create_profile_step()

            self._execute_password_step()

            self._execute_biometrics_step()

            self._execute_loading_step()

            # Dismiss the post-loading overlays before verifying the main
            # app, so wallet locators aren't obscured by the popup. On
            # landscape the popup reliably blocks wallet detection.
            self._dismiss_push_notifications()

            if self.config.verify_main_app:
                self._execute_main_app_verification()

            execution_result = self._build_success_result()
            self.logger.info(
                f"✅ Complete onboarding flow executed successfully ({flow_type})"
            )
            return execution_result

        except Exception as e:
            error_result = self._build_error_result(e)
            self.logger.error(
                f"❌ Onboarding flow failed at step '{self.current_step}': {e!s}"
            )
            raise OnboardingFlowError(
                f"Onboarding failed at step '{self.current_step}': {e!s}",
                step=self.current_step,
                results=error_result,
            )

    def _login_existing_profile_if_present(self) -> bool:
        """Platforms without an app-data reset (iOS) relaunch into the
        welcome-back screen; log the known test user in instead of failing
        at the welcome step."""
        from pages.onboarding.welcome_back_page import WelcomeBackPage

        if not is_ios(self.driver):
            return False
        self.current_step = "existing_profile_login"
        # A relaunch lands on Welcome, on Welcome back, or straight on the
        # home screen when the app was still unlocked.
        bundle_id = ios_bundle_id(self.driver)
        self.driver.terminate_app(bundle_id)
        self.driver.activate_app(bundle_id)
        self.app.wait_for_condition(
            lambda: len(self.app.driver.find_elements("xpath", "//*")) > 5,
            timeout=10,
            poll_interval=1.0,
        )
        welcome_back = WelcomeBackPage(self.driver)
        if not welcome_back.is_welcome_back_screen_displayed(timeout=5):
            from support.screen_identity import SCREEN_ANCHORS
            home_landmarks = (WalletAccountsLocators.FOOTER_SEND, *SCREEN_ANCHORS.values())
            if any(self.app.is_on_screen(l, timeout=1) for l in home_landmarks):
                self.logger.info("Step 1: app already on the home screen; profile is logged in")
                self.step_results["existing_profile_login"] = {
                    "success": True,
                    "timestamp": datetime.now(),
                    "already_home": True,
                }
                return True
            return False
        self.logger.info("Step 1: Welcome-back screen; logging in the existing profile")
        step_start = datetime.now()
        if not welcome_back.perform_login(self.test_user.password):
            raise AssertionError(
                "Login to the existing profile failed. Its password may no longer "
                "be the default (test_change_password_and_login changes it); "
                "reinstall the app to start from a fresh profile."
            )
        self.step_results["existing_profile_login"] = {
            "success": True,
            "timestamp": datetime.now(),
            "duration": (datetime.now() - step_start).total_seconds(),
        }
        return True

    def _execute_welcome_step(self):
        """Execute welcome screen interaction"""
        self.current_step = "welcome_screen"
        self.logger.info("Step 1: Welcome Screen")

        # Wait for session to be ready before checking for UI
        try:
            init_manager = AppInitializationManager(self.driver)
            init_manager._wait_for_session_ready(timeout=5.0)
        except Exception as exc:
            self.logger.debug("Session readiness check skipped: %s", exc)

        # Best-effort wait for the UI tree to populate before interacting
        self.app.wait_for_condition(
            lambda: len(self.app.driver.find_elements("xpath", "//*")) > 5,
            timeout=10,
            poll_interval=1.0,
        )

        try:
            from support.gestures import Gestures
            Gestures(self.app.driver).activation_tap()
        except Exception:
            self.logger.debug("Initial tap attempt skipped", exc_info=True)

        if self.config.validate_each_step:
            welcome_visible = False
            for attempt in range(3):
                if self.welcome_page.is_screen_displayed(timeout=15):
                    welcome_visible = True
                    break
                if attempt < 2:
                    self.logger.debug(
                        f"Welcome screen not visible yet (attempt {attempt + 1}/3), waiting..."
                    )
                    time.sleep(5)

            assert welcome_visible, (
                "Welcome screen should be displayed"
            )

        assert self.welcome_page.click_create_profile(), (
            "Failed to tap Create profile on the welcome screen"
        )

        self.step_results["welcome_screen"] = {
            "success": True,
            "timestamp": datetime.now(),
        }

        if self.config.take_screenshots:
            self._take_screenshot("welcome_completed")

    def _execute_seed_phrase_import_step(self):
        self.current_step = "seed_phrase_import"
        self.logger.info("Step 2: Seed Phrase Import")

        if self.config.validate_each_step:
            assert self.create_profile_page.is_screen_displayed(), (
                "Create profile screen should be displayed before seed phrase import"
            )

        assert self.create_profile_page.click_use_recovery_phrase(), (
            "Failed to tap Use recovery phrase"
        )

        seed_phrase = self.config.seed_phrase or generate_seed_phrase()
        self.config.seed_phrase = seed_phrase

        seed_page = SeedPhraseInputPage(self.driver, flow_type="create")
        if self.config.validate_each_step:
            assert seed_page.is_screen_displayed(), (
                "Seed phrase input screen should be displayed"
            )

        success = seed_page.import_seed_phrase(seed_phrase)
        assert success, "Should successfully import seed phrase via clipboard"

        self.step_results["seed_phrase_import"] = {
            "success": True,
            "word_count": len(seed_phrase.split()),
            "timestamp": datetime.now(),
        }

        if self.config.take_screenshots:
            self._take_screenshot("seed_phrase_import_completed")

    def _execute_create_profile_step(self):
        self.current_step = "create_profile_screen"
        self.logger.info("Step 2: Create Profile Screen")

        if self.config.validate_each_step:
            assert self.create_profile_page.is_screen_displayed(), (
                "Create profile screen should be displayed"
            )

        assert self.create_profile_page.click_lets_go(), (
            "Failed to tap Let's go on the create-profile screen"
        )

        self.step_results["create_profile_screen"] = {
            "success": True,
            "timestamp": datetime.now(),
        }

        if self.config.take_screenshots:
            self._take_screenshot("profile_created")

    def _execute_password_step(self):
        self.current_step = "password_screen"
        self.logger.info("Step 3: Password Screen")
        step_start = datetime.now()

        if self.config.validate_each_step:
            assert self.password_page.is_screen_displayed(), (
                "Password screen should be displayed"
            )

        success = self.password_page.create_password(self.test_user.password)
        assert success, "Should successfully create password"

        elapsed = (datetime.now() - step_start).total_seconds()
        self.logger.info("Step 3 completed in %.1fs", elapsed)
        self.step_results["password_screen"] = {
            "success": True,
            "password_length": len(self.test_user.password),
            "timestamp": datetime.now(),
        }

        if self.config.take_screenshots:
            self._take_screenshot("password_created")

    def _execute_biometrics_step(self):
        """Dismiss biometrics prompt if it appears after password confirmation."""
        self.current_step = "biometrics_screen"
        self.logger.info("Step 4: Biometrics Screen (dismiss if present)")
        step_start = datetime.now()

        # 15s — Pi/RC1 can take longer than the previous 3s to render.
        self.logger.info("Checking for biometrics prompt (timeout=15s)")
        if self.biometrics_page.is_screen_displayed(timeout=15):
            self.logger.info("Biometrics prompt detected, selecting 'Maybe later'")
            dismissed = self.biometrics_page.select_maybe_later()
            if not dismissed:
                self.logger.error("Failed to dismiss biometrics prompt")
            self.step_results["biometrics_screen"] = {
                "success": dismissed,
                "action": "dismissed" if dismissed else "dismiss_failed",
                "timestamp": datetime.now(),
            }
        else:
            self.logger.info("Biometrics prompt not displayed, skipping")
            self.step_results["biometrics_screen"] = {
                "success": True,
                "action": "not_displayed",
                "timestamp": datetime.now(),
            }

        elapsed = (datetime.now() - step_start).total_seconds()
        self.logger.info("Step 4 completed in %.1fs", elapsed)

        if self.config.take_screenshots:
            self._take_screenshot("biometrics_handled")

    def _execute_loading_step(self):
        """Execute loading screen wait"""
        self.current_step = "loading_screen"
        self.logger.info("Step 5: Loading Screen")
        step_start = datetime.now()

        if self.config.wait_for_complete_loading:
            self.logger.info(
                "Waiting for loading completion (timeout=120s)"
            )
            success = self.loading_page.wait_for_loading_completion(timeout=120)
            elapsed = (datetime.now() - step_start).total_seconds()
            self.logger.info(
                "Loading wait finished in %.1fs (success=%s)", elapsed, success
            )
            assert success, "Should successfully complete loading"

        self.step_results["loading_screen"] = {
            "success": True,
            "timestamp": datetime.now(),
        }

    def _execute_main_app_verification(self):
        """Execute main app verification with multi-locator fallback.

        On portrait phones the wallet's SwipeView lands on centerPanel by
        default (showing the first account's send/receive footer), so
        FOOTER_SEND is the primary signal. ADD_ACCOUNT_BUTTON only
        renders when we happen to land on leftPanel.
        """
        self.current_step = "wallet_verification"
        self.logger.info("Step 7: Wallet Landing Verification")
        step_start = datetime.now()

        wallet_visible = (
            self.app.is_element_visible(
                WalletAccountsLocators.FOOTER_SEND, timeout=10
            )
            or self.app.is_element_visible(
                WalletAccountsLocators.ADD_ACCOUNT_BUTTON, timeout=10
            )
        )

        if not wallet_visible:
            is_portrait = self.app.is_portrait_mode()
            self.logger.error(
                "Wallet not detected after onboarding "
                f"(portrait={is_portrait})"
            )
            self.app.dump_page_source("wallet_verification_failure")

        assert wallet_visible, (
            "Wallet landing screen should be visible after onboarding"
        )

        elapsed = (datetime.now() - step_start).total_seconds()
        self.logger.info("Step 7 completed in %.1fs", elapsed)
        self.step_results["wallet_verification"] = {
            "success": True,
            "timestamp": datetime.now(),
        }

        if self.config.take_screenshots:
            self._take_screenshot("onboarding_completed")

    def _tap_overlay_corner(self, page, object_name: str) -> bool:
        """iOS exposes the education sheet as one accessibility node with no
        children, so its close button cannot be located; tap where it is
        drawn, the sheet's top-right corner."""
        if not is_ios(self.driver):
            return False
        try:
            sheet = page.find_element_safe(overlay_locator(object_name), timeout=2)
            if not sheet:
                return False
            rect = sheet.rect
            x = int(rect["x"] + rect["width"] - 32)
            y = int(rect["y"] + 32)
            self.logger.info("Closing %s by tapping its top-right corner (%s, %s)", object_name, x, y)
            return bool(page.gestures.tap(x, y))
        except Exception as e:
            self.logger.debug("Corner tap on %s failed: %s", object_name, e)
            return False

    def dismiss_post_onboarding_overlays(self, expected: bool = True) -> None:
        """Answer the overlays a new profile gets on top of the main app
        ("Enable notifications", then the navigation hint); they take every
        tap until they are answered.

        For a test that reaches the main app without this flow (a zero
        onboarding profile gets the same overlays). ``expected`` waits for
        them; otherwise only overlays already on screen are answered. Raises
        OnboardingFlowError when one is left on top.
        """
        if not expected and not any(
            self.app.is_element_present(overlay_locator(name))
            for name in (PushNotificationsLocators.DIALOG_ID, NAV_EDUCATION_ID)
        ):
            return
        self._dismiss_push_notifications()

    def _dismiss_push_notifications(self):
        """Dismiss post-onboarding overlays (EnablePushNotificationsPopup +
        NavigationEducationDialog) that block the UI after the wallet
        landing screen. Treated as expected primary-path; the previous 5s
        timeout missed the popup and downstream drawer-open broke.
        """
        self.current_step = "push_notifications"
        self.logger.info("Step 6: Post-onboarding overlays (push-notifications + nav-edu)")
        step_start = datetime.now()

        actions: list[str] = []

        from pages.base_page import BasePage as _BasePage

        overlay_page = _BasePage(self.driver)
        nav_edu_close = (
            "xpath",
            f"//*[contains(@resource-id,'{NAV_EDUCATION_ID}') or contains(@name,'{NAV_EDUCATION_ID}')]"
            "//*[contains(@resource-id,'headerActionsCloseButton') or contains(@name,'headerActionsCloseButton')]",
        )

        # On iOS the popup shows at once or not at all (absent on a reused
        # iPhone profile, within ~1 s on a fresh simulator install).
        push_timeout = 3 if is_ios(self.driver) else 30
        if not self.push_notifications_page.is_screen_displayed(timeout=push_timeout):
            self.logger.warning(
                f"Push notifications dialog did not appear within {push_timeout}s"
            )

        overlay_actions, error = dismiss_stacked_overlays(
            overlay_page,
            [
                (
                    "push_notifications",
                    PushNotificationsLocators.DIALOG_ID,
                    self.push_notifications_page.select_maybe_later,
                ),
                (
                    "nav_education",
                    NAV_EDUCATION_ID,
                    lambda: (
                        (
                            overlay_page.try_click(nav_edu_close, timeout=5)
                            or self._tap_overlay_corner(overlay_page, NAV_EDUCATION_ID)
                        )
                        and overlay_page.wait_for_invisibility(
                            overlay_locator(NAV_EDUCATION_ID), timeout=5
                        )
                    ),
                ),
            ],
        )
        actions.extend(overlay_actions or ["no_overlays_displayed"])
        if error:
            self.logger.error(error)
            self.step_results["push_notifications"] = {
                "success": False,
                "action": ",".join(actions),
                "timestamp": datetime.now(),
            }
            raise OnboardingFlowError(error)

        self.step_results["push_notifications"] = {
            "success": True,
            "action": ",".join(actions),
            "timestamp": datetime.now(),
        }

        elapsed = (datetime.now() - step_start).total_seconds()
        self.logger.info("Step 6 completed in %.1fs (actions=%s)", elapsed, ",".join(actions))

        if self.config.take_screenshots:
            self._take_screenshot("push_notifications_handled")

    def _take_screenshot(self, name: str):
        """Take screenshot during flow execution"""
        try:
            base_dir = self.config.screenshot_path
            if not base_dir:
                base_dir = get_config().screenshots_dir
        except Exception as exc:
            self.logger.debug("Screenshot dir config failed: %s", exc)
            base_dir = None

        if base_dir:
            try:
                Path(base_dir).mkdir(parents=True, exist_ok=True)
                timestamp = datetime.now().strftime("%H%M%S")
                screenshot_name = f"{name}_{timestamp}.png"
                screenshot_path = Path(base_dir) / screenshot_name
                self.driver.save_screenshot(str(screenshot_path))
                self.logger.debug(f"📷 Screenshot saved: {screenshot_path}")
            except Exception as e:
                self.logger.warning(f"⚠️ Failed to take screenshot '{name}': {e}")

    def _build_success_result(self) -> dict[str, Any]:
        """Build success result dictionary"""
        end_time = datetime.now()
        duration = (end_time - self.start_time).total_seconds()

        return {
            "success": True,
            "user_data": self.test_user.to_test_data(),
            "execution_time_seconds": duration,
            "steps_completed": list(self.step_results.keys()),
            "step_results": self.step_results,
            "config": self.config,
            "start_time": self.start_time.isoformat(),
            "end_time": end_time.isoformat(),
        }

    def _build_error_result(self, error: Exception) -> dict[str, Any]:
        """Build error result dictionary"""
        end_time = datetime.now()
        duration = (end_time - self.start_time).total_seconds()

        return {
            "success": False,
            "error": str(error),
            "failed_step": self.current_step,
            "execution_time_seconds": duration,
            "steps_completed": list(self.step_results.keys()),
            "step_results": self.step_results,
            "config": self.config,
            "start_time": self.start_time.isoformat(),
            "end_time": end_time.isoformat(),
        }




class OnboardingFlowError(Exception):
    """Custom exception for onboarding flow failures"""

    def __init__(self, message: str, step: str = None, results: dict[str, Any] = None):
        super().__init__(message)
        self.step = step
        self.results = results


# Pytest Fixtures


@pytest.fixture(scope="function")
def onboarding_config():
    """Default onboarding configuration fixture"""
    return OnboardingConfig()


@pytest.fixture(scope="function")
def custom_onboarding_config():
    """Factory fixture for creating custom onboarding configurations"""

    def _create_config(**kwargs) -> OnboardingConfig:
        return OnboardingConfig(**kwargs)

    return _create_config


@pytest.fixture(scope="function")
def onboarding_flow_factory(test_environment):
    """
    Factory fixture for creating OnboardingFlow instances with custom configuration.

    This fixture provides more control for tests that need to customize the onboarding process.

    Usage:
        def test_custom_onboarding(onboarding_flow_factory):
            config = OnboardingConfig(custom_display_name="CustomUser")
            flow = onboarding_flow_factory(config)
            result = flow.execute_complete_flow()
    """

    def _create_flow(config: OnboardingConfig, driver=None) -> OnboardingFlow:
        if driver is None:
            from core import SessionManager

            session_manager = SessionManager(test_environment)
            driver = session_manager.get_driver()

        logger = get_logger("onboarding_flow_factory")
        return OnboardingFlow(driver, config, logger)

    return _create_flow


# Additional fixtures for better integration with existing patterns


@pytest.fixture(scope="function")
def user_account():
    """
    User account fixture similar to e2e pattern for consistency.

    Creates user account data compatible with existing framework patterns.
    """
    from datetime import datetime

    from models.user_model import User, UserProfile

    # Create consistent user account similar to e2e pattern
    profile = UserProfile(
        display_name=f"E2EUser_{datetime.now().strftime('%H%M%S')}",
        bio="E2E test user created by fixture",
    )

    return User(profile=profile, password=DEFAULT_USER_PASSWORD, environment="e2e_test")


# Seed Phrase Generation Fixtures


@pytest.fixture(scope="function")
def generated_seed_phrase():
    """Generate a random seed phrase for testing.

    Returns:
        A valid BIP39 seed phrase (12, 18, or 24 words).
    """
    return generate_seed_phrase()


@pytest.fixture(scope="function")
def generated_12_word_seed_phrase():
    """Generate a 12-word seed phrase for testing.

    Returns:
        A valid 12-word BIP39 seed phrase.
    """
    return generate_seed_phrase(12)


@pytest.fixture(scope="function")
def generated_24_word_seed_phrase():
    """Generate a 24-word seed phrase for testing.

    Returns:
        A valid 24-word BIP39 seed phrase.
    """
    return generate_seed_phrase(24)


@pytest.fixture(scope="function")
def onboarding_config_with_seed_phrase(generated_seed_phrase):
    """Create onboarding config that uses a generated seed phrase.

    Args:
        generated_seed_phrase: Automatically injected seed phrase fixture.

    Returns:
        OnboardingConfig configured for seed phrase import.
    """
    return OnboardingConfig(
        use_seed_phrase=True,
        seed_phrase=generated_seed_phrase,
        seed_phrase_autocomplete=False,
        validate_each_step=True,
        take_screenshots=False,
    )
