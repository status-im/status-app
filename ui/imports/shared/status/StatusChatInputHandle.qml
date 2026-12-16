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
    signal dragFinished()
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

        // The input moves the handle by changing its own height
        target: null
        xAxis.enabled: false

        onCanceled: dragHandler.canceled = true
        onActiveChanged: {
            if (active) {
                canceled = false
                // Scene coordinates: the handle itself moves during the drag.
                // Taken on activation, so the drag threshold causes no jump.
                startY = centroid.scenePosition.y
                root.dragStarted()
            } else if (canceled || !root.enabled) {
                root.dragCanceled()
            } else {
                root.dragFinished()
            }
        }
        onCentroidChanged: {
            if (active)
                root.dragged(startY - centroid.scenePosition.y)
        }
    }
}
