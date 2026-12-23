import QtQuick
import QtQuick.Controls
import QtQml.Models
import QtTest

import StatusQ.Popups.Dialog

TestCase {
    name: "StatusAdaptiveWizardDialog"
    when: windowShown

    Component {
        id: windowComponent

        Window { visible: true }
    }

    Component {
        id: wizardComponent

        StatusAdaptiveWizardDialog {
            title: "Wizard"
            steps: [
                TextField { implicitHeight: 60 },
                Item { implicitHeight: 1400 },
                Item { implicitHeight: 120 }
            ]
        }
    }

    Component {
        id: controlledWizard

        StatusAdaptiveWizardDialog {
            id: wizard

            property int page: 0

            currentIndex: page
            footerLeftButtons: page === 2 ? customBack : null

            ObjectModel {
                id: customBack

                Button {
                    text: "Start over"
                    onClicked: wizard.page = 0
                }
            }

            steps: [
                TextField { implicitHeight: 60 },
                Item { implicitHeight: 120 },
                Loader {
                    active: wizard.page === 2
                    sourceComponent: Item { implicitHeight: 200 }
                }
            ]
        }
    }

    component CountingList: ListView {
        property int created: 0
    }

    Component {
        id: listWizard

        StatusAdaptiveWizardDialog {
            title: "Large list"
            steps: [
                CountingList {
                    model: 10000
                    delegate: Item {
                        width: ListView.view.width
                        height: 40
                        Component.onCompleted: (ListView.view as CountingList).created++
                    }
                },
                Item { implicitHeight: 1800 }
            ]
        }
    }

    function test_list_viewport_data() {
        return test_independent_scroll_data()
    }

    function test_list_viewport(data) {
        const window = createTemporaryObject(windowComponent, null, { width: data.width, height: data.height })
        const dialog = createTemporaryObject(listWizard, window.contentItem, { useMaximumStepHeight: !!data.maximum })
        dialog.open()
        tryCompare(dialog, "opened", true)

        const list = dialog.currentItem
        const viewport = dialog.hostedItem
        tryCompare(dialog, "height", data.height * data.ratio)
        tryCompare(list, "height", viewport.height - viewport.topMargin - viewport.bottomMargin)
        verify(!viewport.interactive)
        verify(list.interactive)
        verify(list.created > 0 && list.created < 100)
        list.positionViewAtIndex(5000, ListView.Beginning)
        tryVerify(() => !!list.itemAtIndex(5000))
        const listY = list.contentY

        dialog.nextStep()
        tryCompare(viewport, "interactive", true)
        viewport.contentY = 250
        window.height = 800
        tryCompare(dialog, "height", 800 * data.ratio)
        compare(viewport.contentY, 250)
        dialog.previousStep()
        tryCompare(list, "height", viewport.height - viewport.topMargin - viewport.bottomMargin)
        tryCompare(list, "contentY", listY)
        list.positionViewAtEnd()
        tryVerify(() => !!list.itemAtIndex(list.count - 1))
        verify(list.created < 200)
        dialog.nextStep()
        tryCompare(viewport, "contentY", 250)
        dialog.close()
    }

    function test_external_navigation_data() {
        return test_navigation_data()
    }

    function test_external_navigation(data) {
        const window = createTemporaryObject(windowComponent, null, { width: data.width, height: data.height })
        const dialog = createTemporaryObject(controlledWizard, window.contentItem)
        dialog.open()
        tryCompare(dialog, "opened", true)

        const initialHeight = dialog.height
        dialog.currentItem.text = "Draft"
        dialog.page = 2
        tryCompare(dialog.steps[2], "visible", true)
        waitForRendering(dialog.footer)
        compare(dialog.height, initialHeight + 140 + dialog.footer.height)
        mouseClick(dialog.footerLeftButtons.get(0))
        tryCompare(dialog, "currentIndex", 0)
        tryCompare(dialog.steps[2], "item", null)
        compare(dialog.currentItem.text, "Draft")
        tryCompare(dialog, "height", initialHeight)
        dialog.page = 1
        compare(dialog.currentIndex, 1)
        verify(!dialog.footer.visible)
        dialog.close()
    }

    function test_navigation_data() {
        return [
            { tag: "desktop", width: 1024, height: 640, ratio: 0.8 },
            { tag: "sheet", width: 390, height: 640, ratio: 0.9 }
        ]
    }

    function test_maximum_height_data() {
        return test_navigation_data()
    }

    function test_maximum_height(data) {
        const window = createTemporaryObject(windowComponent, null, { width: data.width, height: data.height })
        const dialog = createTemporaryObject(wizardComponent, window.contentItem)
        dialog.open()
        tryCompare(dialog, "opened", true)

        const bar = findChild(dialog, "statusAdaptiveDialogContentScrollBar")
        const shortHeight = dialog.height
        dialog.useMaximumStepHeight = true
        tryCompare(dialog, "height", data.height * data.ratio)
        verify(!bar.visible)
        verify(!dialog.hostedItem.interactive)
        dialog.nextStep()
        tryCompare(bar, "visible", true)
        compare(dialog.height, data.height * data.ratio)
        dialog.nextStep()
        tryCompare(bar, "visible", false)
        compare(dialog.height, data.height * data.ratio)

        dialog.steps[1].implicitHeight = 180
        tryCompare(dialog, "height", shortHeight + 120 + dialog.footer.height)
        dialog.useMaximumStepHeight = false
        tryCompare(dialog, "height", shortHeight + 60 + dialog.footer.height)
        dialog.close()
    }

    function test_independent_scroll_data() {
        const rows = test_navigation_data()
        return rows.concat(rows.map(row => Object.assign({}, row, { tag: row.tag + " maximum", maximum: true })))
    }

    function test_independent_scroll(data) {
        const window = createTemporaryObject(windowComponent, null, { width: data.width, height: data.height })
        const dialog = createTemporaryObject(wizardComponent, window.contentItem, { currentIndex: 1 })
        dialog.useMaximumStepHeight = !!data.maximum
        dialog.steps[2].implicitHeight = 1200
        dialog.open()
        tryCompare(dialog, "opened", true)

        const scroll = dialog.hostedItem
        tryCompare(dialog.steps[1], "visible", true)
        compare(scroll.contentHeight, 1400)
        scroll.contentY = 850
        dialog.nextStep()
        compare(scroll.contentY, -scroll.topMargin)
        scroll.contentY = 130
        window.height = 520
        tryCompare(dialog, "height", 520 * data.ratio)
        compare(scroll.contentY, 130)
        dialog.previousStep()
        compare(scroll.contentY, 850)
        dialog.currentIndex = 0
        tryCompare(scroll, "contentY", -scroll.topMargin)
        dialog.currentIndex = 1
        tryCompare(scroll, "contentY", 850)
        dialog.currentIndex = 2
        tryCompare(scroll, "contentY", 130)
        dialog.close()
    }

    function test_navigation(data) {
        const window = createTemporaryObject(windowComponent, null, { width: data.width, height: data.height })
        const dialog = createTemporaryObject(wizardComponent, window.contentItem)
        dialog.open()
        tryCompare(dialog, "opened", true)

        const scroll = dialog.hostedItem
        const bar = findChild(dialog, "statusAdaptiveDialogContentScrollBar")
        const field = dialog.currentItem
        const shortHeight = dialog.height
        dialog.previousStep()
        compare(dialog.currentIndex, 0)
        field.text = "Draft"
        verify(!bar.visible)
        compare(dialog.width, data.tag === "sheet" ? data.width : 560)

        dialog.nextStep()
        tryCompare(dialog, "height", data.height * data.ratio)
        tryCompare(dialog, "y", (data.height - dialog.height) / (data.tag === "sheet" ? 1 : 2))
        tryCompare(bar, "visible", true)
        verify(!field.visible)
        waitForRendering(bar)
        const initialY = scroll.contentY
        mouseDrag(bar, bar.width / 2, 8, 0, bar.height / 2)
        tryVerify(() => scroll.contentY > initialY)

        dialog.nextStep()
        dialog.nextStep()
        compare(dialog.currentIndex, 2)
        tryCompare(dialog, "height", shortHeight + 60 + dialog.footer.height)
        tryCompare(bar, "visible", false)
        tryCompare(scroll, "contentY", -scroll.topMargin)
        waitForRendering(dialog.footer)
        mouseClick(dialog.footerLeftButtons.get(0))
        compare(dialog.currentIndex, 1)
        waitForRendering(dialog.footer)
        mouseClick(dialog.footerLeftButtons.get(0))
        verify(!dialog.footer.visible)
        compare(dialog.currentItem, field)
        compare(field.text, "Draft")
        tryCompare(dialog, "height", shortHeight)

        dialog.close()
    }
}
