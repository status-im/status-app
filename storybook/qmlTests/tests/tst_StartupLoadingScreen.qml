import QtQuick
import QtTest

import StatusQ.Core.Theme

import shared.panels

Item {
    id: root

    width: 600
    height: 800

    Component {
        id: screenComponent

        StartupLoadingScreen {
            anchors.fill: parent
        }
    }

    TestCase {
        name: "StartupLoadingScreen"
        when: windowShown

        function createScreen() {
            const screen = createTemporaryObject(screenComponent, root)
            verify(!!screen)
            waitForRendering(screen)
            return screen
        }

        function cleanup() {
            root.Theme.style = Theme.Style.Light
            root.width = 600
        }

        function test_layout_data() {
            return [
                { tag: "desktop", width: 600 },
                { tag: "mobile", width: 360 }
            ]
        }

        function test_layout(data) {
            root.width = data.width
            const screen = createScreen()
            const logo = findChild(screen, "status-logo-mark-icon")
            const track = findChild(screen, "startupLoadingTrack")
            const tagline = findChild(screen, "startupLoadingTagline")

            compare(logo.status, Image.Ready)
            compare(logo.width, 100)
            compare(track.width, 220)
            compare(track.height, 3)
            compare(track.radius, 1.5)
            compare(tagline.font.pixelSize, 14)
            compare(tagline.lineHeight, 21)
            compare(tagline.font.weight, Font.Normal)

            const logoTop = logo.mapToItem(screen, 0, 0).y
            const trackTop = track.mapToItem(screen, 0, 0).y
            const taglineTop = tagline.mapToItem(screen, 0, 0).y
            compare(trackTop - (logoTop + logo.height), 32)
            compare(taglineTop - (trackTop + track.height), 28)

            for (const item of [logo, track, tagline])
                fuzzyCompare(item.mapToItem(screen, item.width / 2, 0).x, screen.width / 2, 1)
            fuzzyCompare((logoTop + taglineTop + tagline.height) / 2, screen.height / 2, 1)

            verify(tagline.width <= screen.width - 24)
            compare(tagline.lineCount, 2)
        }

        function test_colors_data() {
            return [
                { tag: "light", style: Theme.Style.Light, background: "#ffffff", content: "#09101c",
                  fill: "#4360df", track: "#e7eaee" },
                { tag: "dark", style: Theme.Style.Dark, background: "#2c2c2c", content: "#f5f6f8",
                  fill: "#dce0e5", track: "#35383d" }
            ]
        }

        function test_colors(data) {
            root.Theme.style = data.style
            const screen = createScreen()

            compare(screen.background.color.toString(), data.background)
            compare(findChild(screen, "status-logo-mark-icon").color.toString(), data.content)
            compare(findChild(screen, "startupLoadingTagline").color.toString(), data.content)
            compare(findChild(screen, "startupLoadingFill").color.toString(), data.fill)
            compare(findChild(screen, "startupLoadingTrack").color.toString(), data.track)
        }

        function test_fillsOnceAndStaysFull() {
            const screen = createScreen()
            const fill = findChild(screen, "startupLoadingFill")
            const animator = findChild(screen, "startupLoadingAnimator")

            compare(animator.duration, 5000)
            compare(animator.loops, 1)
            compare(animator.easing.type, Easing.Linear)
            compare(animator.running, true)

            tryCompare(animator, "running", false, 8000)
            // From the left to the right edge of the track
            const track = findChild(screen, "startupLoadingTrack")
            compare(fill.mapToItem(track, 0, 0).x, 0)
            compare(fill.width, track.width)

            wait(50)
            compare(animator.running, false)
            compare(fill.mapToItem(track, 0, 0).x, 0)
        }
    }
}
