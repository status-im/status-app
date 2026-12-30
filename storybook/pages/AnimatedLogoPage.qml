import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes

import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Theme

// Playground: ideas for an animated Status logo, e.g. as a busy indicator
SplitView {
    id: root

    // One half of the logo (status-logo-mark.svg), in the coordinates of the whole logo
    component LogoHalf: Shape {
        id: half

        property bool upper
        property color fillColor: "transparent"
        property color strokeColor: "transparent"
        property real strokeWidth: -1
        property real trimStart: 0
        property real trimEnd: 1

        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            scale: Qt.size(half.height / 12.7, half.height / 12.7)
            fillColor: half.fillColor
            strokeColor: half.strokeColor
            strokeWidth: half.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            trim.start: half.trimStart
            trim.end: half.trimEnd

            PathSvg {
                path: half.upper
                      ? "M2.2076,5.5953c0.228,-2.8552 2.2781,-5.37912 5.0548,-5.53786 1.7049,-0.09723 3.4078,0.94386 3.4998,2.63436 0.0746,1.3605 -0.7705,2.3533 -2.2395,2.7342 -0.347,0.091 -0.7026,0.1464 -1.0611,0.1654 -0.7806,0.044 -1.4153,-0.0236 -2.05,-0.0912 -0.634,-0.0675 -1.268,-0.135 -2.0476,-0.0914 -0.36,0.0183 -0.7172,0.0721 -1.0664,0.1608z"
                      : "M8.5994,7.1045c-0.228,2.8553 -2.2781,5.3792 -5.0548,5.5379 -1.7049,0.0973 -3.4078,-0.9438 -3.4998,-2.6343 -0.0713,-1.3605 0.7705,-2.3533 2.2395,-2.7336 0.347,-0.091 0.7026,-0.1464 1.061,-0.1653 0.7797,-0.044 1.4137,0.0233 2.0476,0.0907 0.6348,0.0674 1.2694,0.1348 2.0501,0.0905 0.36,-0.0183 0.7172,-0.0721 1.0664,-0.1607z"
            }
        }
    }

    // Common start and stop. A stopped logo settles to its resting pose instead of jumping to it;
    // an invisible one rests at once and animates nothing.
    component LogoVariant: Item {
        id: variant

        property real size
        property bool running: true
        property color color: "black"
        property real speed: 1

        property int baseDuration: 1600
        readonly property int loopDuration: baseDuration / speed

        // Set by the variants
        property Animation loop
        property Animation settle
        // Whether the loop goes on while the logo settles
        property bool loopWhileSettling: false
        // Whether the size is a parameter of the loop
        property bool restartOnResize: false
        property var rest: () => {}

        readonly property bool active: running && visible

        implicitHeight: size
        implicitWidth: size * 10.8 / 12.7

        function update() {
            if (!loop || !settle)
                return
            if (active) {
                // when still settling, the loop starts afterwards
                if (!settle.running)
                    loop.restart()
            } else if (visible && loop.running) {
                if (!loopWhileSettling)
                    loop.stop()
                settle.start()
            } else if (!visible) {
                settle.stop()
                loop.stop()
                rest()
            }
        }

        onActiveChanged: update()
        onVisibleChanged: update()
        Component.onCompleted: update()

        // Animators take their parameters when they start. Delayed, not to restart on every step
        // of a slider
        onLoopDurationChanged: restartTimer.restart()
        onSizeChanged: if (restartOnResize) restartTimer.restart()

        Timer {
            id: restartTimer
            interval: 200
            onTriggered: if (variant.active) variant.update()
        }

        Connections {
            target: variant.settle
            function onFinished() {
                variant.loop.stop()
                variant.rest()
                variant.update()
            }
        }
    }

    // The logo is point-symmetric: after half a turn it looks the same, so the loop has no seam
    component HalfTurn: LogoVariant {
        id: halfTurn

        rest: () => { turned.rotation = 0 }

        Item {
            id: turned

            // Turns around the centre of symmetry, which is at 5.4035 of 10.8. The parent can't
            // give the size: a layout rounds it to whole pixels, moving its centre off the logo's
            width: halfTurn.size * 2 * 5.4035 / 12.7
            height: halfTurn.size
            anchors.centerIn: parent
            anchors.alignWhenCentered: false

            LogoHalf { anchors.fill: parent; upper: true; fillColor: halfTurn.color }
            LogoHalf { anchors.fill: parent; fillColor: halfTurn.color }
        }

        loop: RotationAnimator {
            target: turned
            from: 0
            to: 180
            duration: halfTurn.loopDuration
            easing.type: Easing.InOutCubic
            loops: Animation.Infinite
        }
        settle: NumberAnimation {
            target: turned
            property: "rotation"
            to: 180
            duration: 300
            easing.type: Easing.OutCubic
        }
    }

    // SineCurve goes from 0 to 1 and back: there and back again in a single animator
    component PullApart: LogoVariant {
        id: pullApart

        readonly property real reachX: size * 0.11
        readonly property real reachY: size * 0.07

        restartOnResize: true

        rest: () => { upper.x = upper.y = lower.x = lower.y = 0 }

        LogoHalf { id: upper; width: parent.width; height: parent.height; upper: true; fillColor: pullApart.color }
        LogoHalf { id: lower; width: parent.width; height: parent.height; fillColor: pullApart.color }

        loop: ParallelAnimation {
            loops: Animation.Infinite
            XAnimator { target: upper; from: 0; to: pullApart.reachX; duration: pullApart.loopDuration; easing.type: Easing.SineCurve }
            YAnimator { target: upper; from: 0; to: -pullApart.reachY; duration: pullApart.loopDuration; easing.type: Easing.SineCurve }
            XAnimator { target: lower; from: 0; to: -pullApart.reachX; duration: pullApart.loopDuration; easing.type: Easing.SineCurve }
            YAnimator { target: lower; from: 0; to: pullApart.reachY; duration: pullApart.loopDuration; easing.type: Easing.SineCurve }
        }
        settle: NumberAnimation {
            targets: [upper, lower]
            properties: "x,y"
            to: 0
            duration: 250
            easing.type: Easing.OutCubic
        }
    }

    component Relay: LogoVariant {
        id: relay

        readonly property real dimmed: 0.2

        rest: () => { first.opacity = second.opacity = 1 }

        LogoHalf { id: first; anchors.fill: parent; upper: true; fillColor: relay.color }
        LogoHalf { id: second; anchors.fill: parent; fillColor: relay.color }

        loop: SequentialAnimation {
            OpacityAnimator { target: second; from: 1; to: relay.dimmed; duration: relay.loopDuration / 2; easing.type: Easing.InOutSine }
            ParallelAnimation {
                loops: Animation.Infinite
                OpacityAnimator { target: first; from: 1; to: relay.dimmed; duration: relay.loopDuration; easing.type: Easing.SineCurve }
                OpacityAnimator { target: second; from: relay.dimmed; to: 1; duration: relay.loopDuration; easing.type: Easing.SineCurve }
            }
        }
        settle: NumberAnimation {
            targets: [first, second]
            property: "opacity"
            to: 1
            duration: 250
        }
    }

    component ShaderLogo: LogoVariant {
        id: shaderLogo

        property alias shader: effect.fragmentShader

        loopWhileSettling: true
        rest: () => { effect.effect = 0 }

        StatusIcon {
            id: mask
            anchors.fill: parent
            visible: false
            icon: "status-logo-mark"
        }

        ShaderEffect {
            id: effect

            readonly property Item source: mask
            readonly property color color: shaderLogo.color
            readonly property real pixel: 1 / Math.max(1, height * Screen.devicePixelRatio)
            readonly property real dimmed: 0.25
            property real phase: 0
            property real effect: 0

            anchors.fill: parent
        }

        loop: ParallelAnimation {
            UniformAnimator { target: effect; uniform: "effect"; from: 0; to: 1; duration: 300 }
            UniformAnimator {
                target: effect
                uniform: "phase"
                from: 0
                to: 1
                duration: shaderLogo.loopDuration
                loops: Animation.Infinite
            }
        }
        settle: NumberAnimation {
            target: effect
            property: "effect"
            from: 1
            to: 0
            duration: 300
        }
    }

    component Wave: ShaderLogo {
        shader: "qrc:/storybook/shaders/logowave.frag.qsb"
    }

    component Fill: ShaderLogo {
        baseDuration: 2600
        shader: "qrc:/storybook/shaders/logofill.frag.qsb"
    }

    // The only one without a render thread counterpart: a path can't be trimmed by an animator
    component Outline: LogoVariant {
        id: outline

        property real drawn: 0
        property real erased: 0
        property real effect: 0

        baseDuration: 2400
        rest: () => { effect = 0; drawn = 0; erased = 0 }

        Repeater {
            model: [true, false]

            // Separate from the outline: trimming cuts the fill as well
            LogoHalf {
                required property bool modelData

                anchors.fill: parent
                upper: modelData
                fillColor: Qt.alpha(outline.color, 1 - 0.85 * outline.effect)
            }
        }
        Repeater {
            model: [true, false]

            LogoHalf {
                required property bool modelData

                anchors.fill: parent
                upper: modelData
                opacity: outline.effect
                strokeColor: outline.color
                strokeWidth: outline.effect > 0 && outline.drawn > outline.erased
                             ? Math.max(1, outline.size * 0.05) : -1
                trimStart: outline.erased
                trimEnd: outline.drawn
            }
        }

        loop: ParallelAnimation {
            NumberAnimation { target: outline; property: "effect"; from: 0; to: 1; duration: 300 }
            SequentialAnimation {
                loops: Animation.Infinite
                PropertyAction { target: outline; property: "erased"; value: 0 }
                NumberAnimation { target: outline; property: "drawn"; from: 0; to: 1; duration: outline.loopDuration / 2; easing.type: Easing.InOutSine }
                NumberAnimation { target: outline; property: "erased"; from: 0; to: 1; duration: outline.loopDuration / 2; easing.type: Easing.InOutSine }
            }
        }
        settle: NumberAnimation { target: outline; property: "effect"; to: 0; duration: 300 }
    }

    // For comparison: what the app uses now
    component CurrentSpinner: Item {
        property real size
        property bool running
        property color color
        property real speed

        implicitWidth: size
        implicitHeight: size

        StatusLoadingIndicator {
            anchors.fill: parent
            color: parent.color
            visible: parent.running
        }
    }

    Component { id: halfTurnComponent; HalfTurn {} }
    Component { id: pullApartComponent; PullApart {} }
    Component { id: relayComponent; Relay {} }
    Component { id: waveComponent; Wave {} }
    Component { id: fillComponent; Fill {} }
    Component { id: outlineComponent; Outline {} }
    Component { id: spinnerComponent; CurrentSpinner {} }

    component Preview: Loader {
        id: preview

        property real size
        property color color

        visible: ctrlVisible.checked
        onLoaded: {
            item.size = Qt.binding(() => preview.size)
            item.color = Qt.binding(() => preview.color)
            item.speed = Qt.binding(() => ctrlSpeed.value)
            item.running = Qt.binding(() => ctrlRunning.checked)
        }
    }

    component ThemedPreviews: Rectangle {
        id: themed

        property Component variant
        readonly property color logoColor: [Theme.palette.directColor1,
                                            Theme.palette.primaryColor1,
                                            Theme.palette.baseColor1][ctrlColor.currentIndex]

        implicitWidth: Math.max(140, ctrlSize.value * 1.3 + 24)
        implicitHeight: column.implicitHeight + 24
        color: Theme.palette.background

        ColumnLayout {
            id: column

            anchors.centerIn: parent
            spacing: 10

            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: ctrlSize.value * 1.3
                implicitHeight: ctrlSize.value * 1.3

                Preview {
                    anchors.centerIn: parent
                    sourceComponent: themed.variant
                    size: ctrlSize.value
                    color: themed.logoColor
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 16

                Repeater {
                    model: [16, 20, 24]

                    Preview {
                        required property int modelData

                        sourceComponent: themed.variant
                        size: modelData
                        color: themed.logoColor
                    }
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 6

                Preview {
                    sourceComponent: themed.variant
                    size: 16
                    color: themed.logoColor
                }
                StatusBaseText {
                    text: "Connecting…"
                    font.pixelSize: Theme.additionalTextSize
                }
            }
        }
    }

    component Card: Pane {
        id: card

        property string name
        property string description
        property bool renderThread: true
        property Component variant

        padding: 1
        background: Rectangle {
            color: "transparent"
            border.color: root.Theme.palette.baseColor2
        }

        contentItem: ColumnLayout {
            spacing: 0

            ColumnLayout {
                Layout.margins: 10
                // the previews decide on the width
                Layout.preferredWidth: 0
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Label {
                        Layout.fillWidth: true
                        text: card.name
                        font.bold: true
                    }
                    Label {
                        text: card.renderThread ? "survives a busy GUI" : "freezes"
                        font.pixelSize: 11
                        color: card.renderThread ? root.Theme.palette.successColor1
                                                 : root.Theme.palette.dangerColor1
                    }
                }
                Label {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    text: card.description
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
            }
            RowLayout {
                spacing: 0

                ThemedPreviews {
                    Theme.style: Theme.Style.Light
                    variant: card.variant
                }
                ThemedPreviews {
                    Theme.style: Theme.Style.Dark
                    variant: card.variant
                }
            }
        }
    }

    Flickable {
        id: flickable

        SplitView.fillWidth: true
        SplitView.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: flow.height + 24

        ScrollBar.vertical: ScrollBar {}

        Flow {
            id: flow

            x: 12
            y: 12
            width: flickable.width - 24
            spacing: 12

            Card {
                name: "Half turn"
                description: "The logo is point-symmetric, so half a turn ends where it began"
                variant: halfTurnComponent
            }
            Card {
                name: "Pull apart"
                description: "The two halves slide away from each other and back"
                variant: pullApartComponent
            }
            Card {
                name: "Relay"
                description: "The halves light up in turns; nothing moves"
                variant: relayComponent
            }
            Card {
                name: "Wave"
                description: "Light runs along the logo (shader)"
                variant: waveComponent
            }
            Card {
                name: "Fill"
                description: "A liquid fills the logo, then drains (shader)"
                variant: fillComponent
            }
            Card {
                name: "Outline"
                description: "The outline draws and erases itself"
                renderThread: false
                variant: outlineComponent
            }
            Card {
                name: "Current spinner"
                description: "StatusLoadingIndicator, for comparison (fixed speed)"
                variant: spinnerComponent
            }
        }
    }

    Pane {
        SplitView.preferredWidth: 260

        ColumnLayout {
            width: parent.width

            Label { text: "Size: %1 px".arg(ctrlSize.value) }
            Slider {
                id: ctrlSize
                Layout.fillWidth: true
                from: 16
                to: 240
                stepSize: 1
                value: 80
            }
            Label { text: "Speed: %1×".arg(ctrlSpeed.value.toFixed(2)) }
            Slider {
                id: ctrlSpeed
                Layout.fillWidth: true
                from: 0.25
                to: 3
                stepSize: 0.05
                value: 1
            }
            Label { text: "Color" }
            ComboBox {
                id: ctrlColor
                Layout.fillWidth: true
                model: ["Text", "Primary", "Muted"]
            }
            Switch {
                id: ctrlRunning
                text: "Running"
                checked: true
            }
            Switch {
                id: ctrlVisible
                text: "Visible"
                checked: true
            }
            Button {
                Layout.fillWidth: true
                text: "Block the GUI thread for 3 s"
                onClicked: {
                    const end = Date.now() + 3000
                    while (Date.now() < end) {}
                }
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.pixelSize: 11
                text: "While blocked, only what runs on the render thread keeps moving."
            }
        }
    }
}

// category: Components
// status: good
