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

    activeFocusOnTab: true
    Keys.onSpacePressed: root.toggleRequested()
    Keys.onReturnPressed: root.toggleRequested()
    Keys.onEnterPressed: root.toggleRequested()

    Accessible.role: Accessible.Button
    Accessible.focusable: true
    Accessible.name: root.expanded ? qsTr("Collapse message input") : qsTr("Expand message input")
    Accessible.onPressAction: if (root.enabled) root.toggleRequested()

    Rectangle {
        anchors.centerIn: parent
        width: 32
        height: 5
        radius: height / 2
        color: root.activeFocus ? Theme.palette.primaryColor1 : Theme.palette.directColor1
        opacity: root.activeFocus ? 1 : hoverHandler.hovered || dragHandler.active ? 0.3 : 0.1
    }

    HoverHandler {
        id: hoverHandler
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        cursorShape: Qt.SizeVerCursor
    }

    TapHandler {
        onTapped: root.toggleRequested()
    }

    StatusChatInputDragHandler {
        id: dragHandler

        onDragStarted: root.dragStarted()
        onDragged: offset => root.dragged(offset)
        onDragFinished: velocity => root.dragFinished(velocity)
        onDragCanceled: root.dragCanceled()
    }
}
