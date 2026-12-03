import QtQuick
import QtTest

import shared.status

Item {
    id: root

    width: 600
    height: 600

    readonly property url stillSource: Qt.resolvedUrl("../../testData/image_example.png")
    readonly property url gifSource: Qt.resolvedUrl("../../testData/image_example.gif")
    readonly property int gifWidth: 320
    readonly property int gifHeight: 180
    readonly property url portraitGifSource: Qt.resolvedUrl("../../testData/image_example_portrait.gif")

    Component {
        id: componentUnderTest

        StatusChatImageLoader {
            imageWidth: 300
        }
    }

    TestCase {
        name: "StatusChatImageLoader"
        when: windowShown

        function decodeWidthFor(imageWidth) {
            return Math.max(1, Math.ceil(imageWidth * Screen.devicePixelRatio / 128)) * 128
        }

        // a still decodes as StatusImage: sourceSize is logical
        function test_stillBuildsOnlyABoundedImage() {
            const control = createTemporaryObject(componentUnderTest, root, { source: root.stillSource })
            verify(control)
            tryVerify(() => control.imageAlias !== null)
            verify(control.imageAlias instanceof Image)
            verify(!(control.imageAlias instanceof AnimatedImage))
            compare(control.imageAlias.sourceSize.width, 300)
            compare(control.imageAlias.cache, false)
            tryCompare(control, "imageLoaded", true)
            verify(control.imageAlias.width <= 300)
        }

        // image_example.gif is 320x180: within the bound it decodes at its
        // own size
        function test_gifBuildsOnlyAnAnimatedImageAtItsOwnSize() {
            const control = createTemporaryObject(componentUnderTest, root,
                                                  { source: root.gifSource, cacheImage: true })
            verify(control)
            tryVerify(() => control.imageAlias !== null)
            verify(control.imageAlias instanceof AnimatedImage)
            compare(control.imageAlias.cache, true)
            tryCompare(control, "imageLoaded", true)
            compare(control.imageAlias.keepNetworkData, true)
            compare(control.imageAlias.implicitWidth, root.gifWidth)
            compare(control.imageAlias.implicitHeight, root.gifHeight)
            compare(control.imageAlias.width, 300)
            compare(control.imageAlias.height, Math.round(300 * root.gifHeight / root.gifWidth))
            verify(control.width > 0)
            verify(control.height > 0)
        }

        function test_decodeFollowsImageWidthAndAsynchronous() {
            const control = createTemporaryObject(componentUnderTest, root,
                                                  { source: root.stillSource, asynchronous: false })
            verify(control)
            verify(control.imageAlias)
            compare(control.imageAlias.asynchronous, false)
            compare(control.imageAlias.sourceSize.width, 300)

            control.imageWidth = 310
            compare(control.imageAlias.sourceSize.width, 310)
        }

        // a gif wider than the bound is scaled down to it, keeping its aspect
        function test_largeGifDecodesAtTheBound() {
            const control = createTemporaryObject(componentUnderTest, root,
                                                  { source: root.gifSource, imageWidth: 50 })
            verify(control)
            const decodeWidth = decodeWidthFor(50)
            verify(decodeWidth < root.gifWidth)
            compare(decodeWidth % 128, 0)
            tryCompare(control, "imageLoaded", true)
            compare(control.imageAlias.maxSourceSize, Qt.size(decodeWidth, decodeWidth))
            tryCompare(control.imageAlias, "implicitWidth", decodeWidth)
            compare(control.imageAlias.implicitHeight, Math.round(decodeWidth * root.gifHeight / root.gifWidth))
        }

        function test_gifBoundFollowsImageWidth() {
            const control = createTemporaryObject(componentUnderTest, root,
                                                  { source: root.gifSource, imageWidth: 50 })
            verify(control)
            tryCompare(control, "imageLoaded", true)
            compare(control.imageAlias.implicitWidth, decodeWidthFor(50))

            control.imageWidth = 300
            verify(decodeWidthFor(300) >= root.gifWidth)
            tryCompare(control.imageAlias, "implicitWidth", root.gifWidth)
            compare(control.imageAlias.implicitHeight, root.gifHeight)
        }

        // image_example_portrait.gif is 64x512: it fits inside imageWidth x
        // imageWidth, whatever the device pixel ratio
        function test_portraitGifFitsInsideImageWidth() {
            const control = createTemporaryObject(componentUnderTest, root, { source: root.portraitGifSource })
            verify(control)
            tryCompare(control, "imageLoaded", true)
            compare(control.imageAlias.height, 300)
            compare(control.imageAlias.width, Math.round(300 * 64 / 512))
        }

        function test_gifIsBoundedBeforeItsWidthIsKnown() {
            const control = createTemporaryObject(componentUnderTest, root,
                                                  { source: root.gifSource, imageWidth: 0 })
            verify(control)
            tryVerify(() => control.imageAlias !== null)
            compare(control.imageAlias.maxSourceSize, Qt.size(128, 128))
        }
    }
}
