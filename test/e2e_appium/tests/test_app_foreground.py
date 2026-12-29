"""Device-free checks for Status foreground, crashes, loading, and wiring."""

import time
import types
from unittest.mock import MagicMock

import pytest

import support.peer_chat_state as peer_chat_state
from fixtures.onboarding_fixture import OnboardingFlow
from pages.messaging.message_context_menu_page import MessageContextMenuPage
from pages.onboarding.loading_page import SplashScreen
from pages.onboarding.welcome_page import WelcomePage
from support.peer_chat_state import ensure_peer_chat_visible

from support.android_logcat import (
    clear_logcat_cache,
    fetch_logcat_entries,
    keep_logcat_entry,
    status_crash_reason,
)
from support.app_foreground import (
    STATUS_LEFT_FOREGROUND,
    app_tree_closed,
    foreground_package,
    restore_status,
    status_in_front,
    status_unavailable_reason,
)

pytestmark = [pytest.mark.gate, pytest.mark.component]

STATUS = "app.status.mobile.pr"
LAUNCHER = "com.google.android.apps.nexuslauncher"

CLOSED_TREE = (
    "<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>"
    f'<hierarchy rotation="0">'
    f'<android.widget.FrameLayout package="{STATUS}" resource-id="android:id/content" />'
    f"</hierarchy>"
)
OPEN_TREE = (
    "<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>"
    f'<hierarchy rotation="0">'
    f'<android.widget.FrameLayout package="{STATUS}" resource-id="android:id/content">'
    f'<android.view.View package="{STATUS}" resource-id="QGuiApplication.mainWindow" />'
    f"</android.widget.FrameLayout></hierarchy>"
)
LAUNCHER_TREE = (
    "<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>"
    f'<hierarchy rotation="0">'
    f'<android.widget.FrameLayout package="{LAUNCHER}" resource-id="android:id/content" />'
    f"</hierarchy>"
)


class _Driver:
    def __init__(
        self,
        package=STATUS,
        source=OPEN_TREE,
        platform="android",
        logcat=None,
    ):
        self.capabilities = {
            "platformName": platform,
            "appPackage": STATUS,
        }
        self.current_package = package
        self.page_source = source
        self.activated = []
        self._logcat = list(logcat or [])
        self.log_types = ["logcat"]

    def activate_app(self, package):
        self.activated.append(package)
        self.current_package = package
        if self.page_source == LAUNCHER_TREE:
            self.page_source = CLOSED_TREE

    def get_log(self, log_type):
        if log_type != "logcat":
            return []
        entries = self._logcat
        self._logcat = []
        return entries

    def get_window_size(self):
        return {"width": 1080, "height": 2400}


@pytest.fixture(autouse=True)
def _clear_logcat():
    clear_logcat_cache()
    yield
    clear_logcat_cache()


def test_status_in_front_when_package_matches():
    assert status_in_front(_Driver()) is True
    assert foreground_package(_Driver()) == STATUS


def test_status_not_in_front_on_the_launcher():
    driver = _Driver(package=LAUNCHER, source=LAUNCHER_TREE)
    assert status_in_front(driver) is False
    assert foreground_package(driver) == LAUNCHER


def test_ios_is_always_in_front():
    driver = _Driver(platform="ios", package=LAUNCHER)
    assert status_in_front(driver) is True
    assert app_tree_closed(driver) is False


def test_empty_status_tree_is_closed():
    assert app_tree_closed(_Driver(source=CLOSED_TREE)) is True


def test_open_status_tree_is_not_closed():
    assert app_tree_closed(_Driver(source=OPEN_TREE)) is False


def test_launcher_tree_is_not_a_closed_status_tree():
    driver = _Driver(package=LAUNCHER, source=LAUNCHER_TREE)
    assert app_tree_closed(driver) is False


def test_restore_activates_status_from_the_launcher(monkeypatch):
    driver = _Driver(package=LAUNCHER, source=LAUNCHER_TREE)
    taps = []

    def wake_tree():
        driver.page_source = OPEN_TREE
        taps.append(True)
        return True

    monkeypatch.setattr("support.app_foreground.Gestures.activation_tap", lambda self: wake_tree())
    monkeypatch.setattr("support.app_foreground.time.sleep", lambda _s: None)
    assert restore_status(driver) is True
    assert driver.activated == [STATUS]
    assert taps == [True]
    assert status_in_front(driver) is True


