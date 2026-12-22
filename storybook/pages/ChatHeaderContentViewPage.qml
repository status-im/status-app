import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Models
import Storybook

import utils

import AppLayouts.Chat.views
import AppLayouts.Chat.stores as ChatStores

SplitView {
    id: root
    orientation: Qt.Vertical

    Logs { id: logs }

    Pane {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        ChatHeaderContentView {
            Tracer {}

            id: view
            Binding on width {
                value: ctrlWidth.value
                when: ctrlWidth.value > ctrlWidth.from
            }

            anchors.centerIn: parent
            rootStore: ChatStores.RootStore {}
            chatContentModule: QtObject {
                function amIChatAdmin() {
                    return true
                }
                readonly property var chatDetails: QtObject {
                    readonly property string id: "foobar"
                    readonly property int position: 1
                    readonly property string name: ctrlTitle.text
                    readonly property string description: ctrlSubTitle.text
                    readonly property string emoji: ctrlEmoji.checked ? "💩" : ""
                    readonly property string color: "magenta"
                    readonly property string icon: ctrlIcon.checked ? ModelsData.icons.cryptPunks : ""
                    readonly property int type: ctrlType.currentValue
                    readonly property bool belongsToCommunity: type === Constants.chatType.communityChat
                    readonly property bool requiresPermissions: ctrlRequiresPermissions.checked
                    readonly property bool canPost: !ctrlLocked.checked
                    readonly property bool hideIfPermissionsNotMet: false
                    readonly property bool muted: ctrlMuted.checked
                }
                readonly property var usersModule: QtObject {
                    readonly property var model: QtObject {
                        readonly property int count: 42
                    }
                }
                readonly property var pinnedMessagesModel: QtObject {
                    readonly property int count: ctrlPinnedMessagesCount.value
                }
            }

            onToggleShowMembersRequested: showMembersButtonHighlighted = !showMembersButtonHighlighted
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 300
        SplitView.preferredHeight: 300

        logsView.logText: logs.logText

        ColumnLayout {
            anchors.fill: parent

            TextField {
                Layout.preferredWidth: 300
                id: ctrlTitle
                placeholderText: "Title"
                text: "welcome"
            }

            TextField {
                Layout.preferredWidth: 300
                id: ctrlSubTitle
                placeholderText: "Subtitle"
                text: "Welcome to our channel: https://status.app"
            }

            RowLayout {
                Label { text: "Width" }
                Slider {
                    id: ctrlWidth
                    from: 50
                    to: 600
                    value: 50
                }
                Label {
                    text: "(implicit)"
                    visible: ctrlWidth.value === ctrlWidth.from
                }
            }

            RowLayout {
                Label { text: "Type:" }
                ComboBox {
                    id: ctrlType
                    Layout.preferredWidth: 200
                    textRole: "text"
                    valueRole: "value"
                    displayText: currentText || ""
                    currentIndex: 3
                    model: [
                        { text: "Unknown", value: Constants.chatType.unknown },
                        { text: "One to one", value: Constants.chatType.oneToOne },
                        { text: "Group chat", value: Constants.chatType.privateGroupChat },
                        { text: "Community chat", value: Constants.chatType.communityChat }
                    ]
                }
                Switch {
                    id: ctrlRequiresPermissions
                    text: "Requires permissions"
                    enabled: ctrlType.currentValue === Constants.chatType.communityChat
                }
                Switch {
                    id: ctrlLocked
                    text: "Locked"
                    enabled: ctrlType.currentValue === Constants.chatType.communityChat
                }
            }

            RowLayout {
                Label { text: "Image" }
                RadioButton {
                    id: ctrlIcon
                    text: "Icon"
                    checked: true
                }
                RadioButton {
                    id: ctrlEmoji
                    text: "Emoji"
                }
                RadioButton {
                    id: ctrlNoImage
                    text: "None"
                }
            }

            RowLayout {
                Label { text: "Pinned messages:" }
                SpinBox {
                    id: ctrlPinnedMessagesCount
                    from: 0
                    to: 100
                    value: 3
                }
            }
            Switch {
                id: ctrlMuted
                text: "Muted"
            }
        }
    }
}

// category: Views
// status: good
