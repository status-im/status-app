import QtQuick
import QtTest

import AppLayouts.Profile.stores
import AppLayouts.Profile.views
import utils

Item {
    id: root
    width: 800
    height: 1600

    property var activePopup: null

    Connections {
        target: Global
        function onOpenPopupRequested(popupComponent, params) {
            if (root.activePopup)
                root.activePopup.destroy()
            root.activePopup = popupComponent.createObject(root, params || {})
            if (root.activePopup)
                root.activePopup.open()
        }
    }

    Component {
        id: viewComponent

        AdvancedView {
            width: 700
            height: 1600
            contentWidth: 700
            isProduction: true

            advancedStore: AdvancedStore {
                property var backends: []
                property string fleet: "fleet-123"
                property bool wakuV2LightClientEnabled: false
                property string messagingBackend: "go-waku"
                readonly property bool isMessagingBackendOverridden: false
                property bool isDebugEnabled: false
                readonly property bool isRuntimeLogLevelSet: false
                property bool refreshTokenEnabled: false
                property bool isCustomScrollingEnabled: false
                property bool isCollectingStorageStats: false
                property bool isClearingOldLogs: false
                property double scrollDeceleration: 0
                property double scrollVelocity: 0
                property int logMaxBackups: 3
                readonly property double logsFolderSizeBytes: 42
                property string archiveProtocolModeLabel: "Torrent"
                property int archiveProtocolMode: 2

                readonly property var experimentalFeatures: QtObject {
                    readonly property string browser: "browser"
                }

                function logDir() { return "/tmp" }
                function clearOldLogs() {}
                function lastStorageStats() { return null }
                function refreshLogsFolderSize() {}
                function collectStorageStats() {}
                function toggleDebug() { return true }
                function setArchiveProtocolMode(mode) {}
                function toggleEnsCommunityPermissionsEnabled() {}
                function setWakuV2LightClientEnabled(lightMode) { return true }
                function setMessagingBackend(backend) {
                    backends.push(backend)
                    messagingBackend = backend
                    return true
                }
                function setCustomScrollingEnabled(custom) {}
                function setScrollDeceleration(value) {}
                function setScrollVelocity(value) {}
                function setMaxLogBackups(max) {}
                function toggleManageCommunityOnTestnet() {}
                function toggleRefreshTokenEnabled() {}
                function toggleExperimentalFeature(feat) {}
                function toggleCopyMessageLinksEnabled() {}
                function refetchTxHistory() {}
            }
        }
    }

    SignalSpy {
        id: reloginSpy
        signalName: "reloginRequested"
    }

    TestCase {
        name: "AdvancedMessagingBackend"
        when: windowShown

        function cleanup() {
            if (root.activePopup) {
                root.activePopup.destroy()
                root.activePopup = null
            }
        }

        function createView() {
            const view = createTemporaryObject(viewComponent, root)
            verify(view)
            reloginSpy.target = view
            reloginSpy.clear()
            view.advancedStore.backends = []
            view.advancedStore.messagingBackend = "go-waku"
            return view
        }

        function openLogosConfirmation(view) {
            const button = findChild(view, "logosDeliveryBackendButton")
            verify(!!button)
            mouseClick(button)
            tryVerify(() => !!root.activePopup, 2000, "confirmation dialog was not opened")
            tryCompare(root.activePopup, "opened", true)
            compare(root.activePopup.objectName, "ConfirmationDialog")
            verify(root.activePopup.confirmationText.indexOf("logged out") >= 0)
            return root.activePopup
        }

        function test_confirmSwitchesBackendAndRequestsRelogin() {
            const view = createView()
            const dialog = openLogosConfirmation(view)
            compare(view.advancedStore.backends.length, 0)

            dialog.confirmButtonClicked()

            compare(view.advancedStore.backends[0], "logos-delivery")
            compare(view.advancedStore.messagingBackend, "logos-delivery")
            compare(reloginSpy.count, 1)
        }

        function test_cancelLeavesGoWakuSelected() {
            const view = createView()
            const dialog = openLogosConfirmation(view)
            const goWaku = findChild(view, "goWakuBackendButton")
            verify(!!goWaku)

            dialog.cancelButtonClicked()

            compare(view.advancedStore.backends.length, 0)
            compare(view.advancedStore.messagingBackend, "go-waku")
            compare(reloginSpy.count, 0)
            tryVerify(() => goWaku.checked, 3000, "go-waku stays selected after cancel")
        }
    }
}
