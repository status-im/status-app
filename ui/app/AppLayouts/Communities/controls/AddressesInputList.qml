import QtQuick
import QtQuick.Controls

import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Utils
import StatusQ.Core.Theme

import utils


Control {
    id: root

    property alias model: listView.model
    readonly property alias count: listView.count

    readonly property bool hasPendingInput: listView.footerItem
                                            ? listView.footerItem.editor.text.trim().length > 0
                                            : false
    property int maximumTextInputHeight: 156

    property int maximumHeight: 405

    signal addAddressesRequested(var addresses)
    signal removeAddressRequested(int index)

    function forceInputFocus() {
        listView.footerItem.editor.edit.forceActiveFocus()
    }

    padding: 8
    rightPadding: 13
    clip: true

    QtObject {
        id: d

        readonly property int delegateHeight: 32
        readonly property int spacing: 8
        readonly property int scrollBarWidth: 4
        readonly property int scrollBarOffset: 5
    }

    background: Rectangle {
        radius: Theme.radius
        color: Theme.palette.statusListItem.backgroundColor
    }

    contentItem: StatusListView {
        id: listView

        readonly property int maximumHeight:
            root.maximumHeight - root.bottomPadding - root.topPadding

        clip: false
        // Keep keyboard focus in the footer when the first address row is added.
        currentIndex: -1

        verticalScrollBar {
            implicitWidth: d.scrollBarWidth + ScrollBar.vertical.padding * 2
            parent: listView.parent
            anchors {
                left: listView.right
                top: listView.top
                bottom: listView.bottom
                leftMargin: -verticalScrollBar.leftPadding + d.scrollBarOffset
            }
        }

        spacing: d.spacing
        implicitHeight: Math.min(contentHeight, maximumHeight)
        implicitWidth: root.availableWidth

        delegate: Rectangle {
            id: delegate

            radius: height / 2
            color: Theme.palette.directColor8

            width: ListView.view.width
            height: d.delegateHeight

            states: State {
                when: !model.valid

                PropertyChanges {
                    target: delegate

                    color: StatusColors.alphaColor(
                               Theme.palette.dangerColor1, 0.05)
                }

                PropertyChanges {
                    target: statusIcon

                    width: 21
                    height: 21
                    icon: "warning"
                    color: Theme.palette.dangerColor1
                }

                PropertyChanges {
                    target: addressText

                    color: Theme.palette.dangerColor1
                }
            }

            StatusIcon {
                id: statusIcon

                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.left
                anchors.horizontalCenterOffset: 18

                width: 16
                height: 16
                icon: "checkbox"
                color: Theme.palette.successColor1
            }

            StatusBaseText {
                id: addressText

                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: deleteIcon.left
                anchors.margins: 7
                anchors.leftMargin: 34

                color: Theme.palette.directColor1

                font.pixelSize: Theme.primaryTextFontSize
                font.weight: Font.Medium

                elide: Text.ElideMiddle
                text: model.address
            }

            StatusIcon {
                id: deleteIcon

                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 10

                width: 16
                height: 16

                icon: "delete"
                color: Theme.palette.directColor1

                StatusMouseArea {
                    objectName: "airdropRemoveAddressButton"

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        root.removeAddressRequested(model.index)
                    }
                }
            }
        }

        footer: Column {
            id: addressEntry

            property alias editor: input
            property bool hasError: false

            width: root.availableWidth
            spacing: 4

            function validate() {
                const accepted = []
                const invalid = []
                const entries = input.text.trim().split(/[\s+,]/)

                for (const entry of entries) {
                    if (!entry)
                        continue

                    if (Utils.isValidAddress(entry))
                        accepted.push(entry)
                    else
                        invalid.push(entry)
                }

                if (accepted.length > 0)
                    root.addAddressesRequested(accepted)

                if (accepted.length > 0 || invalid.length === 0) {
                    input.text = invalid.join("\n")
                    input.cursorPosition = input.text.length
                }

                validationTimer.stop()
                hasError = invalid.length > 0

                if (accepted.length > 0)
                    Qt.callLater(listView.positionViewAtEnd)
            }

            onHeightChanged: Qt.callLater(listView.positionViewAtEnd)

            Timer {
                id: validationTimer

                interval: 1000
                onTriggered: addressEntry.validate()
            }

            StatusBaseInput {
                id: input
                objectName: "airdropAddressesInput"

                showBackground: false
                maximumLength: 2000

                width: parent.width
                height: edit.implicitHeight + topPadding + bottomPadding

                leftPadding: 0
                rightPadding: 0
                topPadding: bottomPadding + (listView.count ? d.spacing : 0)
                bottomPadding: 5

                multiline: true
                edit.textFormat: TextEdit.PlainText

                placeholderText: root.count ? qsTr("Enter another ETH address")
                                            : qsTr("Example: 0x39cf...fbd2")
                verticalAlignment: Qt.AlignTop
                placeholder.verticalAlignment: Qt.AlignTop
                Accessible.description: errorLabel.visible ? errorLabel.text : ""

                onTextChanged: {
                    addressEntry.hasError = false

                    if (text.trim().length > 0)
                        validationTimer.restart()
                    else
                        validationTimer.stop()
                }

                Keys.onPressed: event => {
                    if (event.matches(StandardKey.Paste) && edit.canPaste) {
                        event.accepted = true
                        edit.paste()
                        addressEntry.validate()
                        return
                    }

                    if ((event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
                            || event.modifiers & Qt.ShiftModifier) {
                        event.accepted = false
                        return
                    }

                    event.accepted = true
                    addressEntry.validate()
                }
            }

            StatusBaseText {
                id: errorLabel
                objectName: "airdropAddressesError"

                visible: addressEntry.hasError
                width: parent.width
                wrapMode: Text.WordWrap
                color: Theme.palette.dangerColor1
                font.pixelSize: Theme.tertiaryTextFontSize
                text: qsTr("Correct or remove invalid ETH addresses.")
            }
        }
    }
}
