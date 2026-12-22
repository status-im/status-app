import QtQuick
import QtTest

import StatusQ
import StatusQ.Core.Theme
import StatusQ.Components

Item {
    id: root

    width: 600
    height: 200

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance {
        theme: root.Theme
    }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance {
        theme: root.Theme
    }
    readonly property MessageHeaderServices headerServices: StatusMessageHeaderServices {
        theme: root.Theme
    }

    Component {
        id: messageComponent

        StatusMessage {
            width: 500
            height: 100
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            headerServices: root.headerServices
            disableHover: true
            overrideBackground: true
            overrideBackgroundColor: "#ffffff"
        }
    }

    TestCase {
        name: "StatusMessageHighlight"
        when: windowShown

        function pixel(image, item, x) {
            const scale = image.width / item.width
            return image.pixel(Math.floor(x * scale), Math.floor(item.height / 2 * scale))
        }

        function sampleAt(message, started, elapsed) {
            wait(Math.max(0, elapsed - (Date.now() - started)))
            const image = grabImage(message.background)
            return {
                background: pixel(image, message.background, 20),
                accent: pixel(image, message.background, 1),
                outsideAccent: pixel(image, message.background, 5)
            }
        }

        function test_doublePulseAndFade_data() {
            return [
                { tag: "light", style: Theme.Style.Light },
                { tag: "dark", style: Theme.Style.Dark }
            ]
        }

        function test_doublePulseAndFade(data) {
            const message = createTemporaryObject(messageComponent, root)
            verify(!!message, "Component exists")
            message.Theme.style = data.style
            const base = message.Theme.palette.background
            message.overrideBackgroundColor = base
            waitForRendering(message)

            const started = Date.now()
            message.startMessageFoundAnimation()
            const first = sampleAt(message, started, 280)
            const dip = sampleAt(message, started, 680)
            const second = sampleAt(message, started, 1100)
            const held = sampleAt(message, started, 2500)
            const fading = sampleAt(message, started, 3500)
            const finished = sampleAt(message, started, 4200)
            const strength = color => Math.abs(color.r - base.r)

            verify(strength(first.background) > strength(dip.background) + 0.05)
            verify(strength(second.background) > strength(dip.background) + 0.05)
            verify(strength(dip.background) > 0.02)
            verify(Math.abs(second.background.r - held.background.r) < 0.03)
            verify(strength(first.accent) > strength(first.background) + 0.1)
            verify(Math.abs(first.outsideAccent.r - first.background.r) < 0.03)
            verify(strength(fading.background) < strength(held.background))
            verify(strength(fading.background) > strength(finished.background))
            verify(strength(fading.accent) < strength(held.accent))
            verify(strength(fading.accent) > strength(finished.accent))
            fuzzyCompare(finished.background.r, base.r, 0.01)
            fuzzyCompare(finished.accent.r, base.r, 0.01)
        }

        function test_restartAndStop() {
            const message = createTemporaryObject(messageComponent, root)
            verify(!!message, "Component exists")
            waitForRendering(message)

            message.startMessageFoundAnimation()
            wait(2000)
            message.startMessageFoundAnimation()
            wait(2200)
            const replayed = grabImage(message.background)
            verify(pixel(replayed, message.background, 20).r < 0.95)
            verify(pixel(replayed, message.background, 1).r < 0.8)

            message.stopMessageFoundAnimation()
            waitForRendering(message)
            const stopped = grabImage(message.background)
            compare(pixel(stopped, message.background, 20).r, 1)
            compare(pixel(stopped, message.background, 1).r, 1)
        }
    }
}
