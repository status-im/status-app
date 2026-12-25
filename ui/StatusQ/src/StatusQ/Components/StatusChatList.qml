import QtQuick
import QtQuick.Layouts

import SortFilterProxyModel

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils
import StatusQ.Components
import StatusQ.Controls

Item {
    id: root

    property string selfChatId

    implicitWidth: 288

    // Rows have fixed heights so the (virtualized) list never needs to build
    // a delegate to know its geometry. Must match the implicit heights of
    // StatusChatListItem (40 + 2*verticalPadding) and
    // StatusChatListCategoryItem (34).
    readonly property int chatRowHeight: 48
    readonly property int categoryRowHeight: 34

    // Space reserved at the right edge for the overlaid scrollbar so it
    // never covers row controls — the padding the hosts' outer ScrollView
    // used to reserve, now owned by the list itself.
    readonly property int scrollBarWidth: Math.max(Theme.halfPadding, 8)
    readonly property int scrollBarSpacing: 2 // gap between rows and the scrollbar

    property string categoryId: ""
    property var model: null
    property bool draggableItems: false
    property bool highlightItem: true
    property bool showCategoryActionButtons: false
    property bool showThreads: true
    property bool ignoreCategoryCollapse: false
    property bool isMobile: Utils.isMobile

    property alias statusChatListItems: statusChatListItems
    property alias footer: statusChatListItems.footer

    property alias popupMenu: popupMenuSlot.sourceComponent
    // Falls back to popupMenu when no thread-specific menu is provided.
    property alias threadPopupMenu: threadPopupMenuSlot.sourceComponent
    property alias categoryPopupMenu: categoryPopupMenuSlot.sourceComponent

    signal chatItemSelected(string categoryId, string id)
    signal chatItemClicked(string id)
    signal chatItemUnmuted(string id)
    signal categoryReordered(string categoryId, int to)
    signal chatItemReordered(string categoryId, string chatId, int to)
    signal categoryAddButtonClicked(string id)
    signal toggleCollapsedCommunityCategory(string categoryId, bool collapsed)
    signal toggleCollapsedThreads(string chatId, bool collapsed)

    Binding {
        target: statusChatListItems.verticalScrollBar
        property: "implicitWidth"
        value: root.scrollBarWidth
    }

    StatusListView {
        id: statusChatListItems
        width: parent.width
        height: parent.height
        objectName: "chatListItems"
        // Rows hidden by their collapsed category (model-computed "hidden"
        // role) are filtered out entirely — a zero-height delegate would
        // still be instantiated by the ListView. The "hidden" role is part
        // of the model contract: rows without it are filtered out too.
        model: SortFilterProxyModel {
            sourceModel: root.model
            filters: [
                ValueFilter {
                    roleName: "hidden"
                    value: false
                    enabled: !root.ignoreCategoryCollapse
                },
                ValueFilter {
                    roleName: "isThread"
                    value: false
                    enabled: !root.showThreads
                }
            ]
        }
        spacing: 0
        // content stops before the overlaid scrollbar; delegates and footer
        // size to availableWidth
        rightMargin: root.scrollBarWidth + root.scrollBarSpacing
        // only interactive when there is something to scroll — an interactive
        // Flickable consumes clicks on its empty area, which must fall
        // through to the hosts' empty-area handlers
        interactive: contentHeight > height

        delegate: DropArea {
            id: chatListDelegate
            objectName: model.name
            width: ListView.view.availableWidth
            height: isCategory ? root.categoryRowHeight : root.chatRowHeight
            keys: ["x-status-draggable-chat-list-item-and-categories"]

            readonly property int visualIndex: index
            readonly property string chatId: model.itemId
            readonly property string categoryId: model.categoryId
            readonly property int position: model.position // needed for the DnD
            readonly property int categoryPosition: model.categoryPosition // needed for the DnD
            readonly property bool isThread: model.isThread ?? false
            readonly property bool isCategory: model.isCategory
            readonly property Item item: isCategory ? draggableItem.actions[0] : draggableItem.actions[1]

            onEntered: function(drag) {
                drag.accept();
                statusChatListCategoryItem.highlighted = true;
                statusChatListItem.highlighted = true;
            }
            onExited: {
                statusChatListCategoryItem.highlighted = false;
                statusChatListItem.highlighted = false;
            }

            onDropped: function(drop) {
                statusChatListCategoryItem.highlighted = false;
                statusChatListItem.highlighted = false;
                if (drop.source.visualIndex === chatListDelegate.visualIndex)
                    return;
                // read from the drag source and this delegate — itemAtIndex
                // is nullable in a virtualized list
                if (drop.source.isCategory) {
                    root.categoryReordered(drop.source.categoryId,
                                           chatListDelegate.categoryPosition);
                } else {
                    root.chatItemReordered(chatListDelegate.categoryId,
                                           drop.source.chatId,
                                           chatListDelegate.position);
                }
            }

            StatusDraggableListItem {
                readonly property bool isCategory: model.isCategory
                readonly property string chatId: chatListDelegate.chatId
                readonly property string categoryId: chatListDelegate.categoryId

                id: draggableItem
                width: chatListDelegate.width
                // bound to the delegate by id: the item reparents to the
                // ListView while dragged, so parent.* would inflate it
                height: chatListDelegate.height
                dragParent: root.draggableItems ? statusChatListItems : null
                visualIndex: chatListDelegate.visualIndex
                draggable: root.draggableItems && statusChatListItems.count > 1 && !chatListDelegate.isThread
                horizontalPadding: 0
                verticalPadding: 0
                icon.width: 0
                icon.height: 0
                spacing: 0
                topInset: 0
                bottomInset: 0

                showDragHandle: root.isMobile
                dragByHandleOnly: root.isMobile
                drawBackgroundBorder: false

                Drag.keys: chatListDelegate.keys

                onClicked: mouse => {
                    if (draggableItem.isCategory) {
                        statusChatListCategoryItem.clicked(mouse);
                    } else if (mouse.button !== Qt.LeftButton ||
                               !statusChatListItem.threadToggleContains(draggableItem, mouse.x, mouse.y)) {
                        statusChatListItem.clicked(mouse);
                    }
                }

                actions: [
                    StatusChatListCategoryItem {
                        id: statusChatListCategoryItem
                        objectName: "categoryItem"
                        Layout.fillWidth: true
                        visible: draggableItem.isCategory

                        function setupPopup() {
                            categoryPopupMenuSlot.active = true
                            categoryPopupMenuSlot.item.categoryItem = model
                        }
                        Connections {
                            enabled: categoryPopupMenuSlot.active && statusChatListCategoryItem.highlighted
                            target: categoryPopupMenuSlot.item
                            function onClosed() {
                                statusChatListCategoryItem.highlighted = false
                                statusChatListCategoryItem.menuButton.highlighted = false
                            }
                        }
                        text: model.name
                        opened: model.categoryOpened
                        highlighted: draggableItem.dragActive
                        showAddButton: root.showCategoryActionButtons
                        showMenuButton: !!root.popupMenu
                        hasUnreadMessages: model.hasUnreadMessages
                        muted: model.muted
                        cursorShape: draggableItem.dragActive ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton && !!root.categoryPopupMenu) {
                                statusChatListCategoryItem.setupPopup()
                                highlighted = true;
                                categoryPopupMenuSlot.item.popup()
                            } else if (mouse.button === Qt.LeftButton) {
                                // We pass the value for collapsed that we want
                                // So if opened == true, we want opened == false -> we pass collapsed = true
                                root.toggleCollapsedCommunityCategory(model.categoryId, statusChatListCategoryItem.opened)
                            }
                        }
                        onToggleButtonClicked: {
                            root.toggleCollapsedCommunityCategory(model.categoryId, statusChatListCategoryItem.opened)
                        }
                        onMenuButtonClicked: {
                            statusChatListCategoryItem.setupPopup()
                            highlighted = true
                            menuButton.highlighted = true
                            categoryPopupMenuSlot.item.popup()
                        }
                        onAddButtonClicked: {
                            root.categoryAddButtonClicked(model.categoryId)
                        }
                    },
                    StatusChatListItem {
                        id: statusChatListItem

                        readonly property bool isContactIcon: type === StatusChatListItem.Type.OneToOneChat && (model.usesDefaultName ?? false)
                        readonly property int iconWidth: 24
                        readonly property int iconHeight: 24

                        objectName: model.name
                        Layout.fillWidth: true
                        height: visible ? implicitHeight : 0
                        visible: !draggableItem.isCategory
                        chatId: model.itemId
                        categoryId: model.categoryId
                        isThread: model.isThread ?? false
                        showThreadToggle: root.showThreads && !isThread && (model.hasFollowedThreads ?? false)
                        threadsCollapsed: model.threadsCollapsed ?? false
                        onThreadToggleClicked: root.toggleCollapsedThreads(chatId, !threadsCollapsed)
                        name: chatId === root.selfChatId ? qsTr("%1 (You)").arg(model.name) : model.name
                        identiconName: model.name
                        type: model.type ?? StatusChatListItem.Type.CommunityChat
                        muted: model.muted
                        hasUnreadMessages: model.hasUnreadMessages
                        notificationsCount: model.notificationsCount
                        highlightWhenCreated: !!model.highlight
                        selected: (model.active && root.highlightItem)

                        asset.isImage: !!model.icon
                        asset.emoji: !!model.emoji ? model.emoji : ""
                        asset.color: isContactIcon ? Theme.palette.indirectColor2 : (!!model.color ? model.color : Theme.palette.userCustomizationColors[model.colorId])
                        asset.bgColor: isContactIcon ? Theme.palette.userCustomizationColors[model.colorId] : "transparent"
                        asset.name: {
                            if (asset.isImage) {
                                return model.icon
                            }
                            if (isContactIcon) {
                                return "contact"
                            }
                            return ""
                        }
                        asset.width: iconWidth
                        asset.height: iconHeight
                        asset.bgRadius: iconWidth / 2
                        asset.bgWidth: iconWidth
                        asset.bgHeight: iconHeight

                        onlineStatus: !!model.onlineStatus ? model.onlineStatus : StatusChatListItem.OnlineStatus.Inactive
                        sensor.enabled: draggableItem.dragActive
                        sensor.cursorShape: dragged ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        dragged: draggableItem.dragActive
                        requiresPermissions: model.requiresPermissions
                        locked: model.locked
                        onClicked: function(mouse) {
                            highlightWhenCreated = false

                            if (mouse.button === Qt.RightButton) {
                                const menuSlot = statusChatListItem.isThread && root.threadPopupMenu
                                               ? threadPopupMenuSlot : popupMenuSlot
                                if (menuSlot.sourceComponent) {
                                    statusChatListItem.highlighted = true

                                    menuSlot.active = true
                                    const originalOpenHandler = menuSlot.item.openHandler
                                    const originalCloseHandler = menuSlot.item.closeHandler

                                    menuSlot.item.openHandler = function () {
                                        if (!!originalOpenHandler) {
                                            originalOpenHandler(statusChatListItem.chatId)
                                        }
                                    }

                                    menuSlot.item.closeHandler = function () {
                                        menuSlot.item.closeHandler = originalCloseHandler
                                        if (statusChatListItem) {
                                            statusChatListItem.highlighted = false
                                        }
                                        if (!!originalCloseHandler) {
                                            originalCloseHandler()
                                        }
                                    }

                                    const p = statusChatListItem.mapToItem(root, mouse.x, mouse.y)

                                    menuSlot.item.popup(p.x + 4, p.y + 6)
                                    menuSlot.item.openHandler = originalOpenHandler
                                }
                            } else {
                                if (!statusChatListItem.selected) {
                                    root.chatItemSelected(statusChatListItem.categoryId, statusChatListItem.chatId)
                                }
                                root.chatItemClicked(statusChatListItem.chatId)
                            }
                        }

                        onUnmute: root.chatItemUnmuted(statusChatListItem.chatId)
                    }
                ]
            }
        }
    }

    // Menus are built on first use — see setupPopup and the right-click handler
    Loader {
        id: popupMenuSlot
        active: false
    }

    Loader {
        id: threadPopupMenuSlot
        active: false
    }

    Loader {
        id: categoryPopupMenuSlot
        active: false
    }
}
