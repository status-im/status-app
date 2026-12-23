import re
from gui.objects_map.names import statusDesktop_mainWindow, statusDesktop_mainWindow_overlay

# Map for communities screens, views locators

# Community Portal
communityPortal = {"container": statusDesktop_mainWindow, "objectName": "communitiesPortalLayout", "type": "CommunitiesPortalLayout", "visible": True}
communityPortal_CreateCommunityButton = {"checkable": False, "container": communityPortal, "objectName": "createCommunityButton", "type": "StatusButton", "visible": True}
communityPortal_JoinCommunityButton = {"checkable": False, "container": communityPortal, "objectName": "joinCommunityButton", "type": "StatusButton", "visible": True}

# Import Community Popup

importCommunityPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": re.compile("^(ImportCommunityPopup|ImportCommunityPopupInstance)$"), "type": "PopupItem", "visible": True}
importCommunityPopup_KeyInput = {"container": statusDesktop_mainWindow_overlay, "id": "keyInput", "type": "StatusTextArea", "unnamed": 1, "visible": True}
importCommunityPopup_JoinButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "joinStatusDialogFooterButton", "type": "StatusButton", "visible": True}

# Community View
mainWindow_communityColumnView_CommunityColumnView = {"container": statusDesktop_mainWindow, "objectName": "communityColumnView", "type": "CommunityColumnView", "visible": True}

# Left Panel
mainWindow_communityHeaderButton_StatusChatInfoButton = {"checkable": False, "container": mainWindow_communityColumnView_CommunityColumnView, "objectName": "communityHeaderButton", "type": "StatusChatInfoButton", "visible": True}
mainWindow_identicon_StatusSmartIdenticon = {"container": mainWindow_communityHeaderButton_StatusChatInfoButton, "id": "identicon", "type": "StatusSmartIdenticon", "unnamed": 1, "visible": True}
mainWindow_statusChatInfoButtonNameText_TruncatedTextWithTooltip = {"container": mainWindow_communityHeaderButton_StatusChatInfoButton, "objectName": "statusChatInfoButtonNameText", "type": "TruncatedTextWithTooltip", "visible": True}
mainWindow_Members_TruncatedTextWithTooltip = {"container": mainWindow_communityHeaderButton_StatusChatInfoButton, "objectName": "statusChatInfoButtonSubTitleText", "type": "TruncatedTextWithTooltip", "visible": True}
mainWindow_startChatButton_StatusIconTabButton = {"checkable": True, "container": mainWindow_communityColumnView_CommunityColumnView, "objectName": "startChatButton", "type": "StatusIconTabButton", "visible": True}
mainWindow_createChatOrCommunity_Loader = {"container": mainWindow_communityColumnView_CommunityColumnView, "id": "createChatOrCommunity", "type": "Loader", "unnamed": 1, "visible": True}

# Welcome banner
welcomeBannerPanel = {"container": statusDesktop_mainWindow, "type": "WelcomeBannerPanel", "unnamed": 1, "visible": True}
welcomeBannerAddMembersButton = {"container": welcomeBannerPanel, "objectName": "CommunityWelcomeBannerPanel_AddMembersButton", "type": "StatusButton", "visible": True}
welcomeBannerManageCommunityButton = {"container": welcomeBannerPanel, "objectName": "CommunityWelcomeBannerPanel_ManageCommunity", "type": "StatusFlatButton", "visible": True}

# Channels and categories
communityChatListAndCategories = {"container": mainWindow_communityColumnView_CommunityColumnView, "id": "communityChatListAndCategories", "type": "StatusChatListAndCategories", "unnamed": 1, "visible": True}
channelAndCategoriesListItems = {"container": communityChatListAndCategories, "objectName": "statusChatListAndCategoriesChatList", "type": "StatusChatList"}
chatListItems = {"container": channelAndCategoriesListItems, "objectName": "chatListItems", "type": "StatusListView", "visible": True}
chatListItemDropAreaItem = {"container": chatListItems,  "id": "chatListDelegate", "type": "DropArea", "isCategory": False, "visible": True}
categoryListItemDropAreaItem = {"container": chatListItems, "id": "chatListDelegate", "type": "DropArea", "isCategory": True, "visible": True}
channel_identicon_StatusSmartIdenticon = {"container": None, "id": "identicon", "type": "StatusSmartIdenticon", "unnamed": 1, "visible": True}
channel_name_StatusBaseText = {"container": None, "type": "StatusBaseText", "unnamed": 1, "visible": True}
mainWindow_createChannelOrCategoryBtn_StatusBaseText = {"container": mainWindow_communityColumnView_CommunityColumnView, "objectName": "createChannelOrCategoryBtn", "type": "StatusBaseText", "visible": True}
create_channel_StatusMenuItem = {"container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "createCommunityChannelBtn", "type": "StatusMenuItem", "visible": True}
mainWindow_Join_Community_StatusButton = {"container": statusDesktop_mainWindow, "objectName": "communityColumnJoinButton", "type": "StatusButton", "visible": True}

# Banned Panel
mainWindow_CommunityBannedMemberPanel = {"container": statusDesktop_mainWindow, "objectName": "communityBannedMemberPanel", "type": "CommunityBannedMemberCenterPanel", "visible": True}
mainWindow_CommunityBannedMemberPanel_UserInfo = {"container": statusDesktop_mainWindow, "objectName": "userInfoPanelBase", "type": "Rectangle", "visible": True}

add_categories_StatusFlatButton = {"checkable": False, "container": statusDesktop_mainWindow, "text": "Add categories", "type": "StatusFlatButton", "visible": True}
categoryItem_StatusChatListCategoryItem = {"container": chatListItems, "objectName": "categoryItem", "type": "StatusChatListCategoryItem", "visible": True}
delete_Category_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "deleteCategoryMenuItem", "type": "StatusMenuItem", "visible": True}
create_category_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "createCommunityCategoryBtn", "type": "StatusMenuItem", "visible": True}
edit_Category_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "editCategoryMenuItem", "type": "StatusMenuItem", "visible": True}
scrollView_menuButton_StatusChatListCategoryItemButton = {"container": chatListItems, "objectName": "categoryItemButtonMore", "type": "StatusChatListCategoryItemButton", "visible": True}
scrollView_toggleButton_StatusChatListCategoryItemButton = {"container": chatListItems, "objectName": "categoryItemButtonToggle", "type": "StatusChatListCategoryItemButton", "visible": True}
scrollView_addButton_StatusChatListCategoryItemButton = {"container": chatListItems, "objectName": "categoryItemButtonAdd", "type": "StatusChatListCategoryItemButton", "visible": True}
add_channels_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow, "text": "Add channels", "type": "StatusButton", "unnamed": 1, "visible": True}
scrollView_general_StatusChatListItem = {"container": chatListItems, "objectName": "general", "type": "StatusChatListItem", "visible": True}
invite_People_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "invitePeople", "type": "StatusMenuItem", "visible": True}
mute_Community_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "StatusMenuItemDelegate", "type": "StatusMenuItem", "visible": True}
leave_Community_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "leaveCommunityMenuItem", "type": "StatusMenuItem", "visible": True}

