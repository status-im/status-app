from ..base_locators import BaseLocators, object_name_pred, xpath_string


def _menu_reaction(code: str) -> tuple:
    """A quick-reaction button in the message context menu. On iOS the menu is
    not an element; its buttons carry the menu's path in their name."""
    return BaseLocators.xpath(
        f"//*[{object_name_pred('MessageContextMenuView')}]"
        f"//android.widget.Button[@content-desc='{code}']"
        f" | //XCUIElementTypeButton[contains(@name,'MessageContextMenuView') and @label='{code}']"
    )


class MessageContextMenuLocators(BaseLocators):
    """Locators for the Message Context Menu (long-press on message).
    
    QML: ui/imports/shared/views/chat/MessageContextMenuView.qml
    
    Note: These locators rely on objectName properties added to StatusAction
    components in MessageContextMenuView.qml. The objectName maps to resource-id
    in Appium.
    """

    # Menu container - StatusMenu with objectName "MessageContextMenuView"
    MENU_CONTAINER = BaseLocators.resource_id_contains("MessageContextMenuView")

    # Primary actions - using resource-id from objectName
    # Note: resource-id has full path prefix (e.g., QGuiApplication.mainWindow...messageContextMenu_replyTo)
    # so we use resource_id_contains() instead of id()
    REPLY_TO = BaseLocators.resource_id_contains("messageContextMenu_replyTo")
    EDIT_MESSAGE = BaseLocators.resource_id_contains("messageContextMenu_edit")
    # Substring match would also hit messageContextMenu_copySelection/_copyLink,
    # which sit before plain copy in the expanded menu's tree order.
    COPY_MESSAGE = BaseLocators.xpath(
        f"//*[{object_name_pred('messageContextMenu_copy')}"
        f" and not{object_name_pred('messageContextMenu_copySelection')}"
        f" and not{object_name_pred('messageContextMenu_copyLink')}]"
    )
    PIN_MESSAGE = BaseLocators.resource_id_contains("messageContextMenu_pin")
    MARK_AS_UNREAD = BaseLocators.resource_id_contains("messageContextMenu_markUnread")
    DELETE_MESSAGE = BaseLocators.resource_id_contains("messageContextMenu_delete")

    # Expand ("more") button. Every collapsed-row action sets visible:
    # !root.expanded in the QML, so this button hides exactly when the menu
    # is expanded — the single signal is_expanded() reads.
    EXPAND_BUTTON = BaseLocators.resource_id_contains("messageContextMenu_expand")

    # Quick reaction emojis - direct children of MessageContextMenuView ScrollView
    # Accessible.name is set to emojiId (Unicode hex code) in EmojiReaction.qml
    # e.g., "1f600" for 😀, "1f44d" for 👍
    
    # Emoji code mapping (Unicode hex codes used in content-desc):
    # 😀 = 1f600, 😃 = 1f603, 😄 = 1f604, 😁 = 1f601, 😆 = 1f606
    # 👍 = 1f44d, 👎 = 1f44e, ❤️ = 2764, 😂 = 1f602, 😢 = 1f622, 😡 = 1f621
    
    # Quick reactions shown in the menu (varies by app configuration)
    REACTION_GRIN = _menu_reaction("1f600")
    REACTION_SMILEY = _menu_reaction("1f603")
    REACTION_SMILE = _menu_reaction("1f604")
    REACTION_BEAM = _menu_reaction("1f601")
    REACTION_LAUGH = _menu_reaction("1f606")
    
    # Common reactions (may need to scroll or open picker)
    REACTION_THUMBS_UP = _menu_reaction("1f44d")
    REACTION_THUMBS_DOWN = _menu_reaction("1f44e")
    REACTION_HEART = _menu_reaction("2764")
    REACTION_JOY = _menu_reaction("1f602")
    REACTION_SAD = _menu_reaction("1f622")
    REACTION_ANGRY = _menu_reaction("1f621")
    
    # "Add reaction" button opens emoji picker
    ADD_REACTION_BUTTON = BaseLocators.content_desc_contains("Add reaction")

    # Delete message confirmation dialog
    DELETE_CONFIRMATION_DIALOG = BaseLocators.resource_id_contains(
        "DeleteMessageConfirmationPopup"
    )
    DELETE_CONFIRMATION_BUTTON = BaseLocators.resource_id_contains(
        "chatButtonsPanelConfirmDeleteMessageButton"
    )

    # Fallback locators using text (less stable, for compatibility)
    @staticmethod
    def action_by_text(text: str) -> tuple:
        """Fallback locator for menu action by visible text.
        
        Use when resource-id locators fail (e.g., older builds without objectName).
        """
        escaped = xpath_string(text)
        return BaseLocators.xpath(
            f"//*[{object_name_pred('MessageContextMenuView')}]"
            f"//*[contains(@text,{escaped}) or contains(@content-desc,{escaped})]"
        )

    # Emoji character to Unicode hex code mapping
    EMOJI_TO_CODE = {
        "😀": "1f600", "😃": "1f603", "😄": "1f604", "😁": "1f601", "😆": "1f606",
        "👍": "1f44d", "👎": "1f44e", "❤": "2764", "❤️": "2764",
        "😂": "1f602", "😢": "1f622", "😡": "1f621",
    }

    @classmethod
    def quick_reaction_by_emoji(cls, emoji: str) -> tuple:
        """Locator for a quick reaction emoji button.
        
        Args:
            emoji: Either the emoji character (e.g., '👍') or hex code (e.g., '1f44d')
        """
        # Convert emoji character to hex code if needed
        code = cls.EMOJI_TO_CODE.get(emoji, emoji)
        return _menu_reaction(code)


