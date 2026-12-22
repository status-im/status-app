#include "StatusQ/chatsinglelinetextitem.h"
#include "chattextaccessibility.h"
#include "roundedrectnode.h"
#include "StatusQ/chattextformat.h"
#include "StatusQ/markdownast.h"
#include <QFontMetricsF>
#include <QTextBoundaryFinder>
#include <QQuickWindow>
#include <QSGRectangleNode>
#include <QSGRendererInterface>
#include <QSGTextNode>
#include <QtMath>
#include <limits>
#include <utility>

namespace {
// The inline link backgrounds, then the text over them.
class TextNode : public QSGNode
{
public:
    quint64 revision = 0;
    QPointF position;
    qreal devicePixelRatio = 0;
    QSGNode* backgrounds = nullptr;
    QSGTextNode* text = nullptr;
};

// Whether the character at `pos` (past combining marks) joins the one before
// it, as QTextEngine's nextCharJoins decides for elided text.
bool nextCharJoins(const QString& text, int pos)
{
    while (pos < text.size() && text.at(pos).category() == QChar::Mark_NonSpacing)
        ++pos;
    if (pos == text.size())
        return false;
    const QChar::JoiningType joining = text.at(pos).joiningType();
    return joining != QChar::Joining_None && joining != QChar::Joining_Transparent;
}
}

ChatSingleLineTextItem::ChatSingleLineTextItem(QQuickItem* parent)
    : QQuickItem(parent)
{
    connectAppearance();
    setFlag(ItemHasContents);
    m_layout.setCacheEnabled(true);
    ChatTextAccessibility::track(this);
}

QString ChatSingleLineTextItem::text() const
{
    QString text = ChatTextFormat::plainText(m_segments,
                                             m_edited ? m_appearance->editedMarkerText() : QString());
    if (!m_trailingText.isEmpty())
        text += (text.isEmpty() ? QString() : QStringLiteral(" ")) + m_trailingText;
    return text;
}

void ChatSingleLineTextItem::setSegments(const QList<ChatTextSegment>& value)
{
    if (m_segments == value)
        return;
    m_segments = value;
    rebuild();
    emit segmentsChanged();
    emit textChanged();
    ChatTextAccessibility::update(this);
}

void ChatSingleLineTextItem::setEdited(bool value)
{
    if (m_edited == value)
        return;
    m_edited = value;
    rebuild();
    emit editedChanged();
    emit textChanged();
    ChatTextAccessibility::update(this);
}

void ChatSingleLineTextItem::setMaximumLineCount(int value)
{
    value = qMax(1, value);
    if (m_maximumLineCount == value)
        return;
    m_maximumLineCount = value;
    rebuild();
    emit maximumLineCountChanged();
}

void ChatSingleLineTextItem::setTrailingText(const QString& value)
{
    if (m_trailingText == value)
        return;
    m_trailingText = value;
    rebuild();
    emit trailingTextChanged();
    emit textChanged();
    ChatTextAccessibility::update(this);
}

void ChatSingleLineTextItem::componentComplete()
{
    QQuickItem::componentComplete();
    if (m_rebuildPending)
        rebuild();
}

// A preview shows one line of a few hundred pixels at most, so the text is cut
// well past what any width can show: 512 characters of even the narrowest
// glyphs span far more than a preview. A long message then costs no more than
// a short one to flatten, measure and shape.
static constexpr qsizetype kPreviewLength = 512;
// One complete code point beyond the cap lets the boundary finder distinguish
// a real boundary from the artificial end of the collected prefix.
static constexpr qsizetype kPreviewBufferLength = kPreviewLength + 2;

