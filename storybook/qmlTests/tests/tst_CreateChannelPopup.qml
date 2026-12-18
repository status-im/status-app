import QtQuick
import QtTest

import AppLayouts.Communities.popups
import AppLayouts.Communities.controls
import AppLayouts.Communities.stores as CommunitiesStores

import utils

Item {
    id: root

    width: 800
    height: 900

    readonly property string sntContractKey: "1-0x744d70fdbe2ba4cf95131626614a1763df805b9e"
    readonly property string daiContractKey: "1-0x6b175474e89094c44da98b954eedeac495271d0f"

    function findAllByObjectName(item, name, out) {
        if (!item)
            return
        if (item.objectName === name)
            out.push(item)
        const kids = item.children || []
        for (let i = 0; i < kids.length; i++)
            findAllByObjectName(kids[i], name, out)
        if (item.contentItem && item.contentItem !== item)
            findAllByObjectName(item.contentItem, name, out)
    }

    function findByTypePrefix(item, prefix) {
        if (!item)
            return null
        if (item.toString().indexOf(prefix) === 0)
            return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; i++) {
            const found = findByTypePrefix(kids[i], prefix)
            if (found)
                return found
        }
        if (item.contentItem && item.contentItem !== item)
            return findByTypePrefix(item.contentItem, prefix)
        return null
    }

    // Wallet assets keyed by group key while stored criteria use contractId keys.
    ListModel {
        id: walletAssets

        ListElement {
            key: "status"
            name: "Status"
            symbol: "SNT"
            shortName: "SNT"
            decimals: 18
            iconSource: ""
            category: 0
        }
    }

    ListModel {
        id: communityChannels

        ListElement {
            itemId: "0xcomm_chan1"
            isThread: false
            archived: false
            isCategory: false
            type: 0
            categoryId: ""
            name: "my-channel"
            emoji: ""
            color: "#4360DF"
            icon: ""
            colorId: 1
        }
    }

    Component {
        id: popupComponent

        CreateChannelPopup {
            anchors.centerIn: parent

            activeCommunity: QtObject {
                readonly property string id: "0xcomm"
                readonly property string name: "TestComm"
                readonly property string image: ""
                readonly property string color: "#4360DF"
                readonly property int memberRole: Constants.memberRole.owner
            }

            assetsModel: walletAssets
            collectiblesModel: ListModel {}
            channelsModel: communityChannels
            isChannelNameTaken: (name, excludedChannelId) => {
                const existing = communityChannels.get(0)
                return existing.itemId !== excludedChannelId && existing.name === name
            }
            saveChannel: () => ({ chatId: chatId, duplicateName: false })
            communitiesStore: CommunitiesStores.CommunitiesStore {
                readonly property bool discordDataExtractionInProgress: false
                property var discordFileList: ListModel {
                    readonly property int selectedCount: count
                    property bool selectedFilesValid: false
                }
                property var discordCategoriesModel: ListModel {}
                property var discordChannelsModel: ListModel {
                    property bool hasSelectedItems: false
                }
            }
        }
    }

    SignalSpy {
        id: editPermissionsSpy
        signalName: "editPermissions"
    }

    SignalSpy {
        id: addPermissionsSpy
        signalName: "addPermissions"
    }

    TestCase {
        name: "CreateChannelPopup"
        when: windowShown

        function makeEditPermissionsModel(holdings) {
            const holdingsModel = Qt.createQmlObject('import QtQuick; ListModel {}', root)
            for (let i = 0; i < holdings.length; i++)
                holdingsModel.append(holdings[i])

            const channelsListModel = Qt.createQmlObject('import QtQuick; ListModel {}', root)
            channelsListModel.append({ key: "0xcomm_chan1", channelName: "my-channel" })

            const permsModel = Qt.createQmlObject('import QtQuick; ListModel {}', root)
            permsModel.append({
                id: "perm-1",
                key: "perm-1",
                permissionType: PermissionTypes.Type.Read,
                holdingsListModel: holdingsModel,
                channelsListModel: channelsListModel,
                isPrivate: false,
                tokenCriteriaMet: true,
                permissionState: PermissionTypes.State.Approved
            })
            return permsModel
        }

        function test_duplicateNameIsValidatedAsTyped_data() {
            return [{ tag: "create", isEdit: false }, { tag: "edit", isEdit: true }]
        }

        function test_duplicateNameIsValidatedAsTyped(data) {
            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: data.isEdit,
                chatId: data.isEdit ? "0xcomm_chan2" : "_newChannel",
                channelName: data.isEdit ? "original-name" : "",
                categoryId: "other-category",
                permissionsModel: null
            })
            verify(dlg)
            dlg.open()

            const nameInput = findChild(dlg.contentItem, "communityChannelNameInput")
            const description = findChild(dlg.contentItem, "createOrEditCommunityChannelDescriptionInput")
            verify(nameInput && description)
            description.text = "Channel description"
            nameInput.text = "my channel"
            tryCompare(nameInput, "text", "my-channel")
            tryCompare(nameInput.errorMessageCmp, "text", "A channel with this name already exists.")
            verify(nameInput.errorMessageCmp.visible)
            verify(!dlg.nextButton.enabled)

            nameInput.text = "My-channel"
            tryCompare(dlg.nextButton, "enabled", true)
            verify(!nameInput.errorMessageCmp.visible)
        }

        function test_descriptionEditPreservesStoredName() {
            const submitted = []
            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: true,
                chatId: "0xcomm_chan2",
                channelName: "my channel",
                channelDescription: "Original description",
                permissionsModel: null,
                saveChannel: name => {
                    submitted.push(name)
                    return { chatId: "0xcomm_chan2", duplicateName: false }
                }
            })
            verify(dlg)
            dlg.open()
            tryCompare(dlg, "opened", true)

            const nameInput = findChild(dlg.contentItem, "communityChannelNameInput")
            compare(nameInput.text, "my channel")
            findChild(dlg.contentItem, "createOrEditCommunityChannelDescriptionInput").text = "Updated description"
            tryCompare(dlg.nextButton, "enabled", true)
            dlg.nextButton.clicked()
            compare(submitted, ["my channel"])
        }

        function test_availableNameRevalidatesAfterChannelRename() {
            const dlg = createTemporaryObject(popupComponent, root, { permissionsModel: null })
            verify(dlg)
            dlg.open()
            tryCompare(dlg, "opened", true)

            const nameInput = findChild(dlg.contentItem, "communityChannelNameInput")
            findChild(dlg.contentItem, "createOrEditCommunityChannelDescriptionInput").text = "Description"
            nameInput.text = "my-channel"
            verify(!dlg.nextButton.enabled)

            try {
                communityChannels.setProperty(0, "name", "renamed-channel")
                tryCompare(dlg.nextButton, "enabled", true)
                verify(!nameInput.errorMessageCmp.visible)
            } finally {
                communityChannels.setProperty(0, "name", "my-channel")
            }
        }

        function test_backendDuplicateKeepsFormOpenForCorrection_data() {
            return [{ tag: "create", isEdit: false }, { tag: "edit", isEdit: true }]
        }

        function test_backendDuplicateKeepsFormOpenForCorrection(data) {
            const savedId = data.isEdit ? "0xcomm_chan2" : "0xcomm_newChannel"
            const submitted = []
            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: data.isEdit,
                chatId: data.isEdit ? savedId : "_newChannel",
                channelName: data.isEdit ? "original-name" : "",
                permissionsModel: null,
                saveChannel: function (name, description) {
                    submitted.push([name, description])
                    return name === "taken" ? { chatId: "", duplicateName: true }
                                             : { chatId: savedId, duplicateName: false }
                }
            })
            verify(dlg)
            dlg.open()

            const nameInput = findChild(dlg.contentItem, "communityChannelNameInput")
            const description = findChild(dlg.contentItem, "createOrEditCommunityChannelDescriptionInput")
            verify(nameInput && description)
            nameInput.text = "taken"
            description.text = "Keep this description"
            tryCompare(dlg.nextButton, "enabled", true)
            dlg.nextButton.clicked()

            compare(submitted, [["taken", "Keep this description"]])
            verify(dlg.opened)
            compare(nameInput.text, "taken")
            compare(description.text, "Keep this description")
            tryCompare(nameInput.errorMessageCmp, "text", "A channel with this name already exists.")
            verify(nameInput.errorMessageCmp.visible)
            verify(!dlg.nextButton.enabled)

            nameInput.text = "available"
            tryCompare(dlg.nextButton, "enabled", true)
            verify(!nameInput.errorMessageCmp.visible)
            dlg.nextButton.clicked()

            compare(submitted, [["taken", "Keep this description"], ["available", "Keep this description"]])
            compare(dlg.chatId, savedId)
            tryCompare(dlg, "opened", false)
        }

        function test_editModeRendersCriterionAmountSymbolAndChannelWithoutTokensStore() {
            const permsModel = makeEditPermissionsModel([{
                key: root.sntContractKey,
                type: Constants.TokenType.ERC20,
                symbol: "SNT",
                shortName: "SNT",
                name: "Status",
                amount: "10000000000000000000",
                decimals: 18,
                available: true
            }])

            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: true,
                chatId: "0xcomm_chan1",
                channelName: "my-channel",
                channelDescription: "desc",
                permissionsModel: permsModel
            })
            verify(!!dlg)
            dlg.open()

            let whoHolds = []
            tryVerify(() => {
                whoHolds = []
                root.findAllByObjectName(dlg.contentItem, "whoHoldsStatusListItem", whoHolds)
                return whoHolds.length > 0 && whoHolds[0].title === "10 SNT"
            })

            let inComm = []
            tryVerify(() => {
                inComm = []
                root.findAllByObjectName(dlg.contentItem, "inCommunityStatusListItem", inComm)
                return inComm.length > 0 && inComm[0].title === "#my-channel"
            })

            dlg.close()
            permsModel.destroy()
        }

        function test_editingEnsPermissionToAddErc20PreservesDecimalsAndSymbol() {
            // Base model only has key/type/amount (no symbol/name/decimals roles).
            const permsModel = makeEditPermissionsModel([{
                key: "*.eth",
                type: Constants.TokenType.ENS,
                amount: "1"
            }])

            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: true,
                chatId: "0xcomm_chan1",
                channelName: "my-channel",
                channelDescription: "desc",
                permissionsModel: permsModel
            })
            verify(!!dlg)
            dlg.open()
            tryCompare(dlg, "opened", true)

            const permView = root.findByTypePrefix(dlg.contentItem, "PermissionsView")
            verify(!!permView)
            permView.editPermissionRequested(0)

            let editView = null
            tryVerify(() => {
                editView = root.findByTypePrefix(dlg.contentItem, "EditPermissionView")
                return !!editView
            })

            editView.dirtyValues.selectedHoldingsModel.append({
                type: Constants.TokenType.ERC20,
                key: root.daiContractKey,
                amount: "25000000000000000000",
                symbol: "DAI",
                name: "Dai Stablecoin",
                decimals: 18
            })

            dlg.nextButton.clicked()

            const panel = root.findByTypePrefix(dlg.contentItem, "PermissionsSettingsPanel")
            verify(!!panel)
            tryCompare(panel, "depth", 1)

            tryVerify(() => {
                const whoHolds = []
                root.findAllByObjectName(dlg.contentItem, "whoHoldsStatusListItem", whoHolds)
                return whoHolds.some(item => item.title === "25 DAI")
            })

            editPermissionsSpy.target = dlg
            editPermissionsSpy.clear()
            const saveChannel = dlg.saveChannel
            dlg.saveChannel = () => ({ chatId: "", duplicateName: false })
            dlg.nextButton.clicked()

            verify(dlg.opened)
            compare(editPermissionsSpy.count, 0)
            const saveError = findChild(dlg.contentItem, "communityChannelSaveError")
            verify(saveError && saveError.visible)

            dlg.saveChannel = saveChannel
            dlg.nextButton.clicked()

            compare(editPermissionsSpy.count, 1)
            const editedList = editPermissionsSpy.signalArguments[0][0]
            compare(editedList.length, 1)
            const daiHolding = editedList[0].holdingsListModel.find(h => h.key === root.daiContractKey)
            verify(!!daiHolding)
            compare(daiHolding.amount, "25000000000000000000")
            compare(daiHolding.symbol, "DAI")
            compare(daiHolding.name, "Dai Stablecoin")
            compare(daiHolding.decimals, 18)

            permsModel.destroy()
        }

        function test_editingEmptyHoldingsPermissionToAddErc20PreservesDecimalsAndSymbol() {
            const permsModel = makeEditPermissionsModel([])

            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: true,
                chatId: "0xcomm_chan1",
                channelName: "my-channel",
                channelDescription: "desc",
                permissionsModel: permsModel
            })
            verify(!!dlg)
            dlg.open()

            const permView = root.findByTypePrefix(dlg.contentItem, "PermissionsView")
            verify(!!permView)
            permView.editPermissionRequested(0)

            let editView = null
            tryVerify(() => {
                editView = root.findByTypePrefix(dlg.contentItem, "EditPermissionView")
                return !!editView
            })

            editView.dirtyValues.holdingsRequired = true
            editView.dirtyValues.selectedHoldingsModel.append({
                type: Constants.TokenType.ERC20,
                key: root.sntContractKey,
                amount: "10000000000000000000",
                symbol: "SNT",
                name: "Status",
                decimals: 18
            })

            dlg.nextButton.clicked()

            tryVerify(() => {
                const whoHolds = []
                root.findAllByObjectName(dlg.contentItem, "whoHoldsStatusListItem", whoHolds)
                return whoHolds.some(item => item.title === "10 SNT")
            })

            editPermissionsSpy.target = dlg
            editPermissionsSpy.clear()
            dlg.nextButton.clicked()

            compare(editPermissionsSpy.count, 1)
            const editedList = editPermissionsSpy.signalArguments[0][0]
            compare(editedList.length, 1)
            compare(editedList[0].holdingsListModel.length, 1)
            compare(editedList[0].holdingsListModel[0].symbol, "SNT")
            compare(editedList[0].holdingsListModel[0].decimals, 18)

            permsModel.destroy()
        }

        function test_backButtonFromPermissionPagePopsEditViewStack() {
            const permsModel = makeEditPermissionsModel([{
                key: root.sntContractKey,
                type: Constants.TokenType.ERC20,
                symbol: "SNT",
                shortName: "SNT",
                name: "Status",
                amount: "10000000000000000000",
                decimals: 18,
                available: true
            }])

            const dlg = createTemporaryObject(popupComponent, root, {
                isEdit: true,
                chatId: "0xcomm_chan1",
                channelName: "my-channel",
                channelDescription: "desc",
                permissionsModel: permsModel
            })
            verify(!!dlg)
            dlg.open()

            const permView = root.findByTypePrefix(dlg.contentItem, "PermissionsView")
            const panel = root.findByTypePrefix(dlg.contentItem, "PermissionsSettingsPanel")
            verify(!!permView && !!panel)

            compare(panel.depth, 1)
            permView.editPermissionRequested(0)
            tryCompare(panel, "depth", 2)

            dlg.backButton.clicked()
            tryCompare(panel, "depth", 1)

            dlg.close()
            permsModel.destroy()
        }
    }
}
