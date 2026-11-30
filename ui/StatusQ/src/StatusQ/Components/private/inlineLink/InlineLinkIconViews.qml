pragma Singleton

import QtQuick

import StatusQ.Components
import StatusQ.Core.Theme

// The views of StatusInlineLinkIcon, one Component per kind shared by every
// icon. A view reads its icon from the StatusInlineLinkIcon it is loaded
// into, its parent.
QtObject {
    readonly property Component emoji: StatusEmoji {
        objectName: "inlineLinkEmoji"
        emoji: parent?.icon?.emoji ?? ""
    }

    readonly property Component image: StatusImage {
        objectName: "inlineLinkImage"
        source: parent?.icon?.image ?? ""
        fillMode: Image.PreserveAspectFit
    }

    // Avatars are a round image or a letter, each one light item, not a
    // StatusSmartIdenticon with its badge, ring and loaders. Both keep a
    // 1 px margin inside the reserved square. An image that fails to load is
    // replaced by the letter.
    readonly property Component avatarImage: StatusRoundedImage {
        objectName: "inlineLinkAvatar"
        image.source: parent?.icon?.image ?? ""
        border.width: 1
        border.color: "transparent"
        onIsErrorChanged: if (isError && parent) parent.failedImage = parent.icon?.image ?? ""
    }

    readonly property Component avatarLetter: StatusLetterIdenticon {
        objectName: "inlineLinkAvatar"
        name: parent?.icon?.name ?? ""
        letterIdenticonColor: Theme.palette.miscColor5
        letterSize: Math.max(7, height / 2)
        scale: width > 2 ? (width - 2) / width : 1
    }

    readonly property Component glyph: StatusRoundIcon {
        objectName: "inlineLinkIcon"
        readonly property bool filled: !!parent?.icon?.filled
        readonly property color linkColor: parent?.linkColor ?? Theme.palette.primaryColor1
        asset.name: parent?.icon?.icon ?? ""
        asset.width: filled ? Math.max(0, width - 4) : width
        asset.height: filled ? Math.max(0, height - 4) : height
        asset.bgWidth: width
        asset.bgHeight: height
        asset.bgRadius: 4
        asset.bgColor: filled ? linkColor : "transparent"
        asset.color: filled ? "white" : linkColor
    }
}