void ChatSingleLineTextItem::rebuild()
{
    // Properties arrive one at a time while the item is created, segments
    // usually before the appearance: shaping for each would lay the text out
    // with the default appearance first, only to throw it away.
    if (!isComponentComplete()) {
        m_rebuildPending = true;
        return;
    }
    m_rebuildPending = false;
    m_capped = false;
    m_text.clear();
    m_formats.clear();
    m_inlineIcons.clear();
    m_inlineSpans.clear();
    int emojiSize = -1;
    bool afterCode = false;
    int quote = 0;
    int blockQuoteLevel = 0;
    const auto append = [this](QStringView text, const QTextCharFormat& format, bool limited = true) {
        if (limited && text.size() > kPreviewBufferLength - m_text.size()) {
            const qsizetype room = qMax(qsizetype(0), kPreviewBufferLength - m_text.size());
            text = text.left(room);
            m_capped = true;
        }
        if (text.isEmpty())
            return;
        m_formats.append({int(m_text.size()), int(text.size()), format});
        m_text += text;
    };
    for (const auto& segment : std::as_const(m_segments)) {
        // Past the preview length: the rest is never shown.
        if (m_capped || m_text.size() >= kPreviewBufferLength) {
            if (!segment.text.isEmpty()) {
                m_capped = true;
                break;
            }
            continue;
        }
        const bool code = segment.codeBlock();
        const bool boundary = !m_text.isEmpty() && (code || afterCode || segment.newBlock());
        if (m_text.isEmpty() || boundary)
            blockQuoteLevel = segment.quoteLevel;
        if (boundary && !m_text.back().isSpace())
            append(QStringLiteral(" "), {});
        if (segment.quoteLevel > 0 && (m_text.isEmpty() || boundary || segment.quoteLevel > quote)) {
            QTextCharFormat prefix;
            prefix.setForeground(m_appearance->quoteColor());
            append(QStringLiteral("> ").repeated(segment.quoteLevel), prefix);
        }
        quote = segment.quoteLevel;
        afterCode = code;
        auto format = ChatTextFormat::emphasis(segment);
        if (segment.code() || code) {
            format.setFontFamilies({m_appearance->codeFontFamily()});
            format.setBackground(m_appearance->codeBackground());
        }
        const auto role = ChatTextFormat::foregroundRole(segment, blockQuoteLevel);
        // An inline link's label takes the inline link colours, as in the
        // message it quotes, a mention the mention ones.
        const bool inlineLink = !segment.inlineIconOffsets.isEmpty();
        // An inline link's background is painted by the item, rounded, as in
        // the message: see inlineBackgrounds().
        const bool pill = inlineLink && !segment.code() && !code;
        if (segment.mention() && !pill)
            format.setBackground(inlineLink ? m_appearance->inlineLinkBackground()
                                            : m_appearance->mentionBackground());
        if (role == ChatTextFormat::ForegroundRole::Mention)
            format.setForeground(inlineLink ? m_appearance->inlineLinkColor() : m_appearance->mentionColor());
        else if (role == ChatTextFormat::ForegroundRole::Link)
            format.setForeground(m_appearance->linkColor());
        else if (role == ChatTextFormat::ForegroundRole::Quote)
            format.setForeground(m_appearance->quoteColor());
        if (pill) {
            // An inline link's label, one line already: each icon reserves an
            // em-wide no-break space, glued to the label as ChatTextItem does.
            QTextCharFormat iconFormat = format;
            const QFontMetricsF metrics(format.font().resolve(m_appearance->font()));
            const qreal em = metrics.horizontalAdvance(QChar(0x2003));
            if (const qreal space = metrics.horizontalAdvance(QChar::Nbsp); space > 0) {
                iconFormat.setFontLetterSpacingType(QFont::PercentageSpacing);
                iconFormat.setFontLetterSpacing(100 * em / space);
            }
            // The narrow no-break spaces at the two ends pad the background as
            // much as it extends above and below an icon, as in ChatTextItem.
            QTextCharFormat paddingFormat = format;
            const qreal textHeight = metrics.ascent() + metrics.descent();
            const qreal padding = (qMax(linesHeight(), textHeight) - qMin(em, textHeight)) / 2;
            if (const qreal narrow = metrics.horizontalAdvance(QChar(0x202f)); padding > narrow) {
                paddingFormat.setFontLetterSpacingType(QFont::AbsoluteSpacing);
                paddingFormat.setFontLetterSpacing(padding - narrow);
            }
            const QString& label = segment.text;
            const int spanStart = int(m_text.size());
            const qsizetype iconsBefore = m_inlineIcons.size();
            int previous = 0;
            for (qsizetype i = 0; i < segment.inlineIconOffsets.size(); ++i) {
                const int offset = segment.inlineIconOffsets.at(i);
                if (offset < previous || offset > label.size())
                    continue;
                append(QStringView(label).mid(previous, offset - previous), format);
                if (i == 0)
                    append(QStringLiteral("\u202f"), paddingFormat);
                const int position = int(m_text.size());
                append(QString(QChar::Nbsp), iconFormat);
                // An icon that ends the label ends the inline link.
                append(QStringLiteral("\u202f"), offset == label.size() ? paddingFormat : format);
                append(QStringLiteral("\u2060"), format);
                if (position < m_text.size())
                    m_inlineIcons.append({position, segment.href, int(i)});
                previous = offset;
            }
            append(QStringView(label).mid(previous), format);
            // A final icon already has a trailing gap; labels need the same padding.
            if (m_inlineIcons.size() > iconsBefore && previous < label.size())
                append(QStringLiteral("\u202f"), paddingFormat);
            // A label cut by the buffer ends past it: it is square there.
            if (spanStart < m_text.size())
                m_inlineSpans.append({spanStart, m_capped ? std::numeric_limits<int>::max()
                                                          : int(m_text.size()), segment.href});
            continue;
        }
        // Cut before flattening and the emoji scan, so their cost is bounded too.
        const QStringView source = code ? QStringView(segment.text).trimmed() : QStringView(segment.text);
        const qsizetype room = kPreviewBufferLength - m_text.size();
        QString text;
        text.reserve(qMin(room, source.size()));
        qsizetype consumed = 0;
        while (consumed < source.size() && text.size() < room) {
            QChar c = source.at(consumed++);
            if (c == '\r' && consumed < source.size() && source.at(consumed) == '\n')
                ++consumed;
            if (c == '\n' || c == '\r' || c == QChar::LineSeparator || c == QChar::ParagraphSeparator)
                c = QLatin1Char(' ');
            text += c;
        }
        if (consumed < source.size())
            m_capped = true;
        // Emoji sizing retains each span's formatting and never enlarges an emoji-only preview.
        if (!segment.code() && !code && Markdown::clusterHasEmoji(text)) {
            if (emojiSize < 0)
                emojiSize = qRound(m_appearance->fontLineHeight());
            int from = 0;
            Markdown::forEachGraphemeCluster(text, [&](QStringView cluster, int start, int end) {
                if (Markdown::clusterHasEmoji(cluster)) {
                    append(text.mid(from, start - from), format);
                    auto emoji = format;
                    emoji.setProperty(QTextFormat::FontPixelSize, emojiSize);
                    append(text.mid(start, end - start), emoji);
                    from = end;
                }
                return true;
            });
            append(text.mid(from), format);
        } else
            append(text, format);
    }
    if (m_text.size() > kPreviewLength) {
        // Find boundaries across segment/format changes, with lookahead still
        // present. Cutting first would make an incomplete cluster look complete.
        QTextBoundaryFinder boundary(QTextBoundaryFinder::Grapheme, m_text);
        boundary.setPosition(kPreviewLength);
        const qsizetype end = boundary.isAtBoundary()
                ? kPreviewLength : qMax(qsizetype(0), boundary.toPreviousBoundary());
        m_text.truncate(end);
        while (!m_formats.isEmpty() && m_formats.last().start >= end)
            m_formats.removeLast();
        if (!m_formats.isEmpty())
            m_formats.last().length = qMin(m_formats.last().length, int(end) - m_formats.last().start);
        while (!m_inlineIcons.isEmpty() && m_inlineIcons.last().position >= end)
            m_inlineIcons.removeLast();
        // A link's span keeps its end: a cut is no end to round.
        while (!m_inlineSpans.isEmpty() && m_inlineSpans.last().start >= end)
            m_inlineSpans.removeLast();
        m_capped = true;
    }
    // A cut text is elided before its end, so the marker could only show
    // after an ellipsis. The accessible text keeps it either way.
    if (m_edited && !m_segments.isEmpty() && !m_capped) {
        QTextCharFormat marker;
        marker.setForeground(m_appearance->editedMarkerColor());
        marker.setProperty(QTextFormat::FontPixelSize, m_appearance->editedMarkerFontSize());
        append(QString(QLatin1Char(' ') + m_appearance->editedMarkerText()), marker, false);
    }
    m_contentLength = int(m_text.size());
    if (!m_trailingText.isEmpty()) {
        QTextCharFormat trailing;
        trailing.setForeground(m_appearance->editedMarkerColor());
        trailing.setProperty(QTextFormat::FontPixelSize, m_appearance->editedMarkerFontSize());
        // One line already, as the content is flattened to one.
        QString text = m_trailingText;
        text.replace(QLatin1Char('\r'), QLatin1Char(' ')).replace(QLatin1Char('\n'), QLatin1Char(' '));
        append(m_text.isEmpty() && !m_capped ? text : QLatin1Char(' ') + text, trailing, false);
    }
    m_boundaries = {0};
    // Cuts fall only in the content: the trailing text is never elided.
    QTextBoundaryFinder finder(QTextBoundaryFinder::Grapheme, m_text.left(m_contentLength));
    for (int end = finder.toNextBoundary(); end >= 0; end = finder.toNextBoundary())
        m_boundaries.append(end);
    m_rightToLeft = QStringView(m_text).left(m_contentLength).isRightToLeft();
    m_layout.setFont(m_appearance->font());
    m_ellipsisWidth = shape(0, true);
    m_naturalWidth = shape(m_contentLength, false);
    if (m_text.isEmpty() && !m_capped) {
        m_baseline = m_height = 0;
    } else {
        const auto minimum = m_appearance->singleLineMetrics();
        const QTextLine line = m_layout.lineAt(0);
        m_baseline = qMax(minimum.ascent, line.ascent());
        m_height = qCeil(m_baseline + qMax(minimum.descent, line.descent()));
    }
    m_fitMinimum = m_fitMaximum = -1;
    m_linesWidth = -1;
    m_cutIndex = -1;
    // A cut text always ends in an ellipsis, so its natural width includes
    // one: an item sized by it shows the text whole instead of searching.
    setImplicitWidth(m_capped ? m_naturalWidth + m_ellipsisWidth : m_naturalWidth);
    layout();
    emit displayedTextChanged();
}

