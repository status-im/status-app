#include "StatusQ/mentiontextobject.h"

#include <QTextDocument>
#include <QFontMetricsF>

QTextCharFormat MentionTextObject::format(const QString& name, const QString& pubKey,
                                          int uniqueId)
{
    QTextCharFormat fmt;
    fmt.setObjectType(MentionType);
    fmt.setProperty(NameProperty, name);
    fmt.setProperty(PubKeyProperty, pubKey);
    fmt.setProperty(UniqueIdProperty, uniqueId);
    fmt.setVerticalAlignment(QTextCharFormat::AlignBottom);
    return fmt;
}

bool MentionTextObject::isMention(const QTextFormat& format)
{
    return format.objectType() == MentionType;
}

QString MentionTextObject::name(const QTextFormat& format)
{
    return format.property(NameProperty).toString();
}

QString MentionTextObject::pubKey(const QTextFormat& format)
{
    return format.property(PubKeyProperty).toString();
}

MentionTextObject::MentionTextObject(QObject* parent)
    : QObject(parent)
{
}

QSizeF MentionTextObject::mentionSize(const QFont& baseFont, const QString& text)
{
    const QFontMetricsF fm(baseFont);
    return QSizeF(fm.horizontalAdvance(text) + 4, fm.height());
}

QSizeF MentionTextObject::intrinsicSize(QTextDocument* doc, int,
                                        const QTextFormat& format)
{
    return mentionSize(doc->defaultFont(),
                       format.property(NameProperty).toString());
}

void MentionTextObject::drawObject(QPainter*, const QRectF&, QTextDocument*, int,
                                   const QTextFormat&)
{
    // Rendering is handled by the QML overlay; nothing to paint here.
}

QTextCharFormat InlineLinkTextObject::format(const QString& url, int uniqueId)
{
    QTextCharFormat fmt;
    fmt.setObjectType(InlineLinkType);
    fmt.setProperty(UrlProperty, url);
    fmt.setProperty(MentionTextObject::UniqueIdProperty, uniqueId);
    fmt.setVerticalAlignment(QTextCharFormat::AlignBottom);
    return fmt;
}

bool InlineLinkTextObject::isInlineLink(const QTextFormat& format)
{
    return format.objectType() == InlineLinkType;
}

QString InlineLinkTextObject::url(const QTextFormat& format)
{
    return format.property(UrlProperty).toString();
}

InlineLinkTextObject::InlineLinkTextObject(WidthOf widthOf, QObject* parent)
    : QObject(parent)
    , m_widthOf(std::move(widthOf))
{
}

QSizeF InlineLinkTextObject::intrinsicSize(QTextDocument* doc, int,
                                           const QTextFormat& format)
{
    const QFontMetricsF fm(doc->defaultFont());
    qreal width = m_widthOf(doc, url(format));
    // An inline link wider than a line is cut short to fit it.
    if (const qreal lineWidth = doc->textWidth(); lineWidth > 0)
        width = qMin(width, lineWidth - doc->documentMargin() * 2);
    return QSizeF(qMax<qreal>(width, 0), fm.height());
}

void InlineLinkTextObject::drawObject(QPainter*, const QRectF&, QTextDocument*, int,
                                      const QTextFormat&)
{
    // Rendering is handled by the QML overlay; nothing to paint here.
}