# Tool Bar
mainWindow_statusToolBar_StatusToolBar = {"container": statusDesktop_mainWindow, "objectName": "statusToolBar", "type": "StatusToolBar", "visible": True}
communitySettingsToolBarBackButton = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "toolBarBackButton", "type": "StatusFlatButton", "visible": True}
statusToolBar_chatToolbarMoreOptionsButton = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "chatToolbarMoreOptionsButton", "type": "StatusToolBarButton", "visible": True}
delete_or_leave_Channel_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "deleteOrLeaveMenuItem", "type": "StatusMenuItem", "visible": True}
edit_Channel_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "editChannelMenuItem", "type": "StatusMenuItem", "visible": True}
copy_channel_link_StatusMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "enabled": True, "objectName": "copyChannelLinkStatusAction", "type": "StatusMenuItem", "visible": True}
statusToolBar_statusSmartIdenticonLetter_StatusLetterIdenticon = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "statusSmartIdenticonLetter", "type": "StatusLetterIdenticon", "visible": True}
statusToolBar_statusChatInfoButtonNameText_TruncatedTextWithTooltip = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "statusChatInfoButtonNameText", "type": "TruncatedTextWithTooltip", "visible": True}
statusToolBar_TruncatedTextWithTooltip = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "statusChatInfoButtonSubTitleText", "type": "TruncatedTextWithTooltip", "visible": True}
statusToolBar_chatInfoBtnInHeader_StatusChatInfoButton = {"checkable": False, "container": mainWindow_statusToolBar_StatusToolBar, "objectName": "chatInfoBtnInHeader", "type": "StatusChatInfoButton",  "visible": True}
statusToolBar_StatusChatInfo_pinText_TruncatedTextWithTooltip = {"container": mainWindow_statusToolBar_StatusToolBar, "objectName": "StatusChatInfo_pinText", "type": "TruncatedTextWithTooltip", "visible": True}

# Chat
mainWindow_ChatMessagesView = {"container": statusDesktop_mainWindow, "type": "ChatMessagesView", "unnamed": 1, "visible": True}
mainWindow_ChatColumnView = {"container": statusDesktop_mainWindow, "type": "ChatColumnView", "unnamed": 1, "visible": True}
chatMessageViewDelegate_channelIdentifierNameText_StyledText = {"container": mainWindow_ChatColumnView, "objectName": "channelIdentifierNameText", "type": "StyledText", "visible": True}
chatMessageViewDelegate_Welcome = {"container": mainWindow_ChatColumnView, "type": "StatusBaseText", "unnamed": 1, "visible": True}
chatMessageViewDelegate_channelIdentifierSmartIdenticon_StatusSmartIdenticon = {"container": mainWindow_ChatMessagesView, "objectName": "channelIdentifierSmartIdenticon", "type": "StatusSmartIdenticon", "visible": True}
mainWindow_chatLogView_StatusListView = {"container": statusDesktop_mainWindow, "objectName": "chatLogView", "type": "WindowedView", "visible": True}
chatLogView_chatMessageViewDelegate_MessageView = {"container": mainWindow_chatLogView_StatusListView, "objectName": "chatMessageViewDelegate", "type": "MessageView", "visible": True}

"""Chat context menu"""
chatContextMenu = {"container": statusDesktop_mainWindow_overlay, "objectName": "ChatContextMenuView", "type": "PopupItem", "visible": True}

"""Kick / Ban member popup"""
kickBanMemberPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "KickBanPopup", "type": "PopupItem", "visible": True}
ban_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "CommunityMembers_BanModal_BanButton", "type": "StatusButton", "visible": True}
confirm_kick_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "CommunityMembers_KickModal_KickButton", "type": "StatusButton", "visible": True}

"""Enable message backup popup"""
enableMessageBackupPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "EnableMessageBackupPopup", "type": "PopupItem", "visible": True}
enableMessageBackupPopupSkipButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "backupMessageSkipStatusFlatButton", "type": "StatusFlatButton", "visible": True}

# Community Settings
mainWindow_communitySettingsBackToCommunityButton_StatusBaseText = {"container": statusDesktop_mainWindow, "objectName": "communitySettingsBackToCommunityButton", "type": "StatusBaseText", "visible": True}
mainWindow_listView_StatusListView = {"container": statusDesktop_mainWindow, "id": "listView", "type": "StatusListView", "unnamed": 1, "visible": True}
overview_StatusNavigationListItem = {"container": statusDesktop_mainWindow, "objectName": "CommunitySettingsView_NavigationListItem_Overview", "type": "StatusNavigationListItem", "visible": True}
members_StatusNavigationListItem = {"container": statusDesktop_mainWindow, "objectName": "CommunitySettingsView_NavigationListItem_Members", "type": "StatusNavigationListItem", "visible": True}
permissions_StatusNavigationListItem = {"container": statusDesktop_mainWindow, "objectName": "CommunitySettingsView_NavigationListItem_Permissions", "type": "StatusNavigationListItem", "visible": True}
tokens_StatusNavigationListItem = {"container": statusDesktop_mainWindow, "objectName": "CommunitySettingsView_NavigationListItem_Tokens", "type": "StatusNavigationListItem", "visible": True}
airdrops_StatusNavigationListItem = {"container": statusDesktop_mainWindow, "objectName": "CommunitySettingsView_NavigationListItem_Airdrops", "type": "StatusNavigationListItem", "visible": True}

