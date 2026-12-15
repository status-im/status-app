import QtQuick
import QtQuick.Controls

import StatusQ
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils

import SortFilterProxyModel

/**
  * One tab of the share picker: the recency-ranked destinations narrowed by
  * chat type, by the share selection (Selected tab) and by the search
  * phrase. Reads the selection to render ticks; emits toggleRequested for
  * the host to mutate it.
  */
Control {
    id: root

    required property var model
    required property ShareSelection selection

    property string selfChatId
    property int chatTypeFilter: -1
    property bool selectedOnly: false
    property string searchPhrase: ""
    property string emptyText: qsTr("No destinations found")

    readonly property alias count: listView.count

    signal toggleRequested(string destinationId)

    QtObject {
        id: d

        // Channel names are searched without their leading "#".
        readonly property string effectiveSearchPhrase: root.searchPhrase.startsWith("#")
            ? root.searchPhrase.substring(1) : root.searchPhrase
    }

    padding: Theme.halfPadding

    contentItem: StatusListView {
        id: listView
        objectName: "shareDestinationListView"

        clip: true
        spacing: Theme.halfPadding

        model: SortFilterProxyModel {
            sourceModel: root.model

            filters: [
                ValueFilter {
                    roleName: "chatType"
                    value: root.chatTypeFilter
                    enabled: root.chatTypeFilter !== -1
                },
                FastExpressionFilter {
                    enabled: root.selectedOnly
                    expression: !!root.selection
                                && root.selection.contains(root.selection.idFor(model.chatId, model.threadId))
                    expectedRoles: ["chatId", "threadId"]
                },
                AnyOf {
                    enabled: !!root.searchPhrase
                    SearchFilter { roleName: "name"; searchPhrase: d.effectiveSearchPhrase }
                    SearchFilter { roleName: "sectionName"; searchPhrase: d.effectiveSearchPhrase }
                }
            ]
        }

        delegate: ShareDestinationDelegate {
            required property var model

            readonly property string destinationId: root.selection?.idFor(chatId, threadId) ?? chatId
            objectName: "shareDestinationDelegate_" + destinationId
            width: ListView.view.width
            selfChatId: root.selfChatId
            threadId: model.threadId ?? ""
            parentChatName: model.parentChatName ?? ""
            communityThumbnail: model.communityThumbnail ?? ""
            checked: !!root.selection && root.selection.contains(destinationId)
            selectable: !root.selection || !root.selection.isFull
            onToggled: root.toggleRequested(destinationId)
        }

        StatusBaseText {
            objectName: "shareDestinationListEmptyText"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Theme.padding * 2
            visible: listView.count === 0
            text: root.selectedOnly && (!root.selection || root.selection.count === 0)
                  ? qsTr("Nothing selected yet") : root.emptyText
            font.pixelSize: Theme.additionalTextSize
            color: Theme.palette.baseColor1
        }
    }
}
