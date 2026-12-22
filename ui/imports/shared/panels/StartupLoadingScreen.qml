import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme

// Shown from the login (or the profile creation) until the app is ready
Pane {
    id: root

    QtObject {
        id: d

        // Not bound to the track's geometry: an animator takes its range when it starts
        readonly property int loaderWidth: 220
        readonly property int loaderHeight: 3
        readonly property real loaderRadius: d.loaderHeight / 2
    }

    padding: 0
    // Keeps the tagline on two lines down to a width of 360
    horizontalPadding: 12

    background: Rectangle {
        color: Theme.palette.background
    }

    contentItem: Item {
        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width, 340)
            spacing: 0

            StatusIcon {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 100
                Layout.preferredHeight: 118
                icon: "status-logo-mark"
                color: Theme.palette.splash.contentColor
            }

            Rectangle {
                objectName: "startupLoadingTrack"

                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 32
                Layout.preferredWidth: d.loaderWidth
                Layout.preferredHeight: d.loaderHeight
                radius: d.loaderRadius
                color: Theme.palette.splash.loaderTrackColor

                // The rounded start of the fill: the clip below is rectangular
                Rectangle {
                    width: d.loaderHeight
                    height: d.loaderHeight
                    radius: d.loaderRadius
                    color: Theme.palette.splash.loaderFillColor
                }

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: d.loaderRadius
                    clip: true

                    Rectangle {
                        objectName: "startupLoadingFill"

                        width: d.loaderWidth
                        height: d.loaderHeight
                        radius: d.loaderRadius
                        color: Theme.palette.splash.loaderFillColor

                        // Runs on the render thread: the GUI thread is busy while the app loads,
                        // which would freeze a NumberAnimation
                        XAnimator on x {
                            objectName: "startupLoadingAnimator"
                            from: -d.loaderWidth
                            to: -d.loaderRadius
                            duration: 5000
                        }
                    }
                }
            }

            StatusBaseText {
                objectName: "startupLoadingTagline"
                Layout.fillWidth: true
                Layout.topMargin: 28
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: font.pixelSize * 1.5
                font.pixelSize: Theme.secondaryTextFontSize
                color: Theme.palette.splash.contentColor
                // Non-breaking hyphens (\u2011), so that no line ends within "censorship-resistant"
                text: qsTr("End\u2011to\u2011end encrypted messaging on a censorship\u2011resistant network powered by its users")
            }
        }
    }
}
