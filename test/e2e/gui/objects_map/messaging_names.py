from gui.objects_map.names import statusDesktop_mainWindow
from gui.objects_map.names import statusDesktop_mainWindow_overlay

# Map for messaging screens, views locators

mainWindow_chatView_ChatView = {"container": statusDesktop_mainWindow, "objectName": "chatViewComponent", "type": "ChatView", "visible": True}

contactsColumnView_chatList = {"container": statusDesktop_mainWindow, "objectName": "ContactsColumnView_chatList", "type": "StatusChatList", "visible": True}
messagesList_addMenuButton = {"container": statusDesktop_mainWindow, "objectName": "addMenuButton", "type": "StatusToolBarButton", "visible": True}
messagesList_startChatMenuItem = {"container": statusDesktop_mainWindow_overlay, "objectName": "startChatButton", "type": "StatusMenuItem", "visible": True, "enabled": True}
mainWindow_search_edit_TextEdit = {"container": statusDesktop_mainWindow, "id": "edit", "type": "TextEdit", "unnamed": 1, "visible": True}
chatList_ListView = {"container": contactsColumnView_chatList, "objectName": "chatListItems", "type": "StatusListView", "visible": True}
chatListItemDropAreaItem = {
    "container": chatList_ListView,
    "id": "chatListDelegate",
    "type": "DropArea",
    "isCategory": False,
    "visible": True,
}
chatList_StatusChatListItem = {"container": chatList_ListView, "type": "StatusChatListItem", "visible": True}

# Tool Bar lives in section chrome, not inside ChatView
mainWindow_statusToolBar_StatusToolBar = {"container": statusDesktop_mainWindow, "objectName": "statusToolBar", "type": "StatusToolBar", "visible": True}
statusToolBar_Confirm_StatusButton = {"checkable": False, "container": mainWindow_statusToolBar_StatusToolBar, "objectName": "inlineSelectorConfirmButton", "type": "StatusButton", "visible": True}
statusToolBar_Cancel_StatusButton = {"checkable": False, "container": mainWindow_statusToolBar_StatusToolBar, "type": "StatusButton", "unnamed": 1, "visible": True}
statusToolBar_StatusTagItem = {"container": mainWindow_statusToolBar_StatusToolBar, "type": "StatusTagItem", "visible": True}

# Chat View
mainWindow_ChatColumnView = {"container": statusDesktop_mainWindow, "type": "ChatColumnView", "unnamed": 1, "visible": True}
inviteToStatusTile = {"container": mainWindow_ChatColumnView, "objectName": "inviteToStatusTile", "visible": True}
chatToBotTile = {"container": mainWindow_ChatColumnView, "objectName": "chatToBotTile", "visible": True}
mainWindow_chatLogView_StatusListView = {"container": statusDesktop_mainWindow, "objectName": "chatLogView", "type": "WindowedView", "visible": True}
chatLogView_chatMessageViewDelegate_MessageView = {"container": mainWindow_chatLogView_StatusListView, "objectName": "chatMessageViewDelegate", "type": "MessageView", "visible": True, "enabled": True}

# Create Chat View
mainWindow_CreateChatView = {"container": statusDesktop_mainWindow, "type": "CreateChatView", "unnamed": 1, "visible": True}
createChatView_confirmBtn = {"container": statusDesktop_mainWindow, "objectName": "inlineSelectorConfirmButton", "type": "StatusButton"}
createChatView_contactsList = {"container": statusDesktop_mainWindow, "objectName": "createChatContactsList", "type": "StatusListView", "visible": True}
createChatView_selfContact = {"container": mainWindow_CreateChatView, "objectName": "createChatSelfContact", "type": "StatusMemberListItem", "visible": True}
mainWindow_Cancel_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow, "text": "Cancel", "type": "StatusButton", "unnamed": 1, "visible": True}
createChatView_cancel_StatusButton = {
    "checkable": False,
    "container": mainWindow_CreateChatView,
    "text": "Cancel",
    "type": "StatusButton",
    "visible": True,
}
createChatViewRecipientInput = {"container": statusDesktop_mainWindow, "objectName": "chatRecipientInput", "type": "StatusTextField", "visible": True}