# Overview Settings View
mainWindow_OverviewSettingsPanel = {"container": statusDesktop_mainWindow, "type": "OverviewSettingsPanel", "unnamed": 1, "visible": True}
communityOverviewSettingsCommunityName_StatusBaseText = {"container": mainWindow_OverviewSettingsPanel, "objectName": "communityOverviewSettingsCommunityName", "type": "StatusBaseText", "visible": True}
communityOverviewSettingsCommunityDescription_StatusBaseText = {"container": mainWindow_OverviewSettingsPanel,  "objectName": "communityOverviewSettingsCommunityDescription", "type": "StatusBaseText", "visible": True}
mainWindow_Edit_Community_StatusButton = {"container": statusDesktop_mainWindow, "objectName": "communityOverviewSettingsEditCommunityButton", "type": "StatusButton", "visible": True}

# Members Settings View
manageCommunityMembersTab = {"container": statusDesktop_mainWindow, "id": "membersTabBar", "type": "StatusTabBar", "unnamed": 1, "visible": True}
membersTab_AllMembers = {"container": manageCommunityMembersTab, "objectName": "allMembersButton", "type": "StatusTabButton", "visible": True}
membersTab_PendingRequests = {"container": manageCommunityMembersTab, "objectName": "pendingRequestsButton", "type": "StatusTabButton", "visible": True}
membersTabPanel = {"container": statusDesktop_mainWindow, "type": "MembersTabPanel", "unnamed": 1, "visible": True}
membersListViews_ListView = {"container": statusDesktop_mainWindow, "objectName": "CommunityMembersTabPanel_MembersListViews", "type": "StatusListView", "visible": True}
memberItem_StatusMemberListItem = {"container": membersListViews_ListView, "id": "memberItem", "type": "ContactListItemDelegate", "unnamed": 1, "visible": True}
communitySettings_MembersTab_Member_Kick_Button = {"container": membersListViews_ListView, "objectName": "MemberListItem_KickButton", "type": "StatusButton", "visible": True}


acceptMemberButton = {"container": memberItem_StatusMemberListItem, "objectName": "MemberListItem_AcceptButton", "type": "StatusButton", "visible": True}
rejectMemberButton = {"container": memberItem_StatusMemberListItem, "objectName": "MemberListItem_RejectButton", "type": "StatusButton", "visible": True}

memberItem_Ban_StatusButton = {"container": membersListViews_ListView, "objectName": "MemberListItem_BanButton", "type": "StatusButton", "visible": True}
memberItem_Unban_StatusButton = {"container": membersListViews_ListView, "objectName": "MemberListItem_UnbanButton", "type": "StatusButton", "visible": True}

# Tokens View
mainWindow_mintPanel_MintTokensSettingsPanel = {"container": statusDesktop_mainWindow, "id": "mintPanel", "type": "MintTokensSettingsPanel", "unnamed": 1, "visible": True}
mainWindow_MintedTokensView = {"container": statusDesktop_mainWindow, "type": "MintedTokensView", "unnamed": 1, "visible": True}
mainWindow_Mint_token_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow, "objectName": "addNewItemButton", "type": "StatusButton", "visible": True}
welcomeSettingsTokens_Image = {"container": mainWindow_MintedTokensView, "objectName": "welcomeSettingsImage", "type": "Image", "visible": True}
welcomeSettingsTokens_Title = {"container": mainWindow_MintedTokensView, "objectName": "welcomeSettingsTitle", "type": "StatusBaseText", "visible": True}
welcomeSettingsTokensSubtitle = {"container": mainWindow_MintedTokensView, "objectName": "welcomeSettingsSubtitle", "type": "StatusBaseText", "visible": True}
checkListText_0_Tokens = {"container": mainWindow_MintedTokensView, "objectName": "checkListText_0", "type": "StatusBaseText", "visible": True}
checkListText_1_Tokens = {"container": mainWindow_MintedTokensView, "objectName": "checkListText_1", "type": "StatusBaseText", "visible": True}
checkListText_2_Tokens = {"container": mainWindow_MintedTokensView, "objectName": "checkListText_2", "type": "StatusBaseText", "visible": True}
mint_Owner_Tokens_InfoBoxPanel = {"container": mainWindow_MintedTokensView, "objectName": "infoBoxPanel", "type": "StatusInfoBoxPanel", "visible": True}
mint_Owner_Tokens_StatusButton = { "container": mainWindow_MintedTokensView, "objectName": "statusInfoBoxPanelButton", "type": "StatusButton", "visible": True}

# Owner Token settings view
mintTokenSettingsPanel = {"container": statusDesktop_mainWindow, "id": "mintTokensSettingsPanel", "type": "MintTokensSettingsPanel", "unnamed": 1, "visible": True}
mainWindow_OwnerTokenWelcomeView = {"container": statusDesktop_mainWindow, "type": "OwnerTokenWelcomeView", "unnamed": 1, "visible": True}
ownerToken_InfoPanel = {"container": mainWindow_OwnerTokenWelcomeView, "type": "InfoPanel", "unnamed": 1, "visible": True}
tokenMasterToken_InfoPanel = {"container": mainWindow_OwnerTokenWelcomeView, "occurrence": 2, "type": "InfoPanel", "unnamed": 1, "visible": True}
next_StatusButton = {"checkable": False, "container": mainWindow_OwnerTokenWelcomeView, "type": "StatusButton", "unnamed": 1, "visible": True}
mintOwnerTokenViewNextButton = {"container": mainWindow_OwnerTokenWelcomeView, "objectName": "welcomeViewNextButton", "type": "StatusButton", "visible": True}
owner_token_StatusBaseText = {"container": ownerToken_InfoPanel, "type": "StatusBaseText", "unnamed": 1, "visible": True}
token_master_StatusBaseText = {"container": tokenMasterToken_InfoPanel, "type": "StatusBaseText", "unnamed": 1, "visible": True}
o_Flickable = {"container": mainWindow_OwnerTokenWelcomeView, "type": "Flickable", "unnamed": 1, "visible": True}

