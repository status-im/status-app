import logging
import time

import allure

import configs.timeouts
import driver
from constants.syncing import INSTALLATION_ID_RE, PairingActivityCenter
from gui.components.pair_and_sync_dialog import PairAndSyncDialog
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.objects_map import activity_center_names
from helpers.chat_helper import skip_message_backup_popup_if_visible

LOG = logging.getLogger(__name__)


class ContactRequest:

    def __init__(self, obj):
        self.object = obj
        try:
            title = getattr(obj, 'title', None)
            self.contact_request = str(title).strip() if title not in (None, '') else None
        except Exception:
            self.contact_request = None
        self.accept_button = Button(activity_center_names.notificationCardAcceptButton)
        self.decline_button = Button(activity_center_names.notificationCardDeclineButton)

    def __repr__(self):
        return self.contact_request

    @allure.step('Accept request')
    def accept(self):
        self.accept_button.click()
        self.accept_button.wait_until_hidden()
        skip_message_backup_popup_if_visible()

    @allure.step('Decline request')
    def decline(self):
        self.decline_button.click()
        self.decline_button.wait_until_hidden()


class ActivityCenter(QObject):

    def __init__(self):
        super().__init__(activity_center_names.activityCenterPanel)
        self.activity_center_notification_card = QObject(activity_center_names.activityCenterNotificationCard)
        self._group_tab = Button(activity_center_names.activityCenterGroupButton)
        self.navigation_button = Button(activity_center_names.activityCenterNavigationButton)
        self._close_button = Button(activity_center_names.activityCenterCloseButton)

    @allure.step('Click activity center tab {text}')
    def click_activity_center_button(self, text: str):
        self._group_tab.real_name['text'] = text

        def tab_ready() -> bool:
            if self._group_tab.is_visible and self._group_tab.is_enabled:
                return True
            if not self._group_tab.is_visible:
                self.navigation_button.click()
            return False

        assert driver.wait_until(tab_ready, configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000), (
            f'Activity center tab {text!r} did not become enabled'
        )
        self._group_tab.click()
        return self

    @staticmethod
    def _card_text(card, attr: str) -> str:
        try:
            value = getattr(card, attr, None)
            return str(value).strip() if value not in (None, '') else ''
        except Exception:
            return ''

    @staticmethod
    def _label_matches(actual: str, expected: str) -> bool:
        if not actual:
            return False
        if actual == expected or expected in actual:
            return True
        visible = actual.replace('…', '').replace('...', '').strip()
        return len(visible) >= 4 and (expected.startswith(visible) or visible.startswith(expected))

    @allure.step('Find notification with {attr} {text}')
    def find_notification(
            self, text: str, attr: str = 'title',
            timeout_sec: int = configs.timeouts.MESSAGING_TIMEOUT_SEC):
        deadline = time.monotonic() + timeout_sec
        while time.monotonic() < deadline:
            for card in driver.find_all(self.activity_center_notification_card.real_name):
                if self._label_matches(self._card_text(card, attr), text):
                    return card
            time.sleep(0.25)
        raise TimeoutError(f'Notification with {attr} {text!r} not found')

    @allure.step('Find contact request')
    def find_contact_request_in_list(
            self, contact: str, timeout_sec: int = configs.timeouts.MESSAGING_TIMEOUT_SEC):
        return ContactRequest(self.find_notification(contact, 'title', timeout_sec))

    @allure.step('Open notification card from activity center')
    def open_notification_card(self, card):
        self._scroll_notification_into_view(card)
        driver.click(card)
        return self

    @allure.step('Close activity center')
    def close(self):
        LOG.info('Closing activity center')
        self._close_button.click()
        return self

    @allure.step('Wait until activity center is fully open')
    def _scroll_notification_into_view(self, card_ref) -> None:
        """ListView may clip the row; clicks outside the viewport often do nothing."""
        try:
            slide = driver.wait(
                activity_center_names.activityCenterSlideContainer,
                configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
            )
            driver.wait_until(lambda: slide._fullyOpen, configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
            list_obj = driver.wait(
                activity_center_names.activityCenterListView,
                configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
            )
            lrect = driver.bounds(list_obj)
        except Exception as e:
            LOG.info('_scroll_notification_into_view: skip (%s)', e)
            return
        lx = int(lrect.x + max(1, lrect.width / 2))
        ly = int(lrect.y + max(1, lrect.height / 2))
        margin = 24
        top, bot = lrect.y + margin, lrect.y + lrect.height - margin
        for _ in range(28):
            try:
                crect = driver.bounds(card_ref)
            except Exception:
                return
            cy = crect.y + crect.height / 2
            if top <= cy <= bot:
                return
            dy = -35 if cy > bot else 35
            try:
                driver.mouse.scroll(list_obj, lx, ly, 0, dy, 1, 0.08)
            except Exception as ex:
                LOG.info('_scroll_notification_into_view: scroll failed %s', ex)
                return
            time.sleep(0.05)
        LOG.info('_scroll_notification_into_view: gave up after scroll attempts')

    @allure.step('Accept contact request')
    def accept_contact_request(self, request):
        self._scroll_notification_into_view(request.object)
        request.accept()
        self.close()
        LOG.info('ActivityCenter: accept_contact_request finished')
        return self

    def _card_plain_text(self, card) -> str:
        parts = [
            self._card_text(card, 'title'),
            self._card_text(card, 'actionText'),
            self._card_text(card, 'content'),
            self._card_text(card, 'singleActionText'),
        ]
        return ' '.join(part for part in parts if part)

    @allure.step('Check whether a pairing request is visible')
    def pairing_request_visible(self, timeout_sec: int = 0) -> bool:
        deadline = time.monotonic() + timeout_sec
        while True:
            for card in driver.find_all(self.activity_center_notification_card.real_name):
                if self._label_matches(
                        self._card_text(card, 'actionText'),
                        PairingActivityCenter.NEW_DEVICE_DETECTED.value):
                    return True
            if time.monotonic() >= deadline:
                return False
            time.sleep(0.25)

    @allure.step('Read this device installation ID from Activity Center')
    def installation_id_from_sync_notification(
            self, timeout_sec: int = configs.timeouts.MESSAGING_TIMEOUT_SEC) -> str:
        card = self.find_notification(
            PairingActivityCenter.SYNC_YOUR_PROFILE.value, 'actionText', timeout_sec)
        match = INSTALLATION_ID_RE.search(self._card_plain_text(card))
        assert match, f'Installation ID not found in {self._card_plain_text(card)!r}'
        return match.group(0)

    @allure.step('Open Pair and Sync for the incoming pairing request')
    def open_pair_and_sync(self, timeout_sec: int = 120) -> PairAndSyncDialog:
        pair_and_sync = PairingActivityCenter.PAIR_AND_SYNC.value
        card = self.find_notification(
            PairingActivityCenter.NEW_DEVICE_DETECTED.value, 'actionText', timeout_sec)
        self._scroll_notification_into_view(card)
        accept_button = Button(activity_center_names.notificationCardAcceptButton)
        accept_button.wait_until_appears()
        assert pair_and_sync in accept_button.text, (
            f'Expected {pair_and_sync!r} action, got {accept_button.text!r}'
        )
        accept_button.click()
        return PairAndSyncDialog().wait_until_appears()