void ChatSingleLineTextItem::prepare(int length, bool ellipsis)
{
    // A cut inside a cursive word (Arabic, Syriac...) keeps the last letter's
    // joining form, so the fragment does not read as a different, complete
    // word. A zero-width joiner before the ellipsis does that, as Text's
    // eliding does (QTextEngine::elidedText).
    const bool joins = ellipsis && length > 0 && nextCharJoins(m_text, length);
    const QString suffix = !ellipsis ? QString()
            : joins ? QStringLiteral("\u200D\u2026") : QStringLiteral("\u2026");
    m_shapedFull = length == m_contentLength && !ellipsis;
    m_shapedLength = length;
    m_layout.setText(m_text.left(length) + suffix + QStringView(m_text).mid(m_contentLength));
    QList<QTextLayout::FormatRange> formats;
    for (const auto& range : std::as_const(m_formats)) {
        if (range.start >= length)
            break;
        formats.append({range.start, qMin(range.length, length - range.start), range.format});
    }
    // The joiner shares the letter's format: a format boundary between them
    // would shape them apart and lose the joining.
    if (joins && !formats.isEmpty() && formats.last().start + formats.last().length == length)
        formats.last().length += suffix.size();
    // The trailing text follows whatever is shown of the content.
    const int shift = length + int(suffix.size()) - m_contentLength;
    for (const auto& range : std::as_const(m_formats)) {
        if (range.start >= m_contentLength)
            formats.append({range.start + shift, range.length, range.format});
    }
    m_layout.setFormats(formats);
}