# Edit owner token view
mainWindow_editOwnerTokenView_EditOwnerTokenView = {"container": statusDesktop_mainWindow, "id": "editOwnerTokenView", "type": "EditOwnerTokenView", "unnamed": 1, "visible": True}
editOwnerTokenView_Flickable = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "type": "Flickable", "unnamed": 1, "visible": True}
editOwnerTokenView_CustomComboItem = {"checkable": False, "container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "type": "CustomComboItem", "unnamed": 1, "visible": True}
editOwnerTokenView_netFilter_NetworkFilter = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "netFilter", "type": "NetworkFilter", "visible": True}
editOwnerTokenView_comboBox_ComboBox = {"container": editOwnerTokenView_netFilter_NetworkFilter, "id": "comboBox", "occurrence": 2, "type": "ComboBox", "unnamed": 1, "visible": True}
editOwnerTokenView_selectedNetworkText = {"container": editOwnerTokenView_netFilter_NetworkFilter, "objectName": "contentItemText", "type": "StatusBaseText", "visible": True}
mainnet_NetworkSelectItemDelegate = {"container": statusDesktop_mainWindow_overlay, "index": 0, "objectName": "Mainnet", "type": "NetworkSelectItemDelegate", "visible": True}
optimism_NetworkSelectItemDelegate = {"container": statusDesktop_mainWindow_overlay, "index": 1, "objectName": "Optimism", "type": "NetworkSelectItemDelegate", "visible": True}
arbitrum_NetworkSelectItemDelegate = {"container": statusDesktop_mainWindow_overlay, "index": 2, "objectName": "Arbitrum", "type": "NetworkSelectItemDelegate", "visible": True}
optimism_StatusRadioButton = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": "networkSelectionRadioButton_Optimism", "type": "StatusRadioButton", "visible": True}
mainnet_StatusRadioButton = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": "networkSelectionRadioButton_Mainnet", "type": "StatusRadioButton", "visible": True}
arbitrum_StatusRadioButton = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": "networkSelectionRadioButton_Arbitrum", "type": "StatusRadioButton", "visible": True}
networkItem_StatusRadioButton = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": re.compile("networkSelectionRadioButton*"), "type": "StatusRadioButton", "visible": True}
networkSelectorDelegate = {"container": statusDesktop_mainWindow_overlay, "objectName": re.compile("networkSelectorDelegate_*"), "type": "NetworkSelectItemDelegate", "visible": True}

editOwnerTokenView_Mint_StatusButton = {"checkable": False, "container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "mintButton", "type": "StatusButton", "visible": True}
editOwnerTokenView_FeeRow = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "type": "FeeRow", "unnamed": 1, "visible": True}
editOwnerTokenView_fees_StatusBaseText = {"container": editOwnerTokenView_FeeRow, "type": "StatusBaseText", "unnamed": 1, "visible": True}

editOwnerTokenView_Owner_StatusBaseText = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "type": "StatusBaseText", "unnamed": 1, "visible": True}
editOwnerTokenView_crown_icon_StatusIcon = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "crown-icon", "type": "StatusIcon", "visible": True}
editOwnerTokenView_symbolBox = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "symbolBox", "type": "CustomPreviewBox", "visible": True}
editOwnerTokenView_totalBox = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "totalBox", "type": "CustomPreviewBox", "visible": True}
editOwnerTokenView_remainingBox = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "remainingBox", "type": "CustomPreviewBox", "visible": True}
editOwnerTokenView_transferableBox = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "transferableBox", "type": "CustomPreviewBox", "visible": True}
editOwnerTokenView_destructibleBox = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "destructibleBox", "type": "CustomPreviewBox", "visible": True}
editOwnerTokenView_token_sale_icon_StatusIcon = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "objectName": "token-sale-icon", "type": "StatusIcon", "visible": True}
editOwnerTokenView_Fees_FeesBox = {"container": mainWindow_editOwnerTokenView_EditOwnerTokenView, "type": "FeesBox", "unnamed": 1, "visible": True}

# Minted tokens view
mainWindow_MintedTokensView = {"container": statusDesktop_mainWindow, "type": "MintedTokensView", "unnamed": 1, "visible": True}
specialCollectible_PrivilegedTokenArtworkPanel = {"container": mainWindow_MintedTokensView, "id": "specialCollectible", "type": "PrivilegedTokenArtworkPanel", "unnamed": 1, "visible": True}
specialCollectible_PrivilegedTokenArtworkPanel_2 = {"container": mainWindow_MintedTokensView, "id": "specialCollectible", "occurrence": 2, "type": "PrivilegedTokenArtworkPanel", "unnamed": 1, "visible": True}
collectibleView_control = {"container": mainWindow_MintedTokensView, "objectName": "collectibleViewControl", "type": "CollectibleView", "visible": True}
mintedAssetListItem = {"container": mainWindow_MintedTokensView, "type": "StatusListItem", "visible": True}
token_sale_icon_StatusIcon = {"container": mainWindow_MintedTokensView, "objectName": "token-sale-icon", "type": "StatusIcon", "visible": True}
crown_icon_StatusIcon = {"container": mainWindow_MintedTokensView, "objectName": "crown-icon", "type": "StatusIcon", "visible": True}

