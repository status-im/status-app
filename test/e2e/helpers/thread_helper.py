"""Desktop UI helpers for chat threads (feature-flagged)."""
import pathlib
import typing

import allure

import configs
import driver
from driver.objects_access import find_descendant_by_object_name, walk_children
from gui.components.messaging.mention_suggestions_popup import MentionSuggestionsPopup
from gui.components.messaging.thread_header_context_menu import ThreadHeaderMenu
from gui.elements.button import Button
from gui.elements.object import QObject
from gui.elements.text_edit import TextEdit
from gui.elements.text_label import TextLabel
from gui.objects_map import messaging_names
from helpers.chat_helper import chat_contains_message_text
from scripts.utils.generators import random_text_message


def thread_title_from_parent_message(parent_text: str) -> str:
    return parent_text[:50]


def thread_parent_message_literal() -> str:
    return f'<mark>{random_text_message()[:30]}'


def _qml_flag(value) -> bool:
    if isinstance(value, str):
        return value.lower() == 'true'
    return bool(value)


def _thread_message_views():
    logs = driver.find_all(messaging_names.mainWindow_chatLogView_StatusListView)
    for log in logs:
        if not _log_is_thread_view(log):
            continue
        real_name = dict(messaging_names.chatLogView_chatMessageViewDelegate_MessageView)
        real_name['container'] = log
        try:
            yield from driver.find_all(real_name)
        except (LookupError, RuntimeError):
            continue


def _log_is_thread_view(log) -> bool:
    node = log
    for _ in range(16):
        try:
            node = node.parent
        except (RuntimeError, AttributeError):
            return False
        if node is None:
            return False
        try:
            if _qml_flag(getattr(node, 'isThreadView', False)):
                return True
        except (RuntimeError, AttributeError):
            continue
    return False


