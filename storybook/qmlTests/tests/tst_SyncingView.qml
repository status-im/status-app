import QtQuick
import QtTest

import AppLayouts.Profile.views
import AppLayouts.Profile.stores as ProfileStores

import utils

Item {
    id: root

    width: 900
    height: 1000

    readonly property string connectionString: "cs3:test-sync-code"

    property var activePopup: null
    property string resyncConnectionString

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
        id: componentUnderTest

        SyncingView {
            width: root.width
            height: root.height
            contentWidth: 640

            devicesStore: ProfileStores.DevicesStore {
                function generateConnectionStringAndRunSetupSyncingPopup(messageSyncingEnabled) {
                    devicesModule.openPopupWithConnectionStringSignal(root.connectionString)
                }

                function inputConnectionStringForResyncing(connectionString) {
                    root.resyncConnectionString = connectionString
                }

                readonly property bool isDeviceSetup: true
                readonly property bool resyncInProgress: false
                readonly property int localPairingState: Constants.LocalPairingState.Idle
                readonly property int localPairingErrorCode: Constants.LocalPairingErrorCode.None
                readonly property string localPairingError: ""
                readonly property string localPairingInstallationId: ""
                readonly property string localPairingInstallationName: ""
                readonly property string localPairingInstallationDeviceType: ""
                readonly property var devicesModel: ListModel {}

                readonly property QtObject devicesModule: QtObject {
                    readonly property bool devicesLoading: false
                    readonly property bool devicesLoadingError: false

                    signal openPopupWithConnectionStringSignal(string rawConnectionString)
                }
            }

            profileStore: ProfileStores.ProfileStore {
                readonly property string displayName: ""
                readonly property bool usesDefaultName: true
                readonly property string pubKey: ""
                readonly property string icon: ""
                readonly property int colorId: 0
            }
        }
    }

    TestCase {
        name: "SyncingView"
        when: windowShown

        property var controlUnderTest: null

        function init() {
            destroyPopup()
            controlUnderTest = createTemporaryObject(componentUnderTest, root)
            verify(!!controlUnderTest)
            waitForRendering(controlUnderTest)
        }

        function cleanup() {
            destroyPopup()
            if (controlUnderTest) {
                controlUnderTest.destroy()
                controlUnderTest = null
            }
        }

        function destroyPopup() {
            if (root.activePopup) {
                root.activePopup.close()
                root.activePopup.destroy()
                root.activePopup = null
            }
        }

        function test_devicesListShowsCurrentAndPairedDevices() {
            const devices = controlUnderTest.devicesStore.devicesModel
            devices.append([
                { installationId: "current", name: "This device", deviceType: "linux", timestamp: 0,
                  isCurrentDevice: true, enabled: false },
                { installationId: "paired", name: "Paired device", deviceType: "ios", timestamp: 0,
                  isCurrentDevice: false, enabled: true },
                { installationId: "suggested", name: "Suggested device", deviceType: "android", timestamp: 0,
                  isCurrentDevice: false, enabled: false }
            ])

            const list = findChild(controlUnderTest, "syncingDevicesList")
            tryCompare(list, "count", 2)
            tryVerify(() => !!list.itemAtIndex(0) && !!list.itemAtIndex(1))
            compare(list.itemAtIndex(0).title, "This device")
            compare(list.itemAtIndex(1).title, "Paired device")

            // Pair and Sync updates the existing installation in the source model.
            devices.setProperty(2, "enabled", true)
            tryCompare(list, "count", 3)

            devices.setProperty(1, "enabled", false)
            tryCompare(list, "count", 2)
            tryVerify(() => list.itemAtIndex(1)?.title === "Suggested device")
        }

        function test_devicePresenceUpdatesWithoutReloading() {
            const devices = controlUnderTest.devicesStore.devicesModel
            devices.append({ installationId: "paired", name: "Paired device", deviceType: "ios",
                             timestamp: (Date.now() - 180000) * 1000000,
                             isCurrentDevice: false, enabled: true })
            const list = findChild(controlUnderTest, "syncingDevicesList")
            verify(!!list, "Object exists")
            tryCompare(list, "count", 1)
            tryVerify(() => !!list.itemAtIndex(0))
            const device = list.itemAtIndex(0)
            tryCompare(device, "subTitle", qsTr("Online %n minute(s) ago", "", 3))

            devices.setProperty(0, "timestamp", (Date.now() - 115000) * 1000000)
            tryCompare(device, "subTitle", qsTr("Online now"))

            devices.setProperty(0, "timestamp", (Date.now() - 125000) * 1000000)
            tryCompare(device, "subTitle", qsTr("Online %n minute(s) ago", "", 2))

            devices.setProperty(0, "timestamp", Date.now() * 1000000)
            tryCompare(device, "subTitle", qsTr("Online now"))

            devices.setProperty(0, "timestamp", (Date.now() - 180000) * 1000000)
            tryCompare(device, "subTitle", qsTr("Online %n minute(s) ago", "", 3))
        }

        function test_setupSyncingPopupCanBeDismissed() {
            const header = findChild(controlUnderTest, "syncNewDeviceTextLabel")
            const subtitle = findChild(controlUnderTest, "syncNewDeviceSubTitleTextLabel")
            const setupButton = findChild(controlUnderTest, "setupSyncingStatusButton")
            verify(!!header)
            verify(!!subtitle)
            verify(!!setupButton)
            compare(header.text, qsTr("Sync a New Device"))
            compare(subtitle.text, qsTr("You own your data. Sync it among your devices."))

            mouseClick(setupButton)
            tryVerify(() => !!root.activePopup, 2000, "setup syncing popup was not opened")
            compare(root.activePopup.rawConnectionString, root.connectionString)
            tryCompare(root.activePopup, "opened", true)

            const closeButton = findChild(root.activePopup, "headerActionsCloseButton")
            verify(!!closeButton)
            mouseClick(closeButton)
            tryCompare(root.activePopup, "opened", false)

            verify(!!findChild(controlUnderTest, "setupSyncingStatusButton"))
        }

        function test_resyncPopupRequestsResyncingFromStore() {
            root.resyncConnectionString = ""
            const resyncButton = findChild(controlUnderTest, "resyncFromDeviceButton")
            verify(!!resyncButton)

            mouseClick(resyncButton)
            tryVerify(() => !!root.activePopup, 2000, "resync popup was not opened")
            tryCompare(root.activePopup, "opened", true)

            findChild(root.activePopup.contentItem, "resyncEnterCode").proceed(root.connectionString)
            compare(root.resyncConnectionString, root.connectionString)
        }
    }
}
