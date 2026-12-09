import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Components
import StatusQ.Controls

import utils

/// Whether the browser offers to open files other apps send to Status, and the
/// types Status opens by default, each with the way to stop that (Android).
ColumnLayout {
    id: root

    /// Whether the offer shows; the host keeps it.
    property bool suggested: true

    property var typesFn: () => SystemUtils.defaultViewerTypes()
    /// Stops Status opening files by default. Android keeps one choice for
    /// all the formats, so clearing one clears them all.
    property var resetFn: () => SystemUtils.resetDefaultViewer()

    /// The types Status opens by default, as the platform last said.
    property var types: []
    /// Their formats, each once (DefaultViewerTypes.key).
    readonly property var formats: DefaultViewerTypes.keys(types)

    signal suggestedToggled(bool suggested)

    function refresh() {
        types = typesFn() ?? []
    }

    function reset() {
        resetFn()
        refresh()
        d.awaitingReturn = true
    }

    /// The app is active again; only a return from the system screen a reset
    /// opened can have changed the types.
    function applicationActivated() {
        if (!d.awaitingReturn)
            return
        d.awaitingReturn = false
        refresh()
    }

    spacing: 0

    Component.onCompleted: refresh()
    onVisibleChanged: if (visible) refresh()

    QtObject {
        id: d
        property bool awaitingReturn: false
    }

    readonly property Connections appState: Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationActive)
                root.applicationActivated()
        }
    }

    StatusListItem {
        Layout.fillWidth: true
        leftPadding: 0
        bgColor: StatusColors.transparent
        title: qsTr("Suggest Status as the default app for files opened from outside Status")
        components: [
            StatusSwitch {
                id: suggestSwitch
                objectName: "suggestDefaultViewerSwitch"
                checked: root.suggested
                onToggled: root.suggestedToggled(checked)
            }
        ]
        onClicked: suggestSwitch.click()
    }

    StatusBaseText {
        objectName: "defaultViewerTypesHeader"
        Layout.fillWidth: true
        Layout.topMargin: Theme.padding
        visible: root.formats.length > 0
        wrapMode: Text.Wrap
        color: Theme.palette.baseColor1
        font.pixelSize: Theme.additionalTextSize
        text: qsTr("Status is the default app for")
    }

    Repeater {
        model: root.formats

        StatusListItem {
            required property string modelData

            objectName: "defaultViewerTypeItem"
            Layout.fillWidth: true
            leftPadding: 0
            bgColor: StatusColors.transparent
            sensor.enabled: false
            title: DefaultViewerTypes.name(modelData)
            components: [
                StatusFlatRoundButton {
                    objectName: "clearDefaultViewerButton"
                    width: 32
                    height: 32
                    type: StatusFlatRoundButton.Type.Tertiary
                    icon.name: "close"
                    Accessible.name: qsTr("Stop opening files with Status by default, for every format")
                    Accessible.onPressAction: root.reset()
                    onClicked: root.reset()
                }
            ]
        }
    }
}
