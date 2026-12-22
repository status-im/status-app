#include "StatusQ/roundedanimatedimage.h"

#include <QBuffer>
#include <QImageReader>
#include <QMovie>
#include <QNetworkReply>
#include <QQmlContext>
#include <QQmlFile>

#include <QtQuick/private/qquickanimatedimage_p_p.h>

#include <cstring>
#include <limits>

namespace {

// A finished reply's body, seekable
class BufferedReply : public QNetworkReply
{
public:
    BufferedReply(const QByteArray& data, const QUrl& url, QObject* parent)
        : QNetworkReply(parent)
        , m_data(data)
    {
        setUrl(url);
        setFinished(true);
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
    }

    BufferedReply(QNetworkReply* source, QObject* parent)
        : BufferedReply(source->readAll(), source->url(), parent)
    {
        setError(source->error(), source->errorString());
    }

    const QByteArray& data() const { return m_data; }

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

const BufferedReply* keptData(const QMovie* movie)
{
    return movie ? dynamic_cast<const BufferedReply*>(movie->device()) : nullptr;
}

void seekToStart(QMovie* movie)
{
    if (movie->cacheMode() == QMovie::CacheNone)
        movie->device()->seek(0);
}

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
    emit maxSourceSizeChanged();
    if (!isComponentComplete())
        return;

    auto d = animatedImagePrivate();
    if (!d->movie || status() != Ready || !m_imageSize.isValid()) {
        if (!hasMaxSourceSize())
            d->sourcesize = QSize();
        load();
        return;
    }
    const QSize sourceSize = boundedSize(m_imageSize);
    if (sourceSize == d->sourcesize)
        return;
    d->sourcesize = sourceSize;
    rebuildMovie();
}

void RoundedAnimatedImage::setCurrentFrame(int frame)
{
    // the movie rewinds by detecting the format from the current position
    QMovie* movie = animatedImagePrivate()->movie;
    if (frame == 0 && currentFrame() != 0 && keptData(movie))
        seekToStart(movie);
    QQuickAnimatedImage::setCurrentFrame(frame);
}

QQuickAnimatedImagePrivate* RoundedAnimatedImage::animatedImagePrivate()
{
    return static_cast<QQuickAnimatedImagePrivate*>(QQuickItemPrivate::get(this));
}

bool RoundedAnimatedImage::hasMaxSourceSize() const
{
    return m_maxSourceSize.width() > 0 || m_maxSourceSize.height() > 0;
}

QSize RoundedAnimatedImage::boundedSize(const QSize& imageSize) const
{
    if (!hasMaxSourceSize() || imageSize.isEmpty())
        return {};
    constexpr int Unbounded = std::numeric_limits<int>::max();
    const qreal maxWidth = m_maxSourceSize.width() > 0 ? m_maxSourceSize.width() : Unbounded;
    const qreal maxHeight = m_maxSourceSize.height() > 0 ? m_maxSourceSize.height() : Unbounded;
    const qreal scale = qMin(maxWidth / imageSize.width(), maxHeight / imageSize.height());
    if (scale >= 1)
        return {};
    return QSize(qMax(1, qRound(imageSize.width() * scale)), qMax(1, qRound(imageSize.height() * scale)));
}

void RoundedAnimatedImage::boundSourceSize(const QSize& imageSize)
{
    m_imageSize = imageSize;
    animatedImagePrivate()->sourcesize = boundedSize(imageSize);
}

void RoundedAnimatedImage::load()
{
    auto d = animatedImagePrivate();
    m_imageSize = QSize();
    bool local = false;
    if (hasMaxSourceSize()) {
        const QQmlContext* context = qmlContext(this);
        QUrl url = context ? context->resolvedUrl(d->url) : d->url;
        qreal devicePixelRatio = 1;
        resolve2xLocalFile(url, d->effectiveDevicePixelRatio(), &url, &devicePixelRatio);
        const QString file = QQmlFile::urlToLocalFileOrQrc(url);
        local = !file.isEmpty();
        if (local)
            boundSourceSize(QImageReader(file).size());
    }

    QQuickAnimatedImage::load();

    if (local && boundFromFirstFrame())
        rebuildMovie();

    if (!d->reply || (!m_keepNetworkData && !hasMaxSourceSize()))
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

    QByteArray streamed;
    if (hasMaxSourceSize()) {
        if (m_keepNetworkData) {
            boundSourceSize(QImageReader(d->reply).size());
            d->reply->seek(0);
        } else {
            streamed = d->reply->peek(d->reply->bytesAvailable());
            QBuffer data(&streamed);
            boundSourceSize(QImageReader(&data).size());
        }
    }
    const QUrl url = d->reply->url();

    startMovie();

    if (boundFromFirstFrame()) {
        if (const BufferedReply* kept = keptData(d->movie))
            streamed = kept->data();
        d->reply = new BufferedReply(streamed, url, this);
        startMovie();
    }
}

void RoundedAnimatedImage::startMovie()
{
    auto d = animatedImagePrivate();
    if (!QMetaObject::invokeMethod(this, "movieRequestFinished", Qt::DirectConnection))
        qWarning() << "RoundedAnimatedImage: QQuickAnimatedImage::movieRequestFinished not found";

    // a restart detects the format from the current position
    if (QMovie* movie = d->movie; keptData(movie)) {
        connect(movie, &QMovie::stateChanged, movie, [movie](QMovie::MovieState state) {
            if (state == QMovie::NotRunning)
                seekToStart(movie);
        });
    }
}

// The decoded frames can be larger than the size the image reader reports
// (a gif's logical screen), so an unbounded movie is checked against its
// first frame
bool RoundedAnimatedImage::boundFromFirstFrame()
{
    auto d = animatedImagePrivate();
    if (!hasMaxSourceSize() || !d->movie || d->sourcesize.isValid())
        return false;
    const QSize frameSize = d->movie->currentImage().size();
    if (!boundedSize(frameSize).isValid())
        return false;
    boundSourceSize(frameSize);
    return true;
}

// Decodes again at d->sourcesize: kept data is reused, a network source
// without it is fetched again
void RoundedAnimatedImage::rebuildMovie()
{
    auto d = animatedImagePrivate();
    if (const BufferedReply* kept = keptData(d->movie)) {
        d->reply = new BufferedReply(kept->data(), kept->url(), this);
        startMovie();
    } else if (d->movie && !d->movie->fileName().isEmpty()) {
        QQuickAnimatedImage::load();
    } else {
        load();
    }
}

void RoundedAnimatedImage::notifyShapeChanged()
{
    emit shapeChanged();
}
