import QtQuick
import QtTest

import AppLayouts.Browser.panels

Item {
    id: root

    width: 600
    height: 200

    Component {
        id: bannerComponent

        DefaultViewerBanner {
            width: 600
            typeName: "MP4 videos"
        }
    }

    Component {
        id: signalSpy
        SignalSpy {}
    }

    TestCase {
        name: "DefaultViewerBanner"
        when: windowShown

        function spy(target, signalName) {
            return createTemporaryObject(signalSpy, root, { target, signalName })
        }

        function test_saysHowToMakeStatusTheDefaultForTheType() {
            const banner = createTemporaryObject(bannerComponent, root)
            compare(findChild(banner, "defaultViewerText").text,
                    "To open MP4 videos in Status by default, Continue → select Status → tap Always")
        }

        function test_aConfirmationReplacesTheQuestionAndItsButtons() {
            const banner = createTemporaryObject(bannerComponent, root,
                                                 { confirmation: "Status is now the default app to open MP4 videos" })
            compare(findChild(banner, "defaultViewerText").text, "Status is now the default app to open MP4 videos")
            verify(!findChild(banner, "defaultViewerContinueButton").visible)
            banner.confirmation = ""
            verify(findChild(banner, "defaultViewerContinueButton").visible)
        }

        function test_eachButtonAsksForItsOwnAnswer_data() {
            return [
                { tag: "continue", button: "defaultViewerContinueButton", signalName: "continueRequested" },
                { tag: "later", button: "defaultViewerLaterButton", signalName: "laterRequested" },
                { tag: "never ask", button: "defaultViewerNeverAskButton", signalName: "neverAskRequested" },
            ]
        }

        function test_eachButtonAsksForItsOwnAnswer(data) {
            const banner = createTemporaryObject(bannerComponent, root)
            const spies = ["continueRequested", "laterRequested", "neverAskRequested"]
                .map(signalName => spy(banner, signalName))
            mouseClick(findChild(banner, data.button))
            for (const s of spies)
                compare(s.count, s.signalName === data.signalName ? 1 : 0)
        }

        function test_theButtonsKeepToTheRightUnderTheText() {
            const banner = createTemporaryObject(bannerComponent, root, { width: 360 })
            const text = findChild(banner, "defaultViewerText")
            const buttons = findChild(banner, "defaultViewerButtons")
            waitForRendering(banner)
            const right = buttons.mapToItem(banner, buttons.width, 0).x
            verify(right > banner.width - 20 && right <= banner.width)
            const label = findChild(banner, "defaultViewerContinueButton").contentItem
            verify(label.mapToItem(banner, 0, 0).y >= text.y + text.height)
        }

        function test_theButtonsFitAPhonesWidth() {
            const banner = createTemporaryObject(bannerComponent, root, { width: 320 })
            for (const name of ["defaultViewerNeverAskButton", "defaultViewerLaterButton",
                                "defaultViewerContinueButton"]) {
                const button = findChild(banner, name)
                const left = button.mapToItem(banner, 0, 0).x
                verify(left >= 0 && left + button.width <= banner.width, name)
            }
        }
    }
}