# Edit community token (collectible / asset)
editCommunityTokenView = {"container": statusDesktop_mainWindow, "type": "EditCommunityTokenView", "visible": True}
mintTokenCollectiblesTab = {"container": statusDesktop_mainWindow, "objectName": "mintTokenCollectiblesTab", "type": "StatusSwitchTabButton", "visible": True}
mintTokenAssetsTab = {"container": statusDesktop_mainWindow, "objectName": "mintTokenAssetsTab", "type": "StatusSwitchTabButton", "visible": True}
editCommunityTokenArtworkPanel = {"container": statusDesktop_mainWindow, "objectName": "editCommunityTokenArtworkPanel", "type": "DropAndEditImagePanel", "visible": True}
editCommunityTokenCollectibleArtwork = {"container": statusDesktop_mainWindow, "objectName": "editCroppedImageItem_Collectible artwork", "type": "EditCroppedImagePanel", "visible": True}
editCommunityTokenAssetIcon = {"container": statusDesktop_mainWindow, "objectName": "editCroppedImageItem_Asset icon", "type": "EditCroppedImagePanel", "visible": True}
editCommunityTokenNameInput = {"container": statusDesktop_mainWindow, "objectName": "editCommunityTokenNameInput", "type": "StatusInput", "visible": True}
editCommunityTokenNameTextEdit = {"container": editCommunityTokenNameInput, "type": "TextEdit", "unnamed": 1, "visible": True}
editCommunityTokenDescriptionInput = {"container": statusDesktop_mainWindow, "objectName": "editCommunityTokenDescriptionInput", "type": "StatusInput", "visible": True}
editCommunityTokenDescriptionTextEdit = {"container": editCommunityTokenDescriptionInput, "type": "TextEdit", "unnamed": 1, "visible": True}
editCommunityTokenSymbolInput = {"container": statusDesktop_mainWindow, "objectName": "editCommunityTokenSymbolInput", "type": "StatusInput", "visible": True}
editCommunityTokenSymbolTextEdit = {"container": editCommunityTokenSymbolInput, "type": "TextEdit", "unnamed": 1, "visible": True}
editCommunityTokenSupplyInput = {"container": statusDesktop_mainWindow, "objectName": "editCommunityTokenSupplyInput", "type": "StatusInput", "visible": True}
editCommunityTokenSupplyTextEdit = {"container": editCommunityTokenSupplyInput, "type": "TextEdit", "unnamed": 1, "visible": True}
editCommunityTokenUnlimitedSupplySwitch = {"checkable": True, "container": statusDesktop_mainWindow, "objectName": "editCommunityTokenUnlimitedSupplySwitch", "type": "StatusSwitch", "visible": True}
editCommunityTokenRemotelyDestructSwitch = {"checkable": True, "container": statusDesktop_mainWindow, "objectName": "editCommunityTokenRemotelyDestructSwitch", "type": "StatusSwitch", "visible": True}
editCommunityTokenShowFeesSwitch = {"checkable": True, "container": statusDesktop_mainWindow, "objectName": "editCommunityTokenShowFeesSwitch", "type": "StatusSwitch", "visible": True}
editCommunityTokenPreviewButton = {"container": statusDesktop_mainWindow, "objectName": "editCommunityTokenPreviewButton", "type": "StatusButton", "visible": True}
communityTokenPreviewView = {"container": statusDesktop_mainWindow, "type": "CommunityTokenView", "visible": True}
communityTokenMintButton = {"container": statusDesktop_mainWindow, "objectName": "communityTokenMintButton", "type": "StatusButton", "visible": True}

# Token details footer
sendOwnerTokenButton = {"container": statusDesktop_mainWindow, "objectName": "sendOwnerTokenButton", "type": "StatusFlatButton", "visible": True}
airdropTokenButton = {"container": statusDesktop_mainWindow, "objectName": "airdropTokenButton", "type": "StatusFlatButton", "visible": True}
remotelyDestructTokenButton = {"container": statusDesktop_mainWindow, "objectName": "remotelyDestructTokenButton", "type": "StatusFlatButton", "visible": True}
burnRemainingTokensButton = {"container": statusDesktop_mainWindow, "objectName": "burnRemainingTokensButton", "type": "StatusFlatButton", "visible": True}
tokenDetailsRemainingBox = {"container": statusDesktop_mainWindow, "objectName": "remainingBox", "type": "CustomPreviewBox", "visible": True}

# Airdrop editor
airdropWhatAddButton = {"container": statusDesktop_mainWindow, "objectName": "addItemButton_What", "type": "StatusRoundButton", "visible": True}
airdropToAddButton = {"container": statusDesktop_mainWindow, "objectName": "addItemButton_To", "type": "StatusRoundButton", "visible": True}
airdropEthAddressesOption = {"container": statusDesktop_mainWindow_overlay, "objectName": "airdropEthAddressesOption", "type": "StatusIconTextButton", "visible": True}
airdropAddressesInput = {"container": statusDesktop_mainWindow, "objectName": "airdropAddressesInput", "type": "StatusBaseInput", "visible": True}
airdropAddressesTextEdit = {"container": airdropAddressesInput, "type": "TextEdit", "unnamed": 1, "visible": True}
airdropShowFeesSwitch = {"checkable": True, "container": statusDesktop_mainWindow, "objectName": "airdropShowFeesSwitch", "type": "StatusSwitch", "visible": True}
createAirdropButton = {"container": statusDesktop_mainWindow, "objectName": "createAirdropButton", "type": "StatusButton", "visible": True}