qreal ChatSingleLineTextItem::shape(int length, bool ellipsis)
{
    prepare(length, ellipsis);
    // Kept left-aligned: a resize within the cached fit range does not reshape,
    // so alignment would go stale. updatePaintNode() places the line instead.
    QTextOption option;
    option.setWrapMode(QTextOption::NoWrap);
    option.setAlignment(Qt::AlignLeft);
    m_layout.setTextOption(option);
    m_layout.beginLayout();
    auto line = m_layout.createLine();
    line.setLineWidth(qMax(qreal(0), width()));
    const qreal width = line.naturalTextWidth();
    m_layout.endLayout();
    return width;
}

bool ChatSingleLineTextItem::shapeLines(int length, bool ellipsis)
{
    prepare(length, ellipsis);
    const qreal available = qMax(qreal(0), width());
    // Absolute: each line is placed below, at the right edge when right-to-left.
    QTextOption option;
    option.setWrapMode(QTextOption::WrapAtWordBoundaryOrAnywhere);
    option.setAlignment(Qt::AlignLeft | Qt::AlignAbsolute);
    m_layout.setTextOption(option);
    // Every line is at least as tall as a single-line preview's, and as the
    // appearance's line height: emoji and code don't make a line jump.
    const auto minimum = m_appearance->singleLineMetrics();
    const qreal lineHeight = linesHeight();
    const int textLength = int(m_layout.text().size());
    qreal y = 0;
    int end = 0;
    m_layout.beginLayout();
    for (int i = 0; i < m_maximumLineCount && end < textLength; ++i) {
        QTextLine line = m_layout.createLine();
        if (!line.isValid())
            break;
        line.setLineWidth(available);
        const qreal ascent = qMax(minimum.ascent, line.ascent());
        const qreal descent = qMax(minimum.descent, line.descent());
        const qreal leading = qMax(qreal(0), lineHeight - ascent - descent);
        const qreal x = m_rightToLeft ? qMax(qreal(0), available - line.naturalTextWidth()) : 0;
        line.setPosition(QPointF(x, y + leading / 2 + ascent - line.ascent()));
        y += ascent + descent + leading;
        end = line.textStart() + line.textLength();
    }
    m_layout.endLayout();
    m_height = textLength == 0 ? 0 : qCeil(y);
    return end >= textLength;
}

