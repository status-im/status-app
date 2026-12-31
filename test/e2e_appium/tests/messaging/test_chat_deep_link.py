import uuid

import pytest

from pages.app import App
from pages.messaging.chat_page import ChatPage
from pages.messaging.group_chat_page import GroupChatPage
from support.platform import is_android
from support.timeouts import CROSS_DEVICE_DELIVERY_TIMEOUT_SECONDS


@pytest.mark.messaging
@pytest.mark.backend_peer
@pytest.mark.portrait
@pytest.mark.device_count(1)
@pytest.mark.timeout(1200)
def test_one_to_one_chat_link_opens_conversation(peer_chat):
    """A one-to-one chat link switches Messages to the peer's chat (Android, portrait)."""
    device, peer = peer_chat.device, peer_chat.peer
    driver = device.driver
    if not is_android(driver):
        pytest.skip("Uses the Android Appium deep-link command")

    chat_page = ChatPage(driver)
    header_page = GroupChatPage(driver)
    peer_names = [name for name in (peer.display_name, peer.alias) if name]
    assert App(driver).click_messages_button(), "Messages did not open"
    assert chat_page.is_loaded(), "The Messages list is not visible"
    if not chat_page.is_element_visible(chat_page.locators.PORTRAIT_SECTION_LAYOUT, timeout=5):
        pytest.skip("Requires the portrait Messages layout")

    # Make a group the peer opens with the phone the active chat, so a link
    # that only shows the centre panel without switching chats leaves the
    # group's header. A new profile has no other chat to use: the support
    # bot's appears only when the user asks for it.
    decoy = f"link-decoy-{uuid.uuid4().hex[:6]}"
    peer.create_group_with(peer_chat.phone_key, decoy)
    if not chat_page.wait_for_row_named(decoy, timeout=CROSS_DEVICE_DELIVERY_TIMEOUT_SECONDS):
        chat_page.dump_page_source("chat_link_decoy_missing")
        pytest.fail(f"The peer's group {decoy!r} never reached the phone's chat list; the chat link was not tried")
    assert chat_page.open_row_named(decoy), f"The group {decoy!r} did not open"
    # A fresh profile is first asked about push notifications when a chat opens.
    chat_page.dismiss_push_notification_prompt(timeout=4)
    chat_page.dismiss_backup_prompt(timeout=4)
    decoy_headers = []

    def decoy_header() -> bool:
        decoy_headers.append(header_page.get_group_name_from_header(timeout=1) or "")
        return decoy in decoy_headers[-1]

    assert chat_page.wait_for_condition(decoy_header, timeout=15, poll_interval=1.0), (
        f"Opening the group's row showed {decoy_headers[-1] if decoy_headers else ''!r}"
    )

    assert chat_page.is_loaded(), "The Messages list did not come back from the group"
    # Start Chat can be on screen while the composer is still sliding off.
    assert chat_page.wait_for_condition(
        lambda: not chat_page.is_on_screen(chat_page.locators.MESSAGE_INPUT, timeout=1),
        timeout=5, poll_interval=0.5,
    ), (
        "A conversation is still on screen over the Messages list"
    )

    driver.execute_script(
        "mobile: deepLink",
        {
            "url": f"status-app://p/{peer.public_key}",
            "package": driver.capabilities.get("appPackage") or "app.status.mobile",
        },
    )

    chat_page.dismiss_push_notification_prompt(timeout=4)
    chat_page.dismiss_backup_prompt(timeout=4)
    if not chat_page.is_on_screen(chat_page.locators.MESSAGE_INPUT, timeout=10):
        header = header_page.get_group_name_from_header(timeout=1) or ""
        list_on_screen = chat_page.is_on_screen(chat_page.locators.ADD_MENU_BUTTON, timeout=1)
        chat_page.dump_page_source("chat_link_no_composer")
        pytest.fail(
            "The chat link did not bring a conversation with a message input on screen; "
            f"header was {header!r}, Messages list on screen={list_on_screen}"
        )
    assert chat_page.is_on_screen(chat_page.locators.TOOLBAR_BACK_BUTTON, timeout=5), (
        "The conversation did not open in the portrait Messages layout"
    )
    # The header can still name the group for a moment while the chat switches.
    headers = []

    def peer_header() -> bool:
        headers.append(header_page.get_group_name_from_header(timeout=1) or "")
        return any(name in headers[-1] for name in peer_names)

    assert chat_page.wait_for_condition(peer_header, timeout=15, poll_interval=1.0), (
        f"The chat link left {headers[-1] if headers else ''!r} open instead of the peer's conversation"
    )
