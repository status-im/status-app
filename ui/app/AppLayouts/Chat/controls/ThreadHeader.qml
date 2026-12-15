pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils

import AppLayouts.Chat.popups

import utils

RowLayout {
    id: root

    required property string threadId
    required property string threadName
    required property string parentChatName
    property bool canOpenParentChat: false
    required property bool canEdit
    property string threadLinkToCopyShare: ""
    required property bool pending
    property bool deletePending: false
    property bool followed: false

    readonly property bool editing: d.editing
    readonly property StatusTextField editor: inputLoader.status === Loader.Ready
                                              ? inputLoader.item as StatusTextField : null

    property bool muted: false
    signal muteRequested(int interval)
    signal unmuteRequested()
    signal renameRequested(string name)
    signal editNameRequested()
    signal markAsReadRequested()
    signal deleteRequested()
    signal followRequested()
    signal unfollowRequested()
    signal parentChatRequested()

    function deleteFinished(error: string) {
        if (error)
            d.error = qsTr("Couldn't delete thread: %1").arg(error)
    }

    function beginEditing() {
        if (!root.canEdit || root.pending || root.deletePending)
            return
        d.draft = root.threadName
        d.error = ""
        d.editing = true
        if (root.editor)
            root.editor.forceActiveFocus(Qt.OtherFocusReason)
    }

    function editFinished(error: string) {
        if (!d.submitted)
            return
        d.submitted = false
        if (!error) {
            d.editing = false
            d.error = ""
        } else {
            d.error = qsTr("Couldn't rename thread: %1").arg(error)
            if (root.editor)
                root.editor.forceActiveFocus(Qt.OtherFocusReason)
        }
    }

    onThreadIdChanged: d.reset()
    onCanEditChanged: if (!canEdit) d.reset()
    onDeletePendingChanged: if (deletePending) d.reset()

    QtObject {
        id: d
        property bool editing: false
        property bool submitted: false
        property string draft
        property string error

        function reset() {
            editing = false
            submitted = false
            draft = ""
            error = ""
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        StatusBaseText {
            objectName: "threadHeaderTitle"
            Layout.fillWidth: true
            visible: !root.editing
            text: root.threadName
            textFormat: Text.PlainText
            font.bold: true
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true

            Loader {
                id: inputLoader
                Layout.fillWidth: true
                active: root.editing
                visible: active
                onLoaded: {
                    root.editor.text = d.draft
                    root.editor.forceActiveFocus(Qt.OtherFocusReason)
                    root.editor.selectAll()
                }
                sourceComponent: StatusTextField {
                    function submit() {
                        if (root.pending || d.submitted || inputMethodComposing)
                            return
                        if (text === "") {
                            d.error = qsTr("Thread name is required")
                            return
                        }
                        if (length > Constants.maxThreadNameLengthForRenaming) {
                            d.error = qsTr("Max %n character(s)", "", Constants.maxThreadNameLengthForRenaming)
                            return
                        }
                        d.error = ""
                        d.submitted = true
                        root.renameRequested(text.trim())
                    }

                    objectName: "threadNameInput"
                    placeholderText: qsTr("Thread name")
                    Accessible.name: placeholderText

                    topPadding: 4
                    bottomPadding: 4

                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                    EnterKey.type: Qt.EnterKeyDone

                    font.bold: true
                    readOnly: root.pending
                    wrapMode: TextInput.Wrap
                    onTextEdited: {
                        d.draft = text
                        d.error = ""
                    }
                    Keys.onPressed: function(event) {
                        switch (event.key) {
                        case Qt.Key_Escape:
                            event.accepted = true
                            d.reset()
                            break
                        }
                    }
                    onAccepted: submit()

                    onActiveFocusChanged: {
                        // context menu might steal the focus; no reason to reset/discard the edit though
                        if (ContextMenu.menu?.visible)
                            return
                        if (!activeFocus)
                            d.reset()
                    }
                }
            }
            StatusFlatButton {
                id: cancelButton
                objectName: "threadNameCancelButton"
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                icon.name: "close"
                visible: d.editing
                tooltip.text: qsTr("Cancel")
                tooltip.orientation: StatusToolTip.Orientation.Bottom
                tooltip.y: height + Theme.padding
                focusPolicy: Qt.NoFocus
                onClicked: d.reset()
            }

            StatusFlatButton {
                id: submitButton
                objectName: "threadNameSubmitButton"
                Layout.preferredWidth: cancelButton.implicitWidth
                Layout.preferredHeight: cancelButton.implicitHeight
                icon.name: "check"
                icon.width: 16
                icon.height: 16
                visible: d.editing
                interactive: (root.editor?.text.length ?? 0) > 0 && !(root.editor?.inputMethodComposing ?? false)
                tooltip.text: qsTr("Rename thread")
                tooltip.orientation: StatusToolTip.Orientation.Bottom
                tooltip.y: height + Theme.padding
                focusPolicy: Qt.NoFocus
                onClicked: root.editor?.submit()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !!root.parentChatName
            spacing: Theme.padding / 2

            StatusBaseText {
                objectName: "threadParentSeparator"
                text: "/"
                font.pixelSize: Theme.additionalTextSize
                color: Theme.palette.baseColor1
                Accessible.ignored: true
            }

            Item {
                Layout.fillWidth: true
                implicitWidth: parentLink.implicitWidth
                implicitHeight: parentLink.implicitHeight

                StatusLinkText {
                    id: parentLink
                    objectName: "threadParentLink"
                    width: Math.min(implicitWidth, parent.width)
                    text: root.parentChatName
                    textFormat: Text.PlainText
                    enabled: root.canOpenParentChat
                    activeFocusOnTab: enabled
                    normalColor: enabled ? linkColor : Theme.palette.baseColor1
                    font.underline: enabled && (containsMouse || activeFocus)
                    Accessible.role: enabled ? Accessible.Link : Accessible.StaticText
                    Accessible.name: text
                    Accessible.onPressAction: if (enabled) root.parentChatRequested()
                    Keys.onReturnPressed: root.parentChatRequested()
                    Keys.onEnterPressed: root.parentChatRequested()
                    onClicked: root.parentChatRequested()
                }
            }
        }

        StatusBaseText {
            objectName: "threadNameError"
            Layout.fillWidth: true
            visible: root.pending || root.deletePending || !!d.error
            text: root.deletePending ? qsTr("Deleting...") : root.pending ? qsTr("Renaming...") : d.error
            textFormat: Text.PlainText
            font.pixelSize: Theme.additionalTextSize
            color: (root.pending || root.deletePending) ? Theme.palette.baseColor1 : Theme.palette.dangerColor1
            wrapMode: Text.Wrap
            Accessible.name: text
        }
    }

    StatusToolBarButton {
        id: menuButton
        objectName: "threadHeaderMenuButton"
        visible: !!root.threadId && !d.editing
        enabled: !root.pending && !root.deletePending
        focusPolicy: SQUtils.Utils.isMobile ? Qt.NoFocus : Qt.StrongFocus
        icon.name: "more"
        highlighted: menu?.opened ?? false
        tooltip.text: qsTr("More")
        tooltip.enabled: !highlighted
        readonly property ThreadContextMenu menu: menuLoader.status === Loader.Ready
                                                  ? menuLoader.item as ThreadContextMenu : null
        Accessible.onPressAction: menuButton.clicked(null)
        Keys.onSpacePressed: menuButton.clicked(null)
        onClicked: {
            menuLoader.active = true
            if (menuButton.menu)
                menuButton.menu.popup(-menuButton.menu.width + menuButton.width, menuButton.height + 4)
        }

        Loader {
            id: menuLoader
            active: false
            sourceComponent: ThreadContextMenu {
                objectName: "threadHeaderContextMenu"
                threadId: root.threadId
                isMobile: SQUtils.Utils.isMobile
                followed: root.followed
                onFollowRequested: root.followRequested()
                onUnfollowRequested: root.unfollowRequested()
                muted: root.muted
                onMuteRequested: interval => root.muteRequested(interval)
                onUnmuteRequested: root.unmuteRequested()
                pinned: false
                pinEnabled: false
                deleteEnabled: root.canEdit && !root.pending && !root.deletePending
                onDeleteRequested: {
                    d.reset()
                    d.error = ""
                    root.deleteRequested()
                }
                threadLinkToCopyShare: root.threadLinkToCopyShare
                editEnabled: root.canEdit && !root.pending && !root.deletePending
                onMarkAsReadRequested: root.markAsReadRequested()
                onEditNameRequested: root.editNameRequested()
            }
        }
    }
}
