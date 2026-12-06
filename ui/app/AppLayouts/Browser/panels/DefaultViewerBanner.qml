import QtQuick
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls

/// Asks whether files of a type should open in Status (see DefaultViewerOffer).
Rectangle {
    id: root

    /// The type, as DefaultViewerTypes names it.
    property string typeName: ""
    /// When set, the strip says this instead of asking, with no buttons.
    property string confirmation: ""

    signal continueRequested()
    signal laterRequested()
    signal neverAskRequested()

    implicitHeight: layout.implicitHeight + 2 * Theme.halfPadding
    color: Theme.palette.primaryColor3

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Theme.halfPadding
        anchors.leftMargin: Theme.padding
        spacing: Theme.halfPadding

        StatusBaseText {
            objectName: "defaultViewerText"
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font.pixelSize: Theme.additionalTextSize
            text: root.confirmation
                  || qsTr("To open %1 in Status by default, Continue → select Status → tap Always").arg(root.typeName)
        }

        RowLayout {
            visible: !root.confirmation
            Layout.alignment: Qt.AlignRight
            spacing: Theme.halfPadding

            StatusFlatButton {
                objectName: "defaultViewerNeverAskButton"
                size: StatusBaseButton.Size.Small
                text: qsTr("Never ask")
                onClicked: root.neverAskRequested()
            }

            StatusFlatButton {
                objectName: "defaultViewerLaterButton"
                size: StatusBaseButton.Size.Small
                text: qsTr("Later")
                onClicked: root.laterRequested()
            }

            StatusButton {
                objectName: "defaultViewerContinueButton"
                size: StatusBaseButton.Size.Small
                text: qsTr("Continue")
                onClicked: root.continueRequested()
            }
        }
    }
}