# Remotely destruct / burn / ownership popups
remotelyDestructPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "remotelyDestructPopup", "visible": True}
tokenHolderSelectCheckBox = {"container": statusDesktop_mainWindow_overlay, "objectName": "tokenHolderSelectCheckBox", "type": "StatusCheckBox", "visible": True}
remotelyDestructShowFeesSwitch = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": "remotelyDestructShowFeesSwitch", "type": "StatusSwitch", "visible": True}
remotelyDestructConfirmButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "remotelyDestructConfirmButton", "type": "StatusButton", "visible": True}
alertPopupAcceptButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "alertPopupAcceptButton", "type": "StatusButton", "visible": True}
burnTokensPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "burnTokensPopup", "visible": True}
burnAllRemainingRadioButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "burnAllRemainingRadioButton", "type": "StatusRadioButton", "visible": True}
burnTokensShowFeesSwitch = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": "burnTokensShowFeesSwitch", "type": "StatusSwitch", "visible": True}
burnTokensConfirmButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "burnTokensConfirmButton", "type": "StatusButton", "visible": True}
transferOwnershipAckCheckBox = {"container": statusDesktop_mainWindow_overlay, "objectName": "transferOwnershipAckCheckBox", "type": "StatusCheckBox", "visible": True}
sendOwnerTokenConfirmButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "sendOwnerTokenConfirmButton", "type": "StatusButton", "visible": True}
finaliseOwnershipPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "finaliseOwnershipPopup", "visible": True}
finaliseOwnershipAcceptButton = {"container": finaliseOwnershipPopup, "objectName": "finaliseOwnershipAcceptButton", "type": "StatusButton", "visible": True}
finaliseOwnershipAckCheckBox = {"container": finaliseOwnershipPopup, "objectName": "finaliseOwnershipAckCheckBox", "type": "StatusCheckBox", "visible": True}
finaliseOwnershipShowFeesSwitch = {"checkable": True, "container": finaliseOwnershipPopup, "objectName": "finaliseOwnershipShowFeesSwitch", "type": "StatusSwitch", "visible": True}
overviewSettingsPrimaryButton = {"container": statusDesktop_mainWindow, "objectName": "overviewSettingsPrimaryButton", "type": "StatusButton", "visible": True}

# Airdrops View
mainWindow_airdropPanel_AirdropsSettingsPanel = {"container": statusDesktop_mainWindow, "id": "airdropPanel", "type": "AirdropsSettingsPanel", "unnamed": 1, "visible": True}
mainWindow_WelcomeSettingsView = {"container": statusDesktop_mainWindow, "type": "WelcomeSettingsView", "unnamed": 1, "visible": True}
mainLayout = {"container": mainWindow_WelcomeSettingsView, "id": "mainLayout", "type": "ColumnLayout", "unnamed": 1, "visible": True}
mainWindow_New_Airdrop_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow, "objectName": "addNewItemButton", "type": "StatusButton", "visible": True}
welcomeSettingsAirdrops_Image = {"container": mainWindow_WelcomeSettingsView, "objectName": "welcomeSettingsImage", "type": "Image", "visible": True}
welcomeSettingsAirdrops_Title = {"container": mainWindow_WelcomeSettingsView, "objectName": "welcomeSettingsTitle", "type": "StatusBaseText", "visible": True}
welcomeSettingsAirdrops_Subtitle = {"container": mainWindow_WelcomeSettingsView, "objectName": "welcomeSettingsSubtitle", "type": "StatusBaseText", "visible": True}
checkListText_0_Airdrops = {"container": mainWindow_WelcomeSettingsView, "objectName": "checkListText_0", "type": "StatusBaseText", "visible": True}
checkListText_1_Airdrops = {"container": mainWindow_WelcomeSettingsView, "objectName": "checkListText_1", "type": "StatusBaseText", "visible": True}
checkListText_2_Airdrops = {"container": mainWindow_WelcomeSettingsView, "objectName": "checkListText_2", "type": "StatusBaseText", "visible": True}
infoBox_StatusInfoBoxPanel = {"container": mainLayout, "id": "infoBox", "type": "StatusInfoBoxPanel", "unnamed": 1, "visible": True}
mint_Owner_token_Airdrops_StatusButton = {"container": mainLayout, "objectName": "statusInfoBoxPanelButton", "type": "StatusButton", "visible": True}

# Permissions Intro View
community_welcome_screen_image = {"container": statusDesktop_mainWindow, "objectName": "welcomeSettingsImage", "type": "Image", "visible": True}
community_welcome_screen_title = {"container": statusDesktop_mainWindow, "objectName": "welcomeSettingsTitle", "type": "StatusBaseText", "visible": True}
community_welcome_screen_subtitle = {"container": statusDesktop_mainWindow, "objectName": "welcomeSettingsSubtitle", "type": "StatusBaseText", "visible": True}
community_welcome_screen_checkList_element1 = {"container": statusDesktop_mainWindow, "objectName": "checkListText_0", "type": "StatusBaseText", "visible": True}
community_welcome_screen_checkList_element2 = {"container": statusDesktop_mainWindow, "objectName": "checkListText_1", "type": "StatusBaseText", "visible": True}
community_welcome_screen_checkList_element3 = {"container": statusDesktop_mainWindow, "objectName": "checkListText_2", "type": "StatusBaseText", "visible": True}
add_new_permission_button = {"container": statusDesktop_mainWindow, "objectName": "addNewItemButton", "type": "StatusButton", "visible": True}

