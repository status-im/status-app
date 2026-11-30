#pragma once

#include <QObject>
#include <QTextObjectInterface>
#include <QTextFormat>
#include <QFont>
#include <QSizeF>
#include <QTextCharFormat>

#include <functional>

// Embedded text object representing a mention: a single ObjectReplacementCharacter
// in the QTextDocument carrying the mention metadata as char-format properties.
// It reserves layout space (intrinsicSize) but is painted by a QML overlay
// (drawObject is intentionally empty).
class MentionTextObject : public QObject, public QTextObjectInterface
{
    Q_OBJECT
    Q_INTERFACES(QTextObjectInterface)

public:
    static constexpr int MentionType      = QTextFormat::UserObject   + 1;
    static constexpr int NameProperty     = QTextFormat::UserProperty + 1;
    static constexpr int PubKeyProperty   = QTextFormat::UserProperty + 2;

    // Monotonically increasing id assigned to every embedded object (mentions
    // and inline links) at insert time. Qt merges adjacent QTextFragments that
    // share an identical QTextCharFormat; a unique id keeps consecutive objects
    // in separate fragments so glyph-level hit-testing / selection stays correct.
    static constexpr int UniqueIdProperty = QTextFormat::UserProperty + 3;

    // The format of a mention object showing `name` for `pubKey`.
    static QTextCharFormat format(const QString& name, const QString& pubKey, int uniqueId);
    static bool isMention(const QTextFormat& format);
    static QString name(const QTextFormat& format);
    static QString pubKey(const QTextFormat& format);

    explicit MentionTextObject(QObject* parent = nullptr);

    static QSizeF mentionSize(const QFont& baseFont, const QString& text);

    QSizeF intrinsicSize(QTextDocument* doc, int posInDocument,
                         const QTextFormat& format) override;

    void drawObject(QPainter* painter, const QRectF& rect,
                    QTextDocument* doc, int posInDocument,
                    const QTextFormat& format) override;
};

// Embedded text object representing an inline link: a single
// ObjectReplacementCharacter carrying the link's URL as a char-format property.
// Like a mention it only reserves layout space; the inline link is a QML
// overlay. Its width comes from `widthOf` (the overlay's measured width, or a
// fallback).
class InlineLinkTextObject : public QObject, public QTextObjectInterface
{
    Q_OBJECT
    Q_INTERFACES(QTextObjectInterface)

public:
    static constexpr int InlineLinkType = QTextFormat::UserObject   + 2;
    static constexpr int UrlProperty    = QTextFormat::UserProperty + 4;

    // The format of an inline link object for `url`. `uniqueId` goes in
    // MentionTextObject::UniqueIdProperty: one id sequence for all objects.
    static QTextCharFormat format(const QString& url, int uniqueId);
    static bool isInlineLink(const QTextFormat& format);
    static QString url(const QTextFormat& format);

    using WidthOf = std::function<qreal(QTextDocument*, const QString& url)>;

    explicit InlineLinkTextObject(WidthOf widthOf, QObject* parent = nullptr);

    QSizeF intrinsicSize(QTextDocument* doc, int posInDocument,
                         const QTextFormat& format) override;

    void drawObject(QPainter* painter, const QRectF& rect,
                    QTextDocument* doc, int posInDocument,
                    const QTextFormat& format) override;

private:
    WidthOf m_widthOf;
};
