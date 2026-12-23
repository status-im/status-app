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

    Component {
        id: animationControllerComponent

        AnimationController {}
    }

    TestCase {
        name: "StatusMessageHighlight"
        when: windowShown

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
            const animation = findChild(message, "messageFoundAnimation")
            verify(!!animation, "Object exists")
            const highlight = findChild(message, "highlightRect")
            verify(!!highlight, "Object exists")
            const accent = findChild(message, "foundAccent")
            verify(!!accent, "Object exists")
            const controller = createTemporaryObject(animationControllerComponent, root,
                                                     { animation: animation })
            verify(!!controller, "Object exists")

            compare(accent.width, 4)
            compare(highlight.width, message.background.width)
            compare(highlight.color, message.Theme.palette.messageHighlightColor)
            compare(accent.color, message.Theme.palette.primaryColor1)

            const phases = animation.animations
            compare(phases.length, 5)
            compare(phases[0].animations[0].duration, 300)
            compare(phases[0].animations[1].duration, 300)
            compare(phases[1].duration, 400)
            compare(phases[2].duration, 300)
            compare(phases[3].duration, 2000)
            compare(phases[4].animations[0].duration, 1000)
            compare(phases[4].animations[1].duration, 1000)

            controller.progress = 0.0375
            fuzzyCompare(highlight.opacity, 0.5, 0.01)
            fuzzyCompare(accent.opacity, 0.5, 0.01)
            controller.progress = 0.075
            fuzzyCompare(highlight.opacity, 1, 0.01)
            fuzzyCompare(accent.opacity, 1, 0.01)
            controller.progress = 0.125
            fuzzyCompare(highlight.opacity, 0.675, 0.01)
            controller.progress = 0.175
            fuzzyCompare(highlight.opacity, 0.35, 0.01)
            fuzzyCompare(accent.opacity, 1, 0.01)
            controller.progress = 0.2125
            fuzzyCompare(highlight.opacity, 0.575, 0.01)
            controller.progress = 0.25
            fuzzyCompare(highlight.opacity, 0.8, 0.01)
            controller.progress = 0.75
            fuzzyCompare(highlight.opacity, 0.8, 0.01)
            fuzzyCompare(accent.opacity, 1, 0.01)
            controller.progress = 0.875
            fuzzyCompare(highlight.opacity, 0.4, 0.01)
            fuzzyCompare(accent.opacity, 0.5, 0.01)
            controller.progress = 1
            fuzzyCompare(highlight.opacity, 0, 0.01)
            fuzzyCompare(accent.opacity, 0, 0.01)
            compare(highlight.visible, false)
            compare(accent.visible, false)
        }

        function test_restartAndStop() {
            const message = createTemporaryObject(messageComponent, root)
            verify(!!message, "Component exists")
            const animation = findChild(message, "messageFoundAnimation")
            verify(!!animation, "Object exists")
            const highlight = findChild(message, "highlightRect")
            verify(!!highlight, "Object exists")
            const accent = findChild(message, "foundAccent")
            verify(!!accent, "Object exists")

            message.startMessageFoundAnimation()
            compare(animation.running, true)
            highlight.opacity = 0.8
            accent.opacity = 1
            message.startMessageFoundAnimation()
            compare(animation.running, true)
            compare(highlight.opacity, 0)
            compare(accent.opacity, 0)

            highlight.opacity = 0.8
            accent.opacity = 1
            message.stopMessageFoundAnimation()
            compare(animation.running, false)
            compare(highlight.opacity, 0)
            compare(accent.opacity, 0)
        }
    }
}
