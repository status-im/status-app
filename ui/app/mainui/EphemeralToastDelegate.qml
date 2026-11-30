import QtQuick

import StatusQ.Components

import AppLayouts.stores
import utils

StatusToastMessage {
    id: toast

    required property var model
    required property RootStore rootStore
    required property ToastsManager toastsManager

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
            toast.toastsManager?.doAction(model.actionType, model.actionData)
        else
            toast.rootStore.ephemeralNotificationClicked(model.timestamp)
        toast.open = false
    }
    onLinkActivated: (link) => {
        // Closing can remove the model row before the action runs.
        const actionType = model.actionType
        const actionData = model.actionData
        toast.open = false
        if (actionType !== ToastsManager.ActionType.None) {
            toast.toastsManager?.doAction(actionType, actionData)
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
        toast.rootStore.removeEphemeralNotification(model.timestamp)
    }
}
