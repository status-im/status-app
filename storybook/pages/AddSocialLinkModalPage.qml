import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Storybook

import StatusQ.Core
import StatusQ.Core.Utils
import StatusQ.Controls

import AppLayouts.Profile.popups

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    ListModel {
        id: links

        ListElement { text: "__github"; url: "https://github.com/status-im" }
    }

    PopupBackground {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 400)
            spacing: 16

            StatusBaseText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Try the existing GitHub username status-im, or add a custom link twice to test duplicate validation. Links stay on this page only."
            }

            StatusButton {
                Layout.alignment: Qt.AlignHCenter
                text: "Add a link"
                onClicked: {
                    const dialog = dialogComponent.createObject(root, {
                        links: links,
                        logger: logs
                    }) as AddSocialLinkModal
                    dialog.open()
                }
            }
        }
    }

    LogsAndControlsPanel {
        SplitView.preferredHeight: 180
        logsView.logText: logs.logText

        StatusButton {
            text: "Reset added links"
            enabled: links.count > 1
            onClicked: {
                links.remove(1, links.count - 1)
                logs.logEvent("Reset to the initial GitHub link")
            }
        }
    }

    Component {
        id: dialogComponent

        AddSocialLinkModal {
            required property ListModel links
            required property Logs logger

            containsSocialLink: (text, url) => ModelUtils.contains(links, "text", text, Qt.CaseInsensitive)
                                              && ModelUtils.contains(links, "url", url, Qt.CaseInsensitive)
            onAddLinkRequested: (linkText, linkUrl, linkType, linkIcon) => {
                links.append({ text: linkText, url: linkUrl })
                logger.logEvent("addLinkRequested", ["text", "url", "type", "icon"], [linkText, linkUrl, linkType, linkIcon])
            }
            onClosed: logger.logEvent("Dialog closed")
        }
    }
}

// category: Popups
