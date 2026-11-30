pragma ComponentBehavior: Bound

import QtQuick

import StatusQ
import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils

// Adapts resolved links into text segments and decorates the supplied renderer.
// The caller owns the renderer and binds its segments to this component's output.
Item {
    id: root

    required property ChatTextItem textItem
    property list<chatTextSegment> sourceSegments
    // URL -> resolved link, as InlineLinkUtils.definition() takes it.
    property var links: ({})

    readonly property list<chatTextSegment> segments: {
        if (!Object.keys(d.definitions).length)
            return root.sourceSegments
        return root.sourceSegments.map(segment => {
            const definition = d.definitions[segment.href]
            if (!definition || segment.explicitLink || segment.code || segment.codeBlock || segment.text !== segment.href)
                return segment
            return Object.assign({}, segment, {
                text: definition.text,
                copyText: segment.href,
                inlineIconOffsets: definition.offsets,
                mention: true,
                bold: true,
                underline: false
            })
        })
    }

    QtObject {
        id: d

        readonly property var definitions: {
            const result = {}
            for (const url of Object.keys(root.links)) {
                const definition = InlineLinkUtils.definition(root.links[url])
                if (definition)
                    result[url] = definition
            }
            return result
        }
    }

    // One delegate per icon, kept across relayouts: the model is the icon
    // count, and positions update through bindings.
    Repeater {
        parent: root.textItem
        model: root.textItem.inlineIconCount
        delegate: Loader {
            required property int index
            readonly property var placement: root.textItem.inlineIconRects[index] ?? null
            readonly property var icon: placement ? d.definitions[placement.href]?.icons[placement.iconIndex] ?? null : null
            readonly property color linkColor: root.textItem.appearance ? root.textItem.appearance.linkColor
                                                                        : Theme.palette.primaryColor1
            // An avatar image that failed to load; its letter is shown instead
            property string failedImage
            x: placement?.rect.x ?? 0
            y: placement?.rect.y ?? 0
            width: placement?.rect.width ?? 0
            height: placement?.rect.height ?? 0
            active: !!icon
            sourceComponent: icon?.emoji ? emojiComponent
                           : icon?.avatar ? (icon.image && icon.image !== failedImage ? avatarImageComponent
                                                                                       : avatarLetterComponent)
                           : icon?.image ? imageComponent : glyphComponent
        }
    }

    // Shared by every instance. The loaded item reads its icon from the
    // Loader it is loaded into, its parent.
    Component {
        id: emojiComponent
        StatusEmoji {
            objectName: "inlineLinkEmoji"
            emoji: parent?.icon?.emoji ?? ""
        }
    }

    Component {
        id: imageComponent
        StatusImage {
            objectName: "inlineLinkImage"
            source: parent?.icon?.image ?? ""
            fillMode: Image.PreserveAspectFit
        }
    }

    // Avatars are a round image or a letter, each one light item, not a
    // StatusSmartIdenticon with its badge, ring and loaders. Both keep a
    // 1 px margin inside the reserved square. An image that fails to load is
    // replaced by the letter.
    Component {
        id: avatarImageComponent
        StatusRoundedImage {
            objectName: "inlineLinkAvatar"
            image.source: parent?.icon?.image ?? ""
            border.width: 1
            border.color: "transparent"
            onIsErrorChanged: if (isError && parent) parent.failedImage = parent.icon?.image ?? ""
        }
    }

    Component {
        id: avatarLetterComponent
        StatusLetterIdenticon {
            objectName: "inlineLinkAvatar"
            name: parent?.icon?.name ?? ""
            letterIdenticonColor: Theme.palette.miscColor5
            letterSize: Math.max(7, height / 2)
            scale: width > 2 ? (width - 2) / width : 1
        }
    }

    Component {
        id: glyphComponent
        StatusRoundIcon {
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
}