class EmojiPickerLocators(BaseLocators):
    """Locators for the Emoji Picker popup.
    
    QML: ui/imports/shared/status/StatusEmojiPopup.qml

    Emoji grid items expose objectName with the pattern:
    "statusEmoji_" + model.shortname.replace(/:/g, "")
    Use emoji_by_shortname for reliable selection.
    """

    # Popup container (android.app.AlertDialog)
    POPUP_CONTAINER = BaseLocators.resource_id_contains("StatusEmojiPopup")
    
    # Search input - objectName is "StatusEmojiPopup_searchBox" in QML
    SEARCH_INPUT = BaseLocators.resource_id_contains("StatusEmojiPopup_searchBox")
    
    # Search input wrapper (contains "Search" placeholder)
    SEARCH_INPUT_WRAPPER = BaseLocators.xpath(
        f"//*[{object_name_pred('StatusEmojiPopup')}]"
        "//*[contains(@content-desc,'Search')]"
    )
    
    # Scrollbar (for scrolling through emojis)
    SCROLLBAR = BaseLocators.resource_id_contains("StatusEmojiPopup.StatusScrollBar")
    
    # Individual emoji items - generic locator (all have same resource-id pattern)
    # Note: These lack identifying info, so we locate by grid position
    EMOJI_GRID_ITEM = BaseLocators.resource_id_contains("StatusEmojiPopup.QQuickItem")

    @staticmethod
    def emoji_by_character(emoji: str) -> tuple:
        """Locator for an emoji in the picker by character.
        
        Note: content-desc may be empty; prefer emoji_by_shortname.
        """
        return BaseLocators.xpath(
            f"//*[{object_name_pred('StatusEmojiPopup')}]"
            f"//*[contains(@content-desc,'{emoji}')]"
        )

    @staticmethod
    def emoji_by_shortname(shortname: str) -> tuple:
        """Locator for an emoji in the picker by shortname (e.g., 'thumbsup').

        End-anchored, so 'heart' does not also match 'heart_eyes' and the like.
        """
        return BaseLocators.tid(f"statusEmoji_{shortname}")
    
    @staticmethod
    def emoji_by_grid_position(index: int) -> tuple:
        """Locator for an emoji by its position in the grid (0-indexed).
        
        Use this as a workaround until emoji accessibility is added.
        Note: Position may vary based on recent emojis shown.
        """
        # Grid items start at index 1 in the AlertDialog children (after search box)
        return BaseLocators.xpath(
            f"(//*[{object_name_pred('StatusEmojiPopup.QQuickItem')}])[{index + 1}]"
        )
