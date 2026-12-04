#include "StatusQ/messageheaderappearance.h"

#include <QFontMetricsF>
#include <QQmlEngine>
#include <QTextLayout>

#include <atomic>

namespace {
quint64 nextRevision()
{
    static std::atomic<quint64> counter{0};
    return ++counter;
}
}

MessageHeaderAppearance::MessageHeaderAppearance(QObject* parent)
    : QObject(parent)
    , m_timeFormatRevision(nextRevision())
    , m_fontRevision(nextRevision())
{
    m_nameFont.setPixelSize(15);
    m_nameFont.setWeight(QFont::Medium);
    m_detailFont.setPixelSize(12);
}

MessageHeaderAppearance* MessageHeaderAppearance::defaults()
{
    // Never destroyed: headers may outlive static destruction at exit.
    static MessageHeaderAppearance* const appearance = [] {
        auto* defaults = new MessageHeaderAppearance;
        QQmlEngine::setObjectOwnership(defaults, QQmlEngine::CppOwnership);
        return defaults;
    }();
    return appearance;
}

const MessageHeaderAppearance::DetailMetrics& MessageHeaderAppearance::detailMetrics() const
{
    if (m_detailMetricsRevision != m_fontRevision) {
        // A line laid out like MessageHeaderShapedText's, so the height and
        // ascent match the detail parts exactly.
        QTextLayout layout(QStringLiteral("0"), m_detailFont);
        layout.beginLayout();
        const QTextLine line = layout.createLine();
        layout.endLayout();
        m_detailMetrics = {line.height(), line.ascent(), QFontMetricsF(m_detailFont).capHeight()};
        m_detailMetricsRevision = m_fontRevision;
    }
    return m_detailMetrics;
}

void MessageHeaderAppearance::emitChange(void (MessageHeaderAppearance::*signal)())
{
    if (signal == &MessageHeaderAppearance::timeFormatChanged)
        m_timeFormatRevision = nextRevision();
    if (signal == &MessageHeaderAppearance::fontsChanged)
        m_fontRevision = nextRevision();
    (this->*signal)();
}