void ChatSingleLineTextItem::layoutLines()
{
    const qreal available = qMax(qreal(0), width());
    if (available == m_linesWidth)
        return;
    m_linesWidth = available;
    const QString previous = m_layout.text();
    const bool wasTruncated = m_truncated;
    m_truncated = m_capped || !shapeLines(m_contentLength, false);
    // A cut text that fits whole, with its ellipsis, needs no search.
    if (m_truncated && !shapeLines(m_contentLength, true)) {
        // The longest start of the content that fits with the ellipsis. At
        // most a few hundred characters, so a plain binary search is cheap.
        int low = 0, high = int(m_boundaries.size()) - 1;
        while (low < high) {
            const int mid = low + (high - low + 1) / 2;
            if (shapeLines(m_boundaries[mid], true))
                low = mid;
            else
                high = mid - 1;
        }
        // Too narrow for even the ellipsis: as much of it as the lines take.
        shapeLines(m_boundaries[low], true);
    }
    if (implicitHeight() != m_height) {
        setImplicitHeight(m_height);
        emit contentHeightChanged();
    }
    ++m_revision;
    update();
    updateInlineIconRects();
    if (previous != m_layout.text())
        emit displayedTextChanged();
    if (wasTruncated != m_truncated)
        emit truncatedChanged();
}

