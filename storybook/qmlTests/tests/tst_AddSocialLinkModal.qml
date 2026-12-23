import QtQuick
import QtTest

import AppLayouts.Profile.popups
import utils

TestCase {
    name: "AddSocialLinkModal"
    when: windowShown

    Component {
        id: windowComponent

        Window { visible: true }
    }

    Component {
        id: dialogComponent

        AddSocialLinkModal {
            containsSocialLink: (text, url) => text === "Taken"
        }
    }

    SignalSpy {
        id: submitted
        signalName: "addLinkRequested"
    }

    function test_username() {
        const dialog = openDialog(1024, 768)
        mouseClick(dialog.currentItem.itemAtIndex(0))
        const target = findChild(dialog.currentItem, "linkTarget")
        target.text = "alice"
        waitForRendering(dialog.footer)
        mouseClick(dialog.footerRightButtons.get(0))
        compare(submitted.count, 1)
        compare(Array.from(submitted.signalArguments[0]),
                ["__twitter", "https://twitter.com/alice", ProfileUtils.linkTextToType("__twitter"), "xtwitter"])
        tryCompare(submitted, "target", null)
    }

    function test_flow_data() {
        return [
            { tag: "desktop", width: 1024, height: 768 },
            { tag: "sheet", width: 390, height: 844 }
        ]
    }

    function openDialog(width, height) {
        const window = createTemporaryObject(windowComponent, null, { width, height })
        window.requestActivate()
        const dialog = createTemporaryObject(dialogComponent, window.contentItem)
        submitted.target = dialog
        submitted.clear()
        dialog.open()
        tryCompare(dialog, "opened", true)
        return dialog
    }

    function test_escape_data() {
        return test_flow_data()
    }

    function test_escape(data) {
        const dialog = openDialog(data.width, data.height)
        mouseClick(dialog.currentItem.itemAtIndex(0))
        const target = findChild(dialog.currentItem, "linkTarget")
        tryCompare(target.input.edit, "activeFocus", true)
        keyClick(Qt.Key_Escape)
        tryCompare(submitted, "target", null)
        compare(submitted.count, 0)
    }

    function test_scroll_data() {
        return [
            { tag: "desktop", width: 1024, height: 440 },
            { tag: "sheet", width: 320, height: 400 }
        ]
    }

    function test_scroll(data) {
        const dialog = openDialog(data.width, data.height)
        const list = dialog.currentItem
        const bar = findChild(dialog, "statusAdaptiveDialogContentScrollBar")
        tryCompare(list.verticalScrollBar, "visible", true)
        verify(!bar.visible)
        const pickerHeight = dialog.height
        mouseDrag(list, list.width / 2, list.height - 8, 0, 16 - list.height)
        tryVerify(() => list.atYEnd)
        tryCompare(list, "moving", false)
        mouseClick(list.itemAtIndex(list.count - 1))
        tryCompare(dialog, "currentIndex", 1)
        const title = findChild(dialog.currentItem, "customTitle")
        tryCompare(title.input.edit, "activeFocus", true)
        title.text = "Draft"
        waitForRendering(dialog.footer)
        mouseClick(dialog.footerLeftButtons.get(0))
        tryCompare(dialog, "height", pickerHeight)
        tryCompare(dialog, "currentIndex", 0)
        tryVerify(() => list.atYEnd)
        list.positionViewAtBeginning()
        waitForRendering(list)
        mouseClick(list.itemAtIndex(0))
        tryCompare(dialog, "currentIndex", 1)
        compare(title.text, "")
        tryVerify(() => dialog.height < pickerHeight)
        tryCompare(bar, "visible", false)
        dialog.close()
        tryCompare(submitted, "target", null)
        compare(submitted.count, 0)
    }

    function test_flow(data) {
        const dialog = openDialog(data.width, data.height)
        verify(!dialog.footer.visible)

        const list = dialog.currentItem
        tryCompare(list, "count", 7)
        mouseClick(list.itemAtIndex(0))
        tryCompare(dialog, "currentIndex", 1)
        verify(dialog.footer.visible)
        const target = findChild(dialog.currentItem, "linkTarget")
        tryCompare(target.input.edit, "activeFocus", true)
        verify(!dialog.footerRightButtons.get(0).enabled)
        target.text = "alice"
        tryCompare(dialog.footerRightButtons.get(0), "enabled", true)
        waitForRendering(dialog.footer)
        mouseClick(dialog.footerLeftButtons.get(0))
        tryCompare(dialog, "currentIndex", 0)
        verify(!dialog.footer.visible)

        const picker = dialog.currentItem
        waitForRendering(picker)
        tryVerify(() => !!picker.itemAtIndex(6))
        mouseClick(picker.itemAtIndex(6))
        tryCompare(dialog, "currentIndex", 1)
        const title = findChild(dialog.currentItem, "customTitle")
        const link = findChild(dialog.currentItem, "linkTarget")
        tryCompare(title.input.edit, "activeFocus", true)
        compare(link.text, "")

        if (data.tag === "sheet") {
            compare(dialog.width, data.width)
            tryCompare(dialog, "y", data.height - dialog.height)
        } else {
            compare(dialog.x, (data.width - dialog.width) / 2)
            tryCompare(dialog, "y", (data.height - dialog.height) / 2)
        }

        const add = dialog.footerRightButtons.get(0)
        title.text = "Example"
        link.text = "invalid"
        verify(!add.enabled)
        title.text = "Taken"
        link.text = "https://example.org"
        verify(!add.enabled)
        title.text = "Example"
        tryCompare(add, "enabled", true)
        waitForRendering(dialog.footer)
        mouseClick(add)
        compare(submitted.count, 1)
        compare(Array.from(submitted.signalArguments[0]),
                ["Example", "https://example.org", ProfileUtils.linkTextToType("Example"), "link"])
        tryCompare(submitted, "target", null)
    }
}
