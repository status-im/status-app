import subprocess

import allure

import configs
import driver
from configs.system import get_platform
from configs.timeouts import APP_LOAD_TIMEOUT_MSEC
from driver.aut import AUT
from gui.components.changes_detected_popup import ChangesDetectedToastMessage
from gui.main_window import MainWindow

_QUIT_SHORTCUT_TIMEOUT_MSEC = 5_000


@allure.step('Launch AUT with a fresh data directory (new device)')
def launch_fresh_aut(keycard_simulator=None):
    fresh_aut = AUT()
    fresh_aut.launch()
    main_window = MainWindow().wait_until_appears().prepare()
    if keycard_simulator is not None:
        keycard_simulator.rebind_app_window(main_window)
        keycard_simulator.wait_until_appears(
            configs.timeouts.APP_LOAD_TIMEOUT_MSEC
        ).start_simulator()
    return fresh_aut, main_window


def _save_settings_if_dirty() -> None:
    toast = ChangesDetectedToastMessage()
    if toast.save_button.is_visible:
        toast.save_changes()


def _quit_via_macos_cmd_q(aut: AUT) -> None:
    assert aut.pid, 'AUT pid is required to send Cmd+Q on macOS'
    script = (
        'tell application "System Events"\n'
        f'  set frontmost of (first process whose unix id is {int(aut.pid)}) to true\n'
        '  keystroke "q" using command down\n'
        'end tell'
    )
    result = subprocess.run(
        ['osascript', '-e', script],
        capture_output=True,
        text=True,
        timeout=30,
    )
    if result.returncode:
        detail = (result.stderr or result.stdout).strip() or f'exit {result.returncode}'
        raise RuntimeError(f'osascript Cmd+Q failed: {detail}')


def _session_stopped(aut: AUT) -> bool:
    return aut.session is None or not aut.session.is_running


@allure.step('Close the main window')
def close_main_window(main_window):
    _save_settings_if_dirty()
    window = main_window.object
    window.close()
    return window


@allure.step('Quit the application with StandardKey.Quit')
def quit_app(main_window, aut):
    assert aut.session is not None and aut.session.is_running, 'AUT is not running before the quit shortcut'
    _save_settings_if_dirty()
    main_window.set_focus()
    if get_platform() == 'Darwin':
        try:
            _quit_via_macos_cmd_q(aut)
        except RuntimeError:
            pass
        if not driver.wait_until(lambda: _session_stopped(aut), _QUIT_SHORTCUT_TIMEOUT_MSEC):
            # Synthetic Qt keys do not hit spontaneous QEvent::Quit on macOS (see main.qml).
            main_window.object._eval('quitApp()')
    else:
        try:
            driver.type_text(main_window.object, '<Ctrl+q>')
        except RuntimeError:
            if aut.session is not None and aut.session.is_running:
                raise
    assert aut.session is not None
    assert driver.wait_until(lambda: _session_stopped(aut), APP_LOAD_TIMEOUT_MSEC), (
        'Application did not quit after the quit shortcut'
    )