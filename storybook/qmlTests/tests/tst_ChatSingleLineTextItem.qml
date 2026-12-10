import QtQuick
import QtTest
import "ChatTextTestUtils.js" as ChatTextTestUtils
import StatusQ
import StatusQ.Components

Item {
    id: root
    width: 1000
    height: 160

    FontMetrics { id: referenceMetrics }
    Text { id: referenceEmoji; textFormat: Text.RichText; visible: false }

    Component {
        id: itemComponent
        ChatSingleLineTextItem {
            appearance: ChatTextAppearance {
                font.pixelSize: 16
            }

            width: 900
        }
    }
    Component {
        id: inputFixture
        Item {
            width: 400
            height: 100
            property alias textItem: preview
            property alias mouseArea: mouseArea
            MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
            }
            ChatSingleLineTextItem {
                appearance: ChatTextAppearance {
                    font.pixelSize: 16
                }

                id: preview
                width: parent.width
                segments: [{text: "https://status.app", href: "https://status.app"}]
            }
        }
    }
    Component { id: clickSpy; SignalSpy { signalName: "clicked" } }

    ChatTextAppearance { id: replyAppearance; font.pixelSize: 15 }
    // Declared as StatusMessageReply declares it: the appearance and the
    // segments arrive one at a time while the item is created.
    Component {
        id: replyComponent
        ChatSingleLineTextItem {
            property int displayedChanges: 0
            appearance: replyAppearance
            clip: true
            edited: false
            onDisplayedTextChanged: ++displayedChanges
        }
    }
    TestCase {
        id: testCase

        readonly property var appearanceProperties: ChatTextTestUtils.appearanceProperties
        property list<chatTextSegment> initialSegments
        function createStyledTemporary(component, parent, properties) {
            return ChatTextTestUtils.create(testCase, component, parent, properties)
        }
        name: "ChatSingleLineTextItem"
        when: windowShown

        function create(text, properties) {
            const item = createStyledTemporary(itemComponent, root, properties || {})
            verify(item)
            item.segments = MarkdownUtils.toChatTextSegments(text, {})
            return item
        }

        function test_semanticForegroundPrecedence() {
            const item = create("")
            item.appearance.color = "black"
            item.appearance.quoteColor = "red"
            item.appearance.linkColor = "blue"
            item.appearance.mentionColor = "lime"
            item.appearance.mentionBackground = "transparent"
            item.segments = [
                {text: "WWWW ", quoteLevel: 1},
                {text: "WWWW ", quoteLevel: 1, href: "https://status.app"},
                {text: "WWWW", quoteLevel: 1, href: "https://status.app", mention: true}
            ]
            let image = grabImage(item)
            for (const color of ["red", "blue", "lime"])
                verify(colorPixels(image, Qt.color(color)) > 2, "Missing semantic foreground " + color)
            item.appearance.quoteColor = "magenta"
            item.appearance.mentionColor = "yellow"
            image = grabImage(item)
            for (const color of ["magenta", "blue", "yellow"])
                verify(colorPixels(image, Qt.color(color)) > 2, "Missing updated foreground " + color)
        }

        function test_flatten_data() {
            return [
                {tag: "line breaks", source: "first\nsecond", expected: "first second"},
                {tag: "quote", source: "before\n> quoted\nafter", expected: "before > quoted after"},
                {tag: "quote continuation", source: "> outer\n> > inner", expected: "> outer > inner"},
                {tag: "fence", source: "before\n```js\none\ntwo\n```\nafter", expected: "before js one two after"},
                {tag: "separate fences", source: "```\none\n```\n```\ntwo\n```", expected: "one two"},
                {tag: "formatting", source: "**bold** *italic* ~~gone~~ `code`", expected: "bold italic gone code"},
                // Deliberate: every line break becomes one space and whitespace
                // is kept as written, so blank lines remain visible as gaps.
                {tag: "blank line", source: "first\n\nsecond", expected: "first  second"},
                {tag: "leading line breaks", source: "\n\nlead", expected: "  lead"},
                {tag: "trailing line breaks", source: "trail\n\n", expected: "trail  "},
                {tag: "spaces around line breaks", source: "a  \n\n  b", expected: "a      b"},
                {tag: "blank line after inline fence", source: "x\n```code```\n\ny", expected: "x code  y"}
            ]
        }
        function test_flatten(data) {
            const item = create(data.source)
            compare(item.displayedText, data.expected)
            verify(!item.truncated)
            verify(item.contentHeight > 0)
        }
        // One height for text, emoji, inline code and fallback scripts, so
        // reply rows neither differ by content nor jump while resizing.
        function test_heightIndependentOfContent() {
            const height = create("hello").contentHeight
            verify(height > 0)
            for (const source of ["hello 😀", "`code`", "**bold**", "مرحبا", "שלום", "hello 😀 `code` مرحبا"])
                compare(create(source).contentHeight, height, source)
            compare(create("hello", {edited: true}).contentHeight, height)
        }

        function test_heightIndependentOfWidth() {
            const item = create("hello **world** 😀 `end`")
            const height = item.contentHeight
            for (const width of [40, 100, 160, 900]) {
                item.width = width
                compare(item.contentHeight, height, `at width ${width}`)
            }
        }

        // Measure only the unchanged word, using its actual font rather than
        // a fixed pixel window. Emoji/code/fallback glyphs are outside it.
        function inkRows(item) {
            referenceMetrics.font = item.appearance.font
            const wordWidth = referenceMetrics.advanceWidth("hello")
            const image = grabImage(item)
            const scale = image.width / item.width
            let top = image.height, bottom = -1
            for (let y = 0; y < image.height; ++y) {
                for (let x = 0; x < Math.min(image.width, Math.floor(wordWidth * scale)); ++x) {
                    const c = image.pixel(x, y)
                    if (c.a > 0.5 && c.r > 0.5 && c.g < 0.5 && c.b < 0.5) {
                        top = Math.min(top, y)
                        bottom = Math.max(bottom, y)
                        break
                    }
                }
            }
            return {top: top / scale, bottom: bottom / scale}
        }

        function test_baselineIndependentOfContent_data() {
            return [
                {tag: "emoji", source: "hello 😀"},
                {tag: "code", source: "hello `code`"},
                {tag: "combining", source: "hello a\u0301"},
                {tag: "fallback", source: "hello مرحبا"}
            ]
        }

        function test_baselineIndependentOfContent(data) {
            const item = create("hello", {color: "red"})
            const plain = inkRows(item)
            verify(plain.bottom > plain.top)
            item.segments = MarkdownUtils.toChatTextSegments(data.source, {})
            const ink = inkRows(item)
            verify(ink.bottom > ink.top)
            compare(ink.top, plain.top, data.source)
            compare(ink.bottom, plain.bottom, data.source)
        }

        function test_baselineIndependentOfWidth_data() {
            return test_baselineIndependentOfContent_data()
        }

        function test_baselineMatchesBetweenItems_data() {
            return [{tag: "plain", source: "hello"}].concat(test_baselineIndependentOfContent_data())
        }

        function test_baselineMatchesBetweenItems(data) {
            const plainItem = create("hello", {color: "red"})
            const plain = inkRows(plainItem)
            // grabImage includes overlapping siblings. Hide the reference so
            // doubled antialiasing cannot change the measured ink boundary.
            plainItem.visible = false
            const ink = inkRows(create(data.source, {color: "red"}))
            verify(plain.bottom > plain.top)
            verify(ink.bottom > ink.top)
            compare(ink.top, plain.top, data.source)
            compare(ink.bottom, plain.bottom, data.source)
        }

        function test_baselineIndependentOfWidth(data) {
            const item = create(data.source + " trailing text", {color: "red"})
            const full = inkRows(item)
            const height = item.contentHeight
            referenceMetrics.font = item.appearance.font
            const narrow = Math.ceil(referenceMetrics.advanceWidth("hello …"))
            for (const width of [narrow, 900, narrow, 900]) {
                item.width = width
                verify(item.displayedText.startsWith("hello"))
                compare(item.truncated, width === narrow)
                const ink = inkRows(item)
                compare(ink.top, full.top, `at width ${width}`)
                compare(ink.bottom, full.bottom, `at width ${width}`)
                compare(item.contentHeight, height, `at width ${width}`)
            }
        }

        function test_resizeAndRestore() {
            const item = create("A **bold** preview with `monospace` and a long suffix")
            const full = item.displayedText
            const naturalWidth = item.implicitWidth
            const height = item.contentHeight
            item.width = 140
            verify(item.truncated)
            verify(item.displayedText.endsWith("…"))
            compare(item.implicitWidth, naturalWidth)
            verify(item.contentHeight <= height + 1)
            item.width = 900
            compare(item.displayedText, full)
            verify(!item.truncated)
            item.width = 0
            compare(item.displayedText, "")
            verify(item.truncated)
            item.width = 1
            compare(item.displayedText, "")
            item.width = 900
            compare(item.displayedText, full)
        }
        function test_unicode_data() {
            return [
                {tag: "family", cluster: "👨‍👩‍👧‍👦"},
                {tag: "skin", cluster: "👍🏽"},
                {tag: "flag", cluster: "🇵🇱"},
                {tag: "keycap", cluster: "1️⃣"},
                {tag: "combining", cluster: "e\u0301"},
                {tag: "arabic", cluster: "مرحبا"}
            ]
        }
        function test_unicode(data) {
            const item = create(data.cluster.repeat(100))
            for (let width = 1; width < 240; width += 7) {
                item.width = width
                const display = item.displayedText
                verify(display === "" || display.endsWith("…"))
                const prefix = display.slice(0, -1)
                // The first five samples each consist of one grapheme cluster.
                if (data.tag !== "arabic")
                    compare(prefix.length % data.cluster.length, 0)
            }
        }
        function test_mixedFormatsFit() {
            const original = [
                {text: "Bold WWWWW ", bold: true},
                {text: "monospace code ", code: true},
                {text: "👨‍👩‍👧‍👦 combining e\u0301 and suffix"}
            ]
            const item = create("", {segments: original})
            item.segments = original
            for (let width = 15; width < 260; width += 9) {
                item.width = width
                verify(item.truncated)
                const text = item.displayedText
                if (!text.length)
                    continue
                let remaining = text.length - 1
                let visible = []
                for (const segment of original) {
                    const length = Math.min(remaining, segment.text.length)
                    if (length > 0)
                        visible.push(Object.assign({}, segment, {text: segment.text.slice(0, length)}))
                    remaining -= length
                }
                visible.push({text: "…"})
                const measurement = createStyledTemporary(itemComponent, root, {
                    segments: visible
                })
                verify(measurement.implicitWidth <= width + 0.01,
                       "Formatted display must fit width " + width)
                measurement.destroy()
            }
        }
        // A marker-only quote keeps its "> " prefix in the reply preview.
        function test_markerOnlyQuote_data() {
            return [
                {tag: "standalone", source: "> ", displayed: "> "},
                {tag: "after-text", source: "before\n> ", displayed: "before > "}
            ]
        }

        function test_markerOnlyQuote(data) {
            compare(create(data.source).displayedText, data.displayed)
        }

        function test_nestedQuoteSegments() {
            const item = create("")
            item.segments = [
                {text: "outer", quoteLevel: 1},
                {text: "inner", quoteLevel: 2, newBlock: true},
                {text: "back", quoteLevel: 1, newBlock: true}
            ]
            compare(item.displayedText, "> outer > > inner > back")
        }
        function colorPixels(image, target) {
            let pixels = 0
            for (let x = 0; x < image.width; ++x) {
                for (let y = 0; y < image.height; ++y) {
                    const color = image.pixel(x, y)
                    if (color.a > 0.5 && Math.abs(color.r - target.r) < 0.15
                            && Math.abs(color.g - target.g) < 0.15
                            && Math.abs(color.b - target.b) < 0.15)
                        pixels++
                }
            }
            return pixels
        }
        function test_paintsFormattingAndAppearanceChanges() {
            const item = create("", {width: 300, quoteColor: "red", codeBackground: "blue", mentionBackground: "lime"})
            item.segments = [
                {text: "mention", href: "https://status.app", quoteLevel: 1, mention: true},
                {text: "code", codeBlock: true}
            ]
            let image = grabImage(item)
            verify(colorPixels(image, Qt.color("red")) > 2)
            verify(colorPixels(image, Qt.color("lime")) > 20)
            verify(colorPixels(image, Qt.color("blue")) > 20)
            item.appearance.quoteColor = "magenta"
            item.appearance.codeBackground = "yellow"
            image = grabImage(item)
            compare(colorPixels(image, Qt.color("red")), 0)
            compare(colorPixels(image, Qt.color("blue")), 0)
            verify(colorPixels(image, Qt.color("magenta")) > 2)
            verify(colorPixels(image, Qt.color("yellow")) > 20)
        }
        // An inline link's label takes the inline link colours, a mention the
        // mention ones, so a quote shows an inline link as its message does.
        function test_inlineLinkColorsApartFromMentions() {
            const item = create("", {width: 400, mentionColor: "black", mentionBackground: "lime",
                                     inlineLinkColor: "black", inlineLinkBackground: "red"})
            item.segments = [{text: "@alice", href: "//0xabc", mention: true}, {text: " "},
                             {text: "Status", href: "https://status.app/cc/x", mention: true, inlineIconOffsets: [0]}]
            let image = grabImage(item)
            verify(colorPixels(image, Qt.color("lime")) > 20)
            verify(colorPixels(image, Qt.color("red")) > 20)
            item.appearance.inlineLinkBackground = "blue"
            image = grabImage(item)
            compare(colorPixels(image, Qt.color("red")), 0)
            verify(colorPixels(image, Qt.color("blue")) > 20)
            verify(colorPixels(image, Qt.color("lime")) > 20)
        }

        // An inline link's background is the item's own, rounded where the
        // link starts and ends, as ChatTextItem paints it.
        readonly property string pillLabel: "Status \u203a general"
        function pill(href) {
            return {text: pillLabel, href: href ?? "https://status.app/cc/x", mention: true,
                    inlineIconOffsets: [0]}
        }

        function test_inlineLinkBackground() {
            const item = create("", {width: 400})
            item.segments = [{text: "See "}, pill(), {text: " now"}]
            const rects = item.inlineLinkRects()
            compare(rects.length, 1)
            const background = rects[0].rect
            compare(rects[0].href, "https://status.app/cc/x")
            verify(rects[0].roundLeft)
            verify(rects[0].roundRight)
            // The whole link, its icon included.
            const icon = item.inlineIconRects[0].rect
            verify(background.x < icon.x)
            verify(background.x + background.width > icon.x + icon.width + 20)
            verify(background.y <= icon.y)
            verify(background.y + background.height >= icon.y + icon.height)
            verify(background.y + background.height <= item.height + 0.5)
            // The label before it isn't covered.
            verify(background.x > 10)
        }

        function test_mentionKeepsItsBackground() {
            const item = create("", {width: 400})
            item.segments = [{text: "@alice", href: "//0xabc", mention: true}]
            compare(item.inlineLinkRects().length, 0)
        }

        function test_inlineLinkBackgroundSquareWhereCut() {
            const item = create("", {width: 900})
            item.segments = [{text: "See "}, pill()]
            const whole = item.inlineLinkRects()[0].rect
            item.width = whole.x + whole.width / 2
            verify(item.truncated)
            const rects = item.inlineLinkRects()
            compare(rects.length, 1)
            verify(rects[0].roundLeft)
            verify(!rects[0].roundRight, "cut by the elision")
            verify(rects[0].rect.width < whole.width)
            // Cut before the link: none.
            item.width = whole.x / 2
            compare(item.inlineLinkRects().length, 0)
        }

        function test_inlineLinkBackgroundSquareWhereCapped_data() {
            return [{tag: "one line", maximumLineCount: 1},
                    {tag: "lines", maximumLineCount: 20}]
        }

        function test_inlineLinkBackgroundSquareWhereCapped(data) {
            // A label past the preview length: the cut is no end of the link,
            // even where all that is kept fits.
            const item = create("", {width: 20000, maximumLineCount: data.maximumLineCount})
            const long = Object.assign(pill(), {text: "abcd ".repeat(150)})
            item.segments = [{text: "See "}, long]
            verify(item.truncated)
            const rects = item.inlineLinkRects()
            verify(rects.length > 0)
            verify(rects[0].roundLeft)
            verify(!rects[rects.length - 1].roundRight, "cut by the preview length")
        }

        function test_inlineLinkBackgroundRightToLeft() {
            const item = create("", {width: 400})
            item.segments = [{text: "\u05e9\u05dc\u05d5\u05dd "}, pill()]
            const rects = item.inlineLinkRects()
            compare(rects.length, 1)
            verify(rects[0].roundLeft)
            verify(rects[0].roundRight)
            verify(rects[0].rect.x > 100, "at the right edge")
        }

        function test_inlineLinkBackgroundOnWrappedLines() {
            const item = create("", {width: 900, maximumLineCount: 3})
            item.segments = [{text: "See "}, pill()]
            const whole = item.inlineLinkRects()[0].rect
            // The link wraps after its first word.
            item.width = whole.x + whole.width * 0.6
            verify(!item.truncated)
            const rects = item.inlineLinkRects()
            compare(rects.length, 2)
            verify(rects[0].roundLeft)
            verify(!rects[0].roundRight, "cut by the line break")
            verify(!rects[1].roundLeft, "cut by the line break")
            verify(rects[1].roundRight)
            verify(rects[1].rect.y >= rects[0].rect.y + rects[0].rect.height - 0.5)
            compare(rects[1].rect.x, 0)
            // Not over the space before the break.
            verify(rects[0].rect.x + rects[0].rect.width <= item.width)
        }

        // In wrapped lines the background takes the appearance's line height,
        // centred on the text, and the link's ends are padded as much: its
        // first icon has the same room on every side.
        function test_inlineLinkPaddingOnWrappedLines() {
            const lineHeight = create("hello").contentHeight + 12
            const item = create("", {width: 900, maximumLineCount: 3, lineHeight: lineHeight})
            item.segments = [{text: "See "}, pill()]
            const background = item.inlineLinkRects()[0].rect
            const icon = item.inlineIconRects[0].rect
            fuzzyCompare(background.height, lineHeight, 1)
            const above = icon.y - background.y
            const below = background.y + background.height - icon.y - icon.height
            fuzzyCompare(above, below, 1)
            fuzzyCompare(icon.x - background.x, above, 1.5)
        }

        // The horizontal extent of the painted text, in item coordinates.
        function inkExtent(item) {
            const image = grabImage(item)
            const scale = image.width / item.width
            const ink = Qt.color("red")
            let left = image.width, right = -1
            for (let x = 0; x < image.width; ++x) {
                for (let y = 0; y < image.height; ++y) {
                    const c = image.pixel(x, y)
                    if (c.a > 0.5 && Math.abs(c.r - ink.r) < 0.3 && c.g < 0.5 && c.b < 0.5) {
                        left = Math.min(left, x)
                        right = Math.max(right, x)
                        break
                    }
                }
            }
            verify(right >= 0, "the text must be painted")
            return {left: left / scale, right: (right + 1) / scale}
        }

        // A right-to-left paragraph sits at the right edge, as Text aligns it,
        // and stays there when a resize reuses the cached layout.
        function test_alignmentFollowsDirection_data() {
            return [
                {tag: "ltr", source: "Hello world", rtl: false},
                {tag: "arabic", source: "مرحبا بالعالم", rtl: true},
                {tag: "hebrew", source: "שלום עולם", rtl: true},
                {tag: "rtl-quote", source: "> مرحبا بالعالم", rtl: true},
                {tag: "rtl-with-ltr-words", source: "تم إصلاح Status في الإصدار", rtl: true},
                {tag: "ltr-with-rtl-words", source: "The greeting is مرحبا", rtl: false}
            ]
        }

        function test_alignmentFollowsDirection(data) {
            const item = create(data.source, {width: 400, color: "red", quoteColor: "red"})
            verify(!item.truncated)
            for (const width of [400, 500]) {
                item.width = width
                const ink = inkExtent(item)
                if (data.rtl) {
                    verify(ink.right > width - 6, `right edge ${ink.right} at width ${width}`)
                    verify(ink.left > width / 3, `left edge ${ink.left} at width ${width}`)
                } else {
                    verify(ink.left < 6, `left edge ${ink.left} at width ${width}`)
                    verify(ink.right < width * 2 / 3, `right edge ${ink.right} at width ${width}`)
                }
            }
        }

        function test_truncatedRightToLeftFillsFromTheRight() {
            const item = create("هذا رد طويل بما يكفي بحيث يجب على المعاينة قطعه وإضافة علامة الحذف في نهايته",
                                {width: 240, color: "red"})
            verify(item.truncated)
            const ink = inkExtent(item)
            verify(ink.right > item.width - 6, `right edge ${ink.right}`)
        }

        // A cut inside a cursive word keeps the last letter's joining form: a
        // zero-width joiner precedes the ellipsis, as in Text's eliding.
        function test_elisionKeepsCursiveJoining_data() {
            return [
                {tag: "arabic", source: "ب".repeat(200), joiner: true},
                {tag: "arabic-bold", source: "**" + "ب".repeat(200) + "**", joiner: true},
                {tag: "latin", source: "b".repeat(200), joiner: false}
            ]
        }

        function test_elisionKeepsCursiveJoining(data) {
            const item = create(data.source, {width: 200})
            verify(item.truncated)
            const shown = item.displayedText
            verify(shown.endsWith("\u2026"))
            compare(shown.endsWith("\u200D\u2026"), data.joiner)
            compare(shown.split("\u200D").length - 1, data.joiner ? 1 : 0)
        }

        // Built once, when complete, not once per property as it arrives.
        function test_builtOnceWhenComplete() {
            const item = createTemporaryObject(replyComponent, root, {
                width: 300, segments: MarkdownUtils.toChatTextSegments("hello **world** 😀", {})})
            verify(!!item)
            compare(item.displayedChanges, 1)
            compare(item.displayedText, "hello world 😀")
        }

        // A long message is cut at the preview length: the preview is elided
        // at any width, while the accessible text keeps the whole message.
        function test_capPreservesGraphemes_data() {
            const rows = []
            for (const cluster of ["👨‍👩‍👧‍👦", "👍🏽", "🇵🇱", "a\u0301", "1️⃣"]) {
                for (const split of [false, true])
                    rows.push({tag: cluster + (split ? "-segments" : ""), cluster, split})
            }
            return rows
        }

        function test_capPreservesGraphemes(data) {
            const splitAt = data.cluster.codePointAt(0) > 0xffff ? 2 : 1
            const prefix = "x".repeat(512 - splitAt)
            const item = create("", {width: 20000})
            item.segments = data.split
                ? [{text: prefix + data.cluster.slice(0, splitAt)},
                   {text: data.cluster.slice(splitAt) + "tail", bold: true}]
                : [{text: prefix + data.cluster + "tail"}]
            compare(item.displayedText, prefix + "…")
            verify(item.truncated)
            compare(item.text, prefix + data.cluster + "tail")

            // A complete cluster ending exactly at the limit must survive.
            const exact = "x".repeat(512 - data.cluster.length) + data.cluster
            item.segments = [{text: exact + "tail"}]
            compare(item.displayedText, exact + "…")
        }

        function test_capOmitsOversizedCluster() {
            const cluster = "a" + "\u0301".repeat(600)
            const item = create("", {width: 20000})
            item.segments = [{text: cluster}, {text: "tail"}]
            compare(item.displayedText, "…")
            verify(item.truncated)
            verify(item.contentHeight > 0)
            compare(item.text, cluster + "tail")
        }

        function test_capAfterNormalizedNewlines() {
            const item = create("", {width: 20000})
            const prefix = "\r\n".repeat(511)
            item.segments = [{text: prefix + "a\u0301tail"}]
            compare(item.displayedText, " ".repeat(511) + "…")
        }

        function test_longTextIsCut_data() {
            return [
                {tag: "narrow", width: 300},
                {tag: "wider-than-the-cut-text", width: 200000}
            ]
        }

        function test_longTextIsCut(data) {
            const source = "word ".repeat(1000).trim()
            const item = create(source, {width: data.width})
            verify(item.truncated)
            verify(item.displayedText.endsWith("\u2026"))
            verify(item.displayedText.length <= 513, `shown ${item.displayedText.length} characters`)
            compare(item.text, source)
            const before = item.contentHeight
            item.width = 100
            compare(item.contentHeight, before)
        }

        function test_cutTextDropsTheEditedMarker() {
            const item = create("word ".repeat(1000), {width: 200000, edited: true})
            verify(item.displayedText.endsWith("\u2026"))
            verify(item.displayedText.indexOf(item.appearance.editedMarkerText) < 0)
            verify(item.text.endsWith(item.appearance.editedMarkerText))
        }

        // The cut never splits a surrogate pair: an emoji straddling it is
        // left out whole.
        function test_cutKeepsSurrogatePairsWhole_data() {
            return [
                {tag: "emoji", source: "a".repeat(511) + "😀" + "b".repeat(100)},
                {tag: "code", source: "`" + "a".repeat(511) + "𝔸" + "b".repeat(100) + "`"}
            ]
        }

        function test_cutKeepsSurrogatePairsWhole(data) {
            const item = create(data.source, {width: 200000})
            compare(item.displayedText, "a".repeat(511) + "\u2026")
        }

        function test_mixedDirection() {
            const item = create("مرحبا بالعالم **bold** [رابط طويل](https://status.app) نهاية", {width: 180})
            verify(item.truncated)
            verify(item.displayedText.endsWith("…"))
            item.width = 900
            verify(!item.truncated)
            verify(item.displayedText.includes("رابط طويل"))
        }
        function test_emptyAndExplicitSeparators() {
            const item = create("")
            compare(item.contentHeight, 0)
            compare(item.displayedText, "")
            verify(!item.truncated)
            item.segments = [{text: "a\r\nb\u2028c\u2029d"}]
            compare(item.displayedText, "a b c d")
            item.segments = []
            compare(item.displayedText, "")
            compare(item.contentHeight, 0)
        }
        function test_editedParticipatesInElision() {
            const item = create("message", {edited: true})
            compare(item.displayedText, "message (edited)")
            item.width = 70
            verify(item.truncated)
            verify(item.displayedText.endsWith("…"))
            item.width = 900
            compare(item.displayedText, "message (edited)")
            item.edited = false
            compare(item.displayedText, "message")
        }
        function test_fontAndFormattingChange() {
            const item = create("**MMMMMMMMMM** `iiiiiiiiii`", {width: 200})
            item.appearance.font.pixelSize = 40
            verify(item.truncated)
            item.appearance.font.pixelSize = 8
            verify(!item.truncated)
            item.width = 60
            item.appearance.codeFontFamily = "serif"
            verify(item.displayedText.endsWith("…"))
            item.appearance.linkColor = "red"
            item.appearance.codeBackground = "yellow"
            verify(item.contentHeight > 0)
        }
        function test_inputPassesThrough() {
            const fixture = createStyledTemporary(inputFixture, root)
            verify(fixture)
            const spy = createStyledTemporary(clickSpy, root, {target: fixture.mouseArea})
            verify(spy.valid)
            mouseClick(fixture.textItem, 10, 10)
            compare(spy.count, 1)
            const touch = touchEvent(fixture.textItem)
            touch.press(0, fixture.textItem, 10, 10).commit()
            touch.release(0, fixture.textItem, 10, 10).commit()
            compare(spy.count, 2)
            verify(!fixture.textItem.activeFocus)
        }
        function test_automaticEmojiSizeFollowsFont() {
            const item = create("😎😎")
            for (const family of ["sans-serif", "serif"]) {
                for (const size of [12, 24, 16]) {
                    item.appearance.font.family = family
                    item.appearance.font.pixelSize = size
                    referenceMetrics.font = item.appearance.font
                    referenceEmoji.font = item.appearance.font
                    referenceEmoji.text = '<span style="font-size: '
                        + Math.round(referenceMetrics.height) + 'px">😎😎</span>'
                    verify(Math.abs(item.implicitWidth - referenceEmoji.implicitWidth) <= 1,
                           "Emoji width must follow rounded font line height")
                }
            }
        }
        function test_emojiOnlyDoesNotEnlarge() {
            const item = create("😎😎")
            verify(item.contentHeight < 40)
        }
        // An inline link's label reserves room for its icons, and reports
        // where they sit for QML to place them.
        function test_inlineLinkIcons() {
            const item = create("")
            const label = "Status \u203a general"
            item.segments = [{text: "See "},
                             {text: label, href: "https://status.app/cc/x", mention: true,
                              inlineIconOffsets: [0, label.length]},
                             {text: " now"}]
            compare(item.text, "See " + label + " now")
            compare(item.inlineIconCount, 2)
            const rects = item.inlineIconRects
            compare(rects[0].href, "https://status.app/cc/x")
            compare(rects[0].iconIndex, 0)
            compare(rects[1].iconIndex, 1)
            for (const placement of rects) {
                verify(placement.rect.width > 0)
                compare(placement.rect.width, placement.rect.height)
                verify(placement.rect.y >= 0)
                verify(placement.rect.y + placement.rect.height <= item.height + 0.5)
            }
            verify(rects[1].rect.x > rects[0].rect.x + rects[0].rect.width)
            // The icon room widens the label.
            const plain = create("See " + label + " now")
            verify(item.implicitWidth > plain.implicitWidth + 2 * rects[0].rect.width - 1)

            // An icon the elision cuts off is left out, and comes back.
            item.width = rects[1].rect.x
            compare(item.inlineIconCount, 1)
            item.width = 900
            compare(item.inlineIconCount, 2)

            item.segments = MarkdownUtils.toChatTextSegments("plain", {})
            compare(item.inlineIconCount, 0)
        }

        function test_inlineLinkIconsFollowRightToLeftAlignment() {
            const item = create("")
            item.segments = [{text: "\u05e9\u05dc\u05d5\u05dd "},
                             {text: "Status", href: "https://status.app/cc/x", mention: true, inlineIconOffsets: [0]}]
            compare(item.inlineIconCount, 1)
            const x = item.inlineIconRects[0].rect.x
            item.width = 600
            tryCompare(item, "inlineIconCount", 1)
            fuzzyCompare(item.inlineIconRects[0].rect.x, x - 300, 1)
        }

        // maximumLineCount wraps the text into a few lines, as the chat
        // input's reply preview shows it, and elides the last one.
        readonly property string longText: "The quick brown fox jumps over the lazy dog. ".repeat(12)

        function test_linesShortTextStaysOnOneLine() {
            const oneLine = create("hello world")
            const item = create("hello world", {maximumLineCount: 3})
            verify(!item.truncated)
            compare(item.displayedText, "hello world")
            compare(item.contentHeight, oneLine.contentHeight)
        }

        function test_linesWrapAndElideTheLast() {
            const oneLine = create("hello").contentHeight
            const item = create(longText, {width: 300, maximumLineCount: 3})
            verify(item.truncated)
            verify(item.displayedText.endsWith("\u2026"))
            // Far more than one line holds, far less than the whole text.
            verify(item.displayedText.length > 2 * create(longText, {width: 300}).displayedText.length)
            verify(item.displayedText.length < longText.length)
            fuzzyCompare(item.contentHeight, 3 * oneLine, 2)
            compare(item.implicitHeight, item.contentHeight)
        }

        function test_linesFollowTheWidth() {
            const oneLine = create("hello").contentHeight
            const text = "The quick brown fox jumps over the lazy dog"
            const item = create(text, {width: 900, maximumLineCount: 3})
            compare(item.contentHeight, oneLine)
            item.width = item.implicitWidth * 0.6
            verify(!item.truncated)
            fuzzyCompare(item.contentHeight, 2 * oneLine, 2)
            item.width = 30
            verify(item.truncated)
            fuzzyCompare(item.contentHeight, 3 * oneLine, 2)
            item.width = 900
            verify(!item.truncated)
            compare(item.displayedText, text)
            compare(item.contentHeight, oneLine)
        }

        function test_linesTakeTheAppearanceLineHeight() {
            const oneLine = create("hello").contentHeight
            const item = create(longText, {width: 300, maximumLineCount: 2, lineHeight: oneLine + 10})
            fuzzyCompare(item.contentHeight, 2 * (oneLine + 10), 2)
            item.appearance.lineHeight = oneLine + 20
            fuzzyCompare(item.contentHeight, 2 * (oneLine + 20), 2)
        }

        function test_linesOfALongTextAreCut() {
            const item = create("word ".repeat(400), {width: 2000, maximumLineCount: 3})
            verify(item.truncated)
            verify(item.displayedText.endsWith("\u2026"))
        }

        function test_linesStartAtTheRightWhenRightToLeft() {
            const item = create("هذا رد طويل بما يكفي بحيث يجب على المعاينة قطعه وإضافة علامة الحذف في نهايته ".repeat(3),
                                {width: 240, color: "red", maximumLineCount: 3})
            verify(item.truncated)
            const ink = inkExtent(item)
            verify(ink.right > item.width - 6, `right edge ${ink.right}`)
        }

        function test_linesPlaceInlineLinkIcons() {
            const label = "Status \u203a general"
            const link = {text: label, href: "https://status.app/cc/x", mention: true, inlineIconOffsets: [0]}
            const item = create("", {width: 300, maximumLineCount: 3})
            item.segments = [link, {text: " " + "filler ".repeat(6)}, link]
            verify(!item.truncated)
            compare(item.inlineIconCount, 2)
            const rects = item.inlineIconRects
            // The first on the first line, the second lines below.
            verify(rects[0].rect.y < create("hello").contentHeight)
            verify(rects[1].rect.y > rects[0].rect.y + rects[0].rect.height)
            for (const placement of rects)
                verify(placement.rect.y + placement.rect.height <= item.height + 0.5)

            // Cut off with the line it is on, and back.
            const line = Math.floor(rects[1].rect.y / create("hello").contentHeight)
            verify(line >= 1)
            item.maximumLineCount = line
            verify(item.truncated)
            compare(item.inlineIconCount, 1)
            item.maximumLineCount = 3
            compare(item.inlineIconCount, 2)
        }

        function test_linesBackToOne() {
            const item = create(longText, {width: 300, maximumLineCount: 3})
            const lines = item.contentHeight
            item.maximumLineCount = 1
            verify(item.contentHeight < lines / 2)
            compare(item.contentHeight, create(longText, {width: 300}).contentHeight)
            compare(item.displayedText, create(longText, {width: 300}).displayedText)
        }

        // The trailing text is never elided: the ellipsis goes before it.
        function test_trailingText_data() {
            return [{tag: "one line", lines: 1}, {tag: "three lines", lines: 3}]
        }

        function test_trailingText(data) {
            const item = create("hello", {maximumLineCount: data.lines, trailingText: "2 Images"})
            verify(!item.truncated)
            compare(item.displayedText, "hello 2 Images")
            compare(item.text, "hello 2 Images")

            item.segments = MarkdownUtils.toChatTextSegments(longText, {})
            item.width = 300
            verify(item.truncated)
            verify(item.displayedText.endsWith("\u2026 2 Images"), item.displayedText)
            verify(item.text.endsWith(" 2 Images"))

            item.segments = []
            compare(item.displayedText, "2 Images")
            compare(item.text, "2 Images")

            item.trailingText = ""
            compare(item.displayedText, "")
        }

        function test_trailingTextAfterTheEditedMarker() {
            const item = create("hello", {edited: true, trailingText: "Sticker"})
            compare(item.displayedText, "hello (edited) Sticker")
        }

        function test_trailingTextInTheMarkerColour() {
            const item = create("", {width: 300, color: "black", editedMarkerColor: "red"})
            item.trailingText = "WWWW"
            verify(colorPixels(grabImage(item), Qt.color("red")) > 2)
        }

        function test_trailingTextAfterACutText() {
            const item = create("word ".repeat(400), {width: 2000, trailingText: "Sticker"})
            verify(item.truncated)
            verify(item.displayedText.endsWith("\u2026 Sticker"))
        }

        function test_continuousResize() {
            const item = create("**Bold text** with a 👨‍👩‍👧‍👦 family and `code`, plus a long ending")
            for (const direction of [1, -1]) {
                for (let i = 20; i < 500; ++i) {
                    const width = direction === 1 ? i : 515 - i
                    item.width = width
                    verify(item.displayedText.length > 0)
                    verify(item.implicitWidth > 0)
                }
            }
        }
    }
}
