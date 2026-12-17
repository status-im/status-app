import QtQuick
import QtTest

import StatusQ

import AppLayouts.Chat.stores as ChatStores
import AppLayouts.stores as AppLayoutStores
import mainui
import shared.stores
import utils

// Every type Popups names by URL or by module and type name loads, so a moved
// file or a renamed type fails here instead of at the popup's first opening.
Item {
    id: root

    width: 800
    height: 800

    RootStore { id: sharedRootStoreMock }

    Component { id: signalSpyComponent; SignalSpy {} }

    Component {
        id: pinnedModelComponent

        ListModel {}
    }

    QtObject {
        id: privateGroup

        property bool amIMember: false
        readonly property var activeItem: ({ type: Constants.chatType.privateGroupChat })
    }

    ChatStores.RootStore {
        id: groupStore

        isChatSectionModule: true
        chatCommunitySectionModule: privateGroup
    }

    ChatStores.MessageStore {
        id: groupMessages

        messageModule: QtObject {
            readonly property int chatType: Constants.chatType.privateGroupChat
            function getChatId() { return "private-group" }
        }
    }

    Component {
        id: communityMessagesComponent

        ChatStores.MessageStore {
            messageModule: QtObject {
                readonly property int chatType: Constants.chatType.communityChat
                property bool amIChatAdmin: false
                property bool isPinMessageAllowedForMembers: true
                function getChatId() { return "community-channel" }
            }
        }
    }

    Component {
        id: popupsComponent

        Popups {
            popupParent: root
            keychain: Keychain {}
            secureStorage: SecureStorage {}
            sharedRootStore: RootStore {}
            rootStore: AppLayoutStores.RootStore {}
            communityTokensStore: CommunityTokensStore {}
            networksStore: NetworksStore {}
        }
    }

    TestCase {
        name: "PopupsDeferredTypes"
        when: windowShown

        function isDeferred(value) {
            return !!value && typeof value.component === "function"
                    && typeof value.adopt === "function"
        }

        function deferredComponents(object) {
            const found = []
            for (const key in object) {
                const value = object[key]
                if (isDeferred(value)) {
                    found.push({ name: key, deferred: value })
                } else if (key === "_deferredComponents") {
                    for (let i = 0; i < value.length; ++i)
                        if (isDeferred(value[i]))
                            found.push({ name: value[i].typeName || value[i].source.toString(),
                                         deferred: value[i] })
                }
            }
            return found
        }

        function test_everyDeferredTypeLoads() {
            ignoreWarning(/AuthenticationStore\.qml:\d+: ReferenceError: mainModule is not defined/)
            ignoreWarning(/SigningStore\.qml:\d+: ReferenceError: mainModule is not defined/)
            ignoreWarning(/KeycardManagementStore\.qml:\d+: ReferenceError: mainModule is not defined/)
            ignoreWarning(/StatusSuccessAction\.qml:\d+:\d+: Duplicate signal name/)
            const popups = createTemporaryObject(popupsComponent, root)
            verify(!!popups)

            const all = deferredComponents(popups)
            verify(all.length > 40, "found only " + all.length)

            for (const entry of all) {
                const component = entry.deferred.component()
                compare(component.status, Component.Ready, entry.name + ": " + component.errorString())
            }
        }

        function test_pinLimitPopupFollowsPrivateGroupMembership() {
            const component = Qt.createComponent("../../../ui/app/mainui/PinnedMessagesPopupInstance.qml")
            compare(component.status, Component.Ready, component.errorString())
            privateGroup.amIMember = true
            const popup = createTemporaryObject(component, root, {
                sharedRootStore: sharedRootStoreMock,
                store: groupStore,
                messageStore: groupMessages,
                messageToPin: "new-pin"
            })
            verify(!!popup)
            compare(popup.isPinActionAvailable, true)

            privateGroup.amIMember = false
            tryCompare(popup, "isPinActionAvailable", false)
        }

        function test_pinLimitPopupFollowsCommunityPermissions() {
            const component = Qt.createComponent("../../../ui/app/mainui/PinnedMessagesPopupInstance.qml")
            compare(component.status, Component.Ready, component.errorString())
            const messages = createTemporaryObject(communityMessagesComponent, root)
            verify(!!messages)
            const pins = createTemporaryObject(pinnedModelComponent, root)
            verify(!!pins)
            pins.append({ id: "existing-pin", unparsedText: "Already pinned", pinned: true })
            const popup = createTemporaryObject(component, root, {
                sharedRootStore: sharedRootStoreMock,
                messageStore: messages,
                messageToPin: "new-pin",
                pinnedMessagesModel: pins,
                destroyOnClose: false
            })
            verify(!!popup)
            const pinSpy = createTemporaryObject(signalSpyComponent, root, {
                target: popup, signalName: "pinMessageRequested"
            })
            const unpinSpy = createTemporaryObject(signalSpyComponent, root, {
                target: popup, signalName: "unpinMessageRequested"
            })
            popup.open()
            tryCompare(popup, "opened", true)
            const list = findChild(popup, "pinnedMessagesPopup_listView")
            verify(!!list)
            tryVerify(() => !!list.itemAtIndex(0))
            const radio = findChild(list.itemAtIndex(0), "pinnedMessagesPopup_radio")
            verify(!!radio)
            mouseClick(findChild(list.itemAtIndex(0), "pinnedMessagesPopup_delegateMouseArea"))
            tryCompare(popup, "messageToUnpin", "existing-pin")
            const confirm = findChild(popup, "pinnedMessagesPopup_confirmPinButton")
            verify(!!confirm)
            verify(confirm.enabled)

            messages.messageModule.isPinMessageAllowedForMembers = false
            tryCompare(radio, "enabled", false)
            tryCompare(confirm, "enabled", false)
            mouseClick(confirm)
            compare(pinSpy.count, 0)
            compare(unpinSpy.count, 0)

            messages.messageModule.amIChatAdmin = true
            tryCompare(confirm, "enabled", true)
            popup.close()
        }
    }
}
