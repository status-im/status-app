import json
import logging

import allure

import configs
import driver
from constants.browser import BrowserJsBridge
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.elements.text_edit import TextEdit
from gui.objects_map import browser_names

LOG = logging.getLogger(__name__)

_WEBVIEW = {'container': browser_names.browserLayout, 'type': 'WebEngineView'}


def _button_js(label: str) -> str:
    quoted = json.dumps(label.lower())
    return (
        '[...document.querySelectorAll("button")]'
        f'.find(b => (b.textContent || "").trim().toLowerCase() === {quoted})'
    )


class BrowserScreen(QObject):

    def __init__(self):
        super().__init__(browser_names.browserLayout)
        self.address_field = TextEdit(browser_names.browserAddressField)
        self.new_tab_button = Button(browser_names.browserNewTabButton)
        self.open_failed_text = QObject(browser_names.browserOpenFailedText)

    @property
    def tab_title(self) -> str:
        return str(self.object.currentTitle)

    @allure.step('Open {url} in the browser address bar')
    def open_url(self, url: str) -> 'BrowserScreen':
        self.new_tab_button.click()
        driver.wait_until(lambda: self.address_field.text == '', configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
        self.address_field.click()
        self.address_field.text = url
        driver.type_text(self.address_field.object, '<Return>')
        LOG.info('Browser address submitted: %s', url)
        return self

    @allure.step('Wait until the current tab title matches {title}')
    def wait_for_title(
            self,
            title: str,
            timeout_msec: int = configs.timeouts.BROWSER_PAGE_LOAD_TIMEOUT_MSEC,
            *,
            startswith: bool = False,
    ) -> None:
        def matches() -> bool:
            current = self.tab_title
            return current.startswith(title) if startswith else current == title

        # Stops waiting as soon as the page's render process is gone.
        driver.wait_until(lambda: matches() or driver.exists(browser_names.browserCrashedPage), timeout_msec)
        assert not driver.exists(browser_names.browserCrashedPage), (
            f'The page render process died while waiting for title {title!r}'
        )
        assert matches(), (
            f'Browser tab title did not match {title!r}; last title={self.tab_title!r}'
        )

    @allure.step('Wait until the address field shows {text}')
    def wait_for_address(
            self,
            text: str,
            timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
    ) -> None:
        assert driver.wait_until(
            lambda: self.address_field.text == text, timeout_msec), (
            f'Browser address field did not match {text!r}; '
            f'last={self.address_field.text!r}'
        )

    def _web_view(self):
        views = [v for v in driver.find_all(_WEBVIEW) if getattr(v, 'visible', False)]
        assert views, 'No visible WebEngineView in the browser'
        return views[-1]

    @allure.step('Reload the current browser tab')
    def reload(self) -> 'BrowserScreen':
        self._web_view().reload()
        return self

    def _eval_page(self, expression: str, timeout_msec: int) -> str:
        mark = BrowserJsBridge.RESULT_TITLE_PREFIX.value
        self._web_view().runJavaScript(
            f'document.title = {json.dumps(mark)} + String({expression})'
        )

        def ready() -> bool:
            return self.tab_title.startswith(mark)

        assert driver.wait_until(ready, timeout_msec), (
            f'Page did not evaluate {expression!r}; title={self.tab_title!r}'
        )
        return self.tab_title[len(mark):]

    @allure.step('Wait until the page evaluates to {expected}')
    def wait_page(
            self,
            expression: str,
            expected: str,
            timeout_msec: int = configs.timeouts.BROWSER_PAGE_LOAD_TIMEOUT_MSEC,
    ) -> None:
        last = None

        def matches() -> bool:
            nonlocal last
            try:
                last = self._eval_page(expression, configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
            except AssertionError:
                return False
            return last == expected

        assert driver.wait_until(matches, timeout_msec), (
            f'Page value {last!r} != {expected!r}'
        )

    @allure.step('Click the page button {text}')
    def click_page_button(
            self,
            text: str,
            timeout_msec: int = configs.timeouts.BROWSER_PAGE_LOAD_TIMEOUT_MSEC,
    ) -> None:
        btn = _button_js(text)
        self.wait_page(f'!!({btn})', 'true', timeout_msec)
        self._web_view().runJavaScript(f'({btn}).click()')