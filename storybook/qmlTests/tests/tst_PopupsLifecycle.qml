import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ
import StatusQ.Core.Theme

import AppLayouts.stores as AppLayoutStores
import AppLayouts.Communities.popups
import AppLayouts.Communities.stores
import AppLayouts.Profile.stores as ProfileStores
import mainui
import mainui.sectionLoaders
import shared.stores
import Storybook.Testing
import utils
import "../../../ui/app/AppLayouts/Communities/stores" as RealCommunityStores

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
        id: portraitWindowComponent

        Window {
            width: 360
            height: 740
        }
    }

    Component {
        id: popupsWithFetchComponent

        PopupsLoader {
            id: loader

            property int initialFetchState: Constants.CommunityFetchState.Fetching

            popupParent: root
            keychain: Keychain {}
            secureStorage: SecureStorage {}
            sharedRootStore: RootStore {}
            rootStore: AppLayoutStores.RootStore {}
            communityTokensStore: CommunityTokensStore {}
            networksStore: NetworksStore {}
            communitiesStore: CommunitiesStore {
                property int communityFetchState: loader.initialFetchState
                property string communityFetchName: "Example Community"
                property int communityFetchTimeoutSeconds: 30

                function cancelPendingCommunityFetch() {
                    communityFetchState = Constants.CommunityFetchState.Idle
                }

                function clearCommunityFetchFailure() {
                    communityFetchState = Constants.CommunityFetchState.Idle
                }
            }
        }
    }

    Component {
        id: retryPopupComponent

        CommunityFetchPopup {
            id: retryPopup

            readonly property QtObject backend: QtObject {
                property bool curatedCommunitiesLoading: false
                property int curatedCommunitiesRefreshError: 0
                property string tags: ""

                property int discordOldestMessageTimestamp: 0
                property bool discordDataExtractionInProgress: false
                property int discordImportErrorsCount: 0
                property int discordImportWarningsCount: 0
                property int discordImportProgress: 0
                property bool discordImportInProgress: false
                property bool discordImportCancelled: false
                property bool discordImportProgressStopped: false
                property int discordImportProgressTotalChunksCount: 0
                property int discordImportProgressCurrentChunk: 0
                property string discordImportCommunityId: ""
                property string discordImportCommunityName: ""
                property string discordImportChannelId: ""
                property string discordImportChannelName: ""
                property url discordImportCommunityImage: ""
                property bool discordImportHasCommunityImage: false
                property bool downloadingCommunityHistoryArchives: false

                signal communityFetchStarted(string communityId, string channelUuid, int requestId,
                                             int timeoutSeconds, string communityName)
                signal communityFetchFailed(string communityId, int requestId)
                signal communityFetchCompleted(string communityId, int requestId)
                signal communityFetchCancelled(string communityId, int requestId)
                signal retryCommunityFetch()

                onRetryCommunityFetch:
                    retryPopup.backend.communityFetchStarted(store.communityFetchId, store.communityFetchChannelUuid,
                                                             2, 60, store.communityFetchName)
            }

            QtObject {
                id: profileSectionModule

                property var advancedModule: null
                property var communitiesModule: null
            }

            RealCommunityStores.CommunitiesStore {
                id: store

                communitiesModuleInst: retryPopup.backend
                mainModuleInst: null
                connections.ignoreUnknownSignals: true
                _signingRequestConnections.ignoreUnknownSignals: true
            }

            state: store.communityFetchState
            communityName: store.communityFetchName
            timeoutSeconds: store.communityFetchTimeoutSeconds
            onRetryRequested: store.retryCommunityFetch()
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
        id: signalSpyComponent

        SignalSpy {}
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
        name: "CommunityFetchRetry"
        when: windowShown

        function test_retryKeepsCommunityDetails() {
            const popup = createTemporaryObject(retryPopupComponent, root)
            verify(popup)
            const retrySpy = createTemporaryObject(signalSpyComponent, root,
                                                  { target: popup.backend, signalName: "retryCommunityFetch" })
            const communityId = "community-id"
            const channelUuid = "channel-uuid"
            const communityName = "Dream Comms"

            popup.backend.communityFetchStarted(communityId, channelUuid, 1, 60, communityName)
            popup.backend.communityFetchFailed(communityId, 1)
            popup.open()
            tryCompare(popup, "opened", true)
            const body = findChild(popup.hostedItem, "communityFetchBody")
            const retryButton = body.visibleChildren.find(item => item.text === "Retry")
            verify(retryButton)
            mouseClick(retryButton)

            compare(retrySpy.count, 1)
            compare(retrySpy.signalArguments[0].length, 0)
            compare(popup.state, Constants.CommunityFetchState.Fetching)
            compare(popup.title, "Community - " + communityName)
            popup.close()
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

        function test_communityFetchLoadsPopupsAndShowsTheDialog_data() {
            return [
                { tag: "fetch starts while inactive", fetchingAtCreation: false },
                { tag: "fetch already in progress", fetchingAtCreation: true }
            ]
        }

        function test_communityFetchLoadsPopupsAndShowsTheDialog(data) {
            const loader = createTemporaryObject(popupsWithFetchComponent, root, {
                initialFetchState: data.fetchingAtCreation
                    ? Constants.CommunityFetchState.Fetching : Constants.CommunityFetchState.Idle
            })

            if (!data.fetchingAtCreation) {
                compare(loader.status, Loader.Null)
                loader.communitiesStore.communityFetchState = Constants.CommunityFetchState.Fetching
            }
            tryVerify(() => loader.item?.communityFetchPopupComponent.instance?.opened ?? false)

            const popups = loader.item
            const popup = popups.communityFetchPopupComponent.instance
            compare(popup.title, "Community - Example Community")
            verifyCommunityFetchTitleElision(popups.communitiesStore, popup)
            verify(popup.hostedItem.height > 0)
            compare(popup.contentItem.y, popup.header.y + popup.header.height)
            verifyCommunityFetchContentSpacing(popup, 480, 316, 132)

            const cancelSpy = createTemporaryObject(signalSpyComponent, root,
                                                    { target: popup, signalName: "cancelRequested" })
            mouseClick(popup.headerActions.closeButton)
            compare(cancelSpy.count, 1)
            tryCompare(popup, "visible", false)

            popups.communitiesStore.communityFetchState = Constants.CommunityFetchState.Failed
            tryVerify(() => popups.communityFetchPopupComponent.instance?.opened ?? false)
            const failedPopup = popups.communityFetchPopupComponent.instance
            compare(failedPopup.title, "Community - Example Community")
            verify(failedPopup.hostedItem.height > 0)
            compare(failedPopup.contentItem.y, failedPopup.header.y + failedPopup.header.height)
            verifyCommunityFetchContentSpacing(failedPopup, 480, 316, 148)
            popups.communitiesStore.communityFetchName = ""
            compare(failedPopup.title, "Community")

            const dismissSpy = createTemporaryObject(signalSpyComponent, root,
                                                     { target: failedPopup, signalName: "dismissFailedRequested" })
            mouseClick(failedPopup.headerActions.closeButton)
            compare(dismissSpy.count, 1)
            tryCompare(failedPopup, "visible", false)
        }

        function test_communityFetchPortraitReservesBottomSafeArea() {
            const window = createTemporaryObject(portraitWindowComponent, root)
            window.show()
            window.contentItem.Overlay.overlay.SafeArea.additionalMargins.bottom = 24
            const loader = createTemporaryObject(popupsWithFetchComponent, window.contentItem,
                                                 { popupParent: window.contentItem })
            tryVerify(() => loader.item?.communityFetchPopupComponent.instance?.opened ?? false)
            const popups = loader.item
            const popup = popups.communityFetchPopupComponent.instance
            verifyCommunityFetchTitleElision(popups.communitiesStore, popup)
            verifyCommunityFetchContentSpacing(popup, 360, 340, 132)
            compare(popup.y + popup.height, window.height)

            popups.communitiesStore.communityFetchState = Constants.CommunityFetchState.Failed
            const body = findChild(popup.hostedItem, "communityFetchBody")
            tryVerify(() => body.visibleChildren.length === 3)
            verifyCommunityFetchContentSpacing(popup, 360, 340, 148)
            compare(body.visibleChildren[2].width, 316)
        }

        function verifyCommunityFetchTitleElision(store, popup) {
            const name = store.communityFetchName
            const longName = "Dream Comms with a very long community name that ends here"
            store.communityFetchName = longName
            const header = findChild(popup.header, "statusAdaptiveDialogHeader")
            compare(header.headline.titleElide, Text.ElideRight)
            compare(header.headline.title, "Community - " + longName)
            store.communityFetchName = name
            tryCompare(popup, "title", "Community - " + name)
        }

        function verifyCommunityFetchContentSpacing(popup, width, height, bodyTop) {
            const host = popup.contentItem
            const body = findChild(popup.hostedItem, "communityFetchBody")
            const position = body.mapToItem(host, 0, 0)
            compare(popup.width, width)
            compare(popup.height, height)
            compare(position.x, host.leftPadding)
            compare(host.y + position.y, bodyTop)
            compare(host.width - position.x - body.width, host.rightPadding)
            const contentBottom = popup.hostedItem.mapToItem(host, 0, popup.hostedItem.height).y
            compare(host.height - contentBottom, host.flickableBottomPadding)

            const rows = body.visibleChildren
            for (let i = 1; i < rows.length; i++) {
                const gap = body.spacing + (i === 2 ? Theme.halfPadding : 0)
                tryVerify(() => rows[i].y - rows[i - 1].y - rows[i - 1].height === gap)
            }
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
