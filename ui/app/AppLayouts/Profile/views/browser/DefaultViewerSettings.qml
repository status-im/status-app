import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Components
import StatusQ.Controls

import shared.panels
import shared.popups
import utils

/// Whether the browser offers to open files other apps send to Status, and the
/// types Status opens by default, each with the way to stop that (Android).
ColumnLayout {
    id: root

    /// Whether the offer shows; the host keeps it.
    property bool suggested: true

    property var typesFn: () => SystemUtils.defaultViewerTypes()
    /// Stops Status opening files by default, for every format at once:
    /// Android clears an app's defaults only all together.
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

    // The formats as one group: the button in its header stops them all.
    Rectangle {
        objectName: "defaultViewerTypesCard"
        Layout.fillWidth: true
        // Ends where the switch above does.
        Layout.rightMargin: Theme.padding
        Layout.topMargin: Theme.padding
        Layout.preferredHeight: card.implicitHeight
        visible: root.formats.length > 0
        radius: Theme.radius
        border.width: 1
        border.color: Theme.palette.directColor8
        color: StatusColors.transparent

        ColumnLayout {
            id: card

            width: parent.width
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.padding
                Layout.rightMargin: Theme.halfPadding
                Layout.topMargin: Theme.halfPadding
                Layout.bottomMargin: Theme.halfPadding

                StatusBaseText {
                    objectName: "defaultViewerTypesHeader"
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Theme.palette.baseColor1
                    font.pixelSize: Theme.additionalTextSize
                    text: qsTr("Status is the default app for")
                }

                StatusFlatRoundButton {
                    objectName: "clearDefaultViewerButton"
                    width: 32
                    height: 32
                    type: StatusFlatRoundButton.Type.Tertiary
                    icon.name: "close"
                    tooltip.text: Accessible.name
                    Accessible.name: qsTr("Stop opening all these files with Status")
                    Accessible.onPressAction: confirmResetDialog.open()
                    onClicked: confirmResetDialog.open()
                }
            }

            Separator {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.palette.baseColor2
            }

            Repeater {
                model: root.formats

                StatusBaseText {
                    required property string modelData

                    objectName: "defaultViewerTypeItem"
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.padding
                    Layout.rightMargin: Theme.padding
                    Layout.topMargin: Theme.halfPadding
                    Layout.bottomMargin: Theme.halfPadding
                    wrapMode: Text.Wrap
                    readonly property string title: text
                    text: DefaultViewerTypes.name(modelData)
                }
            }

            Item {
                Layout.preferredHeight: Theme.halfPadding
            }
        }
    }

    // Android cannot keep some of the formats, so the user confirms losing all of them.
    ConfirmationDialog {
        id: confirmResetDialog

        objectName: "confirmDefaultViewerResetDialog"
        confirmButtonObjectName: "confirmDefaultViewerResetButton"
        showCancelButton: true
        cancelBtnType: ""
        headerSettings.title: qsTr("Stop opening files in Status by default?")
        confirmationText: qsTr("Status will no longer open %1 by default. You can set them again the next time you open a file.")
                          .arg(root.formats.map(format => DefaultViewerTypes.name(format)).join(", "))
        confirmButtonLabel: qsTr("Remove")
        onConfirmButtonClicked: {
            close()
            root.reset()
        }
        onCancelButtonClicked: close()
    }

    StatusBaseText {
        objectName: "defaultViewerResetNote"
        Layout.fillWidth: true
        Layout.topMargin: Theme.halfPadding
        visible: root.formats.length > 0
        wrapMode: Text.Wrap
        color: Theme.palette.baseColor1
        font.pixelSize: Theme.additionalTextSize
        text: qsTr("Android stops Status opening all of them at once.")
    }
}
