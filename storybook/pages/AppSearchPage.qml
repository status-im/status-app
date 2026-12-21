import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "../../ui/app/mainui" as MainUI

Item {
    id: root

    ColumnLayout {
        anchors.centerIn: parent

        Label {
            text: "Search for “planning” to find a reply, or “error” to simulate a failure. Other queries return no results."
            wrapMode: Text.WordWrap
            Layout.maximumWidth: 420
        }

        Button {
            text: "Search in thread"
            onClicked: search.openSearchPopup("project", "planning")
        }
    }

    ListModel { id: locations }
    ListModel { id: results }

    MainUI.AppSearch {
        id: search
        anchors.fill: parent

        threadsEnabled: true
        personalChatsSectionId: "personal"
        locationMenuModel: locations
        resultModel: results
        searchInProgress: false

        prepareLocationMenuModelFn: () => {}
        setSearchLocationFn: () => {}
        getSearchLocationObjectFn: (chatId, threadId) => JSON.stringify({
            location: { value: "personal", title: "Chats" },
            subLocation: { value: chatId, text: "Project chat", imageSource: "",
                           iconName: "", iconColor: "#4360DF", isUserIcon: false },
            thread: { value: threadId, text: "Release planning" }
        })
        isChatKeyFn: () => false
        openProfilePopupFn: () => {}
        resolveMentionsFn: () => ({})

        onSearchMessages: searchTerm => {
            results.clear()
            const query = searchTerm.trim().toLowerCase()
            searchFailed = query === "error"
            if (query === "planning") {
                results.append({
                    itemId: "reply",
                    titleId: "alice",
                    title: "Alice",
                    content: "Planning notes are ready.",
                    time: String(Date.now()),
                    sectionName: "Messages",
                    image: "",
                    color: "#4360DF",
                    isUserIcon: true,
                    colorId: 0,
                    badgePrimaryText: "Project chat",
                    badgeSecondaryText: "Release planning",
                    badgeImage: "",
                    badgeIsLetterIdenticon: true,
                    badgeIconColor: "#4360DF"
                })
            }
        }
    }
}

// category: Popups
// status: good