def test_restore_wakes_a_closed_tree_without_activating(monkeypatch):
    driver = _Driver(source=CLOSED_TREE)
    taps = []

    def wake_tree():
        driver.page_source = OPEN_TREE
        taps.append(True)
        return True

    monkeypatch.setattr("support.app_foreground.Gestures.activation_tap", lambda self: wake_tree())
    monkeypatch.setattr("support.app_foreground.time.sleep", lambda _s: None)
    assert restore_status(driver) is True
    assert driver.activated == []
    assert taps == [True]


def test_restore_does_not_press_back(monkeypatch):
    driver = _Driver(package=LAUNCHER, source=LAUNCHER_TREE)
    driver.back = lambda: (_ for _ in ()).throw(AssertionError("BACK must not be sent"))
    monkeypatch.setattr("support.app_foreground.Gestures.activation_tap", lambda self: True)
    monkeypatch.setattr("support.app_foreground.time.sleep", lambda _s: None)
    assert restore_status(driver) is True


def test_logcat_filter_drops_qt_a11y_empty_descriptions():
    noisy = {"message": "W/Qt A11Y (1): AccessibilityNodeInfo with empty contentDescription: -1"}
    crash = {"message": "E/libsigchain(1): reverting to SIG_DFL handler for signal 11"}
    assert keep_logcat_entry(noisy) is False
    assert keep_logcat_entry(crash) is True


def test_crash_reason_names_the_fatal_signal_and_qml_warnings():
    driver = _Driver(
        logcat=[
            {"message": 'WRN StatusMenuItem.qml:34 "QML QtObject: Cannot find member data"'},
            {"message": "E/libsigchain(5602): reverting to SIG_DFL handler for signal 11"},
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
        ]
    )
    reason = status_crash_reason(driver)
    assert reason is not None
    assert "signal 11" in reason
    assert "has died" in reason
    assert "Cannot find member data" in reason


def test_crash_reason_matches_a_fatal_signal_other_than_11():
    driver = _Driver(
        logcat=[
            {
                "message": (
                    "F/libc: Fatal signal 6 (SIGABRT), code -1 (SI_QUEUE), "
                    "pid 5602, name app.status.mobile.pr"
                )
            },
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
        ]
    )
    reason = status_crash_reason(driver)
    assert reason is not None
    assert "signal 6" in reason
    assert "SIGABRT" in reason


def test_crash_reason_ignores_unrelated_fatal_signal():
    driver = _Driver(
        logcat=[
            {"message": "F/libc: Fatal signal 11 (SIGSEGV), code 1, fault addr 0x0 in tid 1, pid 9999"},
            {"message": "I/ActivityManager: Process com.other.app (pid 9999) has died: fg TOP"},
        ]
    )
    assert status_crash_reason(driver) is None


def test_crash_reason_ignores_death_only_while_status_is_in_front():
    driver = _Driver(
        logcat=[
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 1111) has died: fg TOP"},
        ]
    )
    assert status_crash_reason(driver) is None


def test_crash_reason_ignores_death_of_an_older_status_pid():
    driver = _Driver(
        logcat=[
            {"message": "I/ActivityManager: Start proc 1111:app.status.mobile.pr/u0a1 for next-top-activity"},
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 1111) has died: fg TOP"},
            {"message": "I/ActivityManager: Start proc 5602:app.status.mobile.pr/u0a1 for next-top-activity"},
        ]
    )
    assert status_crash_reason(driver) is None


def test_crash_reason_ignores_a_longer_package_name():
    driver = _Driver(
        logcat=[
            {
                "message": (
                    "F/libc: Fatal signal 11 (SIGSEGV), code 1, "
                    "pid 9999, name app.status.mobile.pr.other"
                )
            },
            {
                "message": (
                    "I/ActivityManager: Process app.status.mobile.pr.other "
                    "(pid 9999) has died: fg TOP"
                )
            },
        ]
    )
    assert status_crash_reason(driver) is None


def test_logcat_cache_does_not_leak_across_drivers():
    first = _Driver(
        logcat=[
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
        ]
    )
    fetch_logcat_entries(first)
    second = _Driver(logcat=[])
    assert status_crash_reason(second) is None


def test_crash_reason_is_none_without_a_crash():
    driver = _Driver(logcat=[{"message": "I/Qt: Qt platform plugin started"}])
    assert status_crash_reason(driver) is None


