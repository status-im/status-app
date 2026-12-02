#include "StatusQ/roundedanimatedimage.h"

#include <QBuffer>
#include <QImageReader>
#include <QMovie>
#include <QNetworkReply>
#include <QQmlContext>
#include <QQmlFile>

#include <QtQuick/private/qquickanimatedimage_p_p.h>

#include <cstring>

namespace {

// A finished reply's body, seekable
class BufferedReply : public QNetworkReply
{
public:
    BufferedReply(QNetworkReply* source, QObject* parent)
        : QNetworkReply(parent)
        , m_data(source->readAll())
    {
        setUrl(source->url());
        setError(source->error(), source->errorString());
        setFinished(true);
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
    }

    bool isSequential() const override { return false; }
    qint64 size() const override { return m_data.size(); }
    void abort() override { }

protected:
    qint64 readData(char* data, qint64 maxSize) override
    {
        const qint64 n = qMin(maxSize, m_data.size() - pos());
        if (n <= 0)
            return n == 0 ? 0 : -1;
        std::memcpy(data, m_data.constData() + pos(), n);
        return n;
    }

private:
    QByteArray m_data;
};

} // namespace

RoundedAnimatedImage::RoundedAnimatedImage(QQuickItem* parent)
    : QQuickAnimatedImage(parent)
    , RoundedImageBase(this)
{
}

RoundedAnimatedImage::RoundedArea RoundedAnimatedImage::roundedArea() const
{
    return static_cast<RoundedArea>(area());
}

void RoundedAnimatedImage::setRoundedArea(RoundedArea area)
{
    setArea(static_cast<Area>(area));
}

QSGNode* RoundedAnimatedImage::updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data)
{
    return updateRoundedNode(oldNode, [this, data](QSGNode* node) {
        return QQuickAnimatedImage::updatePaintNode(node, data);
    });
}

bool RoundedAnimatedImage::keepNetworkData() const
{
    return m_keepNetworkData;
}

void RoundedAnimatedImage::setKeepNetworkData(bool keep)
{
    if (m_keepNetworkData == keep)
        return;
    m_keepNetworkData = keep;
    emit keepNetworkDataChanged();
}

QSize RoundedAnimatedImage::maxSourceSize() const
{
    return m_maxSourceSize;
}

void RoundedAnimatedImage::setMaxSourceSize(const QSize& size)
{
    if (m_maxSourceSize == size)
        return;
    m_maxSourceSize = size;
    if (m_maxSourceSize.isEmpty())
        animatedImagePrivate()->sourcesize = QSize();
    emit maxSourceSizeChanged();
    if (isComponentComplete())
        load();
}

QQuickAnimatedImagePrivate* RoundedAnimatedImage::animatedImagePrivate()
{
    return static_cast<QQuickAnimatedImagePrivate*>(QQuickItemPrivate::get(this));
}

void RoundedAnimatedImage::boundSourceSize(const QSize& imageSize)
{
    auto d = animatedImagePrivate();
    if (imageSize.isEmpty() || (imageSize.width() <= m_maxSourceSize.width()
                                && imageSize.height() <= m_maxSourceSize.height())) {
        d->sourcesize = QSize();
        return;
    }
    const QSize bounded = imageSize.scaled(m_maxSourceSize, Qt::KeepAspectRatio);
    d->sourcesize = bounded.expandedTo(QSize(1, 1));
}

void RoundedAnimatedImage::load()
{
    auto d = animatedImagePrivate();
    if (!m_maxSourceSize.isEmpty()) {
        const QQmlContext* context = qmlContext(this);
        const QString file = QQmlFile::urlToLocalFileOrQrc(context ? context->resolvedUrl(d->url) : d->url);
        if (!file.isEmpty())
            boundSourceSize(QImageReader(file).size());
    }

    QQuickAnimatedImage::load();

    if (!d->reply || (!m_keepNetworkData && m_maxSourceSize.isEmpty()))
        return;

    disconnect(d->reply, &QNetworkReply::finished, this, nullptr);
    connect(d->reply, &QNetworkReply::finished, this,
            [this, reply = d->reply] { replyFinished(reply); });
}

void RoundedAnimatedImage::replyFinished(QNetworkReply* reply)
{
    auto d = animatedImagePrivate();
    if (d->reply != reply)
        return;

    if (m_keepNetworkData) {
        reply->disconnect(this);
        d->reply = new BufferedReply(reply, this);
        reply->deleteLater();
    }

    if (!m_maxSourceSize.isEmpty()) {
        if (m_keepNetworkData) {
            boundSourceSize(QImageReader(d->reply).size());
            d->reply->seek(0);
        } else {
            QBuffer data;
            data.setData(d->reply->peek(d->reply->bytesAvailable()));
            boundSourceSize(QImageReader(&data).size());
        }
    }

    if (!QMetaObject::invokeMethod(this, "movieRequestFinished", Qt::DirectConnection))
        qWarning() << "RoundedAnimatedImage: QQuickAnimatedImage::movieRequestFinished not found";

    // a restart detects the format from the current position
    if (QMovie* movie = d->movie; movie && m_keepNetworkData) {
        connect(movie, &QMovie::stateChanged, movie, [movie](QMovie::MovieState state) {
            if (state == QMovie::NotRunning)
                movie->device()->seek(0);
        });
    }
}

void RoundedAnimatedImage::notifyShapeChanged()
{
    emit shapeChanged();
}
