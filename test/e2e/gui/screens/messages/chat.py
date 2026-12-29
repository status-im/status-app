import pathlib
import time
import typing

import allure
import pyperclip

import configs
import driver
from constants.messaging import Sticker
from driver.objects_access import walk_children
from gui.components.delete_popup import ConfirmationMessagePopup
from gui.components.emoji_popup import EmojiPopup
from gui.components.messaging.clear_chat_history_popup import ClearChatHistoryPopup
from gui.components.messaging.close_chat_popup import CloseChatPopup
from gui.components.messaging.edit_group_name_and_image_popup import EditGroupNameAndImagePopup
from gui.components.messaging.mention_suggestions_popup import MentionSuggestionsPopup
from gui.components.messaging.leave_group_popup import LeaveGroupPopup
from gui.components.messaging.link_preview_options_popup import LinkPreviewOptionsPopup
from gui.components.messaging.chat_input_edit_menu import ChatInputEditMenu
from gui.components.messaging.message_context_menu_popup import MessageContextMenuPopup
from gui.components.messaging.payment_request_popup import PaymentRequestPopup
from gui.components.settings.send_contact_request_popup import SendContactRequestFromProfile
from gui.components.wallet.send_popup import SendPopup
from gui.elements.button import Button
from gui.elements.list import List
from gui.elements.object import QObject
from gui.elements.text_edit import TextEdit
from gui.elements.text_label import TextLabel
from gui.objects_map import messaging_names
from gui.screens.community import BannedCommunityScreen, CommunityScreen
from gui.screens.messages.message import Message, _nudge_outgoing_header, _qml_int
from helpers.chat_helper import plain_text_from_message_object
from scripts.utils.parsers import remove_tags
from scripts.utils.generators import random_sticker


def _message_row(item) -> float:
    try:
        row = _qml_int(item.parent, 'row')
    except (RuntimeError, AttributeError):
        row = None
    return row if row is not None else float('inf')


def _item_contains_message_text(item, message_text: str) -> bool:
    plain = plain_text_from_message_object(item)
    if message_text in plain:
        return True
    # Chat bubbles expose markdown plain text, so a literal "<mark>…" body is read back without the tag.
    visible = remove_tags(message_text).strip()
    if visible and visible != message_text and visible in plain:
        return True
    for attr in ('unparsedText', 'messageText'):
        raw = getattr(item, attr, None)
        if raw and (message_text in str(raw) or (visible and visible in str(raw))):
            return True
    return False


