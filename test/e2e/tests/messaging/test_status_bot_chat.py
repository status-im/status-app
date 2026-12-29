import pytest
from allure_commons._allure import step

from gui.components.settings.send_contact_request_popup import SendContactRequestFromProfile
from gui.screens.messages import MessagesScreen


BOT_INTRO = (
    'Send a contact request to the Status Team peer-to-peer bot over the decentralised network'
)


@pytest.mark.messaging
def test_status_bot_from_landing_opens_contact_request_with_bot_intro(main_screen):
    with step('Chat to Status team bot opens a contact request with the bot intro'):
        messages = main_screen.left_panel.open_messages_screen()
        messages.group_chat.click_chat_to_status_bot_tile()
        popup = SendContactRequestFromProfile().wait_until_appears()
        assert BOT_INTRO in popup.message
        popup.close()

    with step('Opening the bot again still shows the contact request, not a chat'):
        messages = MessagesScreen().wait_until_appears()
        messages.group_chat.click_chat_to_status_bot_tile()
        popup = SendContactRequestFromProfile().wait_until_appears()
        assert BOT_INTRO in popup.message
        assert not messages.group_chat.chat_toolbar_title_visible
        popup.close()