class ThreadPanel:
    def __init__(self):
        self._close_button = Button(messaging_names.closeThreadPanelButton)
        self._send_button = Button(messaging_names.threadSendButton)
        self._new_thread_handle = QObject(messaging_names.newThreadChatInputHandle)
        self._thread_handle = QObject(messaging_names.threadChatInputHandle)

    @property
    @allure.step('Thread chat input handle is visible')
    def chat_input_handle_visible(self) -> bool:
        return self._new_thread_handle.is_visible or self._thread_handle.is_visible

    @property
    @allure.step('Thread side panel is open')
    def is_open(self) -> bool:
        try:
            self._close_button.wait_until_appears(configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
            return True
        except TimeoutError:
            return False

    def _composer(self) -> tuple[TextEdit, Button, bool]:
        """Draft panel from Create Thread, or the composer of an existing thread."""
        draft_field = TextEdit(messaging_names.newThreadMessageInputField)
        thread_field = TextEdit(messaging_names.threadMessageInputField)
        timeout_msec = configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        found = {}

        def ready() -> bool:
            if draft_field.is_visible:
                found['field'] = draft_field
                found['button'] = Button(messaging_names.newThreadSendButton)
                found['drafting'] = True
                return True
            if thread_field.is_visible:
                found['field'] = thread_field
                found['button'] = self._send_button
                found['drafting'] = False
                return True
            return False

        assert driver.wait_until(ready, timeout_msec), (
            f'Thread composer did not appear within {timeout_msec} ms'
        )
        found['field'].click()
        return found['field'], found['button'], found['drafting']

    def _wait_until_draft_created(self):
        draft_field = TextEdit(messaging_names.newThreadMessageInputField)
        timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC
        assert driver.wait_until(lambda: not draft_field.is_visible, timeout_msec), (
            'New thread draft did not finish after the first reply'
        )

    @allure.step('Send message in the open thread panel')
    def send_message(self, message: str):
        field, button, drafting = self._composer()
        field.set_text_property(message)
        button.wait_until_enabled().click()
        if drafting:
            self._wait_until_draft_created()

    @allure.step('Send @mention of {display_name} in the open thread panel')
    def send_mention(self, display_name: str):
        field, button, drafting = self._composer()
        field.clear(verify=False)
        driver.type_text(field.object, '@')
        MentionSuggestionsPopup().wait_until_appears()
        driver.type_text(field.object, MentionSuggestionsPopup.mention_filter_text(display_name))
        MentionSuggestionsPopup().select(display_name)
        button.wait_until_enabled().click()
        if drafting:
            self._wait_until_draft_created()

    @allure.step('Send image in the open thread or thread main chat')
    def send_image(self, path_or_base64: str):
        chat_input = QObject(messaging_names.threadChatInput)
        chat_input.wait_until_appears()
        if isinstance(path_or_base64, str) and path_or_base64.startswith('data:image/'):
            image_payload = path_or_base64
        else:
            image_payload = pathlib.Path(str(path_or_base64)).as_uri()
        chat_input.object.selectImageString(image_payload)
        self._send_button.wait_until_enabled().click()

    @allure.step('Find message in the open thread panel')
    def find_message(self, message_text: str):
        from gui.screens.messages.chat import _item_contains_message_text
        from gui.screens.messages.message import Message

        found = None

        def message_found() -> bool:
            nonlocal found
            for item in _thread_message_views():
                if _item_contains_message_text(item, message_text):
                    found = Message(item)
                    return True
            return False

        timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC
        if not driver.wait_until(message_found, timeout_msec):
            raise LookupError(f'Thread message not found within {timeout_msec} ms: {message_text!r}')
        return found

    @allure.step('Reply to a message in the open thread panel')
    def reply_to_message(self, parent_message_text: str, reply_text: str):
        self.find_message(parent_message_text).hover_message().reply()
        self.send_message(reply_text)

    @allure.step('Close thread side panel')
    def close(self):
        self._close_button.wait_until_appears().click()
        timeout_msec = configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        assert driver.wait_until(lambda: not self._close_button.exists, timeout_msec), (
            f'Thread panel did not close within {timeout_msec} ms'
        )


@allure.step('Unfollow the open thread from its header menu')
def unfollow_open_thread():
    ThreadHeaderMenu().open().select_follow('Unfollow')


@allure.step('Unmute the open thread from its header menu')
def unmute_open_thread():
    ThreadHeaderMenu().open().select_unmute()


@allure.step('Follow the open thread from its header menu')
def follow_open_thread():
    ThreadHeaderMenu().open().select_follow('Follow')


@allure.step('Delete the open thread from its header menu')
def delete_open_thread():
    ThreadHeaderMenu().open().select_delete().confirm()


@allure.step('Mute the open thread until turned back on')
def mute_open_thread():
    ThreadHeaderMenu().open().select_mute_until_turned_on()


@allure.step('Rename the open thread to {new_name!r}')
def rename_open_thread(new_name: str):
    ThreadHeaderMenu().open().select_edit_name()
    field = TextEdit(messaging_names.threadNameInput)
    field.wait_until_appears()
    field.set_text_property(new_name)
    driver.type_text(field.object, '<Return>')
    timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC
    assert driver.wait_until(lambda: not field.is_visible, timeout_msec), (
        f'Thread name field did not close after submitting {new_name!r}'
    )


@allure.step('Start a thread from a message and reply in the side panel')
def start_thread_with_reply(
        messages_screen, parent_message: str, reply_message: str, thread_panel: ThreadPanel):
    messages_screen.chat.find_message_by_text(parent_message, 0).open_context_menu().create_thread()
    assert thread_panel.is_open, 'New thread panel did not open'
    thread_panel.send_message(reply_message)


@allure.step('Start thread from parent message with reply in side panel')
def start_thread_from_message(messages_screen, parent_message: str, reply_message: str, thread_panel: ThreadPanel):
    start_thread_with_reply(messages_screen, parent_message, reply_message, thread_panel)
    thread_panel.find_message(reply_message)
    thread_panel.close()


@allure.step('Open thread {thread_title!r} from chat list')
def open_thread_from_list(messages_screen, thread_title: str):
    messages_screen.left_panel.click_chat_by_name(thread_title)
    wait_for_chat_header(thread_title)


@allure.step('Wait until thread card on {message_text!r} shows {thread_title!r}')
def wait_for_thread_card_on_message(
        chat,
        message_text: str,
        thread_title: str,
        *,
        preview: str | None = None,
        count_contains: str | None = None,
):
    message = chat.find_message_by_text(message_text, 0)
    timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC

    def card_ready() -> bool:
        try:
            if message.thread_card_title() != thread_title:
                return False
            if preview is not None and message.thread_card_preview() != preview:
                return False
            if count_contains is not None and count_contains not in message.thread_card_count():
                return False
            return True
        except LookupError:
            return False

    assert driver.wait_until(card_ready, timeout_msec), (
        f'Thread card on {message_text!r} did not match title={thread_title!r}'
        f'{f", preview={preview!r}" if preview else ""}'
    )


def _message_with_thread_title(chat, thread_title: str):
    for message in chat.messages(0):
        try:
            if message.thread_card_title() == thread_title:
                return message
        except LookupError:
            continue
    return None


def _parent_root_ready(message, root_text: str | None, preview: str | None) -> bool:
    if root_text is not None:
        body = find_descendant_by_object_name(message.object, 'StatusTextMessage_chatText')
        if body is None or not body.visible or root_text not in str(body.text):
            return False
    if preview is not None and message.thread_card_preview() != preview:
        return False
    header = find_descendant_by_object_name(message.object, 'StatusMessage_header')
    if header is None or not header.visible:
        return False
    return find_descendant_by_object_name(message.object, 'StatusMessage_imageAlbum') is None


@allure.step('Wait for new-thread root {thread_title!r} in the main chat')
def wait_for_new_thread_root_in_main_chat(
        chat,
        thread_title: str,
        *,
        root_text: str | None = None,
        preview: str | None = None,
):
    """Card title, visible sender header, no inline album. root_text is the opening text when the root has one."""
    if preview is None and root_text is not None:
        preview = root_text
    timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC

    def ready() -> bool:
        try:
            message = (
                chat.find_message_by_text(root_text, 0)
                if root_text is not None
                else _message_with_thread_title(chat, thread_title)
            )
        except LookupError:
            return False
        if message is None:
            return False
        try:
            if message.thread_card_title() != thread_title:
                return False
            return _parent_root_ready(message, root_text, preview)
        except LookupError:
            return False

    assert driver.wait_until(ready, timeout_msec), (
        f'New-thread root {thread_title!r} did not appear in the main chat'
    )


def _wait_for_album_images_on_message(message, image_count: int, timeout_msec: int):
    def album_images_ready() -> bool:
        for index in range(image_count):
            slot = find_descendant_by_object_name(message.object, f'album_image_loader_{index}')
            if slot is None or not slot.imageLoaded:
                return False
        return True

    assert driver.wait_until(album_images_ready, timeout_msec), (
        f'{image_count} album images did not load on message'
    )


@allure.step('Verify new thread album via card and side panel')
def verify_new_thread_album_via_card(
        chat,
        thread_panel: ThreadPanel,
        root_text: str,
        thread_title: str,
        preview: str,
        image_count: int,
        *,
        send_reply: bool = False,
        reply_text: str = '',
):
    timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC
    wait_for_new_thread_root_in_main_chat(
        chat, thread_title, root_text=root_text, preview=preview,
    )
    chat.find_message_by_text(root_text, 0).open_thread_from_card()
    assert thread_panel.is_open
    _wait_for_album_images_on_message(thread_panel.find_message(root_text), image_count, timeout_msec)
    if send_reply:
        thread_panel.send_message(reply_text)
        thread_panel.find_message(reply_text)
    thread_panel.close()
    if send_reply:
        wait_for_new_thread_root_in_main_chat(
            chat, thread_title, root_text=root_text, preview=reply_text,
        )


@allure.step('Wait until thread row {thread_title!r} listed={present}')
def wait_for_thread_list_row(messages_screen, thread_title: str, present: bool):
    timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC

    def listed() -> bool:
        return (thread_title in messages_screen.left_panel.get_chats_names) is present

    assert driver.wait_until(listed, timeout_msec), (
        f'Thread row {thread_title!r} presence did not become {present} within {timeout_msec} ms'
    )


def _header_label_text(locator: dict) -> str:
    label = TextLabel(locator)
    if not driver.exists(label.real_name):
        return ''
    return str(label.object.text)


@allure.step('Active chat header title')
def active_chat_header_title() -> str:
    for locator in (messaging_names.threadHeaderTitle, messaging_names.statusChatInfoButton):
        try:
            title = _header_label_text(locator)
        except Exception:
            continue
        if title:
            return title
    return ''


@allure.step('Wait until chat header shows {expected!r}')
def wait_for_chat_header(expected: str, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC):
    assert driver.wait_until(lambda: active_chat_header_title() == expected, timeout_msec), (
        f'Chat header did not become {expected!r} within {timeout_msec} ms; '
        f'last title was {active_chat_header_title()!r}'
    )


@allure.step('Wait until reply is absent from main chat transcript')
def wait_until_reply_not_in_main_chat(chat, reply_text: str):
    timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_MSEC
    assert driver.wait_until(
        lambda: not chat_contains_message_text(chat, reply_text),
        timeout_msec,
    ), f'Reply {reply_text!r} appeared in main chat transcript'


@allure.step('Wait until notifications count for {item_name!r} is at least {min_count}')
def wait_for_notifications_count(
        drop_area_real_name: dict,
        item_name: str,
        min_count: int,
        timeout_msec: int = configs.timeouts.MESSAGING_TIMEOUT_MSEC,
) -> int:
    last_count: typing.Optional[int] = None

    def _ready() -> bool:
        nonlocal last_count
        last_count = list_item_notifications_count(drop_area_real_name, item_name)
        return last_count >= min_count

    assert driver.wait_until(_ready, timeout_msec), (
        f'Notifications for {item_name!r} did not reach {min_count}; last count was {last_count}'
    )
    return last_count or 0


def list_item_notifications_count(drop_area_real_name: dict, item_name: str) -> int:
    for obj in driver.find_all(drop_area_real_name):
        if str(getattr(obj, 'objectName', '')) != item_name:
            continue
        return _row_badge_count(getattr(obj, 'item', obj))
    raise LookupError(f'Chat list item {item_name!r} not found')


def _row_badge_count(list_item) -> int:
    count = int(getattr(list_item, 'notificationsCount', 0) or 0)
    if count == 0 and not _row_muted(list_item) and _qml_flag(getattr(list_item, 'hasUnreadMessages', False)):
        return 1
    return count


def _messages_list_row(drop_area_real_name: dict, item_name: str, chat_list_item_real_name: dict):
    for obj in driver.find_all(drop_area_real_name):
        if str(getattr(obj, 'objectName', '')) != item_name:
            continue
        return getattr(obj, 'item', obj)
    real_name = dict(chat_list_item_real_name)
    real_name['objectName'] = item_name
    matches = driver.find_all(real_name)
    if not matches:
        raise LookupError(f'Messages list item {item_name!r} not found')
    return getattr(matches[0], 'item', matches[0])


def _row_muted(list_item) -> bool:
    if _qml_flag(getattr(list_item, 'muted', False)):
        return True
    for child in walk_children(list_item, depth=6):
        try:
            if str(getattr(child, 'id', '')) != 'mutedIcon':
                continue
        except (RuntimeError, AttributeError):
            continue
        return _qml_flag(getattr(child, 'active', False)) and _qml_flag(getattr(child, 'visible', False))
    return False


def messages_list_notifications_count(chat_list_item_real_name: dict, item_name: str) -> int:
    return _row_badge_count(
        _messages_list_row(messaging_names.chatListItemDropAreaItem, item_name, chat_list_item_real_name),
    )


def messages_list_row_muted(chat_list_item_real_name: dict, item_name: str) -> bool:
    return _row_muted(
        _messages_list_row(messaging_names.chatListItemDropAreaItem, item_name, chat_list_item_real_name),
    )


@allure.step('Wait until chat list item {item_name!r} is muted')
def wait_for_messages_list_row_muted(
        chat_list_item_real_name: dict,
        item_name: str,
        timeout_msec: int = configs.timeouts.MESSAGING_TIMEOUT_MSEC,
) -> bool:
    def _muted() -> bool:
        try:
            return messages_list_row_muted(chat_list_item_real_name, item_name)
        except LookupError:
            return False

    assert driver.wait_until(_muted, timeout_msec), (
        f'Messages list item {item_name!r} did not become muted within {timeout_msec} ms'
    )
    return True
