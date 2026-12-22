pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import StatusQ
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils

/*!
     \qmltype StatusSectionLayout
     \inherits LayoutChooser
     \inqmlmodule StatusQ.Layout
     \since StatusQ.Layout 0.1
     \brief Displays a three column layout in landscape mode or a three views swipeview in portrait mode, with a header in the central panel.
     Inherits \l{https://doc.qt.io/qt-6/qml-qtquick-controls2-splitview.html}{SplitView}.

     The \c StatusSectionLayout displays a three column layout in landscape mode or a three views swipeview in portrait mode, with a header in the central panel to be used as the base layout of all application
     sections.
     For example:

     \qml
    StatusSectionLayout {
        id: root

        headerContent: RowLayout {
            ...
        }

        leftPanel: Item {
            ...
        }

        centerPanel: Item {
            ...
        }

        rightPanel: Item {
            ...
        }
     }
     \endqml

     For a list of components available see StatusQ.
*/

LayoutChooser {
    id: root
    implicitWidth: ThemeUtils.portraitBreakpoint.width
    implicitHeight: ThemeUtils.portraitBreakpoint.height

    enum Panels {
        LeftPanel,
        CentralPanel,
        RightPanel
    }

    // used in StatusSectionLayoutLandscape for panel resizing/persistence
    property string userUID
    property string sectionName
    // the landscape splitter handle; null keeps the landscape default
    property Component handle: null

    /*!
        \qmlproperty int StatusSectionLayout::leftPanelWidthOverride
        This property provides an external override for the left panel width.

        When greater than 0, the layout uses this value to temporarily expand the
        left panel area. When set to 0, the override is cleared and the layout
        collapses the left panel back to its default width.
    */
    property int leftPanelWidthOverride: 0
    /*!
        \qmlproperty Item StatusSectionLayout::leftPanel
        This property holds the left panel of the component.
    */
    property Item leftPanel
    /*!
        \qmlproperty Item StatusSectionLayout::centerPanel
        This property holds the center panel of the component.
    */
    property Item centerPanel
    /*!
        \qmlproperty Item StatusSectionLayout::rightPanel
        This property holds the right panel of the component.
    */
    property Item rightPanel
    /*!
        \qmlproperty Item StatusSectionLayout::rightPanelHeaderContent
        This property holds optional header content for the right panel.
    */
    property Item rightPanelHeaderContent
    /*!
        \qmlproperty Item StatusSectionLayout::footer
        This property holds the footer of the component.
    */
    property Item footer
    /*!
        \qmlproperty Item StatusAppLayout::headerBackground
        This property holds the headerBackground of the component.
    */
    property Item headerBackground
    /*!
        \qmlproperty bool StatusSectionLayout::showRightPanel
        This property sets the right panel component's visibility to true/false.
        Default value is false.
    */
    property bool showRightPanel: false
    /*!
        \qmlproperty int StatusSectionLayout::rightPanelWidth
        This property sets the right panel component's width.
        Default value is 300.
    */
    property int rightPanelWidth: 300
    /*!
        \qmlproperty bool StatusSectionLayout::showHeader
        This property sets the header component's visibility to true/false.
        Default value is true.
    */
    property bool showHeader: true
    /*!
        \qmlproperty bool StatusSectionLayout::showFooter
        This property sets the footer component's visibility to true/false.
        Default value is true.
    */
    property bool showFooter: true
    /*!
        \qmlproperty real StatusSectionLayout::footerSpacing
        This property sets the gap between the center panel and the footer.
        Only applied in landscape; the portrait layout stacks them with no gap.
        Default value is Theme.halfPadding.
    */
    property real footerSpacing: Theme.halfPadding
    /*!
        \qmlproperty real StatusSectionLayout::headerPadding
        This property sets the padding for the header component
        Default value is Theme.halfPadding.
    */
    property real headerPadding: Theme.halfPadding
    /*!
        \qmlproperty int StatusSectionLayout::leftPadding
        This property sets the left padding for the portrait view
        Default value is the indicator width + standard padding as left margin
    */
    property real leftPortraitPadding: 0
    /*!
        \qmlproperty string StatusSectionLayout::backButtonName
        This property holds a reference to the backButtonName property of the
        header component.
    */
    property string backButtonName

    /*!
        \qmlproperty bool StatusSectionLayout::landscapeBackButtonVisible
        Controls visibility of the landscape header's back button independently of its text.
    */
    property bool landscapeBackButtonVisible: !!backButtonName

    /*!
        \qmlproperty Item StatusSectionLayout::headerContent
        This property holds a reference to the custom header content of
        the header component.
    */
    property Item headerContent
    /*!
        \qmlproperty color StatusSectionLayout::backgroundColor
        This property holds color of the centeral component of
        the section
    */
    property color backgroundColor: Theme.palette.statusAppLayout.rightPanelBackgroundColor
    /*!
        \qmlproperty bool StatusSectionLayout::invertedLayout
        This property sets the flow to  Footer - Center - Header
        when true, otherwise  Header - Center - Footer
    */
    property bool invertedLayout: false

    /*!
        \qmlproperty int StatusSectionLayout::currentIndex
        This property holds the current index of the active panel.

        Kept here rather than in the portrait view, which only exists while
        portrait is the chosen layout; landscape ignores it. Changed with
        \l setCurrentIndex() or by the portrait view (swipes).
    */
    readonly property int currentIndex: d.currentIndex

    /*!
        \qmlproperty int StatusSectionLayout::initialIndex
        The panel index the section starts on.
    */
    property int initialIndex: 0

    function setCurrentIndex(index: int) {
        d.currentIndex = index
        if (d.portrait)
            d.portrait.setCurrentIndex(index)
    }

    /*!
        \qmlmethod StatusSectionLayout::jumpToIndex(int index)
        Like \l setCurrentIndex(), without the portrait view's slide.
    */
    function jumpToIndex(index: int) {
        // The view first: it follows d.currentIndex with a slide
        if (d.portrait)
            d.portrait.jumpToIndex(index)
        d.currentIndex = index
    }

    /*!
        \qmlsignal
        This signal is emitted when the back button of the header component
        is pressed.
    */
    signal backButtonClicked()

    signal swiped(int previousIndex, int currentIndex)

    /*!
        \qmlmethod StatusSectionLayout::goToNextPanel()
        This method is used to focus the panel that needs to be active.
    */
    function goToNextPanel() {
        if (root.isPortrait && d.portrait)
            d.portrait.incrementCurrentIndex()
    }

    function goToPreviousPanel() {
        if (root.isPortrait && d.portrait)
            d.portrait.decrementCurrentIndex()
    }

    /*!
        Optional innermost Back tier, offered the press before the view tier.
        Duck-typed as \c {{ readonly property bool canGoBack; function tryGoBack(): bool }} —
        the same interface as \c subsectionHistory. Set it to give a section
        navigation that lives *inside* its content, e.g. the Browser's web history.

        Prefer this over redeclaring \c tryGoBack() in a derived component: QML has
        no way to call the shadowed base implementation, so an override silently
        drops the view and subsection tiers, and \c canGoBack (being \c readonly)
        cannot be extended to match.
    */
    property var contentHistory: null

    /*!
        Optional StatusQ.Core.Utils.SubsectionNavigationHistory. When set, Back
        steps the portrait SwipeView panels first, then retraces subsection
        navigation within the section before the section is left.
    */
    property var subsectionHistory: null

    function tryGoBack() {
        if (root.contentHistory && root.contentHistory.tryGoBack()) // content tier
            return true
        if (root.isPortrait && d.portrait && d.portrait.tryGoBack(false)) // content tier was already tried
            return true
        if (root.subsectionHistory && root.subsectionHistory.tryGoBack()) { // subsection tier
            // Advance to the central panel so the restored subsection's detail is
            // shown (mirrors a normal item click); no-op in landscape.
            root.goToNextPanel()
            return true
        }
        return false
    }

    // Returning to the leaf (left) panel — via Back, the header back button or a
    // swipe — dismisses the active subsection so it isn't retraced later.
    Connections {
        target: root
        enabled: !!root.subsectionHistory
        function onCurrentIndexChanged() {
            if (root.currentIndex === 0)
                root.subsectionHistory.dropLeaf()
        }
    }

    /*!
        True when Back can step the section's content, the portrait SwipeView,
        trigger the header back button, or retrace subsection history. Used by
        AppMain to enable the desktop Back shortcut / mouse button for in-section
        navigation. Must stay the exact disjunction of the tiers tried by
        \c tryGoBack(), or the entry points will be gated on a stale predicate.
    */
    readonly property bool canGoBack:
        (!!root.contentHistory && root.contentHistory.canGoBack)
        || (root.isPortrait && !!d.portrait && d.portrait.canGoBackInternally)
        || (!!root.subsectionHistory && root.subsectionHistory.canGoBack)

    /*!
        \qmlsignal StatusSectionLayout::panelSwitchStarted()
        Emitted when a switch between panels starts. In portrait that is the
        swipe slide beginning (a drag or a \c currentIndex change): consumers
        should defer expensive panel swaps (e.g. replacing a skeleton with
        the real panel) until \l panelSwitchEnded, or the swap frame stutters
        the slide. Landscape has no slide, so a \c currentIndex change emits
        both signals back-to-back.
    */
    signal panelSwitchStarted()

    /*!
        \qmlsignal StatusSectionLayout::panelSwitchEnded()
        Emitted when a switch between panels ends: the portrait swipe settled
        on a page, or immediately after \l panelSwitchStarted in landscape.
        The pair stays balanced across rotations: rotating to landscape
        mid-slide ends the switch immediately, rotating into a still-running
        slide starts one.
    */
    signal panelSwitchEnded()

    // True while the portrait swipe is moving between pages.
    readonly property bool panelSwitchOngoing: d.panelSwitchOngoing

    // While the slide runs, keep QML incubation gentle so heavy async section
    // loads don't steal the animation's frame budget. The signal pair is
    // guaranteed balanced, so the hint can't leak.
    onPanelSwitchStarted: IncubationHints.pushGentle()
    onPanelSwitchEnded: IncubationHints.popGentle()

    // Landscape shows every panel at once — no slide — but consumers still
    // get each switch bracketed by the signal pair, back-to-back.
    onCurrentIndexChanged: {
        root.swiped(d.currentIndexCache, root.currentIndex)
        d.currentIndexCache = root.currentIndex
        if (!root.isPortrait) {
            root.panelSwitchStarted()
            root.panelSwitchEnded()
        }
    }

    readonly property int windowWidth: root.Window?.width ?? Screen.width

    /*!
        \qmlproperty bool StatusSectionLayout::coalesceResizes
        Whether a change of the section's own box should be treated as a
        system-driven geometry transition (see \l geometryTransitionOngoing).

        Defaults to true on mobile, where the window is only ever resized by the
        system — a rotation, split screen or multi-window — and every such
        resize arrives as a run of intermediate sizes over a few hundred
        milliseconds. False on desktop, where a resize is the user dragging the
        window edge and the panels must track it live.
    */
    property bool coalesceResizes: SQUtils.Utils.isMobile

    /*!
        \qmlproperty bool StatusSectionLayout::geometryTransitionOngoing
        True while the section's geometry is being changed by something other
        than the user: a device rotation, the portrait/landscape swap, or the
        landscape left column animating to a new width.

        The panel slots hold their last good box for the duration, so the whole
        transition costs one relayout of the (populated, expensive) panel
        subtrees instead of one per intermediate size. Outside a transition the
        slots are live pass-throughs.

        Derived from the settle timer rather than latched by hand: there is no
        "end" to forget, so no path can leave a panel frozen at a stale size.
    */
    readonly property bool geometryTransitionOngoing: geometrySettleTimer.running

    // Runs for as long as the bracket is up, and stopping it is the only way
    // the bracket comes down. Started (never restarted - restart() would drop
    // `running` for an instant and flush the very relayout being coalesced) by
    // every input that can begin a transition; stops on the first tick that
    // sees no input since the last one and no left-column animation still in
    // flight, that animation outliving the resize that triggered it.
    Timer {
        id: geometrySettleTimer
        interval: 48
        repeat: true
        onTriggered: {
            if (d.geometryInputSeen || (!!d.landscape && d.landscape.leftColumnAnimating)) {
                d.geometryInputSeen = false
                return
            }
            geometrySettleTimer.stop()
        }
    }

    onWidthChanged: if (root.coalesceResizes) d.beginGeometryTransition()
    onHeightChanged: if (root.coalesceResizes) d.beginGeometryTransition()
    // A swap between the two sub-layouts, not the initial choice: bracketing
    // that one would only delay the section's first layout.
    onChosenLayoutChanged: {
        if (chosenLayout)
            chosenLayout.active = true
        if (d.previousChosenLayout)
            d.beginGeometryTransition()
        d.previousChosenLayout = chosenLayout
    }

    // The one input that arrives *before* the window starts resizing, so the
    // bracket is already up when the platform's rotation animation begins.
    Connections {
        target: root.Screen
        function onOrientationChanged() { d.beginGeometryTransition() }
        function onPrimaryOrientationChanged() { d.beginGeometryTransition() }
    }

    criteria: [
        root.windowWidth < ThemeUtils.portraitBreakpoint.width, // Portrait mode
        true // Defaults to landscape mode
    ]

    layoutChoices: [
        portraitLoader,
        landscapeLoader
    ]

    readonly property bool isPortrait: chosenLayout === portraitLoader

    /*!
        \qmlproperty real StatusSectionLayout::leftPanelSlotWidth
        \qmlproperty real StatusSectionLayout::leftPanelSlotHeight
        \qmlproperty real StatusSectionLayout::centerPanelSlotWidth
        \qmlproperty real StatusSectionLayout::centerPanelSlotHeight
        \qmlproperty real StatusSectionLayout::rightPanelSlotWidth
        \qmlproperty real StatusSectionLayout::rightPanelSlotHeight

        The box each slot will give its panel, taken from whichever sub-layout
        is currently chosen. They are valid before a panel arrives, which is the
        point: a section that builds its panels outside the tree (as the ones
        behind an async Loader do) can size them to these and be adopted without
        a single resize. The centre one is the one that cannot be guessed from
        the section's own box - it is short by the header and the footer, and
        narrow by the left column in landscape.
    */
    readonly property real leftPanelSlotWidth: chosenLayout?.item ? chosenLayout.item.leftPanelSlotWidth : 0
    readonly property real leftPanelSlotHeight: chosenLayout?.item ? chosenLayout.item.leftPanelSlotHeight : 0
    readonly property real centerPanelSlotWidth: chosenLayout?.item ? chosenLayout.item.centerPanelSlotWidth : 0
    readonly property real centerPanelSlotHeight: chosenLayout?.item ? chosenLayout.item.centerPanelSlotHeight : 0
    readonly property real rightPanelSlotWidth: chosenLayout?.item ? chosenLayout.item.rightPanelSlotWidth : 0
    readonly property real rightPanelSlotHeight: chosenLayout?.item ? chosenLayout.item.rightPanelSlotHeight : 0

    // Each orientation's view is built the first time LayoutChooser chooses it and
    // is never destroyed (not when the section is hidden, not on rotation): views
    // hold LayoutItemProxys onto section-owned items, and Qt 6.11 leaves a dangling
    // implicit-size connection on the target when a proxy is destroyed. LayoutChooser
    // toggles the loaders' visibility; the panels are owned by whichever view's
    // slots are live, so they move across when the views swap.
    Loader {
        id: landscapeLoader
        objectName: "landscapeLoader"
        anchors.fill: parent
        visible: false
        active: false

        sourceComponent: StatusSectionLayoutLandscape {
            userUID: root.userUID
            sectionName: root.sectionName
            leftPanelWidthOverride: root.leftPanelWidthOverride
            leftPanel: root.leftPanel
            centerPanel: root.centerPanel
            rightPanel: root.rightPanel
            footer: root.footer
            headerBackground: root.headerBackground
            showRightPanel: root.showRightPanel
            rightPanelWidth: root.rightPanelWidth
            showHeader: root.showHeader
            headerPadding: root.headerPadding
            showFooter: root.showFooter
            footerSpacing: root.footerSpacing
            backButtonName: root.backButtonName
            backButtonVisible: root.landscapeBackButtonVisible
            headerContent: root.headerContent
            backgroundColor: root.backgroundColor
            panelsFrozen: root.geometryTransitionOngoing

            onBackButtonClicked: root.backButtonClicked()

            Component.onCompleted: {
                if (root.handle)
                    handle = root.handle
            }
        }
    }

    Loader {
        id: portraitLoader
        objectName: "portraitLoader"
        anchors.fill: parent
        visible: false
        active: false

        sourceComponent: StatusSectionLayoutPortrait {
            id: portraitView

            leftPadding: root.leftPortraitPadding
            leftPanel: root.leftPanel
            centerPanel: root.centerPanel
            rightPanel: root.rightPanel
            rightPanelHeaderContent: root.rightPanelHeaderContent
            contentHistory: root.contentHistory
            footer: root.footer
            headerBackground: root.headerBackground
            showRightPanel: root.showRightPanel
            rightPanelWidth: root.rightPanelWidth
            showHeader: root.showHeader
            headerPadding: root.headerPadding
            showFooter: root.showFooter
            backButtonName: root.backButtonName
            headerContent: root.headerContent
            backgroundColor: root.backgroundColor
            invertedLayout: root.invertedLayout
            panelsFrozen: root.geometryTransitionOngoing

            // Bound from the start, like the alias it replaces: the index is
            // applied while the pages are still in the view, and the view then
            // keeps the current page as pages come and go. Changes made by the
            // view (swipes, pages joining before the current one) flow back once
            // construction is over.
            currentIndex: root.currentIndex
            property bool indexSynced: false

            onCurrentIndexChanged: {
                if (indexSynced)
                    d.currentIndex = currentIndex

                // Workaround for QTBUG-74328
                interactive = false
                interactive = Qt.binding(() => portraitView.panelDragEnabled)
            }

            onBackButtonClicked: root.backButtonClicked()

            onPanelSwitchStarted: d.portraitSwitchOngoing = true
            onPanelSwitchEnded: d.portraitSwitchOngoing = false

            Component.onCompleted: indexSynced = true
        }
    }

    QtObject {
        id: d

        readonly property StatusSectionLayoutPortrait portrait: portraitLoader.item as StatusSectionLayoutPortrait
        readonly property StatusSectionLayoutLandscape landscape: landscapeLoader.item as StatusSectionLayoutLandscape
        property bool portraitSwitchOngoing: false
        property int currentIndex: root.initialIndex
        property int currentIndexCache: root.initialIndex

        // Set by every geometry input, cleared by the settle tick that sees it.
        // Only ever read from that tick, so a stale true costs one extra tick
        // and can never wedge the bracket up.
        property bool geometryInputSeen: false

        property var previousChosenLayout: null

        function beginGeometryTransition() {
            d.geometryInputSeen = true
            geometrySettleTimer.start()
        }

        // The emitted bracket pairs on the edges of this: a slide counts as
        // a panel switch only while the portrait layout is the visible one.
        // Rotating away mid-slide closes the bracket immediately (nothing
        // visible left to defer for); rotating into a still-running slide
        // opens one — start/end stay paired across orientation changes.
        readonly property bool panelSwitchOngoing:
            root.isPortrait && !!d.portrait && d.portraitSwitchOngoing

        onPanelSwitchOngoingChanged: {
            if (panelSwitchOngoing)
                root.panelSwitchStarted()
            else
                root.panelSwitchEnded()
        }
    }
}
