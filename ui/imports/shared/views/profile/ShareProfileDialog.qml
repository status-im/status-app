import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Popups.Dialog

import utils
import shared.controls
import shared.popups
import shared.controls.chat

StatusDialog {
    id: root

    required property bool isCurrentUser
    required property string publicKey
    required property string qrCode
    required property string linkToProfile
    required property var emojiHash
    required property int colorId

    required property string displayName
    required property bool usesDefaultName
    required property string largeImage
    // Nothing but the code and the close button; fills the screen of a phone
    property bool qrCodeOnly: false

    readonly property bool landscape: !qrCodeOnly && parent && parent.width >= parent.height
    readonly property int preferredPortraitWidth: 500

    title: qrCodeOnly ? "" : isCurrentUser ? qsTr("Share profile to invite contacts") : qsTr("%1's profile").arg(displayName)

    header.visible: true
    showHeaderDivider: !qrCodeOnly
    footer: null

    width: landscape
           ? Math.max(0, Math.min(680, parent.width - 2 * (Theme.padding
                                      + Math.max(parent.SafeArea.margins.left, parent.SafeArea.margins.right))))
           : qrCodeOnly ? 360 : preferredPortraitWidth
    fullScreenSheet: qrCodeOnly

    topPadding: qrCodeOnly ? 0 : Theme.padding
    bottomPadding: qrCodeOnly ? Theme.defaultHalfPadding : landscape ? Theme.padding : Theme.xlPadding
    horizontalPadding: 0

    StatusScrollView {
        id: scrollView

        anchors.fill: parent
        contentWidth: availableWidth

        horizontalPadding: root.landscape ? padding : 0
        verticalPadding: root.landscape ? 0 : padding

        // Size the dialog from the desired content height. The QR tile can then
        // shrink to the actual viewport height when the dialog is capped.
        implicitHeight: topPadding + bottomPadding
                        + (root.landscape ? Math.max(layout.preferredQrSize, details.implicitHeight)
                                          : layout.preferredQrSize + layout.stackedDetailsHeight)

        GridLayout {
            id: layout

            readonly property real preferredPortraitMargin: scrollView.padding + (root.qrCodeOnly ? 0 : 40)
            readonly property real portraitSideMargin: Math.max(Theme.halfPadding,
                Math.min(preferredPortraitMargin, Math.floor((scrollView.availableWidth - emojiHashInput.implicitWidth) / 2)))
            readonly property real stackedDetailsHeight: root.qrCodeOnly ? 0 : details.implicitHeight + rowSpacing
            readonly property real preferredQrSize: Math.max(0, root.landscape
                ? Math.min(224, (width - columnSpacing) * 0.4, width - columnSpacing - emojiHashInput.implicitWidth)
                : (root.qrCodeOnly ? scrollView.availableWidth : Math.min(scrollView.availableWidth, root.preferredPortraitWidth))
                  - 2 * preferredPortraitMargin)
            readonly property int qrSize: Math.floor(Math.max(0, Math.min(preferredQrSize,
                scrollView.availableHeight - (root.landscape ? 0 : stackedDetailsHeight))))

            anchors.left: parent.left
            anchors.leftMargin: root.landscape ? 0 : portraitSideMargin
            anchors.right: parent.right
            anchors.rightMargin: anchors.leftMargin
            height: root.qrCodeOnly && root.bottomSheet ? Math.max(implicitHeight, scrollView.availableHeight) : implicitHeight
            columns: root.landscape ? 2 : 1
            columnSpacing: Theme.padding
            rowSpacing: Theme.halfPadding

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: layout.qrSize
                Layout.preferredHeight: layout.qrSize
                color: StatusColors.white

                Image {
                    objectName: "profileQRCodeImage"
                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    mipmap: true
                    smooth: false
                    source: root.qrCode

                    StatusUserImage {
                        objectName: "profileQRCodeUserImage"
                        anchors.centerIn: parent

                        name: root.displayName
                        usesDefaultName: root.usesDefaultName
                        image: root.largeImage
                        userColor: Utils.colorForColorId(Theme.palette, root.colorId)

                        interactive: false
                        imageWidth: root.qrCodeOnly ? Math.round(parent.width * 0.34)
                                                    : root.landscape ? Math.round(parent.width * 0.2) : 78
                        imageHeight: imageWidth
                    }

                    StatusMouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: qrContextMenu.popup()
                    }

                    ImageContextMenu {
                        id: qrContextMenu
                        imageSource: root.qrCode
                    }
                }
            }

            ColumnLayout {
                id: details

                Layout.fillWidth: true
                visible: !root.qrCodeOnly
                spacing: Theme.halfPadding

                StatusBaseText {
                    Layout.topMargin: root.landscape ? 0 : Theme.smallPadding
                    Layout.fillWidth: true
                    text: qsTr("Profile link")
                }

                StatusBaseInput {
                    id: profileLinkInput
                    readonly property string shareLinkText: root.isCurrentUser ? qsTr("Privacy first! Join me on Status for truly private and secure chats. Use my profile link to download Status and connect: %1").arg(root.linkToProfile)
                                                                               : qsTr("Connect with %1 on Status: %2").arg(root.displayName).arg(root.linkToProfile)

                    objectName: "profileLinkInput"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    leftPadding: Theme.padding
                    rightPadding: Theme.halfPadding
                    topPadding: 0
                    bottomPadding: 0
                    placeholder.rightPadding: Theme.halfPadding
                    placeholder.elide: Text.ElideMiddle
                    placeholderText: root.linkToProfile
                    placeholderTextColor: Theme.palette.directColor1
                    edit.readOnly: true
                    background.color: "transparent"
                    background.border.color: Theme.palette.baseColor2
                    rightComponent: SQUtils.Utils.isMobile ? shareButton : copyButton
                }

                Component {
                    id: shareButton
                    ShareButton {
                        textToShare: profileLinkInput.shareLinkText
                    }
                }

                Component {
                    id: copyButton
                    CopyButton {
                        textToCopy: profileLinkInput.shareLinkText
                        tooltipText: root.isCurrentUser ? qsTr("Copy invitation & link") : qsTr("Copy link")
                    }
                }

                StatusBaseText {
                    Layout.topMargin: Theme.halfPadding
                    Layout.fillWidth: true
                    text: qsTr("Emoji hash")
                }

                StatusBaseInput {
                    id: emojiHashInput

                    objectName: "emojiHashInput"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    leftPadding: Theme.padding
                    rightPadding: Theme.halfPadding
                    topPadding: 0
                    bottomPadding: 0
                    edit.readOnly: true
                    background.color: "transparent"
                    background.border.color: Theme.palette.baseColor2
                    leftComponent: EmojiHash {
                        objectName: "profileEmojiHash"
                        emojiHash: root.emojiHash
                        oneRow: true
                        // Below this width the full-size hash and copy button need more than the available row.
                        compact: !root.landscape && scrollView.width < 344
                    }
                    rightComponent: CopyButton {
                        objectName: "profileEmojiHashCopyButton"
                        textToCopy: emojiHash.join("")
                        tooltipText: qsTr("Copy emoji hash")
                    }
                }
            }
        }
    }
}
