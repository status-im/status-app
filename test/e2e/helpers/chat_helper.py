"""
Chat helper functions for common chat operations.
"""
import allure
import pyperclip

import configs
import driver
from driver.objects_access import find_descendant_by_object_name
from gui.components.community.enable_message_backup_popup import EnableMessageBackupPopup
from scripts.utils.parsers import remove_tags

_MESSAGE_TEXT_PARSE_DEPTH = 48


def _message_chat_text(obj):
    try:
        return find_descendant_by_object_name(
            obj, 'StatusTextMessage_chatText', _MESSAGE_TEXT_PARSE_DEPTH,
        )
    except (LookupError, RuntimeError, AttributeError):
        return None


def plain_text_from_message_object(obj) -> str:
    try:
        chat_text = _message_chat_text(obj)
        if chat_text is not None:
            text = getattr(chat_text, 'text', None)
            if text not in (None, ''):
                plain = remove_tags(str(text)).strip()
                if plain:
                    return plain
    except (LookupError, RuntimeError, AttributeError):
        pass

    for attr in ('unparsedText', 'messageText'):
        raw = getattr(obj, attr, None)
        if raw not in (None, ''):
            plain = remove_tags(str(raw)).strip()
            if plain:
                if getattr(obj, 'isEdited', False) and '(edited)' not in plain:
                    plain = f'{plain} (edited)'
                return plain
    return ''


def inline_link_hrefs(obj) -> list[str]:
    try:
        chat_text = _message_chat_text(obj)
        if chat_text is None:
            return []
        # inlineLinkRects() is an invokable of ChatTextItem: the driver
        # returns a callable for it.
        rects = chat_text.inlineLinkRects
        if callable(rects):
            rects = rects()
        rects = rects or []
        return [str(href) for rect in rects if (href := getattr(rect, 'href', None))]
    except (LookupError, RuntimeError, AttributeError, TypeError):
        return []


def message_unparsed_text(obj) -> str:
    try:
        return str(getattr(obj, 'unparsedText', '') or '')
    except (LookupError, RuntimeError, AttributeError):
        return ''


def activate_message_link(obj, href: str) -> None:
    chat_text = _message_chat_text(obj)
    if chat_text is None:
        raise LookupError(f'Message text bubble was not found for link {href!r}')
    chat_text.messageLinkActivated(href)


@allure.step('Activate inline link {href!r}')
def activate_inline_link(obj, href: str) -> None:
    assert driver.wait_until(
        lambda: href in inline_link_hrefs(obj),
        configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
    ), f'Inline chip for {href!r} did not appear'
    activate_message_link(obj, href)


@allure.step('Copy the message text, including inline link URLs')
def copy_message_text_selection(obj) -> str:
    chat_text = _message_chat_text(obj)
    if chat_text is None:
        raise LookupError('Message text bubble was not found')
    chat_text.selectAll()
    selected = str(chat_text.selectedText)
    result = chat_text.copySelection()
    pasted = str(pyperclip.paste())
    assert result in (True, "true", 1) and pasted == selected, (
        f'Clipboard {pasted!r} did not match the selection {selected!r} '
        f'(copySelection returned {result!r})'
    )
    return pasted


def message_plain_text(msg) -> str:
    return plain_text_from_message_object(msg.object)


@allure.step('Get visible message texts from chat')
def get_visible_message_texts(chat):
    texts = []
    for msg in chat.messages(index=None):
        text = message_plain_text(msg)
        if text:
            texts.append(text)
    return texts


@allure.step('Get latest visible message text')
def latest_message_text(chat) -> str:
    try:
        messages = chat.messages(0)
    except Exception:
        return ''
    if not messages:
        return ''
    return message_plain_text(messages[0])


@allure.step('Check if chat contains message text')
def chat_contains_message_text(chat, needle: str) -> bool:
    try:
        return any(needle in text for text in get_visible_message_texts(chat))
    except Exception:
        return False


@allure.step('Skip Enable Messages backup popup')
def skip_message_backup_popup_if_visible(attempts = 4, appear_timeout_msec: int = 1000):
    message_back_up_popup = EnableMessageBackupPopup()
    if not message_back_up_popup.is_visible:
        try:
            message_back_up_popup.wait_until_appears(timeout_msec=appear_timeout_msec)
        except (TimeoutError, Exception):
            return

    for attempt in range(1, attempts + 1):
        message_back_up_popup.skip_button.click()
        try:
            message_back_up_popup.wait_until_hidden(timeout_msec=configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
            return
        except Exception as e:
            if attempt < attempts:
                continue
            else:
                raise Exception(f"Failed to close EnableMessageBackupPopup after {attempts} attempts: {e}")


@allure.step('Close Activity center if open')
def close_activity_center_if_visible():
    from gui.components.activity_center import ActivityCenter

    activity_center = ActivityCenter()
    if not activity_center.is_visible:
        return
    activity_center.close()
    try:
        activity_center.wait_until_hidden(timeout_msec=configs.timeouts.UI_LOAD_TIMEOUT_MSEC)
    except (TimeoutError, Exception):
        pass