# Chat Messages View
mainWindow_ChatMessagesView = {"container": statusDesktop_mainWindow, "type": "ChatMessagesView", "unnamed": 1, "visible": True}
chatView_log = {"container": statusDesktop_mainWindow, "objectName": "chatLogView", "type": "WindowedView", "visible": True}
groupchatLogView_chatMessageViewDelegate_MessageView = {"container": chatView_log, "objectName": "chatMessageViewDelegate", "type": "MessageView", "visible": True}
groupMessagesItem = {"container": groupchatLogView_chatMessageViewDelegate_MessageView, "type": "StatusBaseText", "unnamed": 1, "visible": True}
chatMessageViewDelegate_ChannelIdentifierView = {"container": chatLogView_chatMessageViewDelegate_MessageView, "type": "ChannelIdentifierView", "unnamed": 1, "visible": True}
chatLogView_Item = {"container": chatView_log, "type": "Item", "unnamed": 1, "visible": True}
statusChatInfoButton = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "statusChatInfoButtonNameText", "type": "TruncatedTextWithTooltip", "visible": True}
threadHeaderTitle = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "threadHeaderTitle", "type": "StatusBaseText", "visible": True}
threadHeaderMenuButton = {"container": statusDesktop_mainWindow, "objectName": "threadHeaderMenuButton", "type": "StatusToolBarButton", "visible": True}
threadContextMenuFollow = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_follow", "type": "StatusMenuItem", "visible": True, "enabled": True}
threadContextMenuCopyLink = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_copyShare", "type": "StatusMenuItem", "visible": True, "enabled": True}
threadContextMenuEditName = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_editName", "type": "StatusMenuItem", "visible": True, "enabled": True}
threadContextMenuMute = {
    "container": statusDesktop_mainWindow_overlay,
    "text": "Mute thread",
    "type": "StatusMenuItem",
    "visible": True,
    "enabled": True,
}
muteChatMenuFor15Mins = {
    "container": statusDesktop_mainWindow_overlay,
    "objectName": "muteChatMenu_for15Mins",
    "type": "StatusMenuItem",
    "visible": True,
    "enabled": True,
}
muteChatMenuUntilTurnedOn = {
    "container": statusDesktop_mainWindow_overlay,
    "objectName": "muteChatMenu_untilTurnedOn",
    "type": "StatusMenuItem",
    "visible": True,
    "enabled": True,
}
threadNameInput = {"container": statusDesktop_mainWindow, "objectName": "threadNameInput", "type": "StatusTextField", "visible": True}
threadContextMenuDelete = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_delete", "type": "StatusMenuItem", "visible": True, "enabled": True}
threadContextMenuUnmute = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_unmuteThread", "type": "StatusMenuItem", "visible": True, "enabled": True}
threadDeleteConfirmPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_confirmDeletePopup", "visible": True}
threadDeleteConfirmButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "threadContextMenu_confirmDeleteButton", "type": "StatusButton", "visible": True}
moreOptionsButton_StatusFlatRoundButton = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "chatToolbarMoreOptionsButton", "type": "StatusToolBarButton", "visible": True}
mainWindow_Overlay = {"container": statusDesktop_mainWindow, "type": "Overlay", "unnamed": 1, "visible": True}
edit_name_and_image_StatusMenuItem = {"checkable": False, "container": mainWindow_Overlay, "enabled": True, "objectName": "editNameAndImageMenuItem", "text": "Edit name and image", "type": "StatusMenuItem", "visible": True}
leave_group_StatusMenuItem = {"checkable": False, "container": mainWindow_Overlay, "enabled": True, "objectName": "deleteOrLeaveMenuItem", "text": "Leave group", "type": "StatusMenuItem", "visible": True}
mainWindow_inputScrollView_StatusScrollView = {"container": statusDesktop_mainWindow, "id": "inputScrollView", "type": "StatusScrollView", "unnamed": 1, "visible": True}
inputScrollView_Message_PlaceholderText = {"container": mainWindow_inputScrollView_StatusScrollView, "text": "Type something", "type": "PlaceholderText", "unnamed": 1, "visible": True}
tiny_pin_icon_StatusIcon = {"container": chatLogView_chatMessageViewDelegate_MessageView, "objectName": "tiny/pin-icon", "type": "StatusIcon"}
add_remove_from_group_StatusMenuItem = {"container": mainWindow_Overlay, "enabled": True, "objectName": "addRemoveFromGroupStatusAction", "type": "StatusMenuItem", "visible": True}
inputScrollView_messageInputField_TextArea = {"container": mainWindow_inputScrollView_StatusScrollView, "objectName": "messageInputField", "type": "TextArea", "visible": True}
mainWindow_statusChatInputEmojiButton_StatusFlatRoundButton = {"container": statusDesktop_mainWindow, "objectName": "statusChatInputEmojiButton", "type": "ChatIcon", "visible": True}
mainWindow_statusChatInputTokenButton = {"container": statusDesktop_mainWindow, "objectName": "statusChatInputTokenButton", "type": "ChatIcon", "visible": True}
mainWindow_statusChatInputThreadButton = {"container": statusDesktop_mainWindow, "objectName": "statusChatInputThreadButton", "type": "ChatIcon", "visible": True}
paymentRequestMiniCard = {"container": statusDesktop_mainWindow, "objectName": "paymentRequestMiniCard", "type": "PaymentRequestMiniCardDelegate", "visible": True}
paymentRequestCard = {"container": statusDesktop_mainWindow, "objectName": "PaymentRequestDelegate_0", "type": "PaymentRequestCardDelegate", "visible": True}
paymentRequestAmountField = {"container": statusDesktop_mainWindow_overlay, "objectName": "amountToSend_textField", "type": "StatusTextField", "visible": True}
paymentRequestAccountSelector = {"container": statusDesktop_mainWindow_overlay, "objectName": "accountSelector", "type": "StatusComboBox", "visible": True}
paymentRequestAddButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "addButton", "type": "StatusButton", "visible": True}
mainWindow_imageBtn_StatusFlatRoundButton = {"container": statusDesktop_mainWindow, "id": "imageBtn", "type": "StatusFlatRoundButton", "unnamed": 1, "visible": True}
mainWindow_statusChatInput_StatusChatInput = {"container": statusDesktop_mainWindow, "objectName": "statusChatInput", "type": "Control", "visible": True}
mainWindow_statusChatInputHandle = {"container": mainWindow_statusChatInput_StatusChatInput, "objectName": "statusChatInputHandle", "visible": True}
createChatInput = {"container": statusDesktop_mainWindow, "objectName": "createChatInput", "type": "Control", "visible": True}
createChatInputHandle = {"container": createChatInput, "objectName": "statusChatInputHandle", "visible": True}
threadChatInput = {"container": statusDesktop_mainWindow, "objectName": "statusChatInput", "type": "Control", "isThread": True, "visible": True}
threadChatInputHandle = {"container": threadChatInput, "objectName": "statusChatInputHandle", "visible": True}
threadMessageInputField = {"container": threadChatInput, "objectName": "messageInputField", "type": "TextArea", "visible": True}
threadSendButton = {"container": threadChatInput, "objectName": "statusChatInputSendButton", "type": "Control", "visible": True}
newThreadChatInput = {"container": statusDesktop_mainWindow, "objectName": "newThreadChatInput", "type": "Control", "visible": True}
newThreadChatInputHandle = {"container": newThreadChatInput, "objectName": "statusChatInputHandle", "visible": True}
newThreadMessageInputField = {"container": newThreadChatInput, "objectName": "messageInputField", "type": "TextArea", "visible": True}
newThreadSendButton = {"container": newThreadChatInput, "objectName": "statusChatInputSendButton", "type": "Control", "visible": True}
mainWindow_suggestionsBox = {"container": statusDesktop_mainWindow, "objectName": "suggestionsBox", "type": "Control", "visible": True}
mainWindow_suggestionBoxList = {"container": mainWindow_suggestionsBox, "objectName": "suggestionBoxList", "type": "StatusListView", "visible": True}
suggestionsBox_mentionSuggestion_Rectangle = {"container": mainWindow_suggestionBoxList, "type": "Rectangle", "visible": True}
mainWindow_statusChatInputSendButton = {"container": statusDesktop_mainWindow, "objectName": "statusChatInputSendButton",
                                       "type": "Control", "visible": True}
