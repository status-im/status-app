import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Popups.Dialog

import utils

Item {
    id: root
    width: d.desktopWindowWidth
    height: d.desktopWindowHeight

    Component {
        id: componentUnderTest
        StatusDialog {
            width: 400
            title: "Test dialog"
            standardButtons: Dialog.Ok
            contentItem: StatusBaseText {
                text: "Nothing to see here"
            }
        }
    }

    Component {
        id: customFooterComponent
        StatusDialog {
            width: 400
            title: "Custom footer"
            contentItem: StatusBaseText {
                text: "Nothing to see here"
            }
            footer: StatusDialogFooter {}
        }
    }

    Component {
        id: fractionalContentComponent
        StatusDialog {
            width: 401
            standardButtons: Dialog.Ok
            contentItem: Item {
                implicitWidth: 200.3
                implicitHeight: 100.3
            }
        }
    }

    QtObject {
        id: d
        readonly property int desktopWindowWidth: ThemeUtils.portraitBreakpoint.width + 100
        readonly property int desktopWindowHeight: ThemeUtils.portraitBreakpoint.height + 100
        readonly property int mobileWindowWidth: mobileWindowHeight / 2
        readonly property int mobileWindowHeight: ThemeUtils.portraitBreakpoint.height - 100
    }

    property StatusDialog controlUnderTest: null

    TestCase {
        name: "StatusDialog"
        when: windowShown

        function init() {
            controlUnderTest = createTemporaryObject(componentUnderTest, root)
        }

        function cleanup() {
            root.width = d.desktopWindowWidth
            root.height = d.desktopWindowHeight
        }

        function test_centered_on_desktop() {
            verify(!!controlUnderTest)
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)

            tryCompare(controlUnderTest, "width", 400) // popup width should stay the same
            verify(controlUnderTest.height > 0)

            tryVerify(() => controlUnderTest.x > 0) // popup not stuck in topleft corner
            tryVerify(() => controlUnderTest.y > 0)

            compare(controlUnderTest.bottomSheet, false) // not bottom sheet on desktop
        }

        function test_popupType_is_item() {
            compare(controlUnderTest.popupType, Popup.Item)
        }

        function test_nested_dialog_stays_item_and_centered() {
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)

            const nested = createTemporaryObject(componentUnderTest, root)
            verify(!!nested)
            nested.open()
            tryCompare(nested, "opened", true)

            compare(nested.popupType, Popup.Item)
            tryVerify(() => nested.x > 0)
            tryVerify(() => nested.y > 0)
            compare(nested.parent, nested.Overlay.overlay)
        }

        function test_geometry_on_whole_pixels_data() {
            return [
                { tag: "desktop", width: d.desktopWindowWidth, height: d.desktopWindowHeight, bottomSheet: false },
                { tag: "desktop odd", width: d.desktopWindowWidth + 1, height: d.desktopWindowHeight + 1, bottomSheet: false },
                { tag: "bottom sheet", width: d.mobileWindowWidth, height: d.mobileWindowHeight, bottomSheet: true },
            ]
        }

        function test_geometry_on_whole_pixels(data) {
            root.width = data.width
            root.height = data.height

            const dialog = createTemporaryObject(fractionalContentComponent, root)
            dialog.open()
            tryCompare(dialog, "opened", true)
            compare(dialog.bottomSheet, data.bottomSheet)
            verify(dialog.implicitHeight % 1 !== 0)

            tryVerify(() => Number.isInteger(dialog.x), 1000, `x: ${dialog.x}`)
            tryVerify(() => Number.isInteger(dialog.y), 1000, `y: ${dialog.y}`)
            tryVerify(() => Number.isInteger(dialog.height), 1000, `height: ${dialog.height}`)
        }

        function test_bottomSheet_on_mobile() {
            root.width = d.mobileWindowWidth
            root.height = d.mobileWindowHeight

            verify(!!controlUnderTest)
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)

            tryCompare(controlUnderTest, "width", root.width) // popup width should match the window width
            verify(controlUnderTest.height > 0)

            compare(controlUnderTest.bottomSheet, true) // bottom sheet on mobile
        }

        // The overlay's safe area carries the system bars and the keyboard
        function test_centered_dialog_stays_inside_the_safe_area() {
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)
            const overlay = controlUnderTest.parent
            overlay.SafeArea.additionalMargins.top = 40
            overlay.SafeArea.additionalMargins.bottom = 300

            compare(controlUnderTest.bottomSheet, false)
            tryVerify(() => controlUnderTest.y >= 40)
            tryVerify(() => controlUnderTest.y + controlUnderTest.height <= root.height - 300)
            compare(controlUnderTest.footer.bottomPadding, controlUnderTest.padding)

            overlay.SafeArea.additionalMargins.top = 0
            overlay.SafeArea.additionalMargins.bottom = 0
        }

        function test_bottomSheet_footer_clears_the_bottom_inset() {
            root.width = d.mobileWindowWidth
            root.height = d.mobileWindowHeight
            controlUnderTest.open()
            tryCompare(controlUnderTest, "opened", true)
            const overlay = controlUnderTest.parent
            overlay.SafeArea.additionalMargins.bottom = 30

            compare(controlUnderTest.bottomSheet, true)
            tryCompare(controlUnderTest.footer, "bottomPadding", controlUnderTest.padding + 30)

            overlay.SafeArea.additionalMargins.bottom = 0
        }

        // A custom footer reads the inset from the dialog, which only overlaps it as a bottom sheet
        function test_custom_footer_follows_the_dialog_placement_data() {
            return [
                { tag: "centered", mobile: false, inset: 0 },
                { tag: "bottom sheet", mobile: true, inset: 30 }
            ]
        }

        function test_custom_footer_follows_the_dialog_placement(data) {
            if (data.mobile) {
                root.width = d.mobileWindowWidth
                root.height = d.mobileWindowHeight
            }
            const dialog = createTemporaryObject(customFooterComponent, root)
            dialog.open()
            tryCompare(dialog, "opened", true)
            const overlay = dialog.parent
            overlay.SafeArea.additionalMargins.bottom = 30

            compare(dialog.bottomSheet, data.mobile)
            tryCompare(dialog.footer, "bottomPadding", dialog.footer.padding + data.inset)

            overlay.SafeArea.additionalMargins.bottom = 0
        }
    }
}
