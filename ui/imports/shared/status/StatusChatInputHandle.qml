import QtQuick

import StatusQ.Core.Theme

// The bar on top of the chat input that expands and collapses it, by dragging
// it vertically or by a tap. It only reports the gestures: the input decides
// what they do to its height.
Item {
    id: root

    property bool expanded

    readonly property alias dragging: dragHandler.active

    signal toggleRequested()
    signal dragStarted()
    // `offset` is the distance from where the drag started, positive upwards
    signal dragged(real offset)
    // `velocity` is the speed of the pointer when released, in pixels per
    // second, positive upwards
    signal dragFinished(real velocity)
    // The gesture was taken away, e.g. the handle got disabled meanwhile
    signal dragCanceled()

    implicitHeight: 20

    Accessible.role: Accessible.Button
    Accessible.name: root.expanded ? qsTr("Collapse message input") : qsTr("Expand message input")
    Accessible.onPressAction: if (root.enabled) root.toggleRequested()

    Rectangle {
        anchors.centerIn: parent
        width: 32
        height: 5
        radius: height / 2
        color: Theme.palette.directColor1
        opacity: hoverHandler.hovered || dragHandler.active ? 0.3 : 0.1
    }

    HoverHandler {
        id: hoverHandler
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        cursorShape: Qt.SizeVerCursor
    }

    TapHandler {
        onTapped: root.toggleRequested()
    }

    DragHandler {
        id: dragHandler

        property bool canceled: false
        property real startY: 0
        // Recent pointer positions, {time, y}, to tell the speed on release
        property var samples: []

        // Only the last moment of the gesture counts for its speed
        readonly property int velocityWindow: 100

        // The input moves the handle by changing its own height
        target: null
        xAxis.enabled: false

        function addSample(y) {
            const now = Date.now()
            samples = samples.filter(s => now - s.time <= velocityWindow)
            samples.push({ time: now, y })
        }

        // A pointer that stopped before the release has no speed
        function releaseVelocity() {
            const now = Date.now()
            const recent = samples.filter(s => now - s.time <= velocityWindow)
            if (recent.length < 2)
                return 0
            const first = recent[0]
            const last = recent[recent.length - 1]
            const duration = last.time - first.time
            return duration > 0 ? (first.y - last.y) * 1000 / duration : 0
        }

        onCanceled: dragHandler.canceled = true
        onActiveChanged: {
            if (active) {
                canceled = false
                // Scene coordinates: the handle itself moves during the drag.
                // Taken on activation, so the drag threshold causes no jump.
                startY = centroid.scenePosition.y
                samples = []
                addSample(startY)
                root.dragStarted()
            } else if (canceled || !root.enabled) {
                root.dragCanceled()
            } else {
                root.dragFinished(releaseVelocity())
            }
        }
        onCentroidChanged: {
            if (!active)
                return
            addSample(centroid.scenePosition.y)
            root.dragged(startY - centroid.scenePosition.y)
        }
    }
}
