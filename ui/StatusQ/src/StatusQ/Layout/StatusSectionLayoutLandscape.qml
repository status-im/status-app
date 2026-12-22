import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import StatusQ.Components
import StatusQ.Core.Theme
/*!
     \qmltype StatusSectionLayoutLandscape
     \inherits SplitView
     \inqmlmodule StatusQ.Layout
     \since StatusQ.Layout 0.1
     \brief Displays a three column layout with a header in the central panel + floating panel.
     Inherits \l{https://doc.qt.io/qt-6/qml-qtquick-controls-control.html}{Control}.

     The \c StatusSectionLayoutLandscape displays a three column layout with a header in the central panel to be used as the base layout of all application
     sections.
     For example:

     \qml
    StatusSectionLayoutLandscape {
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

Control {
    id: root
    implicitWidth: 822
    implicitHeight: 600

    property string userUID
    property string sectionName

    Component.onCompleted: d.restoreState()
    Component.onDestruction: d.saveState()

    // Keep same “API surface” used by StatusSectionLayout.qml
    property Component handle: Component {
        Item {
            // Don't bind `visible`: SplitView sets it to hide a handle with no panel on its
            // right, and crashes when such a handle is shown again and pressed.
            implicitWidth: d.showLeftSplitter ? 8 : 0 // resize target wider than the actual rect below
            onImplicitWidthChanged: width = implicitWidth // SplitView doesn't follow its changes
            Rectangle {
                id: outerHandle
                width: parent.width/4
                height: parent.height
                anchors.horizontalCenter: parent.horizontalCenter
                color: parent.SplitHandle.pressed ? Theme.palette.primaryColor1
                                                  : (parent.SplitHandle.hovered ? Theme.palette.primaryColor2 : Theme.palette.primaryColor3)
                Behavior on color { ColorAnimation { duration: ThemeUtils.AnimationDuration.Fast } }
            }
            Rectangle { // inner handle
                width: parent.width/2
                height: 186 // by design
                anchors.centerIn: parent
                color: outerHandle.color
                Behavior on color { ColorAnimation { duration: ThemeUtils.AnimationDuration.Fast } }
            }
            SplitHandle.onPressedChanged: {
                if (!SplitHandle.pressed) {
                    d.saveState()
                }
            }
        }
    }
    /*!
        \qmlproperty int StatusSectionLayoutLandscape::leftPanelWidthOverride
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
        \qmlproperty alias StatusSectionLayout::backButtonName
        This property holds a reference to the backButtonName property of the
        header component.
    */
    property alias backButtonName: statusToolBar.backButtonName
    property alias backButtonVisible: statusToolBar.backButtonVisible

    /*!
        \qmlproperty Item StatusSectionLayout::headerContent
        This property holds a reference to the custom header content of
        the header component.
    */
    property Item headerContent

    /*!
        \qmlproperty color StatusSectionLayoutLandscape::backgroundColor
        This property holds color of the centeral component of
        the section
    */
    property color backgroundColor: Theme.palette.statusAppLayout.rightPanelBackgroundColor

    /*!
        \qmlproperty bool StatusSectionLayoutLandscape::panelsFrozen
        While true the panel slots stop tracking their box: each panel keeps the
        last geometry it was given. See \l StatusSectionLayout::panelsFrozen.
    */
    property bool panelsFrozen: false

    /*!
        \qmlproperty real StatusSectionLayoutLandscape::leftPanelSlotWidth
        \qmlproperty real StatusSectionLayoutLandscape::leftPanelSlotHeight
        The box the left panel slot will give its panel. Valid whether or not a
        panel has arrived, so a section that builds its panel before the chrome
        adopts it can pre-size it exactly and make the handoff resize-free.
    */
    readonly property real leftPanelSlotWidth: leftPanelProxy.width
    readonly property real leftPanelSlotHeight: leftPanelProxy.height
    /*!
        \qmlproperty real StatusSectionLayoutLandscape::centerPanelSlotWidth
        \qmlproperty real StatusSectionLayoutLandscape::centerPanelSlotHeight
        The box the centre panel slot will give its panel. Valid whether or not a
        panel has arrived, so a section that builds its panel before the chrome
        adopts it can pre-size it exactly and make the handoff resize-free.
    */
    readonly property real centerPanelSlotWidth: centerPanelProxy.width
    readonly property real centerPanelSlotHeight: centerPanelProxy.height
    /*!
        \qmlproperty real StatusSectionLayoutLandscape::rightPanelSlotWidth
        \qmlproperty real StatusSectionLayoutLandscape::rightPanelSlotHeight
        The box the right panel slot will give its panel. Valid whether or not a
        panel has arrived, so a section that builds its panel before the chrome
        adopts it can pre-size it exactly and make the handoff resize-free.
    */
    readonly property real rightPanelSlotWidth: rightPanelProxy.width
    readonly property real rightPanelSlotHeight: rightPanelProxy.height

    /*!
        \qmlproperty bool StatusSectionLayoutLandscape::leftColumnAnimating
        True while the left column is animating to a new width. The centre
        panel's width is the complement, so this walks both panels through a
        run of sizes; \l StatusSectionLayout holds its geometry bracket open
        until it clears.
    */
    readonly property bool leftColumnAnimating: leftPanelWidthAnimation.running
    onLeftColumnAnimatingChanged: {
        if (!leftColumnAnimating && root.leftPanelWidthOverride === 0) {
            Qt.callLater(() => d.restoreState())
        }
    }

    /*!
        \qmlsignal
        This signal is emitted when the back button of the header component
        is pressed.
    */
    signal backButtonClicked()

    QtObject {
        id: d

        // Minimal width of the left/right panel in its collapsed state.
        readonly property int minimalLeftPanelWidth: 200
        readonly property int minimalRightPanelWidth: 150

        // Default width of the left panel in its collapsed state.
        readonly property int defaultLeftPanelWidth: 300

        // Effective left panel used for geometry reference:
        // - If real leftPanel if provided
        // - else virtualLeftPanel while leftPanelWidthOverride is provided
        readonly property Item effectiveLeftPanel: !!root.leftPanel ? root.leftPanel
                                                                    : (root.leftPanelWidthOverride !== 0 ? virtualLeftPanel : null)

        // Resolved left panel width used by the layout, taking overrides into account.
        property int effectiveLeftPanelWidth: root.leftPanelWidthOverride !== 0 ? root.leftPanelWidthOverride :
                                                                                  (!!root.leftPanel ? d.defaultLeftPanelWidth : 0)

        Behavior on effectiveLeftPanelWidth {
            PropertyAnimation {
                id: leftPanelWidthAnimation
                duration: ThemeUtils.AnimationDuration.Fast
            }
        }

        // Settings
        readonly property bool showLeftSplitter: {
            return d.effectiveLeftPanelWidth !== 0 && d.effectiveLeftPanelWidth !== root.leftPanelWidthOverride
        }
        readonly property Settings settings: Settings {
            category: "%1_%2".arg(root.userUID).arg(root.sectionName)
            property var splitView
        }
        function saveState() {
            if (!root.visible)
                return
            if (!d.settings.category || d.settings.category === "_" || root.leftPanelWidthOverride !== 0)
                return
            d.settings.splitView = splitView.saveState()
        }
        function restoreState() {
            if (!d.settings.category || d.settings.category === "_")
                return
            splitView.restoreState(d.settings.splitView)
        }
    }

    // ------------------------------------------------------------------------------------
    // Main SplitView layout: displays a three column layout with a
    // header in the central panel to be used as the base layout of all application
    // ------------------------------------------------------------------------------------
    SplitView {
        id: splitView
        anchors.fill: parent
        handle: root.handle

        // Use effectiveLeftPanelWidth so geometry exists when leftPanel == null but a leftPanelWidthOverride value is provided
        Control {
            visible: d.effectiveLeftPanelWidth > 0 // otherwise the splitter shows up here, even with 0 width
            SplitView.preferredWidth: d.effectiveLeftPanelWidth
            SplitView.minimumWidth: !!root.leftPanel ? d.minimalLeftPanelWidth : 0
            SplitView.fillHeight: true
            background: Rectangle {
                color: root.Theme.palette.baseColor4
            }
            contentItem: SectionPanelSlot {
                id: leftPanelProxy
                target: d.effectiveLeftPanel
                frozen: root.panelsFrozen
            }
        }

        Control {
            SplitView.minimumWidth: !!root.centerPanel ? 300 : 0
            SplitView.fillWidth: !!root.centerPanel
            SplitView.fillHeight: !!root.centerPanel
            background: Rectangle {
                color: root.backgroundColor
            }

            contentItem: Item {
                LayoutItemProxy {
                    anchors.top: parent.top
                    width: parent.width
                    target: root.headerBackground
                }

                StatusToolBar {
                    id: statusToolBar
                    anchors.top: parent.top
                    width: visible ? parent.width : 0
                    height: visible ? implicitHeight : 0
                    visible: root.showHeader
                    padding: root.headerPadding
                    backButtonName: root.backButtonName
                    headerContent: LayoutItemProxy {
                        target: root.headerContent
                    }
                    onBackButtonClicked: root.backButtonClicked()
                }

                SectionPanelSlot {
                    id: centerPanelProxy
                    width: parent.width
                    anchors.top: statusToolBar.bottom
                    anchors.bottom: footerSlot.top
                    anchors.bottomMargin: footerSlot.visible ? root.footerSpacing : 0
                    target: root.centerPanel
                    frozen: root.panelsFrozen
                }

                LayoutItemProxy {
                    id: footerSlot
                    width: parent.width
                    height: visible ? implicitHeight : 0
                    anchors.bottom: parent.bottom
                    target: root.footer
                    visible: root.showFooter && !!target
                }
            }
        }

        Control {
            SplitView.preferredWidth: root.showRightPanel ? root.rightPanelWidth : 0
            SplitView.minimumWidth: root.showRightPanel ? d.minimalRightPanelWidth : 0
            opacity: root.showRightPanel ? 1.0 : 0.0
            visible: (opacity > 0.1)
            background: Rectangle {
                color: root.Theme.palette.baseColor4
            }
            contentItem: SectionPanelSlot {
                id: rightPanelProxy
                target: root.rightPanel
                frozen: root.panelsFrozen
            }
        }
    }

    // -------------------------------------------------------------------------------------------------------------
    // Virtual left panel is a real item in the scene graph.
    // It exists only to give geometry/anchor reference when no leftPanel is provided but there's a need
    // of expanding the left panel area
    // -------------------------------------------------------------------------------------------------------------
    Rectangle {
        id: virtualLeftPanel
        visible: !root.leftPanel && root.leftPanelWidthOverride !== 0
        width: root.leftPanelWidthOverride
        height: root.height
        color: Theme.palette.baseColor4
    }
}