def test_unavailable_reason_prefers_crash_over_launcher():
    driver = _Driver(
        package=LAUNCHER,
        source=LAUNCHER_TREE,
        logcat=[
            {"message": "E/libsigchain(5602): reverting to SIG_DFL handler for signal 11"},
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
        ],
    )
    reason = status_unavailable_reason(driver)
    assert reason is not None
    assert "signal 11" in reason
    assert "has died" in reason


def test_unavailable_reason_names_the_foreign_package():
    driver = _Driver(package=LAUNCHER, source=LAUNCHER_TREE)
    reason = status_unavailable_reason(driver)
    assert reason == f"{STATUS_LEFT_FOREGROUND} (current_package={LAUNCHER})"


def test_logcat_fetch_keeps_entries_after_the_buffer_is_consumed():
    driver = _Driver(logcat=[{"message": "carry-forward"}])
    first = fetch_logcat_entries(driver)
    second = fetch_logcat_entries(driver)
    assert first == second
    assert first[0]["message"] == "carry-forward"


def _magic_driver(package=STATUS, logcat=None):
    driver = MagicMock()
    driver.capabilities = {"platformName": "android", "appPackage": STATUS}
    driver.current_package = package
    driver.log_types = ["logcat"]
    driver.get_log.return_value = list(logcat or [])
    driver.get_window_size.return_value = {"width": 1080, "height": 2400}
    return driver


def _onboarding_flow(package=STATUS, logcat=None):
    flow = OnboardingFlow.__new__(OnboardingFlow)
    flow.driver = _magic_driver(package, logcat)
    flow.logger = MagicMock()
    flow.app = MagicMock()
    flow.current_step = "initialization"
    flow.step_results = {}
    flow.config = MagicMock(take_screenshots=False)
    return flow


def test_loading_succeeds_when_status_is_in_front(monkeypatch):
    splash = SplashScreen(_magic_driver())
    monkeypatch.setattr(
        "pages.onboarding.loading_page.WebDriverWait",
        lambda driver, timeout: MagicMock(until=lambda *_a, **_k: True),
    )
    assert splash.wait_for_loading_completion(timeout=1) is True


def test_loading_fails_when_the_launcher_is_in_front(monkeypatch):
    splash = SplashScreen(_magic_driver(package=LAUNCHER))
    monkeypatch.setattr(
        "pages.onboarding.loading_page.WebDriverWait",
        lambda driver, timeout: MagicMock(until=lambda *_a, **_k: True),
    )
    assert splash.wait_for_loading_completion(timeout=1) is False


def test_welcome_reach_fails_immediately_when_status_left(monkeypatch):
    page = WelcomePage(_magic_driver(package=LAUNCHER))
    monkeypatch.setattr(page, "dump_page_source", lambda *_a, **_k: None)
    started = time.monotonic()
    assert page.reach(timeout=30) is None
    assert page.reach_failure == f"{STATUS_LEFT_FOREGROUND} (current_package={LAUNCHER})"
    assert time.monotonic() - started < 2.0