# Permissions Settings View
mainWindow_editPermissionView_EditPermissionView = {"container": statusDesktop_mainWindow, "id": "editPermissionView", "type": "EditPermissionView", "unnamed": 1, "visible": True}
editPermissionView_Who_holds_StatusItemSelector = {"container": mainWindow_editPermissionView_EditPermissionView, "objectName": "tokensSelector", "type": "StatusItemSelector", "visible": True}
editPermissionView_Is_allowed_to_StatusFlowSelector = {"container": mainWindow_editPermissionView_EditPermissionView, "objectName": "permissionsSelector", "type": "StatusFlowSelector", "visible": True}
editPermissionView_In_StatusItemSelector = {"container": mainWindow_editPermissionView_EditPermissionView, "id": "inSelector", "type": "StatusItemSelector", "unnamed": 1, "visible": True}
editPermissionView_whoHoldsSwitch_StatusSwitch = {"checkable": True, "container": mainWindow_editPermissionView_EditPermissionView, "id": "whoHoldsSwitch", "type": "StatusSwitch", "unnamed": 1, "visible": True}
# Legacy: top-level overlay TextEdit — unreliable since HoldingsDropdown uses SearchBox + inner edit (see holdingsDropdown_*).
edit_TextEdit = {"container": statusDesktop_mainWindow_overlay, "type": "TextEdit", "unnamed": 1, "visible": True}
# HoldingsDropdown (Who holds +) opens ExtendedDropdownContent with SearchBox id searcher (StatusTextField).
holdingsDropdown_SearchBox = {"container": statusDesktop_mainWindow_overlay, "id": "searcher", "type": "SearchBox", "unnamed": 1, "visible": True}
holdingsDropdown_assetSearch_TextEdit = holdingsDropdown_SearchBox
inputValue_StyledTextField = {"container": statusDesktop_mainWindow_overlay, "id": "inputValue", "type": "StatusTextField", "unnamed": 1, "visible": True}
o_TokenItem = {"container": statusDesktop_mainWindow_overlay, "index": 0, "type": "TokenItem", "unnamed": 1, "visible": True}
add_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "addButton", "type": "StatusButton", "visible": True}
add_update_statusButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "addOrUpdateButton", "type": "StatusButton", "visible": True}
add_StatusButton_in = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "type": "StatusButton", "unnamed": 1, "visible": True}
customPermissionListItem = {"container": statusDesktop_mainWindow_overlay, "objectName": "becomeAdmin", "type": "CustomPermissionListItem", "visible": True}
checkBox_StatusCheckBox = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "id": "checkBox", "type": "StatusCheckBox", "unnamed": 1, "visible": True}
editPermissionView_switchItem_StatusSwitch = {"checkable": True, "container": mainWindow_editPermissionView_EditPermissionView, "objectName": "switchItem", "type": "StatusSwitch", "visible": True}
editPermissionView_Create_permission_StatusButton = {"checkable": False, "container": mainWindow_editPermissionView_EditPermissionView, "objectName": "createPermissionButton", "type": "StatusButton", "visible": True}
mainWindow_PermissionsView = {"container": statusDesktop_mainWindow, "type": "PermissionsView", "unnamed": 1, "visible": True}
o_StatusListItemTag = {"container": mainWindow_PermissionsView, "type": "StatusListItemTag", "visible": True}
o_IntroPanel = {"container": mainWindow_PermissionsView, "type": "IntroPanel", "unnamed": 1, "visible": True}
mainWindow_PermissionsSettingsPanel = {"container": statusDesktop_mainWindow, "type": "PermissionsSettingsPanel", "unnamed": 1, "visible": True}
whoHoldsTagListItem = {"container": mainWindow_PermissionsView, "objectName": "whoHoldsStatusListItem", "type": "StatusListItemTag", "visible": True}
isAllowedTagListItem = {"container": mainWindow_PermissionsView, "objectName": "isAllowedStatusListItem", "type": "StatusListItemTag", "visible": True}
inCommunityTagListItem = {"container": mainWindow_PermissionsView, "objectName": "inCommunityStatusListItem", "type": "StatusListItemTag", "visible": True}
edit_pencil_icon_StatusIcon = {"container": mainWindow_PermissionsView, "objectName": "edit_pencil-icon", "type": "StatusIcon", "visible": True}
delete_icon_StatusIcon = {"container": mainWindow_PermissionsView, "objectName": "delete-icon", "type": "StatusIcon", "visible": True}
hide_icon_StatusIcon = {"container": mainWindow_PermissionsView, "objectName": "hide-icon", "type": "StatusIcon", "visible": True}
copy_icon_StatusIcon = {"container": mainWindow_PermissionsView, "objectName": "copy-icon", "type": "StatusIcon", "visible": True}
editPermissionView_settingsDirtyToastMessage_SettingsDirtyToastMessage = {"container": mainWindow_editPermissionView_EditPermissionView, "id": "settingsDirtyToastMessage", "type": "SettingsDirtyToastMessage", "unnamed": 1, "visible": True}
update_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "type": "StatusButton", "unnamed": 1, "visible": True}
isAllowedToEditPermissionView_StatusListItemTag = {"container": mainWindow_editPermissionView_EditPermissionView, "type": "StatusListItemTag", "unnamed": 1, "visible": True}
editPermissionView_duplicationPanel_WarningPanel = {"container": mainWindow_editPermissionView_EditPermissionView, "objectName": "duplicationPanel", "type": "WarningPanel", "visible": True}
create_permission_StatusButton = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "createChannelNextBtn", "type": "StatusButton", "visible": True}
who_holds_StatusItemSelector = {"container": statusDesktop_mainWindow_overlay, "objectName": "tokensSelector", "type": "StatusItemSelector", "visible": True}
is_allowed_to_StatusFlowSelector = {"container": statusDesktop_mainWindow_overlay, "objectName": "permissionsSelector", "type": "StatusFlowSelector", "visible": True}
switchItem_StatusSwitch = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "objectName": "switchItem", "occurrence": 2, "type": "StatusSwitch", "visible": True}
whoHoldsSwitch_StatusSwitch = {"checkable": True, "container": statusDesktop_mainWindow_overlay, "id": "whoHoldsSwitch", "type": "StatusSwitch", "unnamed": 1, "visible": True}
whoHoldsPlusButton = {"container": statusDesktop_mainWindow, "objectName": re.compile("addItemButton_Who*"), "type": "StatusRoundButton", "visible": True}
isAllowedPlusButton = {"container": statusDesktop_mainWindow, "objectName": re.compile("addItemButton_Is*"), "type": "StatusRoundButton", "visible": True}
inPlusButton = {"container": statusDesktop_mainWindow, "objectName": "addItemButton_In", "type": "StatusRoundButton", "visible": True}
holdingsPopup = {"container": statusDesktop_mainWindow_overlay, "objectName": "HoldingsDropdown", "type": "PopupItem", "visible": True}
holdingsPopup_SearchBox = {"container": statusDesktop_mainWindow_overlay, "id": "searcher", "type": "SearchBox", "unnamed": 1, "visible": True}
holdingsPopup_assetSearch_TextEdit = holdingsPopup_SearchBox
holdingsPopup_TokenItem = {"container": holdingsPopup, "index": 0, "type": "TokenItem", "unnamed": 1, "visible": True}
holdingsPopup_AssetsTab_StatusSwitchTabButton = {"container": holdingsPopup, "text": "Assets", "type": "StatusSwitchTabButton", "visible": True}
holdingsPopup_CollectiblesTab_StatusSwitchTabButton = {"container": holdingsPopup, "text": "Collectibles", "type": "StatusSwitchTabButton", "visible": True}
holdingsPopup_MintAsset_StatusIconTextButton = {"container": holdingsPopup, "text": "Mint asset", "type": "StatusIconTextButton", "visible": True}