class ChatView(QObject):

    def __init__(self):
        super().__init__(messaging_names.mainWindow_ChatColumnView)
        self._message_list_item = QObject(messaging_names.chatLogView_chatMessageViewDelegate_MessageView)
        self._deleted_message = QObject(messaging_names.chatMessageViewDelegate_deletedMessage_RowLayout)
        self._recent_messages_button_overlay = QObject(messaging_names.layout_recentMessagesButton_overlay)
        self._recent_messages_button_in_log = QObject(messaging_names.layout_recentMessagesButton_inLog)
        self._chat_input = QObject(messaging_names.mainWindow_statusChatInput_StatusChatInput)
        self._chat_log = QObject(messaging_names.chatView_log)
        self._payment_request_card = QObject(dict(messaging_names.paymentRequestCard))

    def _recent_messages_button(self) -> typing.Optional[QObject]:
        for button in (self._recent_messages_button_overlay, self._recent_messages_button_in_log):
            if button.is_visible:
                return button
        return None

    @allure.step('Scroll chat to recent messages')
    def _scroll_to_recent_messages(self) -> None:
        button = self._recent_messages_button()
        if button is not None:
            button.object.click()
            button.wait_until_hidden()

    @property
    @allure.step('Recent messages button is visible')
    def recent_messages_button_visible(self) -> bool:
        return self._recent_messages_button() is not None

    @allure.step('Wait until new note {1} is reachable')
    def wait_until_new_messages_reachable(self, message_text: str, timeout_msec: int = None) -> None:
        timeout_msec = timeout_msec or configs.timeouts.MESSAGING_TIMEOUT_MSEC

        def reachable() -> bool:
            return self.message_is_above_chat_input(message_text) or self.recent_messages_button_visible

        assert driver.wait_until(reachable, timeout_msec), (
            f'New note {message_text!r} stayed covered and the recent-messages button did not appear'
        )

    @allure.step('Open recent messages')
    def open_recent_messages(self):
        self._scroll_to_recent_messages()
        return self

    @allure.step('Scroll the chat log')
    def scroll_chat_log(self, dy: int = -120, steps: int = 6):
        log = self._chat_log.wait_until_appears()
        driver.mouse.scroll(
            log.object,
            max(1, log.width // 2),
            max(1, log.height // 2),
            0,
            dy,
            steps=steps,
            sleep=0.05,
        )
        return self

    @allure.step('Message {1} sits above the chat input')
    def message_is_above_chat_input(self, message_text: str) -> bool:
        message = self._find_message_by_text_once(message_text, None, scroll_to_recent=False)
        if message is None:
            return False
        message_bounds = driver.bounds(message.object)
        log_bounds = self._chat_log.wait_until_appears().bounds
        if (
            message_bounds.x >= log_bounds.x + log_bounds.width
            or message_bounds.x + message_bounds.width <= log_bounds.x
            or message_bounds.y >= log_bounds.y + log_bounds.height
            or message_bounds.y + message_bounds.height <= log_bounds.y
        ):
            return False
        input_bounds = self._chat_input.wait_until_appears().bounds
        return message_bounds.y + message_bounds.height <= input_bounds.y + 2

    @allure.step('Scroll until message {1} sits above the chat input')
    def scroll_until_message_above_chat_input(self, message_text: str, attempts: int = 8) -> bool:
        if self.message_is_above_chat_input(message_text):
            return True
        if self.recent_messages_button_visible:
            self.open_recent_messages()
            if self.message_is_above_chat_input(message_text):
                return True
        for dy in (-120, 120):
            for _ in range(attempts):
                self.scroll_chat_log(dy=dy)
                if self.message_is_above_chat_input(message_text):
                    return True
        return self.message_is_above_chat_input(message_text)

    def _iter_message_objects(self, index: typing.Optional[int], scroll_to_recent: bool = True):
        if scroll_to_recent:
            self._scroll_to_recent_messages()

        messages = sorted(
            (
                item for item in driver.find_all(self._message_list_item.real_name)
                if getattr(item, 'isMessage', True)
            ),
            key=_message_row,
        )
        if index is not None:
            return messages[index:index + 1]
        return messages

    @allure.step('Get messages')
    def messages(self, index: int, scroll_to_recent: bool = True) -> typing.List[Message]:
        return [Message(item) for item in self._iter_message_objects(index, scroll_to_recent)]

    @allure.step('Open send modal from address link in message')
    def open_send_modal_from_link(self, text: str, index: int = 0):
        message = self.find_message_by_text(text, index)
        message.activate_link(f'//send-via-personal-chat//{text}')
        return SendPopup().wait_until_appears()

    @allure.step('Get payment request card')
    def payment_request_card(self, index: int = 0) -> QObject:
        self._payment_request_card.real_name['objectName'] = f'PaymentRequestDelegate_{index}'
        return self._payment_request_card.wait_until_appears(configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000)

    @allure.step('Open send modal from payment request card')
    def open_send_modal_from_payment_request(self, index: int = 0) -> SendPopup:
        self.payment_request_card(index).click()
        return SendPopup().wait_until_appears(configs.timeouts.ROUTES_TIMEOUT_MSEC)

    @allure.step('Get deleted message state')
    def get_deleted_message_state(self):
        return self._deleted_message.exists

    def _find_message_by_text_once(
            self,
            message_text: str,
            index: typing.Optional[int],
            scroll_to_recent: bool = True,
    ) -> typing.Optional[Message]:
        indexes = (index, None) if index is not None else (None,)
        for current_index in indexes:
            for item in self._iter_message_objects(current_index, scroll_to_recent):
                if _item_contains_message_text(item, message_text):
                    return Message(item)
        return None

    def find_message_by_text(
            self,
            message_text: str,
            index: typing.Optional[int] = None,
            scroll_to_recent: bool = True,
    ) -> Message:
        message = None
        last_error = None

        def message_found() -> bool:
            nonlocal last_error, message
            try:
                message = self._find_message_by_text_once(
                    message_text, index, scroll_to_recent=scroll_to_recent,
                )
                return message is not None
            except Exception as error:
                last_error = error
                return False

        timeout_msec = configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000
        if not driver.wait_until(message_found, timeout_msec):
            raise LookupError(
                f'Message not found within {timeout_msec} ms: {message_text!r}; '
                f'last error was {last_error!r}'
            )
        return message

    def _latest_outgoing_message(self) -> typing.Optional[Message]:
        # Incoming SDS ACKs from the other AUT sit above our bubble; skip them.
        for index in range(20):
            items = self._iter_message_objects(index, scroll_to_recent=index == 0)
            item = items[0] if items else None
            if item is None:
                return None
            try:
                if bool(getattr(item, 'amISender', False)):
                    return Message(item)
            except (RuntimeError, AttributeError):
                continue
        return None

    def latest_message_id(self) -> str:
        message = self._latest_outgoing_message()
        return message.message_id if message is not None else ''

    def _iter_outgoing_candidates(
            self,
            message_text: typing.Optional[str],
            after_message_id: typing.Optional[str],
    ) -> typing.List[Message]:
        candidates = []
        for item in self._iter_message_objects(None, scroll_to_recent=True):
            if message_text is not None:
                if message_text not in plain_text_from_message_object(item):
                    continue
            else:
                try:
                    if not bool(getattr(item, 'amISender', False)):
                        continue
                except (RuntimeError, AttributeError):
                    continue
            message = Message(item)
            if after_message_id and message.message_id == after_message_id:
                continue
            candidates.append(message)
        return candidates

    def _resolve_outgoing_message(
            self,
            message_text: typing.Optional[str],
            after_message_id: typing.Optional[str],
    ) -> tuple[typing.Optional[Message], str]:
        candidates = self._iter_outgoing_candidates(message_text, after_message_id)
        if not candidates:
            return None, 'message not found'
        if message_text is None:
            latest = self._latest_outgoing_message()
            if latest is None or (after_message_id and latest.message_id == after_message_id):
                return None, 'message not found'
            target_id = latest.message_id
            candidates = [
                message for message in candidates if message.message_id == target_id
            ] or [latest]
        best = max(candidates, key=lambda message: message._outgoing_snapshot().is_delivered())
        return best, best.describe_outgoing()

    def _wait_until_outgoing(
            self,
            label: str,
            is_ready,
            message_text: typing.Optional[str] = None,
            timeout_msec: int = configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000,
            after_message_id: typing.Optional[str] = None,
    ) -> Message:
        found = None
        last_seen = ''

        def reached() -> bool:
            nonlocal found, last_seen
            message, last_seen = self._resolve_outgoing_message(message_text, after_message_id)
            if message is None:
                return False
            if is_ready(message):
                found = message
                return True
            # Community header ticks/label often bind only after the bubble is hovered.
            _nudge_outgoing_header(message)
            if is_ready(message):
                found = message
                return True
            return False

        assert driver.wait_until(reached, timeout_msec), (
            f'Outgoing message was not marked {label} within {timeout_msec} ms'
            + (f': {message_text!r}' if message_text is not None else '')
            + f'; last seen: {last_seen}'
        )
        return found

    @allure.step('Wait until outgoing message appears in the chat view')
    def wait_until_outgoing_visible(self, message_text=None, **kwargs) -> Message:
        return self._wait_until_outgoing(
            'visible in the chat', lambda message: True, message_text, **kwargs,
        )

    @allure.step('Wait until outgoing message is marked Sent')
    def wait_until_outgoing_sent(self, message_text=None, **kwargs) -> Message:
        return self._wait_until_outgoing(
            'sent', lambda message: message.is_outgoing_sent, message_text, **kwargs,
        )

    @allure.step('Wait until outgoing message is marked Delivered')
    def wait_until_outgoing_delivered(self, message_text=None, **kwargs) -> Message:
        return self._wait_until_outgoing(
            'delivered', lambda message: message.is_outgoing_delivered, message_text, **kwargs,
        )

    @allure.step('Wait for message pinned state')
    def wait_for_message_pinned(
            self,
            message_text: str,
            expected: bool,
            index: typing.Optional[int] = None,
            timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
    ) -> Message:
        message = None
        last_error = None

        def state_matches() -> bool:
            nonlocal last_error, message
            try:
                message = self._find_message_by_text_once(message_text, index)
                return message is not None and message.pinned_state is expected
            except Exception as error:
                last_error = error
                return False

        state = 'pinned' if expected else 'unpinned'
        if not driver.wait_until(state_matches, timeout_msec):
            raise TimeoutError(
                f'Message {message_text!r} did not become {state} within {timeout_msec} ms; '
                f'last error was {last_error!r}'
            )
        return message

    def _find_community_invitation_message(self, index: typing.Optional[int] = 0) -> typing.Optional[Message]:
        for _message in self.messages(index):
            if _message.has_community_invite():
                return _message
        return None

    def _find_community_invitation_message_from_newest(self, start_index: int = 0) -> typing.Optional[Message]:
        for message_index in range(start_index, start_index + 20):
            message = self._find_community_invitation_message(message_index)
            if message:
                return message
        return None

    def _invitation_matches_community(self, message: Message, community: str) -> bool:
        invitation_name = message.community_invitation.get('name', '')
        if invitation_name == community:
            return True
        return message.has_community_invite() and not invitation_name

    def _find_named_invitation_message(
            self,
            community: str,
            index: typing.Optional[int],
    ) -> typing.Optional[Message]:
        for _message in self.messages(index):
            if self._invitation_matches_community(_message, community):
                return _message
        return None

    def _find_invitation_message(
            self,
            community: typing.Optional[str] = None,
            index: typing.Optional[int] = 0,
    ) -> typing.Optional[Message]:
        if community:
            message = self._find_named_invitation_message(community, index)
            if message is not None:
                return message
            for message_index in range(20):
                message = self._find_named_invitation_message(community, message_index)
                if message is not None:
                    return message
            return None

        message = self._find_community_invitation_message(index)
        if message is not None:
            return message
        return self._find_community_invitation_message_from_newest(0)

    def _wait_for_invitation_message(
            self,
            community: typing.Optional[str] = None,
            index: typing.Optional[int] = 0,
            timeout_msec: int = configs.timeouts.MESSAGING_TIMEOUT_SEC * 1000,
    ) -> Message:
        message = None

        def invitation_found() -> bool:
            nonlocal message
            message = self._find_invitation_message(community, index)
            return message is not None

        if not driver.wait_until(invitation_found, timeout_msec):
            label = community or 'Community invitation'
            raise LookupError(f'{label} was not found within {timeout_msec} ms')
        return message

    @allure.step('Open community invitation without relying on preview name')
    def click_community_invite_message(
            self,
            index: int = 0,
            expected_link: str = None,
    ) -> CommunityScreen:
        message = self._wait_for_invitation_message(index=index)
        return message.open_community_invitation(expected_link=expected_link)

    @allure.step('Open banned community invitation')
    def open_banned_community(self, community, index) -> 'BannedCommunityScreen':
        message = self._wait_for_invitation_message(community=community, index=index)
        return message.open_banned_community_invitation()

    @allure.step('Wait until a sticker message appears in chat')
    def wait_until_sticker_message(
            self,
            timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC,
    ) -> Message:
        found = []

        def sticker_visible():
            found.clear()
            for msg in self.messages(None):
                if msg.is_sticker_message:
                    found.append(msg)
                    return True
            return False

        assert driver.wait_until(sticker_visible, timeout_msec), 'Sticker message not found in chat'
        return found[0]


class CreateChatView(QObject):

    def __init__(self):
        super().__init__(messaging_names.mainWindow_CreateChatView)
        self._confirm_button = Button(messaging_names.createChatView_confirmBtn)
        self._cancel_button = Button(messaging_names.createChatView_cancel_StatusButton)
        self._create_chat_contacts_list = List(messaging_names.createChatView_contactsList)
        self._self_contact = QObject(messaging_names.createChatView_selfContact)
        self._chat_input_handle = QObject(messaging_names.createChatInputHandle)
        self.recipient_input = QObject(messaging_names.createChatViewRecipientInput)

    @property
    @allure.step('Start chat input handle is visible')
    def chat_input_handle_visible(self) -> bool:
        return self._chat_input_handle.is_visible

    @allure.step('Cancel Start chat')
    def cancel(self):
        self._cancel_button.wait_until_appears().click()
        return self

    @property
    @allure.step('Get contacts')
    def contact_names(self) -> typing.List[str]:
        user_names = [str(item.userName) for item in self._create_chat_contacts_list.items]
        return user_names

    @allure.step('Select contact in the list')
    def select_contact(self, contact: str):
        try:
            driver.wait_until(
                lambda: contact in self.contact_names,
                configs.timeouts.UI_LOAD_TIMEOUT_MSEC
            )
        except Exception:
            raise LookupError(f'Contact: {contact} was not found in {self.contact_names}')
        self._create_chat_contacts_list.select(contact, 'userName')

    @allure.step('Create chat by adding contacts from contact list')
    def create_chat(self, members):
        for member in members[0:]:
            time.sleep(0.2)
            self.select_contact(member)
        self._confirm_button.click()
        return ChatMessagesView().wait_until_appears()

    @property
    @allure.step('Get the own profile row name')
    def self_contact_name(self) -> str:
        self._self_contact.wait_until_appears()
        return str(self._self_contact.object.userName)

    @allure.step('Open the chat with the own profile')
    def open_self_chat(self):
        self._self_contact.wait_until_appears().click()
        return ChatMessagesView().wait_until_appears()

    @allure.step('Create chat by sending a chat key')
    def create_chat_with_chat_key(self, chat_key):
        self.recipient_input.set_text_property(chat_key)
        return SendContactRequestFromProfile().wait_until_appears()


def _wait_visible_object_text(element: QObject, timeout_msec: int) -> str:
    def ready() -> bool:
        try:
            return bool(element.is_visible and str(element.object.text))
        except Exception:
            return False

    if not driver.wait_until(ready, timeout_msec):
        return ''
    return str(element.object.text)


class ChatMessagesView(QObject):

    def __init__(self):
        super().__init__(messaging_names.mainWindow_ChatMessagesView)
        self._group_chat_message_item = TextLabel(messaging_names.chatLogView_Item)
        self._group_name_label = TextLabel(messaging_names.statusChatInfoButton)
        self._more_button = Button(messaging_names.moreOptionsButton_StatusFlatRoundButton)
        self._edit_menu_item = QObject(messaging_names.edit_name_and_image_StatusMenuItem)
        self._leave_group_item = QObject(messaging_names.leave_group_StatusMenuItem)
        self._add_remove_item = QObject(messaging_names.add_remove_from_group_StatusMenuItem)
        self._clear_history_item = QObject(messaging_names.clear_History_StatusMenuItem)
        self._clear_group_chhat_history_item = QObject(messaging_names.clear_group_chat_history_item)
        self._close_chat_item = QObject(messaging_names.close_Chat_StatusMenuItem)
        self._chat_input = QObject(messaging_names.mainWindow_statusChatInput_StatusChatInput)
        self._chat_input_handle = QObject(messaging_names.mainWindow_statusChatInputHandle)
        self._chat_column = QObject(messaging_names.mainWindow_ChatColumnView)
        self._chat_to_bot_tile = QObject(messaging_names.chatToBotTile)
        self._message_input_area = QObject(messaging_names.inputScrollView_messageInputField_TextArea)
        self._message_field = TextEdit(messaging_names.inputScrollView_messageInputField_TextArea)
        self._emoji_button = Button(messaging_names.mainWindow_statusChatInputEmojiButton_StatusFlatRoundButton)
        self._token_button = Button(messaging_names.mainWindow_statusChatInputTokenButton)
        self._thread_button = Button(messaging_names.mainWindow_statusChatInputThreadButton)
        self._payment_request_preview = QObject(messaging_names.paymentRequestMiniCard)
        self._image_button = Button(messaging_names.mainWindow_imageBtn_StatusFlatRoundButton)
        self._link_preview_title = QObject(messaging_names.mainWindow_linkPreviewTitleText_StatusBaseText)
        self._link_preview_preview_subtitle = QObject(messaging_names.mainWindow_linkPreviewSubtitleText_StatusBaseText)
        self._link_preview_show_preview = QObject(messaging_names.mainWindow_titleText_StatusBaseText)
        self._link_preview_show_description = QObject(messaging_names.mainWindow_subtitleText_StatusBaseText)
        self._link_preview_card = QObject(messaging_names.mainWindow_settingsCard_LinkPreviewSettingsCard)
        self._options_combobox = QObject(messaging_names.mainWindow_optionsComboBox_ComboBox)
        self._close_preview_button = QObject(messaging_names.mainWindow_closeLinkPreviewButton_StatusFlatRoundButton)
        self._send_message_button = Button(messaging_names.mainWindow_statusChatInputSendButton)
        self._mention_suggestions = MentionSuggestionsPopup()

    def wait_until_appears(self, timeout_msec: int = configs.timeouts.UI_LOAD_TIMEOUT_MSEC, check_interval=0.5):
        super().wait_until_appears(timeout_msec, check_interval)
        self._chat_input.wait_until_appears(timeout_msec)
        self._message_field.wait_until_appears(timeout_msec)
        return self

    @property
    @allure.step('Get chat input height')
    def chat_input_height(self) -> int:
        return self._chat_input.wait_until_appears().height

    @property
    @allure.step('Chat input handle is visible')
    def chat_input_handle_visible(self) -> bool:
        return self._chat_input_handle.is_visible

    @property
    @allure.step('Get chat input text')
    def chat_input_text(self) -> str:
        return self._message_field.wait_until_appears().text

    @allure.step('Wait until chat input height changes from {1}')
    def wait_for_chat_input_height_change(self, previous_height: int, timeout_msec: int = None) -> int:
        timeout_msec = timeout_msec or configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        assert driver.wait_until(
            lambda: abs(self.chat_input_height - previous_height) >= 20,
            timeout_msec,
        ), f'Chat input height stayed at {self.chat_input_height} (was {previous_height})'
        return self.wait_until_chat_input_height_settles(timeout_msec)

    @allure.step('Wait until the chat input height stops changing')
    def wait_until_chat_input_height_settles(self, timeout_msec: int = None) -> int:
        timeout_msec = timeout_msec or configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        samples = []

        def settled() -> bool:
            samples.append(self.chat_input_height)
            if len(samples) < 4:
                return False
            recent = samples[-4:]
            return max(recent) - min(recent) < 3

        assert driver.wait_until(settled, timeout_msec), (
            f'Chat input height kept changing around {self.chat_input_height}'
        )
        return self.chat_input_height

    @allure.step('Tap the chat input handle')
    def tap_chat_input_handle(self):
        before = self.chat_input_height
        self._chat_input_handle.wait_until_appears().click()
        self.wait_for_chat_input_height_change(before)
        return self

    @allure.step('Wait until the chat input is about {1} px tall')
    def wait_until_chat_input_near_height(self, height: int, timeout_msec: int = None) -> int:
        timeout_msec = timeout_msec or configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        assert driver.wait_until(
            lambda: abs(self.chat_input_height - height) < 20,
            timeout_msec,
        ), f'Chat input height stayed at {self.chat_input_height}, expected about {height}'
        return self.chat_input_height

    @allure.step('Collapse the chat input')
    def collapse_chat_input(self, collapsed_height: int):
        # A tap from a height below the maximum expands first, then a second tap collapses.
        if abs(self.chat_input_height - collapsed_height) < 20:
            return self
        self.tap_chat_input_handle()
        if abs(self.chat_input_height - collapsed_height) >= 20:
            self.tap_chat_input_handle()
        self.wait_until_chat_input_near_height(collapsed_height)
        return self

    @allure.step('Drag the chat input handle up')
    def drag_chat_input_handle_up(self, distance: int = 160):
        handle = self._chat_input_handle.wait_until_appears()
        column = self._chat_column.wait_until_appears()
        before = self.chat_input_height
        # Mouse events need a QML item, not the window, and use that item's
        # coordinates. The chat column stays put while the handle moves up.
        handle_bounds = handle.bounds
        column_bounds = column.bounds
        start_x = int(handle_bounds.x - column_bounds.x + handle_bounds.width / 2)
        start_y = int(handle_bounds.y - column_bounds.y + handle_bounds.height / 2)
        driver.mouse.press_and_move(
            column.object,
            start_x,
            start_y,
            start_x,
            max(1, start_y - distance),
            step=4,
            sleep=0.01,
        )
        self.wait_for_chat_input_height_change(before)
        return self

    @allure.step('Drag across the chat input text')
    def drag_across_chat_input_text(self):
        field = self._message_input_area.wait_until_appears()
        y = max(1, field.height // 2)
        driver.mouse.press_and_move(field.object, 12, y, max(24, field.width // 3), y, step=4, sleep=0.01)
        return self

    @allure.step('Type a long message in the chat input')
    def type_long_message(self, message: str, lines: int = 8):
        before = self.chat_input_height
        self._message_field.wait_until_appears()
        # Newlines in type_text do not become line breaks, so set the text itself.
        self._message_field.set_text_property(('line\n' * lines) + message)
        self.wait_for_chat_input_height_change(before)
        return self

    @property
    @allure.step('Mention suggestions are visible')
    def mention_suggestions_visible(self) -> bool:
        return self._mention_suggestions.is_visible

    @allure.step('Choose mention of {1} in the chat input')
    def choose_mention(self, display_name: str):
        self._message_field.wait_until_appears()
        self._message_field.click()
        self._message_field.clear(verify=False)
        driver.type_text(self._message_field.object, '@')
        self._mention_suggestions.wait_until_appears()
        filter_text = MentionSuggestionsPopup.mention_filter_text(display_name)
        driver.type_text(self._message_field.object, filter_text)
        self._mention_suggestions.select(display_name)
        return self

    @property
    @allure.step('Get group name')
    def group_name(self) -> str:
        return self._group_name_label.text

    @property
    def chat_toolbar_title_visible(self) -> bool:
        return self._group_name_label.is_visible

    @allure.step('Get open chat name from the toolbar')
    def toolbar_chat_name(self) -> str:
        if not self.chat_toolbar_title_visible:
            return ''
        return self.group_name

    @property
    def chat_to_status_bot_tile_visible(self) -> bool:
        return self._chat_to_bot_tile.is_visible

    @allure.step('Click Chat to Status team bot on the landing page')
    def click_chat_to_status_bot_tile(self):
        self._chat_to_bot_tile.wait_until_appears().click()

    @allure.step('Click Chat to Status team bot tile when it is visible')
    def click_chat_to_status_bot_tile_if_visible(self):
        if self._chat_to_bot_tile.is_visible:
            self._chat_to_bot_tile.click()

    @allure.step('Get group welcome message')
    def group_welcome_message(self) -> str:
        for delegate in walk_children(self._group_chat_message_item.wait_until_appears().object):
            if getattr(delegate, 'id', '') == 'msgDelegate':
                for item in walk_children(delegate):
                    if getattr(item, 'id', '') == 'descText':
                        return str(item.text)

    @property
    @allure.step('Get gray text from message area')
    def gray_text_from_message_area(self) -> str:
        placeholder = driver.wait_exists(
            self._message_input_area.real_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ).placeholderText
        return str(placeholder) if placeholder is not None else ''

    @property
    @allure.step('Get enabled state of message area')
    def is_message_area_enabled(self) -> bool:
        return bool(driver.wait_exists(
            self._message_input_area.real_name,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ).enabled)

    @allure.step('Click more options button')
    def open_more_options(self):
        self._more_button.wait_until_appears()
        MessageContextMenuPopup().dismiss_if_visible(self._more_button)
        self._more_button.click()

    @allure.step('Choose edit group name option')
    def open_edit_group_name_form(self):
        self.open_more_options()
        self._edit_menu_item.wait_until_appears().click()
        return EditGroupNameAndImagePopup().wait_until_appears()

    @allure.step('Choose leave group option')
    def leave_group(self):
        last_error: typing.Optional[BaseException] = None
        for _ in range(2):
            try:
                self.open_more_options()
                self._leave_group_item.wait_until_appears().click()
                return LeaveGroupPopup().wait_until_appears()
            except TimeoutError as err:
                last_error = err
        raise last_error  # type: ignore[misc]

    @allure.step('Open payment request modal')
    def open_payment_request_modal(self) -> PaymentRequestPopup:
        self._token_button.click()
        return PaymentRequestPopup().wait_until_appears()

    @allure.step('Start a new thread from the composer')
    def start_new_thread_from_composer(self):
        self._thread_button.wait_until_appears().click()
        assert driver.wait_until(
            lambda: self._thread_button.is_checked,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), 'Thread toggle did not turn on'

    @allure.step('Wait for payment request preview in composer')
    def wait_for_payment_request_preview(self) -> QObject:
        return self._payment_request_preview.wait_until_appears()

    @allure.step('Send message to group chat')
    def send_message_to_group_chat(self, message: str):
        self.type_message(message)
        self.confirm_sending_message()

    @allure.step('Send message with @mention of {1}')
    def send_message_mentioning(self, display_name: str):
        self._message_field.wait_until_appears()
        self._message_field.click()
        self._message_field.clear(verify=False)
        driver.type_text(self._message_field.object, '@')
        self._mention_suggestions.wait_until_appears()
        filter_text = MentionSuggestionsPopup.mention_filter_text(display_name)
        driver.type_text(self._message_field.object, filter_text)
        self._mention_suggestions.select(display_name)
        self.confirm_sending_message()

    @allure.step('Type text to message field')
    def type_message(self, message: str):
        self._message_field.wait_until_appears()
        self._message_field.click()
        self._message_field.set_text_property(message)

    @allure.step('Wait until spell check reports issues')
    def wait_for_spell_issues(self):
        assert driver.wait_until(
            lambda: self._message_field.has_spell_issues(),
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), 'Spell check did not report any issues'

    @allure.step('Wait until spell check reports no issues')
    def wait_for_no_spell_issues(self):
        assert driver.wait_until(
            lambda: self._message_field.has_no_spell_issues(),
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), 'Spell check still reports issues'

    @allure.step('Apply spelling suggestion {3} for {2}')
    def apply_spelling_suggestion(self, text: str, word: str, suggestion: str):
        self.type_message(text)
        self.wait_for_spell_issues()
        position = text.find(word) + 2
        self._message_field.right_click_at_character(position)
        ChatInputEditMenu().wait_until_appears().select_spelling_suggestion(suggestion)

    @allure.step('Confirm sending message')
    def confirm_sending_message(self):
        assert driver.wait_until(
            lambda: self._send_message_button.is_enabled,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), 'Send button stayed disabled after composing message'
        self._send_message_button.click()

    @allure.step('Click options combobox')
    def click_options(self):
        self._options_combobox.click()
        return LinkPreviewOptionsPopup().wait_until_appears()

    @allure.step('Close link preview popup by clicking preview bubble area')
    def close_link_preview_popup(self):
        self._link_preview_card.click()
        return self

    @allure.step('Get text of title of link preview bubble')
    def get_link_preview_bubble_title(self, timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC) -> str:
        return _wait_visible_object_text(self._link_preview_title, timeout_msec)

    @allure.step('Get text of description of link preview bubble')
    def get_link_preview_bubble_description(self, timeout_msec: int = configs.timeouts.APP_LOAD_TIMEOUT_MSEC) -> str:
        return _wait_visible_object_text(self._link_preview_preview_subtitle, timeout_msec)

    @allure.step('Get text of title of show link preview bubble')
    def get_show_link_preview_bubble_title(self) -> str:
        return str(self._link_preview_show_preview.object.text)

    @allure.step('Get text of description of show link preview bubble')
    def get_show_link_preview_bubble_description(self) -> str:
        return str(self._link_preview_show_description.object.text)

    @allure.step('Get close button visibility state')
    def does_close_button_exist(self) -> bool:
        return self._close_preview_button.is_visible

    @allure.step('Send sticker to chat')
    def send_sticker_to_chat(self, sticker: Sticker = None, url: str = ''):
        sticker = sticker or random_sticker()
        self._chat_input.object.selectStickerForTest(sticker.hash, sticker.pack_id, url)

    @allure.step('Send emoji to chat')
    def send_emoji_to_chat(self, emoji: str):
        self._emoji_button.click()
        EmojiPopup().wait_until_appears().select(emoji)
        self.send_message()

    @allure.step('Send image to chat')
    def send_image_to_chat(self, path_or_base64):
        self.choose_image(path_or_base64)
        self.send_message()

    @allure.step('Attach images to chat input')
    def choose_images(self, paths):
        for path in paths:
            self.choose_image(path)
        return self

    @allure.step('Send image album to chat')
    def send_images_to_chat(self, paths):
        self.choose_images(paths)
        self.send_message()

    @allure.step('Start a thread from the main chat input')
    def start_thread(self, text: str, title: str = '', images=()):
        if text:
            self.type_message(text)
        chat_input = self._chat_input.object
        chat_input.initialThreadName = title
        chat_input.startNewThread = True
        self.choose_images(images)
        self.send_message()

    @allure.step('Send GIF URL to chat')
    def send_gif_to_chat(self, url: str):
        chat_input = self._chat_input.object
        try:
            chat_input.selectGifUrlForTest(url)
            return
        except AttributeError:
            pass
        self.type_message(url)
        self.confirm_sending_message()

    @allure.step('Choose image')
    def choose_image(self, path_or_base64):
        # check if input is base64 or path
        if isinstance(path_or_base64, str) and path_or_base64.startswith('data:image/'):
            self._chat_input.object.selectImageString(path_or_base64)  # if base64, pass as is
        else:
            fileuri = pathlib.Path(str(path_or_base64)).as_uri()  # if path, convert to path uri
            self._chat_input.object.selectImageString(fileuri)

    @allure.step('Confirm sending message')
    def send_message(self):
        assert driver.wait_until(
            lambda: self._send_message_button.is_enabled,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), 'Send button stayed disabled'
        self._send_message_button.click()

    @allure.step('Remove member from chat')
    def remove_member_from_chat(self, member):
        self.open_more_options()
        self._add_remove_item.wait_until_appears().click()
        from gui.screens.messages.panels import ToolBar
        tool_bar = ToolBar().wait_until_appears()
        tool_bar.click_contact_close_icon(member)
        tool_bar.confirm_button.wait_until_appears().click()

    @allure.step('Clear chat history option')
    def clear_history(self):
        self.open_more_options()
        self._clear_history_item.wait_until_appears().click()
        clear_history_popup = ClearChatHistoryPopup().wait_until_appears()
        clear_history_popup.confirm_clearing_chat()

    @allure.step('Clear group chat history option')
    def clear_group_chat_history(self):
        self.open_more_options()
        self._clear_group_chhat_history_item.wait_until_appears().click()
        clear_history_popup = ClearChatHistoryPopup().wait_until_appears()
        clear_history_popup.confirm_clearing_chat()

    @allure.step('Close chat')
    def close_chat(self):
        self.open_more_options()
        self._close_chat_item.wait_until_appears().click()
        CloseChatPopup().wait_until_appears().confirm_closing_chat()



class MessageQuickActions(QObject):
    def __init__(self, message: Message, mode: str = 'right_click'):
        super().__init__(messaging_names.messageContextView)
        self._message = message
        self._mode = mode
        self._expand_button = Button(messaging_names.chatMessageViewDelegate_messageContextMenuExpandButton)
        self._pin_button = Button(messaging_names.chatMessageViewDelegate_messageContextMenuPinButton)
        self._unpin_button = Button(messaging_names.chatMessageViewDelegate_messageContextMenuUnpinButton)
        self._edit_button = Button(messaging_names.chatMessageViewDelegate_messageContextMenuEditButton)
        self._edit_menu_item = Button(messaging_names.chatMessageViewDelegate_messageContextMenuEditMenuItem)
        self._delete_button = Button(messaging_names.chatMessageViewDelegate_messageContextMenuDeleteButton)
        self._reply_button = Button(messaging_names.chatMessageViewDelegate_messageContextMenuReplyButton)
        self._reply_menu_item = Button(messaging_names.chatMessageViewDelegate_messageContextMenuReplyMenuItem)
        self._open_thread_menu_item = Button(
            messaging_names.chatMessageViewDelegate_messageContextMenuOpenThreadMenuItem)
        self._copy_link_menu_item = Button(
            messaging_names.chatMessageViewDelegate_messageContextMenuCopyLinkMenuItem)
        self._reply_panel = QObject(messaging_names.mainWindow_replyPanel_StatusChatInputReplyPanel)
        self._edit_message_field = TextEdit(messaging_names.inputScrollView_messageInputField_TextArea)
        self._message_input_area = TextEdit(messaging_names.inputScrollView_messageInputField_TextArea)
        self._send_message_button = Button(messaging_names.mainWindow_statusChatInputSendButton)

    def _edit_action(self) -> Button:
        return self._edit_menu_item if self._mode == 'right_click' else self._edit_button

    def _reply_action(self) -> Button:
        return self._reply_menu_item if self._mode == 'right_click' else self._reply_button

    def _open_context_menu(self):
        if self._mode == 'right_click':
            self._message.open_context_menu_for_message()
            return

        if self._message.delegate_button is None:
            raise LookupError('Message delegate not found; cannot open quick actions')

        last_error = None

        def menu_ready():
            nonlocal last_error
            try:
                self._message.delegate_button.hover()
                return self.is_visible
            except Exception as error:
                last_error = error
                return False

        timeout_msec = configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        if not driver.wait_until(menu_ready, timeout_msec):
            raise TimeoutError(
                f'Message context menu was not ready within {timeout_msec} ms; '
                f'last error was {last_error!r}'
            )

    def _expand_collapsed_menu(self):
        if self._mode == 'right_click':
            return self

        timeout_msec = configs.timeouts.UI_LOAD_TIMEOUT_MSEC
        try:
            self._expand_button.wait_until_appears(timeout_msec)
        except TimeoutError:
            return self
        self._expand_button.click()
        assert driver.wait_until(
            lambda: self.is_visible and self._pin_button.is_visible,
            timeout_msec,
        ), f'Message context menu did not expand within {timeout_msec} ms'
        return self

    def expand(self):
        self._open_context_menu()
        return self._expand_collapsed_menu()

    @allure.step('Click pin button')
    def pin_message(self):
        self._open_context_menu()
        self._expand_collapsed_menu()
        self._pin_button.wait_until_appears().click()

    @allure.step('Click unpin button')
    def unpin_message(self):
        self._open_context_menu()
        self._expand_collapsed_menu()
        self._unpin_button.wait_until_appears().click()

    @allure.step('Edit message and save changes')
    def edit_message(self, text: str, thread_panel: bool = False):
        self._open_context_menu()
        self._edit_action().wait_until_appears().click()
        if thread_panel:
            field = TextEdit(messaging_names.threadMessageInputField)
            send_button = Button(messaging_names.threadSendButton)
        else:
            field = self._edit_message_field
            send_button = self._send_message_button
        field.wait_until_appears()
        field.set_text_property(text)
        send_button.wait_until_enabled().click()

    @allure.step('Delete message')
    def delete_message(self):
        self.expand()
        self._delete_button.click()
        ConfirmationMessagePopup().wait_until_appears().delete_button.click()

    @allure.step('Copy link to message')
    def copy_link(self) -> str:
        self._open_context_menu()
        self._expand_collapsed_menu()
        self._copy_link_menu_item.wait_until_appears().click()
        return str(pyperclip.paste())

    @allure.step('Create thread from message')
    def create_thread(self):
        self._open_context_menu()
        self._expand_collapsed_menu()
        self._open_thread_menu_item.wait_until_appears().click()

    @allure.step('Pin action is visible in message context menu')
    def is_pin_action_visible(self) -> bool:
        return self._context_menu_action_visible(self._pin_button)

    @allure.step('Start reply')
    def reply(self):
        self._open_context_menu()
        self._reply_action().wait_until_appears().click()
        return self

    @allure.step('Reply to own message')
    def reply_own_message(self, text: str):
        self.reply()
        assert self._reply_panel.exists
        self._message_input_area.set_text_property(text)
        assert driver.wait_until(
            lambda: self._send_message_button.is_enabled,
            configs.timeouts.UI_LOAD_TIMEOUT_MSEC,
        ), 'Send button stayed disabled after reply text'
        self._send_message_button.click()

    def _dismiss_context_menu(self):
        popup = MessageContextMenuPopup()
        if not popup.is_visible:
            return
        # The menu can overlap the centre of the input, so hover the end of the input farther from it.
        menu = driver.bounds(popup.object)
        field = driver.bounds(self._message_input_area.object)
        left_gap = menu.x - field.x
        right_gap = (field.x + field.width) - (menu.x + menu.width)
        x = 10 if left_gap >= right_gap else field.width - 10
        driver.move(self._message_input_area.object, x, field.height // 2)
        driver.wait_until(lambda: not popup.is_visible, MessageContextMenuPopup._DISMISS_TIMEOUT_MSEC)

    def _context_menu_action_visible(self, action: Button) -> bool:
        try:
            self._open_context_menu()
            self._expand_collapsed_menu()
        except (LookupError, TimeoutError):
            self._dismiss_context_menu()
            return False
        try:
            return action.is_visible
        finally:
            self._dismiss_context_menu()

    @allure.step('Delete button is visible')
    def is_delete_button_visible(self) -> bool:
        return self._context_menu_action_visible(self._delete_button)