def test_welcome_reach_fails_immediately_when_status_crashes(monkeypatch):
    page = WelcomePage(
        _magic_driver(
            logcat=[
                {"message": "E/libsigchain(5602): reverting to SIG_DFL handler for signal 11"},
                {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
            ]
        )
    )
    monkeypatch.setattr(page, "dump_page_source", lambda *_a, **_k: None)
    started = time.monotonic()
    assert page.reach(timeout=30) is None
    assert "Status crashed" in page.reach_failure
    assert "has died" in page.reach_failure
    assert time.monotonic() - started < 2.0


def test_loading_fails_when_logcat_shows_a_fatal_signal(monkeypatch):
    splash = SplashScreen(
        _magic_driver(
            logcat=[
                {"message": "E/libsigchain(5602): reverting to SIG_DFL handler for signal 11"},
                {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
            ]
        )
    )
    monkeypatch.setattr(
        "pages.onboarding.loading_page.WebDriverWait",
        lambda driver, timeout: MagicMock(until=lambda *_a, **_k: True),
    )
    assert splash.wait_for_loading_completion(timeout=1) is False


def test_messages_verification_fails_immediately_when_status_left(monkeypatch):
    flow = _onboarding_flow(package=LAUNCHER)
    loaded = []
    monkeypatch.setattr(
        "fixtures.onboarding_fixture.ChatPage",
        lambda driver: MagicMock(
            is_loaded=lambda timeout=15, **_k: loaded.append(timeout) or False
        ),
    )
    with pytest.raises(AssertionError, match="Status left the foreground"):
        flow._execute_main_app_verification()
    assert loaded == []


def test_messages_verification_fails_immediately_on_a_fatal_signal(monkeypatch):
    flow = _onboarding_flow(
        logcat=[
            {
                "message": (
                    "F/libc: Fatal signal 6 (SIGABRT), code -1 (SI_QUEUE), "
                    "pid 5602, name app.status.mobile.pr"
                )
            },
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
        ]
    )
    loaded = []
    monkeypatch.setattr(
        "fixtures.onboarding_fixture.ChatPage",
        lambda driver: MagicMock(
            is_loaded=lambda timeout=15, **_k: loaded.append(timeout) or False
        ),
    )
    with pytest.raises(AssertionError, match="signal 6"):
        flow._execute_main_app_verification()
    assert loaded == []


def test_messages_verification_fails_when_status_leaves_during_load(monkeypatch):
    flow = _onboarding_flow()
    calls = []

    class _ChatPage:
        def __init__(self, driver):
            self.driver = driver

        def is_loaded(self, timeout=15, while_alive=None):
            calls.append(timeout)
            self.driver.current_package = LAUNCHER
            if while_alive:
                while_alive()
            return False

    monkeypatch.setattr("fixtures.onboarding_fixture.ChatPage", _ChatPage)
    with pytest.raises(AssertionError, match="Status left the foreground"):
        flow._execute_main_app_verification()
    assert calls == [15]


def test_messages_verification_lets_chat_page_reach_the_list(monkeypatch):
    flow = _onboarding_flow()
    seen = []
    monkeypatch.setattr(
        "fixtures.onboarding_fixture.ChatPage",
        lambda driver: MagicMock(
            is_loaded=lambda timeout=15, **_k: seen.append(timeout) or True
        ),
    )
    flow._execute_main_app_verification()
    assert seen == [15]


def test_biometrics_wait_aborts_when_status_crashes():
    flow = _onboarding_flow(
        logcat=[
            {"message": "E/libsigchain(5602): reverting to SIG_DFL handler for signal 11"},
            {"message": "I/ActivityManager: Process app.status.mobile.pr (pid 5602) has died: fg TOP"},
        ]
    )
    flow.biometrics_page = MagicMock()
    flow.biometrics_page.is_screen_displayed.return_value = False
    with pytest.raises(AssertionError, match="has died"):
        flow._execute_biometrics_step()
    flow.biometrics_page.is_screen_displayed.assert_not_called()


def test_menu_dismiss_fails_when_back_leaves_status(monkeypatch):
    driver = _magic_driver()
    page = MessageContextMenuPage(driver)
    page.is_displayed = lambda timeout=2: True
    page.wait_until_hidden = lambda timeout=5: True

    def back():
        page.driver.current_package = LAUNCHER

    page.driver.back = back
    monkeypatch.setattr(
        "pages.messaging.message_context_menu_page.status_in_front",
        lambda drv: drv.current_package == STATUS,
    )
    monkeypatch.setattr(
        "pages.messaging.message_context_menu_page.foreground_package",
        lambda drv: drv.current_package,
    )
    assert page.dismiss() is False


def test_menu_dismiss_succeeds_when_status_stays_in_front(monkeypatch):
    page = MessageContextMenuPage(_magic_driver())
    page.is_displayed = lambda timeout=2: True
    page.wait_until_hidden = lambda timeout=5: True
    page.driver.back = lambda: None
    monkeypatch.setattr(
        "pages.messaging.message_context_menu_page.status_in_front",
        lambda drv: drv.current_package == STATUS,
    )
    assert page.dismiss() is True


def test_ensure_peer_chat_visible_restores_status_first(monkeypatch):
    order = []
    driver = object()
    device = types.SimpleNamespace(driver=driver)
    peer = types.SimpleNamespace(
        display_name="peer", alias="abcd", chat_key="zzzz", public_key="pk"
    )
    monkeypatch.setattr(
        peer_chat_state,
        "restore_status",
        lambda drv: order.append(("restore", drv)) or True,
    )

    class FakeChat:
        def __init__(self, drv):
            order.append(("chat", drv))

        def wait_for_message_input(self, timeout=2):
            return True

    monkeypatch.setattr(peer_chat_state, "ChatPage", FakeChat)
    monkeypatch.setattr(
        peer_chat_state, "_composer_ready", lambda chat, prompt_timeout=1: chat
    )
    result = ensure_peer_chat_visible(device, peer)
    assert isinstance(result, FakeChat)
    assert order[0] == ("restore", driver)
    assert order[1][0] == "chat"