# Edit Community
mainWindow_communityEditPanelScrollView_EditSettingsPanel = {"container": statusDesktop_mainWindow, "objectName": "communityEditPanelScrollView", "type": "EditSettingsPanel", "visible": True}
communityEditPanelScrollView_Flickable = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "type": "Flickable", "unnamed": 1, "visible": True}
communityEditPanelScrollView_communityNameInput_TextEdit = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "communityNameInput", "type": "TextEdit", "visible": True}
communityEditPanelScrollView_communityDescriptionInput_TextEdit = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "communityDescriptionInput", "type": "TextEdit", "visible": True}
communityEditPanelScrollView_communityLogoPicker_LogoPicker = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "communityLogoPicker", "type": "LogoPicker", "visible": True}
communityEditPanelScrollView_image_StatusImage = {"container": communityEditPanelScrollView_communityLogoPicker_LogoPicker, "id": "image", "type": "StatusImage", "unnamed": 1, "visible": True}
communityEditPanelScrollView_editButton_StatusRoundButton = {"container": communityEditPanelScrollView_communityLogoPicker_LogoPicker, "id": "editButton", "type": "StatusRoundButton", "unnamed": 1, "visible": True}
communityEditPanelScrollView_communityBannerPicker_BannerPicker = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "communityBannerPicker", "type": "BannerPicker", "visible": True}
communityEditPanelScrollView_image_StatusImage_2 = {"container": communityEditPanelScrollView_communityBannerPicker_BannerPicker, "id": "image", "type": "StatusImage", "unnamed": 1, "visible": True}
communityEditPanelScrollView_editButton_StatusRoundButton_2 = {"container": communityEditPanelScrollView_communityBannerPicker_BannerPicker, "id": "editButton", "type": "StatusRoundButton", "unnamed": 1, "visible": True}
communityEditPanelScrollView_StatusPickerButton = {"checkable": False, "container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "type": "StatusPickerButton", "unnamed": 1, "visible": True}
communityEditPanelScrollView_communityTagsPicker_TagsPicker = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "communityTagsPicker", "type": "TagsPicker", "visible": True}
communityEditPanelScrollView_flow_Flow = {"container": communityEditPanelScrollView_communityTagsPicker_TagsPicker, "id": "flow", "type": "Flow", "unnamed": 1, "visible": True}
communityEditPanelScrollView_StatusCommunityTag = {"container": communityEditPanelScrollView_communityTagsPicker_TagsPicker, "type": "StatusCommunityTag", "unnamed": 1, "visible": True}
communityEditPanelScrollView_Choose_StatusPickerButton = {"checkable": False, "container": communityEditPanelScrollView_communityTagsPicker_TagsPicker, "type": "StatusPickerButton", "unnamed": 1, "visible": True}
communityEditPanelScrollView_archiveSupportToggle_StatusCheckBox = {"checkable": True, "container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "id": "archiveSupportToggle", "type": "StatusCheckBox", "unnamed": 1, "visible": True}
communityEditPanelScrollView_requestToJoinToggle_StatusCheckBox = {"checkable": True, "container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "id": "requestToJoinToggle", "type": "StatusCheckBox", "unnamed": 1, "visible": True}
communityEditPanelScrollView_pinMessagesToggle_StatusCheckBox = {"checkable": True, "container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "id": "pinMessagesToggle", "type": "StatusCheckBox", "unnamed": 1, "visible": True}
communityEditPanelScrollView_editCommunityIntroInput_TextEdit = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "editCommunityIntroInput", "type": "TextEdit", "visible": True}
communityEditPanelScrollView_editCommunityOutroInput_TextEdit = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "editCommunityOutroInput", "type": "TextEdit", "visible": True}
editPermissionView_Update_permission_StatusButton = {"checkable": False, "container": mainWindow_editPermissionView_EditPermissionView, "objectName": "settingsDirtyToastMessageSaveButton", "type": "StatusButton", "visible": True}
croppedImageEditLogo = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "editCroppedImageItem_Community logo", "type": "EditCroppedImagePanel", "visible": True}
croppedImageEditBanner = {"container": mainWindow_communityEditPanelScrollView_EditSettingsPanel, "objectName": "editCroppedImageItem_Community banner", "type": "EditCroppedImagePanel", "visible": True}

# User List Panel
mainWindow_userListPanel_StatusListView = {"container": statusDesktop_mainWindow, "objectName": "userListPanel", "type": "StatusListView", "visible": True}
userListPanel_StatusMemberListItem = {"container": mainWindow_userListPanel_StatusListView, "type": "StatusMemberListItem", "unnamed": 1, "visible": True}
statusBadge_StatusBadge = {"container": userListPanel_StatusMemberListItem, "id": "statusBadge", "type": "StatusBadge", "unnamed": 1, "visible": True}
mainWindow_membersTabBar_StatusTabBar = {"container": statusDesktop_mainWindow, "id": "membersTabBar", "type": "StatusTabBar", "unnamed": 1, "visible": True}
membersTabBar_Banned_StatusTabButton = {"checkable": True, "container": mainWindow_membersTabBar_StatusTabBar, "objectName": "bannedButton", "type": "StatusTabButton", "visible": True}
membersTabBar_All_Members_StatusTabButton = {"checkable": True, "container": mainWindow_membersTabBar_StatusTabBar, "objectName": "allMembersButton", "type": "StatusTabButton", "visible": True}

# Context menu
leaveCommunityContextMenuItem = {"checkable": False, "container": statusDesktop_mainWindow_overlay, "objectName": "CommunitiesListPanel_leaveCommunityButtonInPopup", "type": "StatusButton", "visible": True}

# Leave confirmation popup
leaveCommunityButton = {"container": statusDesktop_mainWindow_overlay, "objectName": "CommunitiesListPanel_leaveCommunityButtonInPopup", "type": "StatusButton", "visible": True}
