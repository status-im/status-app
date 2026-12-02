import QtQuick
import QtTest

import StatusQ.Core.Theme

import AppLayouts.stores
import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Profile.stores
import shared.stores as SharedStores

import mainui
import utils
import "helpers"

Item {
    id: root
    width: 400
    height: 400

    RootStore {
        id: mockRootStore

        signal showEphemeralNewsNotification(string newsTitle, string newsArticleJson)

        property int notificationCount: 0
        property var notifications: []
        property var clickedNotificationIds: []
        property var removedNotificationIds: []

        function clearNotifications() {
            notifications = []
            notificationCount = 0
            clickedNotificationIds = []
            removedNotificationIds = []
        }

        function removeEphemeralNotification(timestamp) {
            for (let i = 0; i < toastModel.count; ++i) {
                if (toastModel.get(i).timestamp.toString() === timestamp) {
                    removedNotificationIds = removedNotificationIds.concat([timestamp])
                    toastModel.remove(i)
                    return
                }
            }
        }

        function ephemeralNotificationClicked(timestamp) {
            clickedNotificationIds = clickedNotificationIds.concat([timestamp])
        }

        function displayEphemeralNotification(title, subTitle, image, icon, iconColor,
                                              loading, ephNotifType, actionType, actionData, url) {
            notifications = notifications.concat([{
                                                      title: title,
                                                      subTitle: subTitle,
                                                      image: image,
                                                      icon: icon,
                                                      iconColor: iconColor,
                                                      loading: loading,
                                                      ephNotifType: ephNotifType,
                                                      actionType: actionType,
                                                      actionData: actionData,
                                                      url: url
                                                  }])
            notificationCount = notifications.length
        }
    }

    PopupsTestFixture {
        id: popupFixture
        popupParent: root
    }

    ContactsStore {
        id: mockContactsStore
        signal contactRemoved(string displayName, bool theyRemovedUs)
    }

    ChatStores.RootStore {
        id: mockChatStore
    }

    SharedStores.CommunityTokensStore {
        id: mockCommunityTokensStore
        signal ownershipLost(string communityId, string communityName)
    }

    ProfileStore {
        id: mockProfileStore
        signal profileSettingsSaveSucceeded()
        signal profileSettingsSaveFailed()
    }

    DevicesStore {
        id: mockDevicesStore
        signal localBackupExportCompleted(bool success)
        signal localBackupImportCompleted(bool success)
    }

    Component {
        id: managerComponent
        ToastsManager {
            rootStore: mockRootStore
            contactsStore: mockContactsStore
            rootChatStore: mockChatStore
            communityTokensStore: mockCommunityTokensStore
            profileStore: mockProfileStore
            devicesStore: mockDevicesStore
        }
    }

    ListModel {
        id: toastModel
    }

    Component {
        id: toastListComponent

        ListView {
            anchors.fill: parent
            model: toastModel

            delegate: EphemeralToastDelegate {
                width: ListView.view.width
                onActionRequested: (actionType, actionData) => root.manager.doAction(actionType, actionData)
                onNotificationClicked: (timestamp) => mockRootStore.ephemeralNotificationClicked(timestamp)
                onNotificationRemoved: (timestamp) => mockRootStore.removeEphemeralNotification(timestamp)

                onOpenChanged: {
                    if (!open)
                        close()
                }
            }
        }
    }

    property var manager: null

    TestCase {
        name: "ToastsManager"
        when: windowShown

        function init() {
            mockRootStore.clearNotifications()
            manager = createTemporaryObject(managerComponent, root)
            verify(!!manager)
        }

        function cleanup() {
            toastModel.clear()
            manager = null
            mockRootStore.clearNotifications()
        }

        function lastNotification() {
            return mockRootStore.notifications[mockRootStore.notifications.length - 1]
        }

        function test_contactRemoved_forwardsToast() {
            mockContactsStore.contactRemoved("Alice", false)
            tryCompare(mockRootStore, "notificationCount", 1)

            const toast = lastNotification()
            compare(toast.title, "Contact removed")
            compare(toast.subTitle, "You removed Alice as a contact")
            compare(toast.icon, "checkmark-circle")
            compare(toast.ephNotifType, Constants.ephemeralNotificationType.success)
            verify(!toast.loading)
        }

        function test_contactRemovedByThem_forwardsToast() {
            mockContactsStore.contactRemoved("Bob", true)
            tryCompare(mockRootStore, "notificationCount", 1)

            const toast = lastNotification()
            compare(toast.title, "Contact removed")
            compare(toast.subTitle, "Bob removed you as a contact")
            compare(toast.icon, "warning")
            compare(toast.ephNotifType, Constants.ephemeralNotificationType.danger)
        }

        function test_profileSettingsSaveSucceeded_forwardsToast() {
            mockProfileStore.profileSettingsSaveSucceeded()
            tryCompare(mockRootStore, "notificationCount", 1)

            const toast = lastNotification()
            compare(toast.title, "Profile changes saved")
            compare(toast.icon, "checkmark-circle")
            compare(toast.ephNotifType, Constants.ephemeralNotificationType.success)
        }

        function test_profileSettingsSaveFailed_forwardsToast() {
            mockProfileStore.profileSettingsSaveFailed()
            tryCompare(mockRootStore, "notificationCount", 1)

            const toast = lastNotification()
            compare(toast.title, "Profile changes could not be saved")
            compare(toast.icon, "warning")
            compare(toast.ephNotifType, Constants.ephemeralNotificationType.danger)
        }

        function test_localBackupImportCompleted_forwardsToast() {
            mockDevicesStore.localBackupImportCompleted(true)
            tryCompare(mockRootStore, "notificationCount", 1)
            compare(lastNotification().title, "Your data backup restored successfully")
            compare(lastNotification().ephNotifType, Constants.ephemeralNotificationType.success)

            mockRootStore.clearNotifications()
            mockDevicesStore.localBackupImportCompleted(false)
            tryCompare(mockRootStore, "notificationCount", 1)
            compare(lastNotification().title,
                    "Import failed. Make sure the backup file matches your profile key.")
            compare(lastNotification().icon, "warning")
            compare(lastNotification().ephNotifType, Constants.ephemeralNotificationType.danger)
        }

        function test_localBackupExportFailed_forwardsToast() {
            mockDevicesStore.localBackupExportCompleted(false)
            tryCompare(mockRootStore, "notificationCount", 1)

            const toast = lastNotification()
            compare(toast.title, "Backup failed")
            compare(toast.icon, "warning")
            compare(toast.ephNotifType, Constants.ephemeralNotificationType.danger)
            compare(toast.url, "#%1/%2"
                    .arg(Constants.appSection.profile)
                    .arg(Constants.settingsSubsection.backupSettings))
        }

        function test_localBackupExportSucceeded_silent() {
            mockDevicesStore.localBackupExportCompleted(true)
            compare(mockRootStore.notificationCount, 0)
        }

        function test_ownershipLost_forwardsToast() {
            mockCommunityTokensStore.ownershipLost("cid", "MyCommunity")
            tryCompare(mockRootStore, "notificationCount", 1)

            const toast = lastNotification()
            verify(toast.title.indexOf("MyCommunity") !== -1)
            compare(toast.icon, "crown-off")
            compare(toast.ephNotifType, Constants.ephemeralNotificationType.danger)
        }

        function test_newsToastsOpenTheirOwnArticles() {
            const olderArticle = {
                notificationId: "older-id",
                newsTitle: "Older news",
                newsContent: "Content of the older article",
                newsImageUrl: Assets.png("status-logo"),
                newsLink: "https://status.app/",
                newsLinkLabel: "Read the older article",
                timestamp: Date.now() - 1000
            }
            const newerArticle = {
                notificationId: "newer-id",
                newsTitle: "Newer news",
                newsContent: "Content of the newer article",
                timestamp: Date.now()
            }
            mockRootStore.showEphemeralNewsNotification(olderArticle.newsTitle, JSON.stringify(olderArticle))
            mockRootStore.showEphemeralNewsNotification(newerArticle.newsTitle, JSON.stringify(newerArticle))
            compare(mockRootStore.notificationCount, 2)

            popupFixture.prepare(this)
            const articles = [olderArticle, newerArticle]
            for (let i = 0; i < articles.length; ++i) {
                toastModel.append(Object.assign({}, mockRootStore.notifications[i], {
                    timestamp: articles[i].timestamp.toString(),
                    durationInMs: 0
                }))
            }

            const toastList = createTemporaryObject(toastListComponent, root)
            verify(!!toastList)
            for (let i = 0; i < articles.length; ++i) {
                const article = articles[i]
                tryVerify(() => !!toastList.itemAtIndex(0))
                const toast = toastList.itemAtIndex(0)
                compare(toast.primaryText, article.newsTitle)
                compare(toast.secondaryText, "Read more")
                verify(toast.actionRequired)

                if (i === 0)
                    toast.clicked()
                else
                    toast.linkActivated(" ")

                compare(toastModel.count, articles.length - i - 1)

                tryVerify(() => popupFixture.popups.item?.currentPopup?.opened)
                const popup = popupFixture.popups.item.currentPopup
                compare(popup.title, article.newsTitle)
                compare(popup.notification, article)
                compare(!!findChild(popup, "newsImage"), !!article.newsImageUrl)
                compare(popup.footer.visible, !!article.newsLink)
                popup.close()
                tryVerify(() => !popup || !popup.visible)
            }
        }

        function test_timestampIdsRemainStrings() {
            const timestamp = "1764611759000"
            mockRootStore.displayEphemeralNotification(
                "Toast", "", "", "", "", false,
                Constants.ephemeralNotificationType.normal,
                ToastsManager.ActionType.None, "", ""
            )
            toastModel.append(Object.assign({}, lastNotification(), {
                timestamp: timestamp,
                durationInMs: 0
            }))

            const toastList = createTemporaryObject(toastListComponent, root)
            verify(!!toastList)
            tryVerify(() => !!toastList.itemAtIndex(0))
            toastList.itemAtIndex(0).clicked()

            compare(mockRootStore.clickedNotificationIds.length, 1)
            compare(typeof mockRootStore.clickedNotificationIds[0], "string")
            compare(mockRootStore.clickedNotificationIds[0], timestamp)
            tryVerify(() => mockRootStore.removedNotificationIds.length === 1)
            compare(typeof mockRootStore.removedNotificationIds[0], "string")
            compare(mockRootStore.removedNotificationIds[0], timestamp)
            tryVerify(() => toastModel.count === 0)
        }
    }
}
