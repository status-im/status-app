import QtQuick

import StatusQ.Components

import utils

StatusToastMessage {
    id: root

    required property var model
    property string timestampId: ""

    signal actionRequested(int actionType, var actionData)
    signal notificationClicked(string timestamp)
    signal notificationRemoved(string timestamp)

    Component.onCompleted: timestampId = model.timestamp.toString()

    readonly property bool isTokenToast:
        model.actionType === ToastsManager.ActionType.OpenFirstCommunityTokenPopup ||
        model.actionType === ToastsManager.ActionType.ViewTransactionDetails
    readonly property bool isSquare: isTokenToast && !!model.actionData &&
                                    JSON.parse(model.actionData).tokenType === Constants.TokenType.ERC721

    objectName: "statusToastMessage"
    primaryText: model.title
    secondaryText: model.subTitle
    image: model.image
    imageRadius: model.image && isSquare ? 8 : imageSize / 2
    icon.name: model.icon
    iconColor: model.iconColor
    loading: model.loading
    type: model.ephNotifType
    linkUrl: model.url
    actionRequired: model.actionType !== ToastsManager.ActionType.None
    duration: model.durationInMs
    onClicked: {
        if (model.actionType === ToastsManager.ActionType.OpenNewsMessagePopup)
            root.actionRequested(model.actionType, model.actionData)
        else
            root.notificationClicked(root.timestampId)
        root.open = false
    }
    onLinkActivated: (link) => {
        // Closing can remove the model row before the action runs.
        const actionType = model.actionType
        const actionData = model.actionData
        root.open = false
        if (actionType !== ToastsManager.ActionType.None) {
            root.actionRequested(actionType, actionData)
            return
        }

        if (link.startsWith("#") && link !== "#") { // internal link to section
            const sectionArgs = link.substring(1).split("/")
            const section = sectionArgs[0]
            let subsection = sectionArgs.length > 1 ? sectionArgs[1] : 0
            let subsubsection = sectionArgs.length > 2 ? sectionArgs[2] : -1
            Global.changeAppSectionBySectionType(section, subsection, subsubsection)
        }
        else
            Global.requestOpenLink(link)
    }
    onClose: {
        root.notificationRemoved(root.timestampId)
    }
}
