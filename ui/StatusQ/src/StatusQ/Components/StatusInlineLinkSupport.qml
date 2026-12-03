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