void ChatSingleLineTextItem::layout()
{
    if (m_maximumLineCount > 1) {
        layoutLines();
        return;
    }
    const qreal available = qMax(qreal(0), width());
    if (available >= m_fitMinimum && available < m_fitMaximum)
        return;
    const QString previous = m_layout.text();
    const bool wasTruncated = m_truncated;
    m_truncated = m_capped || m_naturalWidth > available;
    if (!m_truncated) {
        // Usually still in the layout from measuring it in rebuild().
        if (!m_shapedFull)
            shape(m_contentLength, false);
        m_fitMinimum = m_naturalWidth;
        m_fitMaximum = std::numeric_limits<qreal>::infinity();
    } else if (m_capped && m_naturalWidth + m_ellipsisWidth <= available) {
        // A cut text wider than the preview can be: all of it, elided.
        m_fitMinimum = shape(m_contentLength, true);
        m_fitMaximum = std::numeric_limits<qreal>::infinity();
        m_cutIndex = -1;
    } else if (m_ellipsisWidth > available) {
        m_fitMaximum = m_ellipsisWidth;
        m_fitMinimum = 0;
        shape(0, false);
    } else {
        int low = 0, high = m_boundaries.size() - 1;
        const int estimate = m_cutIndex > 0 && m_fitMinimum > m_ellipsisWidth
            ? int(m_cutIndex * (available - m_ellipsisWidth) / (m_fitMinimum - m_ellipsisWidth))
            : int(high * available / m_naturalWidth);
        const int guess = qBound(0, estimate, high - 1);
        // Bound the search locally. A global binary search would shape large
        // prefixes of long messages even when resizing reveals only one glyph.
        qreal highWidth = 0;
        const qreal guessedWidth = shape(m_boundaries[guess], true);
        if (guessedWidth <= available) {
            low = guess;
            for (int step = 1;; step *= 2) {
                high = qMin(int(m_boundaries.size()) - 1, guess + step);
                highWidth = shape(m_boundaries[high], true);
                if (highWidth > available || high == m_boundaries.size() - 1)
                    break;
                low = high;
            }
        } else {
            high = guess;
            highWidth = guessedWidth;
            for (int step = 1;; step *= 2) {
                low = qMax(0, guess - step);
                const qreal measuredWidth = shape(m_boundaries[low], true);
                if (measuredWidth <= available || low == 0)
                    break;
                high = low;
                highWidth = measuredWidth;
            }
        }

        while (low + 1 < high) {
            const int mid = low + (high - low) / 2;
            const qreal measuredWidth = shape(m_boundaries[mid], true);
            if (measuredWidth <= available)
                low = mid;
            else {
                high = mid;
                highWidth = measuredWidth;
            }
        }
        m_cutIndex = low;
        m_fitMaximum = qMin(m_naturalWidth, highWidth);
        m_fitMinimum = shape(m_boundaries[low], true);
    }
    const qreal height = m_height;
    if (implicitHeight() != height) {
        setImplicitHeight(height);
        emit contentHeightChanged();
    }
    ++m_revision;
    update();
    updateInlineIconRects();
    if (previous != m_layout.text())
        emit displayedTextChanged();
    if (wasTruncated != m_truncated)
        emit truncatedChanged();
}

void ChatSingleLineTextItem::geometryChange(const QRectF& now, const QRectF& before)
{
    QQuickItem::geometryChange(now, before);
    if (now.width() != before.width()) {
        layout();
        // A right-to-left line moves with the width even when it is not reshaped.
        updateInlineIconRects();
    }
    update();
}

QPointF ChatSingleLineTextItem::linePosition() const
{
    QPointF position;
    if (m_maximumLineCount == 1 && m_layout.lineCount() > 0) {
        const QTextLine line = m_layout.lineAt(0);
        if (m_rightToLeft)
            position.setX(qMax(qreal(0), width() - line.naturalTextWidth()));
        position.setY(m_baseline - line.ascent());
    }
    return position;
}

void ChatSingleLineTextItem::updateInlineIconRects()
{
    QVariantList rects;
    if (!m_inlineIcons.isEmpty() && m_layout.lineCount() > 0) {
        const QPointF origin = linePosition();
        for (const auto& icon : std::as_const(m_inlineIcons)) {
            // Cut off by the elision.
            if (icon.position >= m_shapedLength)
                break;
            // Past the last line, when even the ellipsis doesn't fit.
            const QTextLine line = m_layout.lineForTextPosition(icon.position);
            if (!line.isValid())
                break;
            const qreal x1 = line.cursorToX(icon.position);
            const qreal x2 = line.cursorToX(icon.position + 1);
            const qreal size = qMin(qAbs(x2 - x1), line.height());
            rects.append(QVariantMap{{QStringLiteral("href"), icon.href},
                                     {QStringLiteral("iconIndex"), icon.index},
                                     {QStringLiteral("rect"), QRectF(origin.x() + qMin(x1, x2),
                                         origin.y() + line.y() + (line.height() - size) / 2, size, size)}});
        }
    }
    if (rects == m_inlineIconRects)
        return;
    const bool countChanged = rects.size() != m_inlineIconRects.size();
    m_inlineIconRects = std::move(rects);
    if (countChanged)
        emit inlineIconCountChanged();
    emit inlineIconRectsChanged();
}

