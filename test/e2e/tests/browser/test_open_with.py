"""A file handed to a running Status opens in a browser tab."""
import pytest
from allure_commons._allure import step

import configs
from configs.system import get_platform
from constants.open_with import FILE_NAME_TO_ESCAPE
from driver.aut import AUT
from gui.main_window import MainWindow
from helpers.open_with_helper import (
    open_via_file_manager, open_via_running_instance, open_with_status, sample_file)

pytestmark = [pytest.mark.browser]


def _assert_file_tab(main_screen: MainWindow, name: str) -> None:
    browser = main_screen.left_panel.open_browser()
    browser.wait_for_title(name, configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
    browser.wait_for_address(name, configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
    assert browser.tab_title == name
    assert browser.address_field.text == name
    assert not browser.open_failed_text.exists


@pytest.mark.skipif(get_platform() != 'Darwin', reason='"Open With" through LaunchServices')
def test_open_with_opens_the_file_in_a_browser_tab(main_screen: MainWindow, tmp_path):
    pdf = sample_file(tmp_path)

    with step('Open the file with Status the way Finder does'):
        open_with_status(pdf)

    with step('The browser shows that file'):
        _assert_file_tab(main_screen, pdf.name)


@pytest.mark.skipif(
    get_platform() == 'Darwin',
    reason='macOS delivers the file through LaunchServices',
)
def test_second_instance_opens_the_file_in_a_browser_tab(
        aut: AUT, main_screen: MainWindow, tmp_path):
    pdf = sample_file(tmp_path)

    with step('Hand the file to the running application'):
        open_via_running_instance(aut, pdf)

    with step('The browser shows that file'):
        _assert_file_tab(main_screen, pdf.name)


@pytest.mark.skipif(
    get_platform() == 'Darwin',
    reason='"Open With" passes a path on Linux (.desktop entry) and Windows (open command)',
)
def test_file_manager_opens_the_file_in_a_browser_tab(
        aut: AUT, main_screen: MainWindow, tmp_path):
    pdf = sample_file(tmp_path, FILE_NAME_TO_ESCAPE)

    with step('Hand the file over the way a file manager does'):
        open_via_file_manager(aut, pdf)

    with step('The browser shows that file'):
        _assert_file_tab(main_screen, pdf.name)
