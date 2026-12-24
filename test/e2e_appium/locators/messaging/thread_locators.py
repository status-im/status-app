from ..base_locators import BaseLocators, xpath_string
from .chat_locators import ChatLocators


class ThreadLocators(BaseLocators):
    """Locators for a thread and its share sheet. QML: ChatView.qml, ThreadHeader.qml, ThreadCard.qml"""

    OPEN_THREAD_ACTION = BaseLocators.resource_id_contains("messageContextMenu_openThread")
    NEW_THREAD_INPUT = BaseLocators.resource_id_contains("newThreadChatInput")
    CHAT_INPUT_HANDLE = BaseLocators.tid("statusChatInputHandle")
    HEADER_MENU_BUTTON = BaseLocators.resource_id_contains("threadHeaderMenuButton")
    MESSAGE_INPUT = BaseLocators.resource_id_contains("messageInputField")
    BACK_BUTTON = BaseLocators.resource_id_contains("toolBarBackButton")
    CHAT_INFO_BUTTON = BaseLocators.resource_id_contains("chatInfoBtnInHeader")
    EXPANDED_MENU_MARKER = BaseLocators.resource_id_contains("messageContextMenu_reactionsSeparator")
    THREAD_MENU_SHARE = BaseLocators.resource_id_contains("threadContextMenu_copyShare")
    # The toast's id is shared by every toast, so its text says which one it is (AppMain.qml)
    LINK_FAILED_TOAST = BaseLocators.xpath(
        "//*[contains(@resource-id,'statusToastMessage')]"
        "[contains(@content-desc,\"Couldn't open this thread\")]"
    )
    # AOSP's share sheet shows the text it sends here; vendor sheets (Samsung's
    # among them) have their own ids, so any on-screen text that is a link is the fallback
    CHOOSER_SHARED_TEXT = BaseLocators.id("android:id/content_preview_text")
    CHOOSER_ANY_LINK = BaseLocators.xpath("//*[starts-with(@text,'https://')]")

    @staticmethod
    def message_text_containing(content: str) -> tuple:
        """A message body whose text includes ``content``, edited or not; not quotes or cards."""
        return BaseLocators.xpath(
            f"//*[contains(@resource-id,'{ChatLocators.MESSAGE_TEXT_ID}')]"
            f"[not(contains(@resource-id,'messageThreadSummary'))]"
            f"[contains(@content-desc,{xpath_string(content)})]"
        )

    @staticmethod
    def message_text(content: str) -> tuple:
        """A message body with exactly this text; quotes and thread cards do not match."""
        return BaseLocators.xpath(
            f"//*[contains(@resource-id,'{ChatLocators.MESSAGE_TEXT_ID}')]"
            f"[not(contains(@resource-id,'messageThreadSummary'))]"
            f"[@content-desc={xpath_string(content)}]"
        )

    @staticmethod
    def thread_card_of(parent_text: str) -> tuple:
        """The thread card of the message with exactly ``parent_text``: the card
        is a child of that message's node, beside the message body."""
        return BaseLocators.xpath(
            f"//*[*[contains(@resource-id,'{ChatLocators.MESSAGE_TEXT_ID}')]"
            f"[not(contains(@resource-id,'messageThreadSummary'))]"
            f"[@content-desc={xpath_string(parent_text)}]]"
            f"/*[contains(@resource-id,'messageThreadSummary')]"
        )