chatInputEditMenu = {"container": mainWindow_Overlay, "objectName": "StatusTextEditMenu", "type": "PopupItem", "visible": True}
spellingSuggestion_StatusMenuItem = {"container": chatInputEditMenu, "objectName": "spellingSuggestion_", "type": "StatusMenuItem", "visible": True}
mark_as_Read_StatusMenuItem = {"checkable": False, "container": mainWindow_Overlay, "enabled": True, "objectName": "chatMarkAsReadMenuItem", "type": "StatusMenuItem", "visible": True}
clear_History_StatusMenuItem = {"checkable": False, "container": mainWindow_Overlay, "enabled": True, "objectName": "clearHistoryMenuItem", "type": "StatusMenuItem", "visible": True}
clear_group_chat_history_item = {"checkable": False, "container": mainWindow_Overlay, "enabled": True, "objectName": "clearHistoryGroupMenuItem", "type": "StatusMenuItem", "visible": True}
close_Chat_StatusMenuItem = {"checkable": False, "container": mainWindow_Overlay, "enabled": True, "objectName": "deleteOrLeaveMenuItem", "type": "StatusMenuItem", "visible": True}
o_EmojiReaction = {"container": mainWindow_Overlay, "type": "EmojiReaction", "unnamed": 1, "visible": True}
chatMessageViewDelegate_StatusEmoji = {"container": chatLogView_chatMessageViewDelegate_MessageView, "objectName": "emojiReaction", "type": "StatusEmoji", "unnamed": 1, "visible": True}
messageContextView = {"container": mainWindow_Overlay, "objectName": "MessageContextMenuView", "type": "PopupItem", "visible": True}

