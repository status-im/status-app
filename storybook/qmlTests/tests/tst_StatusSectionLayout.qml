import QtCore
import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ.Layout

// StatusSectionLayout brackets every panel switch with
// panelSwitchStarted/panelSwitchEnded. Landscape shows all panels at once —
// there is no slide — so a currentIndex change must emit the pair
// back-to-back, and the invisible portrait view's own slide must not leak
// extra signals. (The window is 1000px wide: landscape mode.)
Item {
    id: root

    width: 1000
    height: 700

    Component {
        id: layoutComponent

        StatusSectionLayout {
            anchors.fill: parent
            showRightPanel: true
        }
    }

    Component {
        id: initialIndexComponent

        StatusSectionLayout {
            anchors.fill: parent
            initialIndex: StatusSectionLayout.CentralPanel
        }
    }

    Component {
        id: mirrorComponent

        QtObject {
            property StatusSectionLayout source
            readonly property int index: source ? source.currentIndex : -1
        }
    }

    Component {
        id: landscapeComponent

        StatusSectionLayoutLandscape {
            anchors.fill: parent
            showRightPanel: true
        }
    }

    Component {
        id: panelComponent
        Rectangle {
            width: 300
            height: 700
        }
    }

    Component {
        id: settingsProbeComponent
        Settings {}
    }

    SignalSpy {
        id: startedSpy
        signalName: "panelSwitchStarted"
    }

    SignalSpy {
        id: endedSpy
        signalName: "panelSwitchEnded"
    }

    TestCase {
        name: "StatusSectionLayout"
        when: windowShown

        property var layout: null

        function init() {
            layout = createTemporaryObject(layoutComponent, root)
            verify(!!layout)
            layout.leftPanel = createTemporaryObject(panelComponent, root)
            layout.centerPanel = createTemporaryObject(panelComponent, root)
            layout.rightPanel = createTemporaryObject(panelComponent, root)
            waitForRendering(layout)

            startedSpy.target = layout
            endedSpy.target = layout
            startedSpy.clear()
            endedSpy.clear()
        }

        function createLandscapeLayout(userUID, sectionName) {
            const leftPanel = createTemporaryObject(panelComponent, root)
            const centerPanel = createTemporaryObject(panelComponent, root)
            const rightPanel = createTemporaryObject(panelComponent, root)
            verify(!!leftPanel && !!centerPanel && !!rightPanel)

            const item = createTemporaryObject(landscapeComponent, root, {
                userUID: userUID,
                sectionName: sectionName,
                leftPanel: leftPanel,
                centerPanel: centerPanel,
                rightPanel: rightPanel,
                showRightPanel: true
            })
            verify(!!item)
            waitForRendering(item)
            return item
        }

        function splitViewOf(target) {
            const splitView = Array.from(target.children).find(child => child instanceof SplitView)
            verify(!!splitView)
            return splitView
        }

        // The handles of the layout's split view, left to right. The panels are
        // children of its content item, so its other children are the handles.
        function splitHandles(target) {
            const splitView = splitViewOf(target)
            const handles = Array.from(splitView.children).filter(child => child !== splitView.contentItem)
            compare(handles.length, 2)
            return handles
        }

        function isHandleShown(handle) {
            return handle.visible && handle.width > 0
        }

        // What opening the Activity Center does to the layout.
        function expandLeftPanel(target, width) {
            target.leftPanelWidthOverride = width
            tryCompare(target, "leftPanelSlotWidth", width)
            tryCompare(target, "leftColumnAnimating", false)
            waitForItemPolished(splitViewOf(target))
        }

        function collapseLeftPanel(target, expectedWidth) {
            target.leftPanelWidthOverride = 0
            tryCompare(target, "leftPanelSlotWidth", expectedWidth)
            tryCompare(target, "leftColumnAnimating", false)
            waitForItemPolished(splitViewOf(target))
        }

        function dragSplitterMouse(target, startX, endX) {
            const y = target.height / 2
            mousePress(target, startX, y, Qt.LeftButton)
            mouseMove(target, endX, y, 0, Qt.LeftButton)
            mouseRelease(target, endX, y, Qt.LeftButton)
        }

        function dragSplitterTouch(target, startX, endX) {
            const y = target.height / 2
            const touch = touchEvent(target)
            touch.press(0, target, startX, y)
            touch.commit()
            touch.move(0, target, endX, y)
            touch.commit()
            touch.release(0, target, endX, y)
            touch.commit()
        }

        // Drags the portrait view to the right by most of its width
        function dragPageBack(view) {
            const y = view.height / 2
            const touch = touchEvent(view)
            touch.press(0, view, 100, y).commit()
            for (let x = 150; x <= 900; x += 50)
                touch.move(0, view, x, y).commit()
            touch.release(0, view, 900, y).commit()
        }

        function openPortraitCentralPanel() {
            const view = rotate(true).item
            verify(!!view)
            layout.jumpToIndex(StatusSectionLayout.CentralPanel)
            tryCompare(layout, "panelSwitchOngoing", false)
            waitForRendering(layout)
            return view
        }

        function readSplitStateBytes(probe) {
            probe.sync()
            const v = probe.value("splitView")
            if (v === undefined || v === null)
                return ""
            return v instanceof ArrayBuffer ? Array.from(new Uint8Array(v)).join(",") : String(v)
        }

        // QtCore.Settings batches writes on an internal 500ms timer; poll via a
        // separate Settings instance so we wait deterministically without
        // destroying the source layout (proving SplitHandle.onPressedChanged
        // persisted the state rather than Component.onDestruction).
        function waitForSplitStatePersisted(probe, previousBytes) {
            tryVerify(() => {
                const current = readSplitStateBytes(probe)
                return current.length > 0 && current !== previousBytes
            }, 2000)
        }

        // The loader holding each orientation's view.
        function loaderOf(typePrefix) {
            return findChild(layout, typePrefix === "StatusSectionLayoutPortrait" ? "portraitLoader"
                                                                              : "landscapeLoader")
        }

        // What LayoutChooser does on rotation: choose the loader, then flip the
        // loaders' visibility.
        function rotate(toPortrait) {
            const portrait = loaderOf("StatusSectionLayoutPortrait")
            const landscape = loaderOf("StatusSectionLayoutLandscape")
            layout.chosenLayout = toPortrait ? portrait : landscape
            landscape.visible = !toPortrait
            portrait.visible = toPortrait
            return portrait
        }

        function isInside(item, ancestor) {
            for (let p = item; p; p = p.parent)
                if (p === ancestor)
                    return true
            return false
        }

        // A view is built the first time its orientation is chosen, not before.
        function test_aViewIsBuiltWhenFirstChosen() {
            const portrait = loaderOf("StatusSectionLayoutPortrait")
            const landscape = loaderOf("StatusSectionLayoutLandscape")
            verify(!!portrait && !!landscape)
            verify(landscape.visible && !!landscape.item, "the 1000px window starts in landscape")
            compare(portrait.item, null, "the portrait view is not built before it is chosen")
            rotate(true)
            verify(!!portrait.item)
        }

        function test_landscapeBackButtonStillFollowsItsLabelByDefault() {
            const backButton = findChild(loaderOf("StatusSectionLayoutLandscape").item, "toolBarBackButton")
            verify(!!backButton)
            verify(!backButton.visible)
            layout.backButtonName = "Settings"
            tryCompare(backButton, "visible", true)
            compare(backButton.text, "Settings")
        }

        // Hiding the section (as AppMain's StackLayout does) destroys nothing.
        function test_hidingTheSectionKeepsTheView() {
            const landscape = loaderOf("StatusSectionLayoutLandscape")
            const view = landscape.item
            verify(!!view)
            layout.visible = false
            compare(landscape.item, view, "the view survives the section being hidden")
            layout.visible = true
            compare(landscape.item, view)
            tryVerify(() => isInside(layout.leftPanel, view))
        }

        // After rotating and rotating back both views exist; the chosen one is
        // visible and owns the panels.
        function test_rotateAndBackKeepsBothViews() {
            const portrait = loaderOf("StatusSectionLayoutPortrait")
            const landscape = loaderOf("StatusSectionLayoutLandscape")
            const landscapeView = landscape.item
            rotate(true)
            const portraitView = portrait.item
            verify(!!portraitView)
            compare(landscape.item, landscapeView, "the landscape view is kept in portrait")
            tryVerify(() => isInside(layout.centerPanel, portraitView), 1000, "portrait owns the panels")

            rotate(false)
            compare(landscape.item, landscapeView)
            compare(portrait.item, portraitView, "the portrait view is kept in landscape")
            verify(landscape.visible && !portrait.visible)
            tryVerify(() => isInside(layout.leftPanel, landscapeView), 1000, "landscape owns the panels again")
            tryVerify(() => isInside(layout.centerPanel, landscapeView))
            tryVerify(() => isInside(layout.rightPanel, landscapeView))
        }

        // Rotating to landscape mid-slide must close the bracket right away:
        // the slide is no longer visible, so there is nothing left to defer
        // panel swaps for.
        function test_rotateToLandscapeMidSlideClosesBracket() {
            const pv = rotate(true).item // start in portrait
            verify(!!pv)
            pv.contentItem.highlightMoveDuration = 60000 // hold the slide

            layout.setCurrentIndex(StatusSectionLayout.RightPanel)
            compare(startedSpy.count, 1)
            compare(endedSpy.count, 0)

            rotate(false) // rotate away mid-slide
            compare(endedSpy.count, 1,
                    "rotating away mid-slide must close the bracket at once")
            wait(100)
            compare(startedSpy.count, 1)
            compare(endedSpy.count, 1)
        }

        // A switch made in landscape is a back-to-back pair; rotating to
        // portrait afterwards builds the view on the kept index, with no slide
        // and so no further bracket.
        function test_rotateToPortraitKeepsTheIndexWithoutASlide() {
            layout.setCurrentIndex(StatusSectionLayout.RightPanel)
            compare(startedSpy.count, 1, "landscape pair")
            compare(endedSpy.count, 1, "landscape pair")

            const pv = rotate(true).item
            verify(!!pv)
            // the right panel's page is the last one in the view
            compare(pv.currentIndex, pv.count - 1)
            compare(layout.currentIndex, StatusSectionLayout.RightPanel)
            wait(100)
            compare(startedSpy.count, 1)
            compare(endedSpy.count, 1)
        }

        function test_jumpToIndexMovesWithoutASlide() {
            const pv = rotate(true).item
            verify(!!pv)
            const slideDuration = pv.contentItem.highlightMoveDuration
            verify(slideDuration > 0)

            const positions = []
            const record = () => positions.push(pv.contentItem.contentX)
            pv.contentItem.contentXChanged.connect(record)

            layout.jumpToIndex(StatusSectionLayout.CentralPanel)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
            compare(pv.currentIndex, StatusSectionLayout.CentralPanel)
            tryCompare(pv.contentItem, "contentX", pv.currentItem.x)
            wait(100)
            pv.contentItem.contentXChanged.disconnect(record)

            // One step: nowhere in between
            compare(positions, [pv.currentItem.x])
            compare(startedSpy.count, endedSpy.count)

            // Later switches slide as before
            compare(pv.contentItem.highlightMoveDuration, slideDuration)
        }

        function test_jumpToIndexBeforePortraitLoads() {
            layout.jumpToIndex(StatusSectionLayout.CentralPanel)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)

            const pv = rotate(true).item
            verify(!!pv)
            tryCompare(pv, "currentIndex", StatusSectionLayout.CentralPanel)
        }

        // A resumed session builds the layout before its window has a size
        function test_jumpToIndexBeforeTheLayoutHasASize() {
            layout.anchors.fill = undefined
            layout.width = 0
            const pv = rotate(true).item
            verify(!!pv)
            compare(pv.width, 0)
            const slideDuration = pv.contentItem.highlightMoveDuration
            verify(slideDuration > 0)

            const positions = []
            const record = () => positions.push(pv.contentItem.contentX)
            pv.contentItem.contentXChanged.connect(record)

            layout.jumpToIndex(StatusSectionLayout.CentralPanel)
            layout.width = root.width
            tryVerify(() => pv.currentItem.x > 0 && pv.contentItem.contentX === pv.currentItem.x)
            wait(100)
            pv.contentItem.contentXChanged.disconnect(record)

            compare(positions, [pv.currentItem.x])
            compare(pv.contentItem.highlightMoveDuration, slideDuration)
        }

        function test_landscapeSwitchEmitsPairBackToBack() {
            layout.setCurrentIndex(StatusSectionLayout.RightPanel)

            compare(startedSpy.count, 1,
                    "a landscape switch must emit panelSwitchStarted")
            compare(endedSpy.count, 1,
                    "a landscape switch must emit panelSwitchEnded right after")

            wait(500)
            compare(startedSpy.count, 1)
            compare(endedSpy.count, 1)
        }

        // The portrait view is kept after rotating back, but stays out of Back
        // and panel navigation while hidden.
        function test_keptPortraitViewIsInertInLandscape() {
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            rotate(true)
            rotate(false)
            const pv = loaderOf("StatusSectionLayoutPortrait").item
            verify(!!pv)
            verify(pv.canGoBackInternally)

            verify(!layout.canGoBack)
            verify(!layout.tryGoBack())
            layout.goToNextPanel()
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
        }

        function test_landscapeSwitchAfterRoundTripEmitsPair() {
            rotate(true)
            rotate(false)
            startedSpy.clear()
            endedSpy.clear()

            layout.setCurrentIndex(StatusSectionLayout.RightPanel)
            compare(startedSpy.count, 1)
            compare(endedSpy.count, 1)
        }

        function test_currentIndexIsReadOnly() {
            let threw = false
            try {
                layout.currentIndex = StatusSectionLayout.RightPanel
            } catch (e) {
                threw = true
            }
            verify(threw)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
        }

        function test_initialIndexIsTheStartingPanel() {
            const l = createTemporaryObject(initialIndexComponent, root)
            verify(!!l)
            compare(l.currentIndex, StatusSectionLayout.CentralPanel)
            l.setCurrentIndex(StatusSectionLayout.RightPanel)
            compare(l.currentIndex, StatusSectionLayout.RightPanel)
        }

        // Swipes and setCurrentIndex() both reach currentIndex, so a consumer
        // binding on it follows every change.
        function test_consumerBindingFollowsSetterAndSwipes() {
            const mirror = createTemporaryObject(mirrorComponent, root, { source: layout })
            verify(!!mirror)

            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            compare(mirror.index, StatusSectionLayout.CentralPanel)

            const pv = rotate(true).item
            verify(!!pv)
            pv.decrementCurrentIndex()
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
            compare(mirror.index, StatusSectionLayout.LeftPanel)

            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            compare(pv.currentIndex, StatusSectionLayout.CentralPanel)
            compare(mirror.index, StatusSectionLayout.CentralPanel)
        }

        function test_pageDragSlidesToThePreviousPanel() {
            const view = openPortraitCentralPanel()

            dragPageBack(view)

            tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
        }

        // #18185: the drag would skip the page the inner page was opened from
        function test_pageDragDoesNothingOnAnInnerPage() {
            const view = openPortraitCentralPanel()
            layout.backButtonName = "Wallet"

            dragPageBack(view)

            compare(layout.panelSwitchOngoing, false)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)

            layout.backButtonName = ""
            dragPageBack(view)
            tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
        }

        // currentIndex changes reset interactive (QTBUG-74328)
        function test_innerPageStaysUndraggableAfterAPanelSwitch() {
            const view = rotate(true).item
            verify(!!view)
            layout.backButtonName = "Wallet"
            verify(view.interactive, "the left panel can still be left by a drag")

            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            verify(!view.interactive)
            layout.setCurrentIndex(StatusSectionLayout.LeftPanel)
            verify(view.interactive)
        }

        function test_openCentralPanelBeforePortraitLoadsAndAfterBack() {
            const portrait = loaderOf("StatusSectionLayoutPortrait")
            verify(!!portrait, "Object exists")
            compare(portrait.item, null)

            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            const view = rotate(true).item
            verify(!!view, "Object exists")
            tryCompare(view, "currentIndex", StatusSectionLayout.CentralPanel)

            verify(layout.tryGoBack())
            tryCompare(view, "currentIndex", StatusSectionLayout.LeftPanel)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)

            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(view, "currentIndex", StatusSectionLayout.CentralPanel)
        }

        function test_landscapeSplitStateIsIsolatedPerUserAndSection() {
            const settingsA = Qt.createQmlObject(
                'import QtCore; Settings { category: "%1_%2".arg("userA").arg("sectionA"); property int splitWidth: 420 }',
                root)
            const settingsB = Qt.createQmlObject(
                'import QtCore; Settings { category: "%1_%2".arg("userA").arg("sectionB"); property int splitWidth: 300 }',
                root)
            const settingsC = Qt.createQmlObject(
                'import QtCore; Settings { category: "%1_%2".arg("userB").arg("sectionA"); property int splitWidth: 340 }',
                root)

            compare(settingsA.category, "userA_sectionA")
            compare(settingsB.category, "userA_sectionB")
            compare(settingsC.category, "userB_sectionA")
            compare(settingsA.category !== settingsB.category, true)
            compare(settingsA.category !== settingsC.category, true)
            compare(settingsB.category !== settingsC.category, true)

            compare(settingsA.splitWidth, 420)
            compare(settingsB.splitWidth, 300)
            compare(settingsC.splitWidth, 340)
        }

        function test_landscapeSplitterMouseDragSavesAndRestoresWidths() {
            layout.visible = false

            const probe = createTemporaryObject(settingsProbeComponent, root, {
                category: "userMousePersist_chat"
            })
            verify(!!probe)

            const first = createLandscapeLayout("userMousePersist", "chat")
            const handleHalfWidth = 4
            tryCompare(first, "leftPanelSlotWidth", 300)
            tryCompare(first, "rightPanelSlotWidth", 300)

            // Drag left handle +60px (300 -> 360) and right handle +60px (300 -> 240)
            const leftHandleX = first.leftPanelSlotWidth + handleHalfWidth
            dragSplitterMouse(first, leftHandleX, leftHandleX + 60)
            tryCompare(first, "leftPanelSlotWidth", 360)

            const beforeSecondDrag = readSplitStateBytes(probe)
            const rightHandleX = first.width - first.rightPanelSlotWidth - handleHalfWidth
            dragSplitterMouse(first, rightHandleX, rightHandleX + 60)
            tryCompare(first, "rightPanelSlotWidth", 240)

            waitForSplitStatePersisted(probe, beforeSecondDrag)
            const reloaded = createLandscapeLayout("userMousePersist", "chat")
            tryCompare(reloaded, "leftPanelSlotWidth", 360)
            tryCompare(reloaded, "rightPanelSlotWidth", 240)

            // A different user/section must not inherit the saved widths.
            const other = createLandscapeLayout("userMouseOther", "chat")
            tryCompare(other, "leftPanelSlotWidth", 300)
            tryCompare(other, "rightPanelSlotWidth", 300)
        }

        function test_landscapeSplitterMinimumWidthsSaveAndRestore() {
            layout.visible = false

            const probe = createTemporaryObject(settingsProbeComponent, root, {
                category: "userMinWidth_chat"
            })
            verify(!!probe)

            const first = createLandscapeLayout("userMinWidth", "chat")
            const handleHalfWidth = 4
            tryCompare(first, "leftPanelSlotWidth", 300)
            tryCompare(first, "rightPanelSlotWidth", 300)

            // Drag both handles well past their minimum widths (200px left, 150px right)
            const leftHandleX = first.leftPanelSlotWidth + handleHalfWidth
            dragSplitterMouse(first, leftHandleX, 50)
            tryCompare(first, "leftPanelSlotWidth", 200)

            const beforeSecondDrag = readSplitStateBytes(probe)
            const rightHandleX = first.width - first.rightPanelSlotWidth - handleHalfWidth
            dragSplitterMouse(first, rightHandleX, first.width - 50)
            tryCompare(first, "rightPanelSlotWidth", 150)

            // Reload with the same userUID/sectionName before destroying `first`
            waitForSplitStatePersisted(probe, beforeSecondDrag)
            const reloaded = createLandscapeLayout("userMinWidth", "chat")
            tryCompare(reloaded, "leftPanelSlotWidth", 200)
            tryCompare(reloaded, "rightPanelSlotWidth", 150)
        }

        function test_landscapeSplitterTouchDragSavesAndRestoresWidths() {
            layout.visible = false

            const probe = createTemporaryObject(settingsProbeComponent, root, {
                category: "userTouchPersist_chat"
            })
            verify(!!probe)

            const first = createLandscapeLayout("userTouchPersist", "chat")
            const handleHalfWidth = 4
            tryCompare(first, "leftPanelSlotWidth", 300)
            tryCompare(first, "rightPanelSlotWidth", 300)

            // Touch-drag left handle -50px (300 -> 250) and right handle -40px (300 -> 340)
            const leftHandleX = first.leftPanelSlotWidth + handleHalfWidth
            dragSplitterTouch(first, leftHandleX, leftHandleX - 50)
            tryCompare(first, "leftPanelSlotWidth", 250)

            const beforeSecondDrag = readSplitStateBytes(probe)
            const rightHandleX = first.width - first.rightPanelSlotWidth - handleHalfWidth
            dragSplitterTouch(first, rightHandleX, rightHandleX - 40)
            tryCompare(first, "rightPanelSlotWidth", 340)

            // Reload while `first` is still alive
            waitForSplitStatePersisted(probe, beforeSecondDrag)
            const reloaded = createLandscapeLayout("userTouchPersist", "chat")
            tryCompare(reloaded, "leftPanelSlotWidth", 250)
            tryCompare(reloaded, "rightPanelSlotWidth", 340)
        }

        // https://github.com/status-im/status-app/issues/23785
        function test_landscapeNoRightSplitterAfterLeftPanelCollapses() {
            layout.visible = false

            const item = createLandscapeLayout("userNoRightPanel", "wallet")
            item.showRightPanel = false
            waitForItemPolished(splitViewOf(item))

            const [leftHandle, rightHandle] = splitHandles(item)
            verify(isHandleShown(leftHandle))
            verify(!isHandleShown(rightHandle))

            expandLeftPanel(item, 344)
            verify(!isHandleShown(leftHandle))
            verify(!isHandleShown(rightHandle))

            collapseLeftPanel(item, 300)
            tryVerify(() => isHandleShown(leftHandle))

            // Pressing a handle with no panel on its right crashes in SplitView
            mouseClick(item, item.width - 4, item.height / 2)
            verify(!isHandleShown(rightHandle))
            compare(item.centerPanelSlotWidth, item.width - 300 - leftHandle.width)
        }

        function test_landscapeNoSplitterAfterCollapseWithoutLeftPanel() {
            layout.visible = false

            const item = createLandscapeLayout("userNoLeftPanel", "home")
            item.leftPanel = null
            item.showRightPanel = false
            tryCompare(item, "centerPanelSlotWidth", item.width)

            const [leftHandle, rightHandle] = splitHandles(item)
            expandLeftPanel(item, 344)
            verify(!isHandleShown(leftHandle))
            verify(!isHandleShown(rightHandle))

            item.leftPanelWidthOverride = 0
            tryCompare(item, "centerPanelSlotWidth", item.width)
            waitForItemPolished(splitViewOf(item))
            mouseClick(item, item.width - 4, item.height / 2)
            verify(!isHandleShown(leftHandle))
            verify(!isHandleShown(rightHandle))
        }

        function test_landscapeSplittersWhileLeftPanelIsExpanded() {
            layout.visible = false

            const probe = createTemporaryObject(settingsProbeComponent, root, {
                category: "userExpanded_chat"
            })
            verify(!!probe)

            const item = createLandscapeLayout("userExpanded", "chat")
            const [leftHandle, rightHandle] = splitHandles(item)
            const handleHalfWidth = 4

            const before = readSplitStateBytes(probe)
            dragSplitterMouse(item, 300 + handleHalfWidth, 360 + handleHalfWidth)
            tryCompare(item, "leftPanelSlotWidth", 360)
            waitForSplitStatePersisted(probe, before)

            // Expanded: the splitters are gone and take no space
            expandLeftPanel(item, 344)
            verify(!isHandleShown(leftHandle))
            verify(!isHandleShown(rightHandle))
            compare(item.centerPanelSlotWidth, item.width - 344 - 300)
            dragSplitterMouse(item, 344 + handleHalfWidth, 420)
            dragSplitterMouse(item, 344, 420)
            compare(item.leftPanelSlotWidth, 344)

            // Collapsed: back to the saved widths, with both splitters working
            collapseLeftPanel(item, 360)
            tryVerify(() => isHandleShown(leftHandle))
            verify(isHandleShown(rightHandle))
            compare(item.rightPanelSlotWidth, 300)
            compare(item.centerPanelSlotWidth,
                    item.width - 360 - 300 - leftHandle.width - rightHandle.width)
            dragSplitterMouse(item, 360 + handleHalfWidth, 320 + handleHalfWidth)
            tryCompare(item, "leftPanelSlotWidth", 320)
            const rightHandleX = item.width - 300 - handleHalfWidth
            dragSplitterMouse(item, rightHandleX, rightHandleX + 60)
            tryCompare(item, "rightPanelSlotWidth", 240)
        }
    }
}
