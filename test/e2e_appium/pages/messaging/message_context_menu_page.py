
import time

from selenium.webdriver.common.actions import interaction
from selenium.webdriver.common.actions.action_builder import ActionBuilder
from selenium.webdriver.common.actions.pointer_input import PointerInput

from locators.messaging.chat_locators import ChatLocators
from locators.messaging.message_context_menu_locators import (
    EmojiPickerLocators,
    MessageContextMenuLocators,
)
from support.app_foreground import foreground_package, status_in_front
from support.platform import is_ios

from ..base_page import BasePage
from .chat_page import ChatPage


def _rect_of(element):
    """An element's rect for a log line, never raising."""
    try:
        return element.rect
    except Exception as exc:
        return f"unavailable ({exc})"


class MessageContextMenuPage(BasePage):
    """Page object for the Message Context Menu.

    Provides actions for interacting with messages via the context menu:
    - Reply to message
    - Edit message (own messages only)
    - Delete message (own messages only)
    - Copy message
    - Pin/Unpin message
    - React with emoji

    Usage:
        chat_page = ChatPage(driver)
        chat_page.send_message("Hello")

        context_menu = MessageContextMenuPage(driver)
        context_menu.long_press_message("Hello")
        context_menu.tap_reply()
    """

    def __init__(self, driver):
        super().__init__(driver)
        self.locators = MessageContextMenuLocators()
        self.emoji_locators = EmojiPickerLocators()
        self.chat_locators = ChatLocators()

    def is_displayed(self, timeout: int = 5) -> bool:
        """Check if the context menu is currently visible."""
        return self.is_element_visible(self.locators.MENU_CONTAINER, timeout=timeout)

    def wait_until_hidden(self, timeout: int = 10) -> bool:
        """Wait for the context menu to close."""
        return self.wait_for_condition(
            lambda: not self.is_displayed(timeout=1),
            timeout=timeout,
            poll_interval=0.5,
        )

    def long_press_message(
        self,
        message_content: str,
        timeout: int = 10,
        duration_ms: int = 1000,
    ) -> bool:
        """Long-press a message to open the context menu.

        The message must be on screen, not merely in the accessibility tree: a
        delegate the ListView keeps in its cache buffer reports a rect the list
        has not scrolled to, and a press there lands on whatever is painted at
        that point. A present but off-screen message is swiped towards, and the
        delegate pressed must be on screen and no longer moving.
        """
        # An open keyboard halves the sheet: actions past the first fold get
        # clipped behind it and in-menu swipes land on the keys.
        try:
            self.hide_keyboard()
        except Exception:
            pass
        # Try exact match first, then partial match
        locators = (
            self.chat_locators.message_text_exact(message_content),
            self.chat_locators.message_text(message_content),
            self.chat_locators.message_content_desc_any(message_content),
        )

        element = self._find_message(locators, timeout)
        if not element:
            self.logger.error(f"Message '{message_content}' not found")
            return False

        settled = self._wait_until_settled(element)
        if settled is None:
            # The a11y node was replaced under us; press the live one, not the stale handle.
            element = self._find_message(locators, timeout)
            if not element:
                self.logger.error(f"Message '{message_content}' disappeared before the press")
                return False
            settled = self._wait_until_settled(element)
        if not settled:
            self.logger.warning(
                f"Message '{message_content}' never stopped moving; checking again before the press"
            )
        chat = ChatPage(self.driver)
        bounds = chat.chat_bounds()
        scrolled = 0
        if bounds is not None and not chat.message_on_screen(message_content, bounds):
            scrolled = self._scroll_message_into_view(chat, message_content, element, bounds)
        visible = self._settled_on_screen(chat, message_content, timeout, bool(scrolled), bounds)
        if visible is None:
            self.logger.error(
                "Message '%s' is in the tree but not on screen, or still moving, after %s swipe(s); "
                "last rect %s, list band %s",
                message_content, scrolled, _rect_of(element), bounds,
            )
            return False
        # Press the element that satisfied the rule: another delegate carrying the
        # same text may be first in the tree and off screen.
        element = visible

        # Try W3C Actions first, then mobile: longClickGesture as fallback.
        # Different BrowserStack devices respond to different gesture APIs.
        for attempt, strategy in enumerate(("w3c", "mobile_gesture"), start=1):
            try:
                if strategy == "w3c":
                    actions = ActionBuilder(
                        self.driver,
                        mouse=PointerInput(interaction.POINTER_TOUCH, "finger"),
                    )
                    actions.pointer_action.move_to(element)
                    actions.pointer_action.pointer_down()
                    actions.pointer_action.pause(duration_ms / 1000)
                    actions.pointer_action.pointer_up()
                    actions.perform()
                else:
                    self.driver.execute_script(
                        "mobile: longClickGesture",
                        {"elementId": element.id, "duration": duration_ms + 500},
                    )
            except Exception as e:
                self.logger.debug("Long-press strategy %s failed: %s", strategy, e)
                continue

            if self.is_displayed(timeout=5):
                self.logger.info("Context menu opened for message '%s' (strategy=%s)", message_content, strategy)
                return True
            self.logger.debug("Context menu not visible after %s long-press (attempt %d)", strategy, attempt)

        self.logger.warning("Context menu did not appear after all long-press strategies")
        return False

    def _scroll_message_into_view(
        self, chat: ChatPage, message_content: str, element, bounds, max_swipes: int = 3,
    ) -> int:
        """Swipe the chat log towards ``element`` until ``message_content`` is on
        screen or ``max_swipes`` is spent. Returns how many swipes were made."""
        toolbar_bottom, composer_top, _ = bounds
        list_height = composer_top - toolbar_bottom
        if list_height <= 0:
            return 0
        try:
            x = self.driver.get_window_size()["width"] // 2
        except Exception:
            x = 540
        swiped = 0
        for _ in range(max_swipes):
            try:
                rect = element.rect
            except Exception:
                rect = {}
            # Only a rect above the toolbar means older content; a zero rect is a
            # delegate wholly off the display and is treated as newer, below.
            towards_older = rect.get("height", 0) > 0 and rect.get("y", 0) < toolbar_bottom
            if towards_older:
                start_y = toolbar_bottom + int(list_height * 0.1)
                end_y = start_y + int(list_height * 0.4)
            else:
                start_y = composer_top - int(list_height * 0.1)
                end_y = start_y - int(list_height * 0.4)
            try:
                self.driver.swipe(x, start_y, x, end_y, duration=300)
            except Exception as exc:
                self.logger.debug("Swipe towards '%s' failed: %s", message_content, exc)
                return swiped
            swiped += 1
            # Appium returns when the gesture ends; the list flings on after it.
            self._wait_until_settled(element)
            if chat.message_on_screen(message_content, bounds):
                break
        return swiped

    def _settled_on_screen(
        self, chat: ChatPage, message_content: str, timeout, scrolled: bool, bounds,
        attempts: int = 2,
    ):
        """The on-screen delegate carrying ``message_content`` once it has stopped
        moving, or None.

        Settling is read on that delegate, not on the first match: a match off
        the display has a zero rect that stays the same while the list moves.
        """
        bounds = bounds or chat.chat_bounds()
        if bounds is None:
            return None
        for _ in range(attempts):
            visible = chat.visible_message(
                message_content, timeout=timeout, scrolled=scrolled, bounds=bounds,
            )
            if visible is None:
                return None
            if self._wait_until_settled(visible) and chat.rect_within_list(
                visible.rect, *bounds
            ):
                return visible
        return None

    def _find_message(self, locators, timeout):
        for locator in locators:
            element = self.find_element_safe(locator, timeout=timeout // 2)
            if element:
                return element
        return None

    def _wait_until_settled(
        self, element, timeout: float = 5.0, interval: float = 0.3
    ) -> bool | None:
        """Wait for the element to stop moving.

        MessageView.qml ignores a press-and-hold while the chat log is
        scrolling, and a message that has just arrived is exactly what the
        log is scrolling to.
        """
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            try:
                rect = element.rect
            except Exception:
                return None
            if rect == last:
                return True
            last = rect
            time.sleep(interval)
        return False

    def long_press_message_by_element(
        self,
        element,
        duration_ms: int = 1000,
    ) -> bool:
        """Long-press on a message element to open the context menu.

        Args:
            element: WebElement of the message to long-press.
            duration_ms: Duration of the long-press gesture in milliseconds.

        Returns:
            bool: True if context menu opened successfully.
        """
        try:
            actions = ActionBuilder(
                self.driver,
                mouse=PointerInput(interaction.POINTER_TOUCH, "finger"),
            )
            actions.pointer_action.move_to(element)
            actions.pointer_action.pointer_down()
            actions.pointer_action.pause(duration_ms / 1000)
            actions.pointer_action.pointer_up()
            actions.perform()

            return self.is_displayed(timeout=5)
        except Exception as e:
            self.logger.error(f"Long-press on element failed: {e}")
            return False

    def is_expanded(self, timeout: int = 2) -> bool:
        """Check if the menu is open in its expanded state."""
        if not self.is_displayed(timeout=timeout):
            return False
        return not self.is_element_visible(self.locators.EXPAND_BUTTON, timeout=1)

    def tap_expand(self, timeout: int = 5) -> bool:
        """Expand the menu from its collapsed single-row state.

        Idempotent — an already-expanded menu returns True.

        Returns:
            bool: True if the menu is open and expanded.
        """
        if not self.is_displayed(timeout=2):
            self.logger.error("Context menu not visible when trying to expand")
            return False

        if self.is_element_visible(self.locators.EXPAND_BUTTON, timeout=3):
            if not self.try_click(self.locators.EXPAND_BUTTON, timeout=timeout):
                self.logger.error("Failed to tap the expand button")
                return False

        # Success is positive: the menu must still be open with the expand
        # button gone. A tap that dismissed the menu must not read as expanded.
        if not self.wait_for_condition(
            lambda: self.is_expanded(timeout=1), timeout=timeout
        ):
            self.logger.error("Menu is not open in the expanded state")
            return False

        self.logger.info("Context menu expanded")
        return True

    def _tap_menu_action(self, locator: tuple, action_name: str, timeout: int = 5) -> bool:
        """Tap a menu action, expanding the menu first when the action needs it."""
        if not self.is_displayed(timeout=2):
            self.logger.error(f"Context menu not visible when trying to tap {action_name}")
            return False

        # Some actions exist only in the expanded menu: delete always, pin on
        # own messages (edit takes the compact slot).
        if not self.is_element_visible(locator, timeout=1) and not self.is_expanded(timeout=1):
            if not self.tap_expand(timeout=timeout):
                return False

        if not self.try_click(locator, timeout=timeout):
            self.logger.error(f"Failed to tap {action_name}")
            return False

        self.logger.info(f"Tapped {action_name}")
        return True

    # ===== Primary Actions =====

    def tap_reply(self, timeout: int = 5) -> bool:
        """Tap 'Reply to' to start replying to the message.

        Returns:
            bool: True if reply action was triggered.
        """
        return self._tap_menu_action(self.locators.REPLY_TO, "Reply to", timeout)

    def tap_edit(self, timeout: int = 5) -> bool:
        """Tap 'Edit message' to edit own message.

        Note: Only visible for user's own messages.

        Returns:
            bool: True if edit action was triggered.
        """
        return self._tap_menu_action(self.locators.EDIT_MESSAGE, "Edit message", timeout)

    def tap_delete(self, timeout: int = 5) -> bool:
        """Tap 'Delete message' to delete own message.

        Note: Only visible for user's own messages or if user is admin.

        Returns:
            bool: True if delete action was triggered.
        """
        return self._tap_menu_action(self.locators.DELETE_MESSAGE, "Delete message", timeout)

    def tap_copy(self, timeout: int = 5) -> bool:
        """Tap 'Copy message' to copy message text to clipboard.

        Returns:
            bool: True if copy action was triggered.
        """
        return self._tap_menu_action(self.locators.COPY_MESSAGE, "Copy message", timeout)

    def tap_pin(self, timeout: int = 5) -> bool:
        """Tap 'Pin' or 'Unpin' to toggle message pin status.

        Returns:
            bool: True if pin/unpin action was triggered.
        """
        return self._tap_menu_action(self.locators.PIN_MESSAGE, "Pin/Unpin", timeout)

    def tap_mark_as_unread(self, timeout: int = 5) -> bool:
        """Tap 'Mark as unread' to mark conversation unread from this message.

        Returns:
            bool: True if mark as unread action was triggered.
        """
        return self._tap_menu_action(self.locators.MARK_AS_UNREAD, "Mark as unread", timeout)

    # ===== Reactions =====

    def tap_quick_reaction(self, emoji: str, timeout: int = 5) -> bool:
        """Tap a quick reaction emoji from the reactions row.

        Args:
            emoji: The emoji character (e.g., '👍', '❤', '😂')
            timeout: Maximum wait time.

        Returns:
            bool: True if reaction was added.
        """
        locator = self.locators.quick_reaction_by_emoji(emoji)
        if not self.try_click(locator, timeout=timeout):
            self.logger.error(f"Failed to tap quick reaction '{emoji}'")
            return False

        self.logger.info(f"Added quick reaction '{emoji}'")
        return True

    # ===== Default Quick Reactions (shown in context menu) =====
    # These are the default quick reactions visible in the menu row

    def tap_grin(self, timeout: int = 5) -> bool:
        """Add grinning face (😀) reaction - first quick reaction."""
        return self._tap_menu_action(self.locators.REACTION_GRIN, "😀 reaction", timeout)

    def tap_smiley(self, timeout: int = 5) -> bool:
        """Add smiley (😃) reaction - second quick reaction."""
        return self._tap_menu_action(self.locators.REACTION_SMILEY, "😃 reaction", timeout)

    def tap_smile(self, timeout: int = 5) -> bool:
        """Add smile (😄) reaction - third quick reaction."""
        return self._tap_menu_action(self.locators.REACTION_SMILE, "😄 reaction", timeout)

    def tap_beam(self, timeout: int = 5) -> bool:
        """Add beaming (😁) reaction - fourth quick reaction."""
        return self._tap_menu_action(self.locators.REACTION_BEAM, "😁 reaction", timeout)

    def tap_laugh(self, timeout: int = 5) -> bool:
        """Add laughing (😆) reaction - fifth quick reaction."""
        return self._tap_menu_action(self.locators.REACTION_LAUGH, "😆 reaction", timeout)

    # ===== Additional Reactions (via emoji picker) =====
    # These may not be in the quick reactions row - use open_emoji_picker() first

    def tap_thumbs_up(self, timeout: int = 5) -> bool:
        """Add thumbs up (👍) reaction. May require emoji picker."""
        return self._tap_menu_action(self.locators.REACTION_THUMBS_UP, "👍 reaction", timeout)

    def tap_thumbs_down(self, timeout: int = 5) -> bool:
        """Add thumbs down (👎) reaction. May require emoji picker."""
        return self._tap_menu_action(self.locators.REACTION_THUMBS_DOWN, "👎 reaction", timeout)

    def tap_heart(self, timeout: int = 5) -> bool:
        """Add heart (❤) reaction. May require emoji picker."""
        return self._tap_menu_action(self.locators.REACTION_HEART, "❤ reaction", timeout)

    def tap_joy(self, timeout: int = 5) -> bool:
        """Add joy/tears of joy (😂) reaction. May require emoji picker."""
        return self._tap_menu_action(self.locators.REACTION_JOY, "😂 reaction", timeout)

    def tap_sad(self, timeout: int = 5) -> bool:
        """Add sad (😢) reaction. May require emoji picker."""
        return self._tap_menu_action(self.locators.REACTION_SAD, "😢 reaction", timeout)

    def tap_angry(self, timeout: int = 5) -> bool:
        """Add angry (😡) reaction. May require emoji picker."""
        return self._tap_menu_action(self.locators.REACTION_ANGRY, "😡 reaction", timeout)

    def open_emoji_picker(self, timeout: int = 5) -> bool:
        """Tap 'Add reaction' to open the full emoji picker.

        Returns:
            bool: True if emoji picker opened.
        """
        if not self.try_click(self.locators.ADD_REACTION_BUTTON, timeout=timeout):
            self.logger.error("Failed to tap Add reaction button")
            return False

        if self.is_element_visible(self.emoji_locators.POPUP_CONTAINER, timeout=5):
            self.logger.info("Emoji picker opened")
            return True

        self.logger.warning("Emoji picker did not appear")
        return False

    def select_emoji_from_picker(self, emoji: str, timeout: int = 5) -> bool:
        """Select an emoji from the emoji picker popup.

        Args:
            emoji: The emoji character to select.
            timeout: Maximum wait time.

        Returns:
            bool: True if emoji was selected.
        """
        locator = self.emoji_locators.emoji_by_character(emoji)
        if not self.try_click(locator, timeout=timeout):
            self.logger.error(f"Failed to select emoji '{emoji}' from picker")
            return False

        self.logger.info(f"Selected emoji '{emoji}' from picker")
        return True

    def dismiss(self, timeout: int = 5) -> bool:
        """Dismiss the context menu via Android BACK. Tapping outside at
        center-horizontal/10%-from-top lands on the chat header in
        portrait and opens ProfileDialog as a side-effect.
        """
        if not self.is_displayed(timeout=2):
            return self._status_still_in_front_after_dismiss()

        if is_ios(self.driver):
            closed = self.dismiss_popup_ios(self.locators.MENU_CONTAINER, timeout=timeout)
            return closed and self._status_still_in_front_after_dismiss()

        try:
            self.driver.back()
            hidden = self.wait_until_hidden(timeout=timeout)
            return hidden and self._status_still_in_front_after_dismiss()
        except Exception as e:
            self.logger.error(f"Failed to dismiss context menu: {e}")
            return False

    def _status_still_in_front_after_dismiss(self) -> bool:
        if status_in_front(self.driver):
            return True
        self.logger.error(
            "Status left the foreground after dismissing the context menu "
            "(current_package=%s)",
            foreground_package(self.driver) or "unknown",
        )
        return False

    # ===== Action Visibility Checks =====

    def is_reply_visible(self, timeout: int = 2) -> bool:
        """Check if Reply action is visible in the menu."""
        return self.is_element_visible(self.locators.REPLY_TO, timeout=timeout)

    def is_edit_visible(self, timeout: int = 2) -> bool:
        """Check if Edit action is visible (own messages only)."""
        return self.is_element_visible(self.locators.EDIT_MESSAGE, timeout=timeout)

    def is_delete_visible(self, timeout: int = 2) -> bool:
        """Check if Delete action is visible (own messages or admin)."""
        return self.is_element_visible(self.locators.DELETE_MESSAGE, timeout=timeout)

    def is_copy_visible(self, timeout: int = 2) -> bool:
        """Check if Copy action is visible."""
        return self.is_element_visible(self.locators.COPY_MESSAGE, timeout=timeout)

    def is_pin_visible(self, timeout: int = 2) -> bool:
        """Check if Pin/Unpin action is visible."""
        return self.is_element_visible(self.locators.PIN_MESSAGE, timeout=timeout)

    def is_mark_unread_visible(self, timeout: int = 2) -> bool:
        """Check if Mark as unread action is visible."""
        return self.is_element_visible(self.locators.MARK_AS_UNREAD, timeout=timeout)

    # ===== Compound Actions =====

    def reply_to_message(
        self,
        message_content: str,
        reply_text: str,
        timeout: int = 10,
    ) -> bool:
        """Long-press a message and reply to it.

        Args:
            message_content: The message text to reply to.
            reply_text: The reply message text.
            timeout: Maximum wait time for each operation.

        Returns:
            bool: True if reply was sent successfully.
        """
        if not self.long_press_message(message_content, timeout=timeout):
            return False

        if not self.tap_reply(timeout=timeout):
            return False

        # Type and send the reply (assumes reply input is focused)
        from pages.messaging.chat_page import ChatPage
        chat = ChatPage(self.driver)
        return chat.send_message(reply_text, timeout=timeout)

    def confirm_delete(self, timeout: int = 5) -> bool:
        """Confirm the delete message dialog.

        Call this after tap_delete() when the confirmation dialog appears.

        Returns:
            bool: True if confirmation was successful.
        """
        # Wait for confirmation dialog
        if not self.is_element_visible(
            self.locators.DELETE_CONFIRMATION_DIALOG, timeout=timeout
        ):
            self.logger.warning("Delete confirmation dialog not visible")
            return False

        if not self.try_click(self.locators.DELETE_CONFIRMATION_BUTTON, timeout=timeout):
            self.logger.error("Failed to click delete confirmation button")
            return False

        self.logger.info("Confirmed message deletion")
        return True

    def delete_message(self, message_content: str, timeout: int = 10) -> bool:
        """Long-press a message and delete it (with confirmation).

        Args:
            message_content: The message text to delete.
            timeout: Maximum wait time for each operation.

        Returns:
            bool: True if message was deleted.
        """
        if not self.long_press_message(message_content, timeout=timeout):
            return False

        if not self.tap_delete(timeout=timeout):
            return False

        # Handle confirmation dialog
        return self.confirm_delete(timeout=timeout)

    def react_to_message(
        self,
        message_content: str,
        emoji: str = "👍",
        timeout: int = 10,
    ) -> bool:
        """Long-press a message and add a reaction.

        Args:
            message_content: The message text to react to.
            emoji: The emoji to react with (default: thumbs up).
            timeout: Maximum wait time for each operation.

        Returns:
            bool: True if reaction was added.
        """
        if not self.long_press_message(message_content, timeout=timeout):
            return False

        return self.tap_quick_reaction(emoji, timeout=timeout)
