import QtQuick

// The gesture that resizes the chat input: a vertical drag, reported as the
// distance and, on release, the speed. The input decides what they do to its
// height.
DragHandler {
    id: root

    signal dragStarted()
    // `offset` is the distance from where the drag started, positive upwards
    signal dragged(real offset)
    // `velocity` is the speed of the pointer when released, in pixels per
    // second, positive upwards
    signal dragFinished(real velocity)
    // The gesture was taken away, e.g. the input got disabled meanwhile
    signal dragCanceled()

    readonly property QtObject internal: QtObject {
        id: d

        property bool canceled: false
        property real startY: 0
        // Recent pointer positions, {time, y}, to tell the speed on release
        property var samples: []

        // Only the last moment of the gesture counts for its speed
        readonly property int velocityWindow: 100

        function addSample(y) {
            const now = Date.now()
            d.samples = d.samples.filter(s => now - s.time <= d.velocityWindow)
            d.samples.push({ time: now, y })
        }

        // A pointer that stopped before the release has no speed
        function releaseVelocity() {
            const now = Date.now()
            const recent = d.samples.filter(s => now - s.time <= d.velocityWindow)
            if (recent.length < 2)
                return 0
            const first = recent[0]
            const last = recent[recent.length - 1]
            const duration = last.time - first.time
            return duration > 0 ? (first.y - last.y) * 1000 / duration : 0
        }
    }

    // The input moves by changing its own height
    target: null
    xAxis.enabled: false

    onCanceled: d.canceled = true
    onActiveChanged: {
        if (root.active) {
            d.canceled = false
            // Scene coordinates: the input itself moves during the drag. Taken
            // on activation, so the drag threshold causes no jump.
            d.startY = root.centroid.scenePosition.y
            d.samples = []
            d.addSample(d.startY)
            root.dragStarted()
        } else if (d.canceled || !root.enabled || !root.parent?.enabled) {
            root.dragCanceled()
        } else {
            root.dragFinished(d.releaseVelocity())
        }
    }
    onCentroidChanged: {
        if (!root.active)
            return
        d.addSample(root.centroid.scenePosition.y)
        root.dragged(d.startY - root.centroid.scenePosition.y)
    }
}
