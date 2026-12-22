import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Theme
import StatusQ.Components
import StatusQ.Controls

import mainui

import shared.controls

import AppLayouts.Profile.helpers

import utils

Control {
    id: root

    /**
      Expected model structure

        id                  [string] - unique id of the section
        sectionType         [int]    - type of this section (Constants.appSection.*)
        name                [string] - section's name, e.g. "Chat" or "Wallet" or a community name
        icon                [string] - section's icon (url like or blob)
        color               [color]  - the section's color
        banner              [string] - the section's banner image (url like or blob), mostly empty for non-communities
        hasNotification     [bool]   - whether the section has any notification (w/o denoting the number)
        notificationsCount  [int]    - number of notifications, if any
        enabled             [bool]   - whether the section should show in the UI
        active              [bool]   - whether the section is currently active
    **/
    required property var regularItemsModel
    required property var communityItemsModel
    required property var bottomItemsModel

    // defaults to true in landscape (desktop/tablet) mode; can be overridden here
    property bool alwaysVisible: d.windowWidth > d.windowHeight

    required property ContactDetails selfContactDetails
    // External swipe/drag driver can set this directly (0..1).
    // When alwaysVisible is true, we force it to 1.
    property real position: 0.0
    readonly property bool opened: alwaysVisible || position >= 0.999
    // Used by button delegates to auto-close on click in non-always-visible mode.
    readonly property bool interactive: !alwaysVisible && !d.hasPopups
    property var getLinkToProfileFn: function(pubkey) { console.error("IMPLEMENT ME"); return "" }
    property var getEmojiHashFn: function(pubkey) { console.error("IMPLEMENT ME"); return "" }

    property Component communityPopupMenu // required property var model

    required property bool thirdpartyServicesEnabled
    property bool statusSupportBotEnabled: false
    property bool swapProvidersEnabled: true
    property bool profileLoading: false
    property bool signOutAvailable: true
    property bool passwordSetupAvailable: false
    property bool profilePasswordSetupHighlighted: false

    // Set from AppMain: used on mobile so native overlay can dismiss the drawer over Browser WebView.
    property bool browserSectionActive: false
    readonly property bool dismissTapOverlayEnabled: SQUtils.Utils.isMobile
                                                     && !root.alwaysVisible
                                                     && root.position > 0.5
                                                     && root.browserSectionActive

    // Portrait mobile drawer on Browser: keep sidebar open while overlay popups are shown.
    readonly property bool keepOpenWhenPopups: SQUtils.Utils.isMobile && !root.alwaysVisible && root.browserSectionActive

    required property bool acVisible
    required property bool acHasUnseenNotifications // ActivityCenterStore.hasUnseenNotifications
    required property int acUnreadNotificationsCount // ActivityCenterStore.unreadNotificationsCount

    signal itemActivated(int sectionType, string sectionId)
    signal activityCenterRequested(bool shouldShow)
    signal supportBotChatRequested()
    signal viewProfileRequested(string pubKey)
    signal profileMenuOpened()
    signal shareOwnProfileRequested
    signal settingsRequested
    signal setCurrentUserStatusRequested(int status)
    signal signOutRequested
    signal setPasswordRequested
    signal createOrLoginRequested
    signal quitRequested

    Component.onCompleted: d.snapToMode()
    onAlwaysVisibleChanged: d.snapToMode()

    // Leaving Browser before overlay popups dismiss: keepOpenWhenPopups is already false.
    onBrowserSectionActiveChanged: {
        if (!browserSectionActive)
            root.close()
    }

    // Slide in/out from the left.
    x: alwaysVisible ? 0 : (-width + width * position)

    background: Rectangle {
        color: alwaysVisible ? Theme.palette.baseColor4 : Theme.palette.transparent
    }

    // Deferred heavy work (first-time section model builds) waits for this
    // slide to finish — see AppMain's transition-settled notification
    readonly property alias slideAnimationRunning: slideAnimation.running

    // Animate snapping when not directly driven by a drag/swipe.
    Behavior on position {
        enabled: !d.dragActive && !root.alwaysVisible
        NumberAnimation {
            id: slideAnimation
            duration: ThemeUtils.AnimationDuration.Fast
            easing.type: Easing.OutCubic
        }
    }

    function open() { d.dragActive = false; position = 1.0 }
    function close() { if (root.alwaysVisible) return; d.dragActive = false; position = 0.0 } 
    function toggle() { root.position == 0.0 ? open() : close() }

    // On macOS in landscape the app is laid out under the title bar
    // (ExpandedClientAreaHint) and main.qml deliberately does not consume the top
    // inset, so the sidebar has to keep clear of the traffic lights itself.
    // Everywhere else (mobile, macOS portrait) the inset is already consumed above
    // us and only parent.SafeArea reports what is left - taking the window value
    // there would count the status bar twice.
    readonly property real topSafeInset: SQUtils.Utils.isMacOS && root.alwaysVisible
                                         ? (Window.window?.SafeArea.margins.top ?? 0)
                                         : (parent?.SafeArea.margins.top ?? 0)

    // Padding and spacing were previously Drawer properties; keep them as locals.
    topPadding: root.topSafeInset + Theme.defaultHalfPadding
    bottomPadding: parent.SafeArea.margins.bottom + Theme.defaultHalfPadding
    leftPadding: parent.SafeArea.margins.left + Theme.defaultHalfPadding
    rightPadding: alwaysVisible ? Theme.defaultHalfPadding : 0
    spacing: Theme.defaultHalfPadding

    implicitWidth: 60 + root.leftPadding + root.rightPadding // by design

    QtObject {
        id: d

        // UI
        readonly property int windowWidth: root.parent?.Window?.width ?? Screen.width
        readonly property int windowHeight: root.parent?.Window?.height ?? Screen.height

        readonly property color containerBgColor: root.thirdpartyServicesEnabled ? root.Theme.palette.statusAppNavBar.backgroundColor
                                                                                 : root.Theme.palette.privacyColors.primary
        readonly property int containerBgRadius: root.Theme.defaultPadding

        readonly property bool hasPopups: SQUtils.Utils.hasPopups(root.Overlay.overlay.children)

        onHasPopupsChanged: {
            if (d.hasPopups !== root.keepOpenWhenPopups)
                root.close()
        }

        property var popupMenuInstance: null

        // When true, disable snapping animation so the drawer tracks the finger precisely.
        property bool dragActive: false
        // Snap when switching between modes:
        // - alwaysVisible=true  -> force open immediately (position=1)
        // - alwaysVisible=false -> default closed (position=0)
        function snapToMode() {
            d.dragActive = false
            root.position = root.alwaysVisible ? 1.0 : 0.0
        }
    }

    // Overlay area outside the sidebar that captures the first tap
    // to close it and prevents click-through to underlying content.
    Item {
        id: navOutsideTapOverlay
        parent: Window.window?.contentItem
        readonly property point sidebarTopLeft: parent?.mapFromItem(root, 0, 0) ?? Qt.point(0, 0)
        readonly property point sidebarBottomRight: parent?.mapFromItem(root, root.width * root.position, root.height) ?? Qt.point(0, 0)
        height: parent?.height ?? 0
        x: Math.max(0, sidebarBottomRight.x)
        width: Math.max(0, (parent?.width ?? 0) - x)
        visible: !root.alwaysVisible && root.position > 0.5
        enabled: visible

        TapHandler {
            // Ensure this handler captures the gesture even if other handlers
            // started processing it.
            grabPermissions: PointerHandler.CanTakeOverFromAnything

            // Only treat the interaction as a valid tap if the pointer is
            // pressed and released within this overlay area.
            gesturePolicy: TapHandler.ReleaseWithinBounds

            onTapped: root.close()
        }
    }

    // Swipe-to-close inside the drawer (when not alwaysVisible).
    // Use DragHandler so it behaves consistently regardless of the initial open/closed state.
    DragHandler {
        id: closeDrag
        enabled: !root.alwaysVisible && root.position > 0
        xAxis.enabled: true
        yAxis.enabled: false
        // Don't target anything, we don't want to capture the drag
        target: null

        property real _startPos: 0
        property real _lastTx: 0
        property real _lastDelta: 0

        onActiveChanged: {
            if (active) {
                d.dragActive = true
                _startPos = root.position
                _lastTx = translation.x
                _lastDelta = 0
            } else {
                const opening =
                    _lastDelta > 0 ? true :
                    _lastDelta < 0 ? false :
                    root.position >= 0.5

                d.dragActive = false
                root.position = opening ? 1.0 : 0.0
                opening ? root.open() : root.close()
            }
        }

        onTranslationChanged: {
            const dx = translation.x - _lastTx
            _lastDelta = dx
            _lastTx = translation.x

            const nextPos = _startPos + (translation.x / Math.max(1.0, root.width))
            root.position = Math.max(0.0, Math.min(1.0, nextPos))
        }
    }

    contentItem: ColumnLayout {
        spacing: root.spacing

        // main section
        Control {
            objectName: "primaryNavSideBarControl"

            Layout.fillWidth: true
            Layout.fillHeight: true
            topPadding: Theme.defaultHalfPadding
            bottomPadding: Theme.defaultBigPadding

            background: Rectangle {
                color: d.containerBgColor
                radius: d.containerBgRadius
            }

            contentItem: ColumnLayout {
                // regular sections + communities
                SidebarListView {
                    Layout.fillHeight: true
                    model: root.regularItemsModel
                    delegate: Loader {
                        required property int index
                        required property var model
                        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                        sourceComponent: model.sectionType === Constants.appSection.community ? communitySectionButtonComponent
                                                                                              : regularSectionButtonComponent
                    }
                }

                // separator
                SidebarSeparator {
                    Layout.topMargin: Theme.defaultHalfPadding
                    Layout.bottomMargin: Theme.defaultHalfPadding
                }

                // qr code scanner
                SidebarListView {
                    Layout.preferredHeight: contentHeight
                    model: root.bottomItemsModel
                    delegate: BottomSectionButton {}
                }

                // Status support bot
                PrimaryNavSidebarButton {
                    objectName: "Support-navbar"
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.statusSupportBotEnabled

                    icon.name: "status-flat"
                    tooltipText: qsTr("Status Help Bot")

                    thirdpartyServicesEnabled: root.thirdpartyServicesEnabled

                    onClicked: {
                        root.supportBotChatRequested()
                        if (root.interactive)
                            root.close()
                    }
                }

                // own profile
                ProfileButton {
                    objectName: "statusProfileNavBarTabButton"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: root.spacing
                    loading: root.profileLoading
                    name: root.selfContactDetails.preferredDisplayName
                    pubKey: root.selfContactDetails.publicKey
                    compressedPubKey: root.selfContactDetails.compressedPubKey
                    iconSource: root.selfContactDetails.largeImage
                    colorId: root.selfContactDetails.colorId
                    currentUserStatus: root.selfContactDetails.onlineStatus
                    usesDefaultName: root.selfContactDetails.usesDefaultName
                    bio: root.selfContactDetails.bio
                    signOutAvailable: root.signOutAvailable
                    passwordSetupAvailable: root.passwordSetupAvailable
                    passwordSetupHighlighted: root.profilePasswordSetupHighlighted

                    getEmojiHashFn: root.getEmojiHashFn
                    getLinkToProfileFn: root.getLinkToProfileFn

                    onSetCurrentUserStatusRequested: (status) => root.setCurrentUserStatusRequested(status)
                    onViewProfileRequested: (pubKey) => root.viewProfileRequested(pubKey)
                    onMenuOpened: root.profileMenuOpened()
                    onShareOwnProfileRequested: root.shareOwnProfileRequested()
                    onSettingsRequested: root.settingsRequested()
                    onSignOutRequested: root.signOutRequested()
                    onSetPasswordRequested: root.setPasswordRequested()
                    onCreateOrLoginRequested: root.createOrLoginRequested()
                    onQuitRequested: root.quitRequested()
                }
            }
        }

        // AC button
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: width

            // prevent opacity multiplying; root has a "transparent" background!
            color: d.containerBgColor
            radius: d.containerBgRadius

            // prevent badge peeking out when we're fully hidden
            clip: root.position === 0

            PrimaryNavSidebarButton {
                anchors.fill: parent
                bgRadius: parent.radius

                objectName: "Activity Center-navbar"

                checkable: true
                checked: root.acVisible
                tooltipText: qsTr("Activity Center")

                icon.name: "notification"

                showBadge: (root.acHasUnseenNotifications || root.acUnreadNotificationsCount) && root.opened
                badgeCount: root.acUnreadNotificationsCount

                thirdpartyServicesEnabled: root.thirdpartyServicesEnabled

                onToggled: {
                    root.activityCenterRequested(checked)
                    if (!root.keepOpenWhenPopups)
                        root.close()
                }
            }
        }
    }

    component RegularSectionButton: PrimaryNavSidebarButton {
        objectName: model.name + "-navbar"
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined

        readonly property bool swapUnavailable: model.sectionType === Constants.appSection.swap
                                                && !root.swapProvidersEnabled

        tooltipText: swapUnavailable ? qsTr("There are no enabled providers")
                                     : Utils.translatedSectionName(model.sectionType)
        checked: model.active
        enabled: model.sectionType !== Constants.appSection.loadingSection
        opacity: !enabled || swapUnavailable ? ThemeUtils.disabledOpacity : 1
        rippleEnabled: !swapUnavailable
        icon.name: model.icon
        icon.source: model.image
        text: model.icon.length > 0 ? "" : model.name

        showBadge: model.hasNotification
        badgeCount: model.notificationsCount

        thirdpartyServicesEnabled: root.thirdpartyServicesEnabled

        onClicked: {
            if (swapUnavailable)
                return
            root.itemActivated(model.sectionType, model.id)
            if (root.interactive)
                root.close()
        }
    }

    Component {
        id: regularSectionButtonComponent
        RegularSectionButton {}
    }

    component CommunitySectionButton: RegularSectionButton {
        id: communityNavBarButton
        objectName: "CommunityNavBarButton_" + model.name

        tooltipText: model.name

        // different bg with a border instead of solid bg color when checked
        background: Rectangle {
            color: {
                if (!communityNavBarButton.thirdpartyServicesEnabled) {
                    if (communityNavBarButton.hovered || communityNavBarButton.highlighted)
                        return StatusColors.alphaColor(StatusColors.white, 0.25)
                }

                if (communityNavBarButton.hovered || communityNavBarButton.highlighted)
                    return Theme.palette.primaryColor2

                return Theme.palette.transparent
            }

            border.width: 2
            border.color: communityNavBarButton.checked ? Theme.palette.primaryColor1 : Theme.palette.transparent

            radius: communityNavBarButton.bgRadius
        }

        // context menu
        function openCommunityContextMenu(x, y) {
            if (!root.communityPopupMenu)
                return

            closeContextMenu()

            d.popupMenuInstance = root.communityPopupMenu.createObject(this, {model})
            this.highlighted = Qt.binding(() => !!d.popupMenuInstance && d.popupMenuInstance.opened && d.popupMenuInstance.parent === this)
            d.popupMenuInstance.popup(this, x, y)
        }
        function closeContextMenu() {
            d.popupMenuInstance?.close()
            d.popupMenuInstance?.destroy()
            d.popupMenuInstance = null
        }
        onContextMenuRequested: (x, y) => openCommunityContextMenu(x, y)
        onClicked: closeContextMenu()

        // "banned" decoration
        StatusRoundIcon {
            visible: model.amIBanned
            width: 16
            height: width
            anchors.top: parent.top
            anchors.left: parent.right
            anchors.leftMargin: -width

            color: Theme.palette.dangerColor1
            border.color: d.containerBgColor
            border.width: 2
            asset.name: "cancel"
            asset.color: d.containerBgColor
            asset.width: 10
        }

        Binding on icon.color {
            value: model.color
            when: !highlighted || !down || !checked
        }
    }

    Component {
        id: communitySectionButtonComponent
        CommunitySectionButton {}
    }

    component BottomSectionButton: RegularSectionButton {
        showBadge: model.hasNotification
    }

    component SidebarListView: ListView {
        id: sidebarLV

        Layout.fillWidth: true
        clip: true
        spacing: root.spacing
        interactive: contentHeight > height

        // Fade out the scrolled-away ends: computed by the shader on the
        // list's layer, with no second layer for a mask. Always on: atYEnd
        // and atYBeginning also flip with the list's own height, and
        // toggling the layer from a geometry change of the layered item is
        // unsafe (see StatusChatInputToolBar)
        layer.enabled: true
        layer.effect: StatusEdgeFadeEffect {
            topFade: sidebarLV.height * 0.1
            bottomFade: sidebarLV.height * 0.1
            topEdgeOpacity: sidebarLV.atYBeginning ? 1 : 0
            bottomEdgeOpacity: sidebarLV.atYEnd ? 1 : 0
        }
    }

    component SidebarSeparator: Rectangle {
        Layout.preferredWidth: Theme.defaultPadding
        Layout.preferredHeight: 1
        Layout.alignment: Qt.AlignHCenter
        color: Theme.palette.baseColor1
    }

    // Component that provides clipping for the indicator
    Item {
        id: swipeIndicatorWrapper
        anchors.left: root.right
        anchors.verticalCenter: root.verticalCenter
        anchors.verticalCenterOffset: Math.min((root.height - height) * 0.5, root.height * 0.25)
        // position the indicator closer to the natural position of the thumb
        width: SQUtils.Utils.swipeIndicatorWidth
        height: 160
        // Clip the indicator to create a hiding below the navbar effect
        clip: true
        visible: root.interactive

        NativeIndicator {
            width: swipeIndicatorWrapper.width
            height: swipeIndicatorWrapper.height
            x: -width * root.position
            source: Assets.svg("swipe-indicator")
        }
    }

    // Beneath the QML swipe fallback: takes the click it passes on for a handle tap,
    // which would otherwise reach the content under the handle
    MouseArea {
        anchors.fill: handleTapArea
        enabled: !navSwipeHandler.isNative && handleTapArea.visible
        onClicked: {}
    }

    // Swipe gesture handler for sidebar (native on iOS/Android/macOS)
    // Must be OUTSIDE the sidebar so it can catch gestures when the sidebar is closed.
    NativeSwipeHandler {
        id: navSwipeHandler
        anchors.verticalCenter: swipeIndicatorWrapper.verticalCenter
        anchors.left: contentItem.right
        width: root.width
        height: 200 // Max 200px is allowed on Android
        openDistance: root.width
        enabled: root.interactive
        visible: enabled

        dismissTapOverlaySceneRect: {
            const ci = Window.window?.contentItem
            // iOS/Android: non-empty rect drives native overlay so taps over WebView close the navbar.
            if (!ci || !root.dismissTapOverlayEnabled)
                return Qt.rect(0, 0, 0, 0)
            // Match navOutsideTapOverlay; avoid .visible so rect is non-zero the frame the drawer opens.
            // mapToItem(null, p) maps to scene for reparented Items.
            const tl = ci.mapToItem(null, Qt.point(navOutsideTapOverlay.x, navOutsideTapOverlay.y))
            return Qt.rect(tl.x, tl.y, navOutsideTapOverlay.width, navOutsideTapOverlay.height)
        }

        property real _startPos: 0

        onTapToDismissRequested: root.close()

        onSwipeStarted: () => {
            d.dragActive = true
            _startPos = root.position
        }
        onSwipeUpdated: (delta, velocity) => {
            const pos = _startPos + (delta / Math.max(1.0, root.width))
            root.position = Math.max(0.0, Math.min(1.0, pos))
        }
        onSwipeEnded: (delta, velocity, canceled) => {
            if (canceled) {
                d.dragActive = false
                return
            }
            const opening =
                velocity > ThemeUtils.AnimationDuration.Default ? true :
                velocity < -ThemeUtils.AnimationDuration.Default ? false :
                root.position >= 0.5

            d.dragActive = false
            opening ? root.open() : root.close()
        }
    }

    Item {
        id: handleTapArea
        objectName: "sidebarHandleTapArea"
        anchors.left: swipeIndicatorWrapper.left
        anchors.verticalCenter: swipeIndicatorWrapper.verticalCenter
        width: swipeIndicatorWrapper.width + Theme.bigPadding
        height: swipeIndicatorWrapper.height
        visible: root.interactive && root.position === 0.0
        activeFocusOnTab: true

        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Open menu")
        Accessible.focusable: true
        Accessible.onPressAction: root.open()

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.open()
                event.accepted = true
            }
        }

        Rectangle {
            objectName: "sidebarHandleFocusRing"
            width: swipeIndicatorWrapper.width + Theme.smallPadding
            height: parent.height
            visible: parent.activeFocus
            color: "transparent"
            radius: width / 2
            border.width: 2
            border.color: Theme.palette.primaryColor1
        }

        TapHandler {
            // The QML swipe fallback needs the press, so only grab exclusively next to a native one
            gesturePolicy: navSwipeHandler.isNative ? TapHandler.ReleaseWithinBounds
                                                    : TapHandler.DragThreshold

            // ReleaseWithinBounds keeps a drag that comes back near its start as a tap
            property bool dragged: false

            onPressedChanged: if (pressed) dragged = false
            onPointChanged: {
                if (pressed && !dragged)
                    dragged = Qt.vector2d(point.position.x - point.pressPosition.x,
                                          point.position.y - point.pressPosition.y).length()
                              >= Application.styleHints.startDragDistance
            }
            onTapped: if (!dragged) root.open()
        }
    }
}
