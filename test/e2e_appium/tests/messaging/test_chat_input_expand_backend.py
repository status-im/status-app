"""Expandable chat input on the phone, with a headless backend as counterparty."""

import uuid

import pytest

from support.peer_chat_state import ensure_peer_chat_visible
from tests.messaging.peer_base import PeerChatBase


def _unique_message(prefix: str = "expand") -> str:
    return f"{prefix}_{uuid.uuid4().hex[:8]}"


@pytest.mark.messaging
@pytest.mark.backend_peer
@pytest.mark.portrait
@pytest.mark.device_count(1)
@pytest.mark.timeout(1200)
@pytest.mark.xfail_ios(
    "test code: the chat input handle is not in the iOS accessibility tree"
)
class TestChatInputExpand(PeerChatBase):
    """The handle resizes the chat input without losing the draft, the keyboard, or new messages."""

    async def test_chat_input_expands_from_the_handle(self) -> None:
        chat_page = self.chat_page()
        draft = _unique_message("draft")
        long_note = "\n".join(_unique_message("line") for _ in range(8))
        sent = _unique_message("sent")

        async with self.step("The chat input handle is visible"):
            assert chat_page.chat_input_handle_visible(), (
                "Chat input handle is not visible"
            )
            collapsed = chat_page.chat_input_height()
            assert collapsed > 0, "Chat input height could not be read"

        async with self.step("Tap the handle and the chat input grows"):
            assert chat_page.tap_chat_input_handle(), (
                "Tapping the handle did not change the chat input height"
            )
            assert chat_page.chat_input_height() >= collapsed + 20
            assert chat_page.tap_chat_input_handle(), (
                "Tapping the handle did not collapse the chat input"
            )

        async with self.step("Swipe the handle up, then down"):
            assert chat_page.drag_chat_input_handle(up=True), (
                "Swipe up on the handle did not change the chat input height"
            )
            taller = chat_page.chat_input_height()
            assert chat_page.drag_chat_input_handle(up=False), (
                "Swipe down on the handle did not change the chat input height"
            )
            assert chat_page.chat_input_height() < taller

        async with self.step("The keyboard stays open while the handle is dragged"):
            assert chat_page.focus_chat_input(), "Could not focus the chat input"
            assert chat_page.keyboard_shown(), "Keyboard did not open for the chat input"
            before_drag = chat_page.chat_input_height()
            assert chat_page.drag_chat_input_handle(up=True), (
                "Dragging the handle did not change the chat input height"
            )
            assert chat_page.keyboard_shown(), (
                "Keyboard closed while the chat input handle was dragged"
            )
            assert abs(chat_page.chat_input_height() - before_drag) >= 20

        async with self.step("A long note grows the chat input, then send collapses it"):
            while chat_page.chat_input_height() > collapsed + 20:
                if not chat_page.tap_chat_input_handle():
                    break
            before_note = chat_page.chat_input_height()
            first_line = long_note.split("\n", 1)[0]
            assert chat_page.type_chat_input(long_note), "Could not type a long note"
            # On Android the panel rect can stay flat while lines wrap inside it.
            assert chat_page.wait_for_condition(
                lambda: chat_page.chat_input_height() > before_note
                or first_line in chat_page.chat_input_text(),
                timeout=self.UI_TIMEOUT,
            ), "Long note did not grow the chat input or land in the field"
            assert chat_page.send_message(sent), f"Failed to send {sent!r}"
            assert chat_page.message_exists(sent, timeout=self.UI_TIMEOUT), (
                f"Sent note {sent!r} is not in the chat"
            )
            await self.await_on_peer(sent)
            assert chat_page.wait_for_condition(
                lambda: abs(chat_page.chat_input_height() - collapsed) < 40,
                timeout=self.UI_TIMEOUT,
            ), "Chat input stayed expanded after send"

        async with self.step("A draft stays after expanding and leaving the chat"):
            assert chat_page.type_chat_input(draft), "Could not type a draft"
            assert chat_page.tap_chat_input_handle(), (
                "Could not expand the chat input over the draft"
            )
            assert chat_page.return_to_chat_list(), "Could not go back to the chat list"
            chat_page = ensure_peer_chat_visible(self.device, self.peer)
            assert chat_page.wait_for_message_input(timeout=self.UI_TIMEOUT)
            assert draft in chat_page.chat_input_text(), (
                f"Draft {draft!r} was lost, chat input reads {chat_page.chat_input_text()!r}"
            )
            assert abs(chat_page.chat_input_height() - collapsed) < 40, (
                "Chat input stayed expanded after returning to the chat"
            )
            assert chat_page.type_chat_input(""), "Could not clear the draft"

        async with self.step("New peer notes stay reachable while the input is expanded"):
            for _ in range(8):
                filler = _unique_message("fill")
                self.send_from_peer(filler)
                await self.await_on_phone(chat_page, filler)
            assert chat_page.tap_chat_input_handle(), (
                "Could not expand the chat input before the unread check"
            )
            incoming = _unique_message("incoming")
            self.send_from_peer(incoming)
            newest_visible = chat_page.message_exists(incoming, timeout=self.CROSS_DEVICE_TIMEOUT)
            assert newest_visible or chat_page.recent_messages_button_visible(timeout=10), (
                f"Peer note {incoming!r} is neither in the chat nor behind the recent-messages button"
            )
            if chat_page.recent_messages_button_visible(timeout=3):
                assert chat_page.open_recent_messages(), "Could not open recent messages"
            if chat_page.chat_input_height() > collapsed + 20:
                assert chat_page.tap_chat_input_handle(), (
                    "Could not collapse the chat input after the unread check"
                )
            assert chat_page.message_exists(incoming, timeout=self.UI_TIMEOUT), (
                f"Peer note {incoming!r} is not visible after collapsing the chat input"
            )

        async with self.step("A horizontal swipe from the handle returns to the chat list"):
            assert chat_page.chat_input_handle_visible(), (
                "Chat input handle is not visible before the horizontal swipe"
            )
            assert chat_page.swipe_from_handle_to_chat_list(), (
                "Horizontal swipe from the chat input handle did not show the chat list"
            )
