import QtQuick
import QtTest

import StatusQ

import AppLayouts.stores as AppLayoutStores
import AppLayouts.Communities.stores
import AppLayouts.Profile.stores as ProfileStores
import mainui
import shared.stores
import Storybook.Testing
import utils

// Lifetime of popups that Popups builds on demand.
Item {
    id: root

    width: 800
    height: 800

    property string resyncCode
    property int resyncCount
    property bool scannerClosedAtResync
    property var scannerPopup

    FakeVideoSource { id: fake }

    QtObject {
        id: grantedAccess
        readonly property string status: "granted"
        readonly property bool granted: true
        readonly property bool canRequest: false
        readonly property bool canOpenSettings: false
        function request() {}
        function openSettings() { return false }
    }

    Component {
        id: popupsWithPairingComponent

        Popups {
            popupParent: root
            keychain: Keychain {}
            secureStorage: SecureStorage {}
            sharedRootStore: RootStore {}
            rootStore: AppLayoutStores.RootStore {}
            communityTokensStore: CommunityTokensStore {}
            networksStore: NetworksStore {}
            devicesStore: ProfileStores.DevicesStore {
                property bool resyncInProgress: false
                property int localPairingState: Constants.LocalPairingState.Idle
                property int localPairingErrorCode: Constants.LocalPairingErrorCode.None
                property string localPairingError: ""
                property string localPairingInstallationId: ""
                property string localPairingInstallationName: ""
                property string localPairingInstallationDeviceType: ""
                property var devicesModel: ListModel {}
                function validateConnectionString(code) { return code === "cs3:valid" ? "" : "invalid" }
                function inputConnectionStringForResyncing(code) {
                    root.scannerClosedAtResync = !root.scannerPopup.opened
                    root.resyncCode = code
                    root.resyncCount++
                    resyncInProgress = true
                    localPairingState = Constants.LocalPairingState.Transferring
                }
            }
            profileStore: ProfileStores.ProfileStore {
                property string displayName: ""
                property bool usesDefaultName: true
                property string pubKey: ""
                property string icon: ""
                property int colorId: 0
            }
        }
    }

    Component {
        id: popupsWithFetchComponent

        Popups {
            popupParent: root
            keychain: Keychain {}
            secureStorage: SecureStorage {}
            sharedRootStore: RootStore {}
            rootStore: AppLayoutStores.RootStore {}
            communityTokensStore: CommunityTokensStore {}
            networksStore: NetworksStore {}
            communitiesStore: CommunitiesStore {
                property int communityFetchState: Constants.CommunityFetchState.Fetching
                property int communityFetchTimeoutSeconds: 30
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

    Component {
        id: notificationComponent

        QtObject {
            property string newsTitle: "Title"
            property string newsContent: "Content"
            property string newsLink: ""
            property string newsLinkLabel: ""
            property string newsImageUrl: ""
            property double timestamp: Date.now()
        }
    }

    TestCase {
        name: "PopupsLifecycle"
        when: windowShown

        function init() {
            // Popups builds its signing/auth/keycard stores up front; they reach for
            // backend context the test does not provide.
            ignoreWarning(/AuthenticationStore\.qml:\d+: ReferenceError: mainModule is not defined/)
            ignoreWarning(/SigningStore\.qml:\d+: ReferenceError: mainModule is not defined/)
            ignoreWarning(/KeycardManagementStore\.qml:\d+: ReferenceError: mainModule is not defined/)
        }

        property var watched: null  // a var drops to null when its object is destroyed

        function test_newsMessagePopupIsDestroyedOnClose() {
            const popups = createTemporaryObject(popupsComponent, root)
            const notification = createTemporaryObject(notificationComponent, root)

            popups.openNewsMessagePopup(notification)
            watched = popups.currentPopup
            verify(!!watched)
            tryCompare(watched, "opened", true)

            watched.close()
            tryVerify(() => watched === null)
        }

        function test_communityFetchInProgressBeforeLoadShowsTheDialog() {
            const popups = createTemporaryObject(popupsWithFetchComponent, root)

            tryVerify(() => popups.communityFetchPopupComponent.instance?.opened ?? false)
            popups.communityFetchPopupComponent.instance.close()
        }

        function test_mainScannerHandsPairingCodeToResyncPopup() {
            root.resyncCode = ""
            root.resyncCount = 0
            root.scannerClosedAtResync = false
            const popups = createTemporaryObject(popupsWithPairingComponent, root)
            popups.openQRScannerPopup()
            root.scannerPopup = popups.currentPopup
            verify(!!root.scannerPopup)
            const scanner = findChild(root.scannerPopup.contentItem, "qrCodeScanner")
            scanner.cameraAccess = grantedAccess
            tryCompare(root.scannerPopup, "opened", true)
            let output
            tryVerify(() => {
                output = findChild(root.scannerPopup, "qrCaptureVideoOutput")
                return !!output && !!output.videoSink
            })
            verify(fake.pushQr(output.videoSink, "cs3:valid", 640, 640))
            tryCompare(root, "resyncCount", 1, 5000)
            compare(root.resyncCode, "cs3:valid")
            verify(root.scannerClosedAtResync)
            verify(popups.currentPopup !== root.scannerPopup)
            tryCompare(popups.currentPopup, "opened", true)
            verify(popups.currentPopup.footer.visible)
            popups.openResyncFromScannedCode("cs3:valid")
            wait(500)
            compare(root.resyncCount, 1)
            popups.currentPopup.close()
        }
    }
}
