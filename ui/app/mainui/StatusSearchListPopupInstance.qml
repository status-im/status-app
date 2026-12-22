import AppLayouts.stores as AppStores

import shared.status

StatusSearchListPopup {
    id: root

    required property AppStores.RootStore rootStore
    property bool threadsEnabled

    readonly property var appSearchModule: root.rootStore.appSearchStore.appSearchModule

    relativeX: root.directParent.width / 2 - root.width / 2
    relativeY: root.directParent.height / 2 - root.height / 2
    model: root.rootStore.chatSearchModel
    threadModel: root.threadsEnabled ? root.appSearchModule.switcherThreadModel : null

    onAboutToShow: root.appSearchModule.setSwitcherOpen(true)
    onAboutToHide: root.appSearchModule.setSwitcherOpen(false)

    onSelected: function (sectionId, chatId, threadId) {
        root.close()
        if (threadId)
            root.rootStore.setActiveSectionThread(sectionId, chatId, threadId)
        else
            root.rootStore.setActiveSectionChat(sectionId, chatId)
    }
}
