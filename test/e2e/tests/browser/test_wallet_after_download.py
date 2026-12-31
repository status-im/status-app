"""The in-app wallet still answers after a download that leaves the page in place."""
import pytest
from allure_commons._allure import step

from gui.components.wallet.dapps_workflow import DappsWorkflow
from helpers.wallet_helper import sign_with_password

pytestmark = [pytest.mark.browser]

_PAGE = 'sign_after_download.html'


def test_personal_sign_still_works_after_a_download(main_screen, user_account, browser_pages):
    page = f'{browser_pages.origin}/{_PAGE}'
    browser = main_screen.left_panel.open_browser()
    browser.open_url(page)
    browser.wait_for_title('E2E Sign After Download')

    with step('Connect, then sign after the download has started'):
        dapps = DappsWorkflow()
        dapps.approve_connection_and_close()
        browser.download_pill.wait_until_appears()
        assert _PAGE in browser.address_field.text, (
            f'Page navigated away after the download; address={browser.address_field.text!r}'
        )
        dapps.approve_sign_request()
        sign_with_password(user_account)

    browser.wait_for_title('signed:0x', startswith=True)
    assert _PAGE in browser.address_field.text, (
        f'Page navigated away after the signature; address={browser.address_field.text!r}'
    )