# User List Panel
mainWindow_UserListPanel = {"container": statusDesktop_mainWindow, "type": "UserListPanel", "unnamed": 1, "visible": True}
userListPanel_StatusMemberListItem = {"container": mainWindow_UserListPanel, "type": "StatusMemberListItem", "unnamed": 1, "visible": True}

# Group chat users list panel
mainWindow_userListPanel_StatusListView = {"container": statusDesktop_mainWindow, "objectName": "userListPanel", "type": "StatusListView", "visible": True}
groupUserListPanel_StatusMemberListItem = {"container": mainWindow_userListPanel_StatusListView, "type": "StatusMemberListItem", "unnamed": 1, "visible": True}

StatusTextMessage_chatTextMessage = {"container": chatLogView_chatMessageViewDelegate_MessageView, "objectName": "StatusTextMessage_chatText", "type": "ChatTextItem", "visible": True}

chatMessageViewDelegate_deletedMessage_RowLayout = {"container": chatLogView_chatMessageViewDelegate_MessageView, "id": "deletedMessage", "type": "RowLayout", "unnamed": 1, "visible": True}
chatMessageViewDelegate_messageContextMenuExpandButton = {"container": messageContextView, "objectName": "messageContextMenu_expand", "type": "StatusFlatRoundButton", "visible": True}
chatMessageViewDelegate_messageContextMenuPinButton = {"container": messageContextView, "objectName": "messageContextMenu_pin", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuUnpinButton = {"container": messageContextView, "objectName": "messageContextMenu_pin", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuEditButton = {"container": messageContextView, "objectName": "messageContextMenu_edit", "type": "StatusFlatRoundButton", "visible": True}
chatMessageViewDelegate_messageContextMenuEditMenuItem = {"container": messageContextView, "objectName": "messageContextMenu_edit", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuDeleteButton = {"container": messageContextView, "objectName": "messageContextMenu_delete", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuReplyButton = {"container": messageContextView, "objectName": "messageContextMenu_replyTo", "type": "StatusFlatRoundButton", "visible": True}
chatMessageViewDelegate_messageContextMenuReplyMenuItem = {"container": messageContextView, "objectName": "messageContextMenu_replyTo", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuOpenThreadMenuItem = {"container": messageContextView, "objectName": "messageContextMenu_openThread", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuCopyMenuItem = {"container": messageContextView, "objectName": "messageContextMenu_copy", "type": "StatusMenuItem", "visible": True}
chatMessageViewDelegate_messageContextMenuCopyLinkMenuItem = {"container": messageContextView, "objectName": "messageContextMenu_copyLink", "type": "StatusMenuItem", "visible": True}
mainWindow_replyPanel_StatusChatInputReplyPanel = {"container": statusDesktop_mainWindow, "objectName": "statusChatInputReplyArea", "type": "StatusChatInputReplyPanel", "visible": True}
closeThreadPanelButton = {"container": statusDesktop_mainWindow, "objectName": "closeThreadPanelButton", "type": "StatusToolBarButton", "visible": True}
# In-column overlay when the input covers the log; in-log anchor when there is room above the input.
layout_recentMessagesButton_overlay = {
    "checkable": False,
    "container": mainWindow_ChatColumnView,
    "objectName": "recentMessagesButton",
    "type": "StatusButton",
    "visible": True,
}
layout_recentMessagesButton_inLog = {
    "checkable": False,
    "container": mainWindow_ChatMessagesView,
    "objectName": "recentMessagesButton",
    "type": "StatusButton",
    "visible": True,
}

# Message link preview
mainWindow_optionsComboBox_ComboBox = {"container": statusDesktop_mainWindow, "id": "optionsComboBox", "type": "ComboBox", "unnamed": 1, "visible": True}
mainWindow_settingsCard_LinkPreviewSettingsCard = {"container": statusDesktop_mainWindow, "id": "settingsCard", "type": "LinkPreviewSettingsCard", "unnamed": 1, "visible": True}
mainWindow_closeLinkPreviewButton_StatusFlatRoundButton = {"container": statusDesktop_mainWindow, "objectName": "closeLinkPreviewButton", "type": "StatusFlatRoundButton", "visible": True}
mainWindow_linkPreviewTitleText_StatusBaseText = {"container":  statusDesktop_mainWindow, "objectName": "linkPreviewTitleText", "type": "StatusBaseText", "visible": True}
mainWindow_linkPreviewSubtitleText_StatusBaseText = {"container": statusDesktop_mainWindow, "objectName": "linkPreviewSubtitleText", "type": "StatusBaseText", "visible": True}
mainWindow_titleText_StatusBaseText = {"container": statusDesktop_mainWindow, "objectName": "titleText", "type": "StatusBaseText", "visible": True}
mainWindow_subtitleText_StatusBaseText = {"container": statusDesktop_mainWindow, "objectName": "subtitleText", "type": "StatusBaseText", "visible": True}
linkPreviewTitle_StatusBaseText = {"container": chatLogView_chatMessageViewDelegate_MessageView, "objectName": "linkPreviewTitle", "type": "StatusBaseText", "visible": True}
linkPreviewEmojiHash_EmojiHash = {"container": chatLogView_chatMessageViewDelegate_MessageView, "objectName": "linkPreviewEmojiHash", "type": "EmojiHash", "visible": True}
