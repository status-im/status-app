import pytest
from allure_commons._allure import step

from constants.browser import (
    MetaMaskTestDapp,
    MetaMaskTestDappButton,
    metamask_test_dapp_accounts_include,
)
from gui.components.wallet.dapps_workflow import DappsWorkflow
from helpers.wallet_helper import get_status_account_address

pytestmark = [pytest.mark.browser, pytest.mark.timeout(400)]


def test_wallet_account_stays_on_test_dapp_after_reload(main_screen):
    address = get_status_account_address(main_screen)
    accounts_show = metamask_test_dapp_accounts_include(address)

    browser = main_screen.left_panel.open_browser()
    browser.open_url(MetaMaskTestDapp.URL.value)
    browser.wait_for_title(MetaMaskTestDapp.TITLE.value)

    with step('Use Status, connect, and approve'):
        browser.click_page_button(MetaMaskTestDappButton.USE_STATUS.value)
        browser.click_page_button(MetaMaskTestDappButton.CONNECT.value)
        DappsWorkflow().approve_connection()
        browser.wait_page(accounts_show, 'true')

    with step('Reload and check the account is still there'):
        browser.reload()
        browser.wait_for_title(MetaMaskTestDapp.TITLE.value)
        browser.wait_page(accounts_show, 'true')