qreal ChatSingleLineTextItem::linesHeight() const
{
    return m_maximumLineCount > 1 ? m_appearance->lineHeight() : 0;
}

// The whole inline link, including the room for its icons, on each line it
// takes: a side is rounded where the link starts or ends, square where a line
// break or the elision cuts it, as ChatTextItem paints it. Spaces before a
// line break are not covered. Each takes the line's height, centred on the
// text.
QList<ChatSingleLineTextItem::InlineBackground> ChatSingleLineTextItem::inlineBackgrounds() const
{
    QList<InlineBackground> backgrounds;
    if (m_inlineSpans.isEmpty() || m_layout.lineCount() == 0)
        return backgrounds;
    const QPointF origin = linePosition();
    const QString text = m_layout.text();
    const qreal minimumHeight = linesHeight();
    for (const auto& span : std::as_const(m_inlineSpans)) {
        const int spanEnd = qMin(span.end, m_shapedLength);
        if (span.start >= spanEnd)
            break;
        for (int i = 0; i < m_layout.lineCount(); ++i) {
            const QTextLine line = m_layout.lineAt(i);
            const int from = qMax(span.start, line.textStart());
            int to = qMin(spanEnd, line.textStart() + line.textLength());
            const bool starts = from == span.start;
            const bool ends = to == span.end;
            if (!ends) {
                while (to > from && text.at(to - 1) == QLatin1Char(' '))
                    --to;
            }
            if (from >= to)
                continue;
            const qreal x1 = line.cursorToX(from);
            const qreal x2 = line.cursorToX(to);
            const qreal height = qMax(minimumHeight, line.height());
            // In a right-to-left run the link starts on the right.
            const bool leftToRight = x1 <= x2;
            backgrounds.append({QRectF(origin.x() + qMin(x1, x2),
                                       origin.y() + line.y() - (height - line.height()) / 2,
                                       qAbs(x2 - x1), height),
                                span.href,
                                leftToRight ? starts : ends,
                                leftToRight ? ends : starts});
        }
    }
    return backgrounds;
}

QVariantList ChatSingleLineTextItem::inlineLinkRects() const
{
    QVariantList rects;
    for (const auto& background : inlineBackgrounds()) {
        rects.append(QVariantMap{{QStringLiteral("rect"), background.rect},
                                 {QStringLiteral("href"), background.href},
                                 {QStringLiteral("roundLeft"), background.roundLeft},
                                 {QStringLiteral("roundRight"), background.roundRight}});
    }
    return rects;
}

