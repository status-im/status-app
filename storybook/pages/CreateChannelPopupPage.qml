import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml

import StatusQ
import StatusQ.Core.Utils as StatusQUtils

import Storybook
import Models
import Mocks

import AppLayouts.Communities.controls
import AppLayouts.Communities.popups
import AppLayouts.Communities.stores as CommunitiesStores

import shared.status
import utils

SplitView {
    id: root

    Connections {
        target: Global

        function onOpenEmojiPopupRequested(params, cb) {
            const popup = emojiPopupComponent.createObject(root, params)
            popup.open()
            cb(popup)
        }
    }

    Component {
        id: emojiPopupComponent

        StatusEmojiPopup {
            height: 440
            emojiModel: StatusQUtils.Emoji.emojiModel
            onClosed: destroy()
        }
    }

    Logs { id: logs }

    orientation: Qt.Vertical

    property var dialog

    function createAndOpenDialog() {
        dialog = dlgComponent.createObject(popupBg)
        dialog.open()
    }

    Component.onCompleted: createAndOpenDialog()

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        PopupBackground {
            id: popupBg
            anchors.fill: parent

            Button {
                anchors.centerIn: parent
                text: "Reopen"

                onClicked: createAndOpenDialog()
            }
        }

        Component {
            id: dlgComponent
            CreateChannelPopup {
                id: dialog
                anchors.centerIn: parent
                destroyOnClose: true
                isEdit: ctrlIsEdit.checked
                isDeleteable: isDeleteableCheckBox.checked
                isDiscordImport: isDiscordCheckBox.checked
                ensCommunityPermissionsEnabled: true
                chatId: isEdit ? "_general" : ""
                channelName: isEdit ? "general" : ""
                channelDescription: isEdit ? "general discussion" : ""
                activeCommunity: QtObject {
                    readonly property string id: "0x039c47e9837a1a7dcd00a6516399d0eb521ab0a92d512ca20a44ac6278bfdbb5c5"
                    readonly property string name: "test-1"
                    readonly property string image: ModelsData.icons.superRare
                    readonly property string color: dialog.isEdit ? "#4360DF" : "green"
                    readonly property int memberRole: Constants.memberRole.owner
                }
                assetsModel: AssetsModel {}
                channelsModel: ChannelsModel {}
                collectiblesModel: CollectiblesModel {}
                tokensStore: TokensStoreMock {
                    function getTokenByKeyOrGroupKeyFromAllTokens(key) {
                        return {}
                    }
                }
                
                permissionsModel: ListModel {
                    function belongsToChat(permissionId, chatId) {
                        return chatId === dialog.chatId
                    }

                    Component.onCompleted: {
                        if (dialog.isEdit) {
                            append({
                                id: "read-snt",
                                key: "read-snt",
                                holdingsListModel: [{
                                    key: "1-0x744d70fdbe2ba4cf95131626614a1763df805b9e",
                                    type: Constants.TokenType.ERC20,
                                    symbol: "SNT",
                                    shortName: "SNT",
                                    name: "Status",
                                    amount: "10000000000000000000",
                                    decimals: 18,
                                    available: true
                                },
                                {
                                    key: "Kitty6",
                                    type: Constants.TokenType.ERC721,
                                    amount: "50.25",
                                    symbol: "KTT",
                                    shortName: "KTT",
                                    name: "Kitty 6",
                                    decimals: 0,
                                    available: true
                                }],
                                channelsListModel: [{
                                    key: "_general",
                                    channelName: "general"
                                }],
                                permissionType: PermissionTypes.Type.Read,
                                permissionState: PermissionTypes.State.Approved,
                                isPrivate: false,
                                tokenCriteriaMet: true
                            })
                            append({
                                id: "view-and-post-ens-dai",
                                key: "view-and-post-ens-dai",
                                holdingsListModel: [{
                                    key: "*.eth",
                                    type: Constants.TokenType.ENS,
                                    symbol: "",
                                    shortName: "",
                                    name: "",
                                    amount: "1",
                                    decimals: 0,
                                    available: true
                                },
                                {
                                    key: "1-0x6b175474e89094c44da98b954eedeac495271d0f",
                                    type: Constants.TokenType.ERC20,
                                    symbol: "DAI",
                                    shortName: "DAI",
                                    name: "Dai Stablecoin",
                                    amount: "25000000000000000000",
                                    decimals: 18,
                                    available: true
                                }],
                                channelsListModel: [{
                                    key: "_general",
                                    channelName: "general"
                                }],
                                permissionType: PermissionTypes.Type.ViewAndPost,
                                permissionState: PermissionTypes.State.Approved,
                                isPrivate: false,
                                tokenCriteriaMet: false
                            })
                        }
                    }
                }

                communitiesStore: CommunitiesStores.CommunitiesStore {
                    property string discordImportChannelName
                    readonly property bool discordImportInProgress: false
                    readonly property bool discordDataExtractionInProgress: false
                    readonly property int discordImportErrorsCount: 0
                    readonly property int discordImportWarningsCount: 0
                    readonly property int discordOldestMessageTimestamp: 0

                    property var discordFileList: ListModel {
                        readonly property int selectedCount: count
                        property bool selectedFilesValid
                    }

                    property var discordCategoriesModel: ListModel {}

                    property var discordChannelsModel: ListModel {
                        property bool hasSelectedItems
                        readonly property int count: 32 // hide the parsing/loading spinner
                    }

                    function setFileListItems(filePaths) {
                        for (const filePath of filePaths) {
                            discordFileList.append({"filePath": filePath, errorMessage: ""})
                        }
                    }

                    function removeFileListItem(path) {
                        for (let i = 0; i < discordFileList.count; i++) {
                            const item = discordFileList.get(i)
                            if (item.filePath === path)
                                discordFileList.remove(i)
                        }
                    }

                    function clearFileList() {
                        discordFileList.clear()
                        discordFileList.selectedFilesValid = false
                    }

                    function clearDiscordCategoriesAndChannels() {
                        discordCategoriesModel.clear()
                        discordChannelsModel.clear()
                        discordChannelsModel.hasSelectedItems = false
                    }

                    function requestExtractChannelsAndCategories() {
                        discordFileList.selectedFilesValid = true
                    }

                    function toggleOneDiscordChannel(id) {
                        logs.logEvent("toggleOneDiscordChannel", ["id"], arguments)
                    }

                    function resetDiscordImport() {
                        logs.logEvent("resetDiscordImport")
                    }

                    function requestCancelDiscordChannelImport(id) {
                        logs.logEvent("requestCancelDiscordChannelImport", ["id"], arguments)
                    }

                    function requestImportDiscordChannel(args, timestamp) {
                        logs.logEvent("requestImportDiscordChannel", ["args", "timestamp"], arguments)
                    }
                }

                isChannelNameTaken: (name, excludedChannelId) =>
                    StatusQUtils.ModelUtils.modelToArray(dialog.channelsModel, ["itemId", "name", "isCategory"])
                    .some(channel => !channel.isCategory && channel.itemId !== excludedChannelId && channel.name === name)

                saveChannel: function (chName, chDescription, chEmoji, chColor, chCategoryId, viewOnlyCanAddReaction, hideIfPermissionsNotMet) {
                    logs.logEvent(dialog.isEdit ? "editCommunityChannel" : "createCommunityChannel",
                                  ["chName", "chDescription", "chEmoji", "chColor", "chCategoryId",
                                   "viewOnlyCanAddReaction", "hideIfPermissionsNotMet"], arguments)
                    return { chatId: dialog.isEdit ? dialog.chatId : "_createdChannel", duplicateName: false }
                }

                onDeleteCommunityChannel: logs.logEvent("onDeleteCommunityChannel")

                onAddPermissions: (permissions) => {
                    logs.logEvent("onAddPermissions", ["permissions"], [JSON.stringify(permissions)])
                }

                onEditPermissions: (permissions) => {
                    logs.logEvent("onEditPermissions", ["permissions"], [JSON.stringify(permissions)])
                }

                onRemovePermissions: (permissions) => {
                    logs.logEvent("onRemovePermissions", ["permissions"], [JSON.stringify(permissions)])
                }
            }
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 100
        SplitView.preferredHeight: 200

        logsView.logText: logs.logText

        ColumnLayout {
            RowLayout {
                RadioButton {
                    text: "Create mode"
                    checked: true
                }
                RadioButton {
                    id: ctrlIsEdit
                    text: "Edit mode"
                }
                RadioButton {
                    id: isDiscordCheckBox
                    text: "isDiscordImport"
                    onToggled: {
                        if (!!dialog && dialog.opened)
                            dialog.close()
                    }
                }
            }
            Switch {
                id: isDeleteableCheckBox
                text: "isDeleteable"
                enabled: ctrlIsEdit.checked
            }
        }
    }
}

// category: Popups

// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2975%3A488608
// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2975%3A488256
// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2903%3A348301
// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2975%3A488848
// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2975%3A489237
// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2975%3A489607
// https://www.figma.com/file/17fc13UBFvInrLgNUKJJg5/Kuba%E2%8E%9CDesktop?node-id=2975%3A492910
