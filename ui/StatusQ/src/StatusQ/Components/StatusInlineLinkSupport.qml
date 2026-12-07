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

    // A ChatTextItem or a ChatSingleLineTextItem: an item that places the
    // icons of the inline links (appearance, inlineIconCount, inlineIconRects).
    required property Item textItem
    property list<chatTextSegment> sourceSegments
    // URL -> resolved link, as InlineLinkUtils.definition() takes it.
    property var links: ({})

    readonly property list<chatTextSegment> segments: InlineLinkUtils.segments(root.sourceSegments, d.definitions)

    QtObject {
        id: d

        readonly property var definitions: InlineLinkUtils.definitions(root.links)
    }

    // One delegate per icon, kept across relayouts: the model is the icon
    // count, and positions update through bindings.
    Repeater {
        parent: root.textItem
        model: root.textItem.inlineIconCount
        delegate: StatusInlineLinkIcon {
            required property int index
            readonly property var placement: root.textItem.inlineIconRects[index] ?? null
            icon: placement ? d.definitions[placement.href]?.icons[placement.iconIndex] ?? null : null
            linkColor: root.textItem.appearance ? root.textItem.appearance.linkColor
                                                : Theme.palette.primaryColor1
            x: placement?.rect.x ?? 0
            y: placement?.rect.y ?? 0
            width: placement?.rect.width ?? 0
            height: placement?.rect.height ?? 0
        }
    }
}