QSGNode* ChatSingleLineTextItem::updatePaintNode(QSGNode* old, UpdatePaintNodeData*)
{
    if (!window() || m_layout.text().isEmpty()) {
        delete old;
        return nullptr;
    }
    auto* root = static_cast<TextNode*>(old);
    if (!root) {
        root = new TextNode;
        root->backgrounds = new QSGNode;
        root->text = window()->createTextNode();
        root->appendChildNode(root->backgrounds);
        root->appendChildNode(root->text);
    }
    QSGTextNode* node = root->text;
    node->setViewport(boundingRect());
    // A right-to-left line sits at the right edge, as Text aligns it. Every
    // line shares one baseline, whatever part of the text is visible.
    const QPointF position = linePosition();
    const qreal devicePixelRatio = window()->effectiveDevicePixelRatio();
    if (root->revision != m_revision || root->position != position
            || root->devicePixelRatio != devicePixelRatio) {
        root->revision = m_revision;
        root->position = position;
        root->devicePixelRatio = devicePixelRatio;
        node->clear();
        node->setColor(m_appearance->color());
        node->addTextLayout(position, &m_layout);

        const QColor color = m_appearance->inlineLinkBackground();
        const QList<InlineBackground> backgrounds = color.isValid() && color.alpha() > 0
                ? inlineBackgrounds() : QList<InlineBackground>();
        // The software renderer draws only its own node types: square, and
        // updated in place, as in ChatTextItem: it does not draw a rectangle
        // node that replaces a removed one in the same update.
        const bool software = window()->rendererInterface()->graphicsApi()
                == QSGRendererInterface::Software;
        if (software) {
            QSGNode* child = root->backgrounds->firstChild();
            for (const auto& background : backgrounds) {
                auto* rectangle = static_cast<QSGRectangleNode*>(child);
                if (!rectangle) {
                    rectangle = window()->createRectangleNode();
                    root->backgrounds->appendChildNode(rectangle);
                } else {
                    child = child->nextSibling();
                }
                rectangle->setRect(background.rect);
                rectangle->setColor(color);
            }
            while (child) {
                QSGNode* next = child->nextSibling();
                root->backgrounds->removeChildNode(child);
                delete child;
                child = next;
            }
        } else {
            while (QSGNode* child = root->backgrounds->firstChild()) {
                root->backgrounds->removeChildNode(child);
                delete child;
            }
            for (const auto& background : backgrounds) {
                Qt::Edges rounded;
                rounded.setFlag(Qt::LeftEdge, background.roundLeft);
                rounded.setFlag(Qt::RightEdge, background.roundRight);
                root->backgrounds->appendChildNode(createRoundedRectNode(
                        background.rect, m_appearance->inlineLinkRadius(), 0, color, {},
                        devicePixelRatio, rounded));
            }
        }
    }
    return root;
}

void ChatSingleLineTextItem::connectAppearance()
{
    connect(m_appearance, &ChatTextAppearance::changed, this, &ChatSingleLineTextItem::applyAppearance);
    connect(m_appearance, &QObject::destroyed, this, [this] {
        m_appearance = ChatTextAppearance::defaults();
        connectAppearance();
        // Owners usually go down together with their items. Restyling is
        // queued, so a dying item skips it: Qt drops queued calls to a
        // destroyed receiver.
        QMetaObject::invokeMethod(this, [this] {
            applyAppearance(ChatTextAppearance::All);
            emit appearanceChanged();
        }, Qt::QueuedConnection);
    });
}

void ChatSingleLineTextItem::setAppearance(ChatTextAppearance* appearance)
{
    if (!appearance)
        appearance = ChatTextAppearance::defaults();
    if (appearance == m_appearance)
        return;
    const ChatTextAppearance::Changes changes = m_appearance->differences(*appearance);
    disconnect(m_appearance, nullptr, this, nullptr);
    m_appearance = appearance;
    connectAppearance();
    if (changes)
        applyAppearance(ChatTextAppearance::All);
    emit appearanceChanged();
}

void ChatSingleLineTextItem::applyAppearance(ChatTextAppearance::Change change)
{
    if (change == ChatTextAppearance::Color) {
        ++m_revision;
        update();
        return;
    }
    switch (change) {
    case ChatTextAppearance::SelectionColor:
    case ChatTextAppearance::SelectionTextColor:
    case ChatTextAppearance::HoverHighlightColor:
    case ChatTextAppearance::QuoteBarColor:
    case ChatTextAppearance::QuoteBarWidth:
    case ChatTextAppearance::QuoteSpacing:
    case ChatTextAppearance::CodeBorderColor:
    case ChatTextAppearance::CodeBlockPadding:
    case ChatTextAppearance::CodeBlockRadius:
    case ChatTextAppearance::EmojiOnlyPixelSize:
        return;
    case ChatTextAppearance::LineHeight:
        // Spaces wrapped lines, and pads their inline links, only.
        if (m_maximumLineCount > 1)
            rebuild();
        return;
    default:
        rebuild();
        if (m_edited && (change == ChatTextAppearance::All
                         || change == ChatTextAppearance::EditedMarkerText)) {
            emit textChanged();
            ChatTextAccessibility::update(this);
        }
    }
}

ChatSingleLineTextItem::~ChatSingleLineTextItem()
{
    ChatTextAccessibility::untrack(this);
    disconnect(m_appearance, nullptr, this, nullptr);
}
