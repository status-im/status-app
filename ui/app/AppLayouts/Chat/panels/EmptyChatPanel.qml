import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils

import utils

StatusScrollView {
    id: root

    signal inviteToStatusRequested()
    signal connectOrFindRequested()
    signal supportBotChatRequested()
    signal selfNotesRequested()
    signal termsOfUseRequested()
    signal privacyPolicyRequested()

    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight
    contentWidth: availableWidth
    contentHeight: content.height
    padding: 0

    Theme.padding: Theme.defaultPadding

    QtObject {
        id: d

        readonly property int logoSize: 110
        readonly property int logoMinSize: 56
        readonly property int contentMaxWidth: 328
    }

    ColumnLayout {
        id: content

        width: root.availableWidth
        height: Math.max(root.availableHeight, implicitHeight - d.logoSize + d.logoMinSize)
        spacing: 0

        Item {
            id: logo
            objectName: "emptyChatPanelImage"

            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Theme.halfPadding
            Layout.preferredWidth: d.logoSize
            Layout.preferredHeight: d.logoSize
            Layout.minimumHeight: d.logoMinSize
            Layout.fillHeight: true
            Layout.maximumHeight: d.logoSize

            StatusIcon {
                anchors.centerIn: parent
                height: logo.height
                width: height
                icon: "status-mark"
                color: Theme.palette.directColor1
            }
        }

        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.maximumWidth: d.contentMaxWidth
            Layout.leftMargin: Theme.padding
            Layout.rightMargin: Theme.padding
            Layout.topMargin: 4

            spacing: Theme.halfPadding

            StatusBaseText {
                objectName: "headlineText"
                Layout.fillWidth: true
                text: qsTr("Start your\nprivate chat on Status")
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSize(27)
                font.weight: Font.DemiBold
                lineHeightMode: Text.FixedHeight
                lineHeight: 32
                wrapMode: Text.Wrap
            }

            StatusBaseText {
                objectName: "subtitleText"
                Layout.fillWidth: true
                text: qsTr("End-to-end encrypted. On a decentralised messaging network run by its users. No ads, no tracking, no data collection")
                horizontalAlignment: Text.AlignHCenter
                color: Theme.palette.secondaryText
                font.pixelSize: Theme.primaryTextFontSize
                lineHeightMode: Text.FixedHeight
                lineHeight: 22
                wrapMode: Text.Wrap
            }

            LandingTile {
                objectName: "inviteToStatusTile"
                Layout.topMargin: Theme.padding - 4 // Figma says 24px, but request for non-standard padding is coming from here https://github.com/status-im/status-app/pull/23782#issuecomment-8001233018
                tinted: true
                icon.name: "add-contact"
                text: qsTr("Invite to Status")
                subTitle: qsTr("Invite people to join you on Status")
                onClicked: root.inviteToStatusRequested()
            }

            LandingTile {
                objectName: "connectOrFindTile"
                tinted: true
                icon.name: "search"
                text: qsTr("Connect or find user")
                subTitle: qsTr("Connect to or find a user already on Status")
                onClicked: root.connectOrFindRequested()
            }

            LandingTile {
                objectName: "chatToBotTile"
                Layout.topMargin: Theme.padding - 4 // Figma says 24px, but request for non-standard padding is coming from here https://github.com/status-im/status-app/pull/23782#issuecomment-8001233018
                icon.name: "status-flat"
                text: qsTr("Chat to Status team bot")
                subTitle: qsTr("Get welcome messages, tips, or share feedback")
                onClicked: root.supportBotChatRequested()
            }

            LandingTile {
                objectName: "selfNotesTile"
                icon.name: "file"
                text: qsTr("Start self-notes")
                subTitle: qsTr("A space for your notes, links, ideas, synced across devices")
                onClicked: root.selfNotesRequested()
            }
        }

        Item {
            Layout.fillHeight: true
        }

        StatusBaseText {
            objectName: "termsText"
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: d.contentMaxWidth
            Layout.leftMargin: Theme.padding
            Layout.rightMargin: Theme.padding
            Layout.topMargin: Theme.halfPadding
            Layout.bottomMargin: Theme.padding
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            //: Keep the <b> and <br> tags; %1 and %2 are links
            text: qsTr("By proceeding you accept <b>Status</b><br>%1 and %2")
                .arg(Utils.getStyledLink(qsTr("Terms of Use"), "#terms", hoveredLink, Theme.palette.primaryColor1, Theme.palette.primaryColor1, false))
                .arg(Utils.getStyledLink(qsTr("Privacy Policy"), "#privacy", hoveredLink, Theme.palette.primaryColor1, Theme.palette.primaryColor1, false))
            font.pixelSize: Theme.primaryTextFontSize
            lineHeightMode: Text.FixedHeight
            lineHeight: 22
            color: Theme.palette.secondaryText
            textFormat: Text.RichText
            onLinkActivated: (link) => {
                if (link === "#terms")
                    root.termsOfUseRequested()
                else if (link === "#privacy")
                    root.privacyPolicyRequested()
            }

            HoverHandler {
                cursorShape: hovered && parent.hoveredLink ? Qt.PointingHandCursor : undefined
            }
        }
    }

    component LandingTile: AbstractButton {
        id: tile

        property string subTitle
        property bool tinted: false

        Layout.fillWidth: true

        implicitWidth: implicitContentWidth + leftPadding + rightPadding
        implicitHeight: Math.max(70, implicitContentHeight + topPadding + bottomPadding)
        padding: Theme.halfPadding
        spacing: Theme.halfPadding
        // A touch leaves the hover shade on once a dialog opens over the tile
        hoverEnabled: !SQUtils.Utils.isMobile

        Accessible.role: Accessible.Button
        Accessible.name: tile.text
        Accessible.description: tile.subTitle

        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) tile.click() }
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) tile.click() }

        background: Rectangle {
            id: tileBackground

            radius: Theme.radius * 2
            color: tile.tinted ? Theme.palette.desktopBlue10 : Theme.palette.background
            border.width: tile.visualFocus ? 2 : tile.tinted ? 0 : 1
            border.color: tile.visualFocus ? Theme.palette.primaryColor1 : Theme.palette.baseColor2

            Rectangle {
                anchors.fill: tileBackground
                anchors.margins: tileBackground.border.width
                radius: tileBackground.radius - tileBackground.border.width
                color: tile.down ? Theme.palette.directColor7 : Theme.palette.directColor8
                visible: tile.down || tile.hovered
            }

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
        }

        contentItem: RowLayout {
            spacing: tile.spacing

            Rectangle {
                objectName: "iconBox"
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Theme.radius
                color: tile.tinted ? "transparent" : Theme.palette.desktopBlue10

                StatusIcon {
                    anchors.centerIn: parent
                    icon: tile.icon.name
                    color: Theme.palette.primaryColor1
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StatusBaseText {
                    Layout.fillWidth: true
                    text: tile.text
                    font.pixelSize: Theme.primaryTextFontSize
                    font.weight: Font.Medium
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 18
                    wrapMode: Text.Wrap
                }

                StatusBaseText {
                    Layout.fillWidth: true
                    text: tile.subTitle
                    color: Theme.palette.secondaryText
                    font.pixelSize: Theme.primaryTextFontSize
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 18
                    wrapMode: Text.Wrap
                }
            }

            StatusIcon {
                icon: "next"
                color: Theme.palette.primaryColor1
            }
        }
    }
}
