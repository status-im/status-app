import QtQuick

import StatusQ
import StatusQ.Components
import StatusQ.Core.Theme

import utils

// Inline link drawn over a link object (U+FFFC) in ChatTextArea, looking
// like the link in a sent message: its label in the mention style with the
// link's icons. A link not resolved (yet) shows its URL. A label wider than
// the space given is cut short with an ellipsis.
Rectangle {
    id: root

    property string url
    // The link as InlineLinkUtils.definition() returns it, or null.
    property var definition: null
    // Colours and radius of the inline link, a MessageTextAppearance.
    property ChatTextAppearance appearance
    property alias font: label.font
    property bool selected

    // The width the inline link needs for its whole label.
    readonly property real fullWidth: Math.ceil(d.advance(d.layout.text)) + 2 * d.padding

    // A click is reported once the double-click interval has passed without a
    // second one, so the first click of a double-click doesn't open the link.
    signal clicked()
    signal doubleClicked()

    color: {
        const base = hover.hovered ? appearance?.hoverHighlightColor ?? Theme.palette.primaryColor3
                                   : appearance?.inlineLinkBackground ?? Theme.palette.baseColor2
        // Keeps the colour's own alpha: the hover colour is a light tint.
        return selected ? Utils.setColorAlpha(base, base.a * 0.75) : base
    }
    radius: appearance?.inlineLinkRadius ?? 0

    QtObject {
        id: d

        // On each side. ChatInputHighlighter sizes a link not measured yet as
        // its URL plus this on both sides (kUnmeasuredInlineLinkPadding).
        readonly property int padding: 2

        // Spacing as ChatTextItem lays out an inline link's icons
        // (chattextitem.cpp), so the label reads the same as in a message:
        // a narrow no-break space before the first icon, a box an em wide for
        // each icon, glued to the text after it, and a narrow no-break space
        // after a label that ends in text.
        readonly property string narrowSpace: "\u202f"
        readonly property string iconBox: "\u2003"
        readonly property string afterIcon: "\u202f\u2060" // + word joiner

        // The label with a box reserved for each icon: { text, at: [box position] }.
        readonly property var layout: {
            if (!root.definition)
                return {text: root.url, at: []}
            const definition = root.definition
            let text = ""
            const at = []
            let previous = 0
            for (let i = 0; i < definition.offsets.length; ++i) {
                const offset = definition.offsets[i]
                text += definition.text.slice(previous, offset)
                if (i === 0)
                    text += d.narrowSpace
                at.push(text.length)
                text += d.iconBox + d.afterIcon
                previous = offset
            }
            text += definition.text.slice(previous)
            if (at.length && previous < definition.text.length)
                text += d.narrowSpace
            return {text, at}
        }
        readonly property real iconSize: d.advance(d.iconBox)
        readonly property real ellipsisWidth: label.truncated ? d.advance("…") : 0

        // The width of `text` in the label's font. It reads metrics.font, so a
        // binding that calls it is redone when the font changes: advanceWidth()
        // alone doesn't make the binding depend on the font.
        function advance(text) {
            metrics.font
            return metrics.advanceWidth(text)
        }
    }

    FontMetrics {
        id: metrics
        font: label.font
    }

    Text {
        id: label

        objectName: "inlineLinkPillLabel"
        anchors.fill: parent
        anchors.leftMargin: d.padding
        anchors.rightMargin: d.padding
        verticalAlignment: Text.AlignVCenter
        text: d.layout.text
        textFormat: Text.PlainText
        color: root.appearance?.inlineLinkColor ?? Theme.palette.primaryColor1
        font.bold: true
        elide: Text.ElideRight
    }

    Repeater {
        model: d.layout.at.length

        delegate: StatusInlineLinkIcon {
            required property int index

            readonly property real offset: d.advance(d.layout.text.slice(0, d.layout.at[index]))

            objectName: "inlineLinkPillIcon"
            icon: root.definition?.icons[index] ?? null
            linkColor: root.appearance?.linkColor ?? Theme.palette.primaryColor1
            x: d.padding + offset
            y: (root.height - height) / 2
            width: d.iconSize
            height: d.iconSize
            // An icon past the ellipsis is cut off with its label.
            visible: offset + d.iconSize <= label.width - d.ellipsisWidth
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    // Taps reach the text area too, so the caret moves as usual.
    TapHandler {
        onSingleTapped: clickTimer.restart()
        onDoubleTapped: {
            clickTimer.stop()
            root.doubleClicked()
        }
    }

    Timer {
        id: clickTimer
        interval: Application.styleHints.mouseDoubleClickInterval
        onTriggered: root.clicked()
    }
}
