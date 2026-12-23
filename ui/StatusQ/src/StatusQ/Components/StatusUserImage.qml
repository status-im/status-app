import QtQuick

import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Theme

Loader {
    id: root

    property int imageHeight: 44
    property int imageWidth: 44

    property string name
    property bool usesDefaultName: false
    property string image
    property bool interactive: true
    property bool disabled: false
    property bool loading: false
    property bool isBridgedAccount: false
    // Badge shown when isBridgedAccount. Defaults to a bridge-agnostic glyph:
    // the message may come from any bridge, not only Discord.
    property url bridgeBadgeImage: Assets.svg("bridge")
    // TODO replace with and move the enum(s) from Constants to StatusQ
    property int onlineStatus: -1
    property color userColor
    property string statusBadgeIcon

    signal clicked(var mouse)

    sourceComponent: StatusSmartIdenticon {
        // async incubation parents the partially-built identicon into the
        // scene early — keep it invisible until it is complete
        visible: root.status === Loader.Ready

        name: root.name
        asset {
            readonly property bool isContactIcon: !root.image && root.usesDefaultName

            width: root.imageWidth
            height: root.imageHeight
            color: isContactIcon ? Theme.palette.indirectColor2 : root.userColor
            name: {
                if (root.image) {
                    return root.image
                }
                if (isContactIcon) {
                    return "contact"
                }
                return ""
            }
            bgWidth: isContactIcon ? root.imageWidth : 0
            bgHeight: isContactIcon ? root.imageHeight : 0
            bgColor: isContactIcon ? root.userColor : "transparent"
            isImage: !!root.image
        }
        loading: root.loading

        badge.visible: root.onlineStatus !== -1 && !root.isBridgedAccount
        badge.width: root.imageWidth/3
        badge.height: root.imageWidth/3
        badge.border.width: Math.floor(0.05 * root.imageWidth)
        badge.border.color: Theme.palette.statusBadge.foregroundColor
        badge.color: {
            if (root.onlineStatus === 1 || root.onlineStatus === 3) // combining Constants.currentUserStatus.xxx and Constants.onlineStatus.xxx :(
                return Theme.palette.successColor1
            return Theme.palette.baseColor1
        }
        badgeIcon.icon: root.statusBadgeIcon

        bridgeBadge.visible: root.isBridgedAccount
        bridgeBadge.image.source: root.bridgeBadgeImage
        // bridge.svg is a transparent landscape glyph; without a fill the
        // avatar shows through and the icon reads as a stray mark.
        bridgeBadge.color: Theme.palette.indirectColor1

        Loader {
            anchors.fill: parent

            active: root.interactive

            sourceComponent: StatusMouseArea {
                cursorShape: hoverEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                hoverEnabled: !root.disabled
                onClicked: (mouse) => {
                    if (!root.disabled) {
                        root.clicked(mouse)
                    }
                }
            }
        }
    }
}
