import json
from enum import Enum


class BrowserJsBridge(Enum):
    RESULT_TITLE_PREFIX = 'status-e2e='


class MetaMaskTestDapp(Enum):
    URL = 'https://metamask.github.io/test-dapp/'
    TITLE = 'E2E Test Dapp'
    ACCOUNTS_ELEMENT = 'accounts'


class MetaMaskTestDappButton(Enum):
    USE_STATUS = 'Use Status'
    CONNECT = 'Connect'


class LocalBrowserSignPage(Enum):
    TITLE = 'E2E Sign'


class DappConnectModalButton(Enum):
    CONNECT = 'Connect'
    CLOSE = 'Close'


def metamask_test_dapp_accounts_include(address: str) -> str:
    element_id = MetaMaskTestDapp.ACCOUNTS_ELEMENT.value
    return (
        f'(document.getElementById({json.dumps(element_id)})?.innerText || "")'
        f'.toLowerCase().includes({json.dumps(address.lower())})'
    )