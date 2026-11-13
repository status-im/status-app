import QtQuick

import StatusQ
import StatusQ.Core

QtObject {
    id: msgDetails

    property bool amISender: false
    property StatusMessageSenderDetails sender: StatusMessageSenderDetails { }
    property bool isEdited: false
    property int contentType: 0
    // Raw message text (with textual "@0x…" mentions) for the client-side markdown renderer.
    property string unparsedText: ""
    // pubKey -> display name, used to resolve mentions in `unparsedText`.
    property var mentionsMap: ({})
    property bool textSegmentsEnabled: true
    readonly property list<chatTextSegment> textSegments: textSegmentsEnabled && unparsedText
                                                         ? MarkdownUtils.toChatTextSegments(unparsedText, mentionsMap)
                                                         : []
    // URL -> StatusInlineLinkSupport metadata, resolved by the application.
    property var inlineLinks: ({})
    property string messageContent: ""
    // Format of an image messageContent ("gif", "webp", "jpeg", "png"), when known
    property string messageContentFormat: ""
    property string messageOriginInfo: ""
    property bool messageDeleted: false
    property var album: []
    property int albumCount: 0
}
