#include "StatusQ/rendersizedimage.h"

#include <QtCore/QCache>
#include <QtCore/QDeadlineTimer>
#include <QtCore/QtMath>
#include <QtGui/QImageReader>
#include <QtQml/QQmlFile>
#include <QtQml/QQmlContext>
#include <QtQml/QQmlInfo>
#include <QtQuick/private/qquickimage_p_p.h>
#include <QtQuickLayouts/private/qquicklayout_p.h>

namespace {

// Native sizes of decoded sources, so a cover decode of a source smaller than its box is
// requested at native size instead of upscaled. Keyed by the URL's hash to keep entries
// small; only touched on the GUI thread (load() and pixmapChange()).
QCache<size_t, QSize>& nativeSizes()
{
    static QCache<size_t, QSize> sizes(RenderSizedImage::maxKnownNativeSizes);
    return sizes;
}

// Remote sources whose load failed, keyed by the URL's hash, with when they may be requested
// again. Only touched on the GUI thread (load() and requestFinished()).
QCache<size_t, QDeadlineTimer>& failedSources()
{
    static QCache<size_t, QDeadlineTimer> sources(RenderSizedImage::maxKnownFailedSources);
    return sources;
}

bool isRemote(const QUrl& url)
{
    return url.scheme() == QLatin1String("https") || url.scheme() == QLatin1String("http");
}

// Whether a load of the source failed within failedSourceRetryMs; drops an expired entry
bool recentlyFailed(size_t key)
{
    const QDeadlineTimer* retry = failedSources().object(key);
    if (!retry)
        return false;
    if (!retry->hasExpired())
        return true;
    failedSources().remove(key);
    return false;
}

bool isRenderSizedFillMode(QQuickImage::FillMode mode)
{
    return mode == QQuickImage::PreserveAspectFit || mode == QQuickImage::PreserveAspectCrop
            || mode == QQuickImage::Stretch;
}

// By file name only, case-insensitive: the image/svg+xml globs (*.svg, *.svgz). Not
// QMimeDatabase, which parses its whole database into the heap for the process lifetime.
bool isVectorFileName(const QString& fileName)
{
    return fileName.endsWith(QLatin1String(".svg"), Qt::CaseInsensitive)
            || fileName.endsWith(QLatin1String(".svgz"), Qt::CaseInsensitive);
}

} // namespace

class RenderSizedImagePrivate : public QQuickImagePrivate
{
public:
    // Private Qt hook, verified against Qt 6.12.1 (tested);
    // tst_StatusImage::test_privateDprHookActive fails if it stops being called.
    // Called by QQuickImageBase::load() when sourceSize is valid or the source is scalable,
    // and again by QQuickImageBase::itemChange() after a DPR change reload.
    // RenderSizedImage::itemChange() also relies on the private
    // devicePixelRatioForLoading() (Qt 6.12), see there.
    bool updateDevicePixelRatio(qreal targetDevicePixelRatio, bool scalable) override
    {
        providerOptions.setPreserveAspectRatioFit(fillMode == QQuickImage::PreserveAspectFit);
        providerOptions.setPreserveAspectRatioCrop(fillMode == QQuickImage::PreserveAspectCrop);

        if (!inLoad)
            return QQuickImagePrivate::updateDevicePixelRatio(targetDevicePixelRatio, scalable);
        if (QQuickImagePrivate::updateDevicePixelRatio(targetDevicePixelRatio, scalable))
            return true;

        if (!sourcesize.isValid() || !isRenderSizedFillMode(fillMode))
            return false;

        // Bundled "@Nx" assets: let Qt pick the variant, which keeps sourceSize logical too.
        QUrl unused;
        qreal assetDevicePixelRatio = 1.0;
        QQuickImageBase::resolve2xLocalFile(resolvedUrl(), targetDevicePixelRatio, &unused,
                                            &assetDevicePixelRatio);
        if (!qFuzzyCompare(assetDevicePixelRatio, 1.0))
            return false;

        // Without the flags Qt fits the decode inside the requested box; with the crop flag
        // it covers the box, which Stretch needs too so neither axis is magnified.
        cover = fillMode != QQuickImage::PreserveAspectFit;
        providerOptions.setPreserveAspectRatioFit(false);
        providerOptions.setPreserveAspectRatioCrop(cover);

        decodeBox = decodeBoxFor(sourcesize, decodeRatioFor(targetDevicePixelRatio));
        devicePixelRatio = requestRatio();
        renderSized = true;
        return true;
    }

    // Each side in device px, rounded up to the next decode step boundary so resizing within
    // a step reuses the decode. Boundaries are 16 device px apart up to 128, then 1/8 of the
    // size apart (at most ~27% extra pixels), capped at maxDecodeSide.
    static int decodeBucket(qreal devicePx)
    {
        int boundary = 0;
        while (boundary < devicePx && boundary < RenderSizedImage::maxDecodeSide)
            boundary += qMax(16, qCeil(boundary / 8.0));
        return qMin(boundary, int(RenderSizedImage::maxDecodeSide));
    }

    qreal decodeRatioFor(qreal targetDevicePixelRatio) const
    {
        return maxDecodeRatio > 0 ? qMin(targetDevicePixelRatio, maxDecodeRatio)
                                  : targetDevicePixelRatio;
    }

    static QSize decodeBoxFor(const QSize& logical, qreal targetDevicePixelRatio)
    {
        const auto side = [targetDevicePixelRatio](int length) {
            return length > 0 ? decodeBucket(length * targetDevicePixelRatio) : 0;
        };
        return { side(logical.width()), side(logical.height()) };
    }

    // Qt requests sourcesize x devicePixelRatio: the ratio that reaches the decode box on
    // both sides, lowered for a known source so a cover decode neither upscales it nor
    // exceeds maxDecodeSide.
    qreal requestRatio()
    {
        qreal ratio = 0;
        if (sourcesize.width() > 0)
            ratio = qMax(ratio, qreal(decodeBox.width()) / sourcesize.width());
        if (sourcesize.height() > 0)
            ratio = qMax(ratio, qreal(decodeBox.height()) / sourcesize.height());

        // A cover decode is at least the request, so keep the request within maxDecodeSide
        if (cover)
            ratio = qMin(ratio, qreal(RenderSizedImage::maxDecodeSide)
                                    / qMax(sourcesize.width(), sourcesize.height()));

        const QSize* known = nativeSizes().object(qHash(resolvedUrl()));
        QSize native = known ? *known : QSize();
        if (cover && native.isEmpty())
            native = probeNativeSize(1.0, nullptr);
        nativeKnown = !native.isEmpty();
        if (cover && nativeKnown) {
            // Qt scales a cover decode by ratio x coverScale
            qreal coverScale = 0;
            if (sourcesize.width() > 0)
                coverScale = qMax(coverScale, qreal(sourcesize.width()) / native.width());
            if (sourcesize.height() > 0)
                coverScale = qMax(coverScale, qreal(sourcesize.height()) / native.height());
            const qreal maxScale = qMin(1.0, qreal(RenderSizedImage::maxDecodeSide)
                                                 / qMax(native.width(), native.height()));
            if (coverScale > 0)
                ratio = qMin(ratio, maxScale / coverScale);
        }
        return ratio > 0 ? ratio : 1.0;
    }

    // Logical implicit size: the decode fitted into the logical box, or the native size
    // when the source was decoded as is because it is smaller than the decode box.
    void updateImplicitRatio()
    {
        const QSize pix(currentPix->width(), currentPix->height());
        const QSize native = currentPix->implicitSize();
        const QSize requested = sourcesize * devicePixelRatio;
        const bool fitsBox = pix != native
                || (requested.width() > 0 && pix.width() >= requested.width())
                || (requested.height() > 0 && pix.height() >= requested.height());
        qreal ratio = 0;
        if (fitsBox) {
            if (sourcesize.width() > 0)
                ratio = qMax(ratio, qreal(pix.width()) / sourcesize.width());
            if (sourcesize.height() > 0)
                ratio = qMax(ratio, qreal(pix.height()) / sourcesize.height());
        }
        devicePixelRatio = ratio > 0 ? ratio : 1.0;
    }

    // Layout.preferredWidth/Height when in a layout that already attached them; read
    // without creating an attached object. An unsized item only gets its geometry at the
    // layout's polish, after the first load.
    QSize layoutPreferredSize() const
    {
        const auto item = static_cast<QQuickItem*>(q_ptr);
        if (!qobject_cast<QQuickLayout*>(item->parentItem()))
            return {};
        const auto attached = qobject_cast<QQuickLayoutAttached*>(
                qmlAttachedPropertiesObject<QQuickLayout>(item, false));
        if (!attached)
            return {};
        return { attached->isPreferredWidthSet() ? qCeil(attached->preferredWidth()) : 0,
                 attached->isPreferredHeightSet() ? qCeil(attached->preferredHeight()) : 0 };
    }

    // Native size of a local source from its header alone, recorded in nativeSizes();
    // empty when the source isn't a readable local raster. assetDevicePixelRatio is that of
    // the "@Nx" variant Qt would pick for targetDevicePixelRatio.
    QSize probeNativeSize(qreal targetDevicePixelRatio, qreal* assetDevicePixelRatio)
    {
        const QUrl resolved = resolvedUrl();
        QUrl file = resolved;
        qreal fileDevicePixelRatio = 1.0;
        QQuickImageBase::resolve2xLocalFile(resolved, targetDevicePixelRatio, &file,
                                            &fileDevicePixelRatio);
        const QString path = QQmlFile::urlToLocalFileOrQrc(file);
        if (vector || path.isEmpty())
            return {};

        QImageReader reader(path);
        const QSize native = reader.size();
        if (native.isEmpty())
            return {};
        if (file == resolved && !nativeSizes().contains(qHash(resolved)))
            nativeSizes().insert(qHash(resolved), new QSize(native));
        if (assetDevicePixelRatio)
            *assetDevicePixelRatio = fileDevicePixelRatio;
        return native;
    }

    QUrl resolvedUrl() const
    {
        const QQmlContext* context = qmlContext(static_cast<const QQuickItem*>(q_ptr));
        return context ? context->resolvedUrl(url) : url;
    }

    bool inLoad = false;
    bool deferredLoad = false;
    bool renderSized = false;
    bool cover = false;
    bool nativeKnown = false;
    bool explicitlySized = false;
    bool vector = false;
    qreal maxDecodeRatio = RenderSizedImage::defaultMaxDecodeDevicePixelRatio;
    QSize decodeBox;
};

RenderSizedImage::RenderSizedImage(QQuickItem* parent)
    : QQuickImage(*(new RenderSizedImagePrivate), parent)
{
    connect(this, &QQuickImageBase::sourceChanged, this, [this](const QUrl& source) {
        Q_D(RenderSizedImage);
        const bool vector = isVectorFileName(source.fileName());
        if (vector != d->vector) {
            d->vector = vector;
            emit vectorChanged();
        }
    });
}

void RenderSizedImage::setSourceSize(const QSize& size)
{
    Q_D(RenderSizedImage);
    const bool sameDecode = d->renderSized && isComponentComplete() && d->status == Ready
            && size.isValid() && size != d->sourcesize
            && RenderSizedImagePrivate::decodeBoxFor(
                       size, d->decodeRatioFor(d->effectiveDevicePixelRatio()))
               == d->decodeBox;
    if (!sameDecode) {
        QQuickImage::setSourceSize(size);
        return;
    }

    d->sourcesize = size;
    emit sourceSizeChanged();
    pixmapChange();
}

int RenderSizedImage::knownNativeSizeCount()
{
    return nativeSizes().size();
}

int RenderSizedImage::knownFailedSourceCount()
{
    return failedSources().size();
}

bool RenderSizedImage::explicitlySized() const
{
    Q_D(const RenderSizedImage);
    return d->explicitlySized;
}

bool RenderSizedImage::isVector() const
{
    Q_D(const RenderSizedImage);
    return d->vector;
}

qreal RenderSizedImage::maxDecodeDevicePixelRatio() const
{
    Q_D(const RenderSizedImage);
    return d->maxDecodeRatio;
}

void RenderSizedImage::setMaxDecodeDevicePixelRatio(qreal ratio)
{
    Q_D(RenderSizedImage);
    if (!(ratio > 0))
        ratio = 0;
    if (ratio == d->maxDecodeRatio)
        return;
    d->maxDecodeRatio = ratio;
    emit maxDecodeDevicePixelRatioChanged();

    const bool decodeChanges = d->renderSized
            && RenderSizedImagePrivate::decodeBoxFor(
                       d->sourcesize, d->decodeRatioFor(d->effectiveDevicePixelRatio()))
               != d->decodeBox;
    if (decodeChanges && isComponentComplete())
        load();
}

void RenderSizedImage::load()
{
    Q_D(RenderSizedImage);
    const QUrl source = d->resolvedUrl();
    if (isRemote(source) && recentlyFailed(qHash(source))) {
        d->deferredLoad = false;
        d->renderSized = false;
        d->currentPix->clear(this);
        d->pendingPix->clear(this);
        d->status = Error;
        d->setProgress(0);
        finishRequest();
        return;
    }

    if (!d->sourcesize.isValid() && isRenderSizedFillMode(d->fillMode)) {
        const QSize preferred = d->layoutPreferredSize();
        if (preferred.width() > 0 || preferred.height() > 0) {
            d->sourcesize = preferred;
            emit sourceSizeChanged();
        }
    }

    // Not sized yet and nothing preferred: give the layout the header's natural size and
    // decode once it has settled, in this frame's polish pass.
    if (!d->sourcesize.isValid() && isRenderSizedFillMode(d->fillMode) && !d->explicitlySized
            && window() && window()->isVisible()) {
        qreal assetDevicePixelRatio = 1.0;
        QSize native = d->probeNativeSize(d->effectiveDevicePixelRatio(), &assetDevicePixelRatio);
        if (!native.isEmpty()) {
            if (autoTransform()) {
                QImageReader reader(QQmlFile::urlToLocalFileOrQrc(d->resolvedUrl()));
                if (reader.transformation() & QImageIOHandler::TransformationRotate90)
                    native.transpose();
            }
            d->deferredLoad = true;
            setImplicitSize(native.width() / assetDevicePixelRatio,
                            native.height() / assetDevicePixelRatio);
            polish();
            return;
        }
    }

    d->deferredLoad = false;
    d->renderSized = false;
    d->inLoad = true;
    QQuickImage::load();
    d->inLoad = false;
}

// Replaces the private slot QQuickImageBase::requestFinished(), which can't be called from
// here; a copy of it as of Qt 6.11.0 (source, unchanged in 6.12.1), re-check on a Qt upgrade. The only change: a
// remote failure already reported is not warned about again.
void RenderSizedImage::requestFinished()
{
    Q_D(RenderSizedImage);
    if (d->pendingPix != d->currentPix
            && d->pendingPix->status() != QQuickPixmap::Null
            && d->pendingPix->status() != QQuickPixmap::Loading) {
        std::swap(d->pendingPix, d->currentPix);
        d->pendingPix->clear(this); // Clear the old image
    }

    if (d->currentPix->isError()) {
        const QUrl source = d->resolvedUrl();
        const size_t key = qHash(source);
        if (!isRemote(source) || !recentlyFailed(key)) {
            if (isRemote(source))
                failedSources().insert(key, new QDeadlineTimer(failedSourceRetryMs));
            qmlWarning(this) << d->currentPix->error();
        }
        d->status = Error;
        d->setProgress(0);
    } else {
        d->status = Ready;
        d->setProgress(1);
    }
    finishRequest();
}

// The tail of QQuickImageBase::requestFinished(), once status and progress are set
void RenderSizedImage::finishRequest()
{
    Q_D(RenderSizedImage);
    pixmapChange(); // sets the implicit size, before statusChanged is emitted
    emit statusChanged(d->status);

    if (sourceSize() != d->oldSourceSize) {
        d->oldSourceSize = sourceSize();
        emit sourceSizeChanged();
    }
    if (autoTransform() != d->oldAutoTransform) {
        d->oldAutoTransform = autoTransform();
        emitAutoTransformBaseChanged();
    }
    if (d->frameCount != d->currentPix->frameCount()) {
        d->frameCount = d->currentPix->frameCount();
        emit frameCountChanged();
    }
    if (d->colorSpace != d->currentPix->colorSpace()) {
        d->colorSpace = d->currentPix->colorSpace();
        emit colorSpaceChanged();
    }
    update();
}

void RenderSizedImage::pixmapChange()
{
    Q_D(RenderSizedImage);
    // A failed load has no native size to learn, and reloading it would only fail again
    if (d->renderSized && !d->currentPix->isNull() && !d->currentPix->isError()) {
        const QSize native = d->currentPix->implicitSize();
        const bool overLimit = d->currentPix->width() > qMin(native.width(), maxDecodeSide)
                || d->currentPix->height() > qMin(native.height(), maxDecodeSide);

        const size_t key = qHash(d->resolvedUrl());
        const QSize* known = nativeSizes().object(key);
        if (!known || *known != native)
            nativeSizes().insert(key, new QSize(native));

        // Only the first cover decode, before the native size is known, can upscale or
        // exceed maxDecodeSide; the reload is requested within both.
        if (overLimit && !d->nativeKnown)
            QMetaObject::invokeMethod(this, &RenderSizedImage::load, Qt::QueuedConnection);

        d->updateImplicitRatio();
    }
    QQuickImage::pixmapChange();
}

void RenderSizedImage::updatePolish()
{
    Q_D(RenderSizedImage);
    QQuickImage::updatePolish();
    // A layout still to polish sizes this item, which loads it through sourceSize
    const auto layout = qobject_cast<QQuickLayout*>(parentItem());
    if (d->deferredLoad && !(layout && QQuickItemPrivate::get(layout)->polishScheduled)) {
        d->deferredLoad = false;
        d->renderSized = false;
        d->inLoad = true;
        QQuickImage::load();
        d->inLoad = false;
    }
}

void RenderSizedImage::geometryChange(const QRectF& newGeometry, const QRectF& oldGeometry)
{
    Q_D(RenderSizedImage);
    // QQuickImage would reset the probed implicit size to the empty pixmap's
    if (d->deferredLoad)
        QQuickImageBase::geometryChange(newGeometry, oldGeometry);
    else
        QQuickImage::geometryChange(newGeometry, oldGeometry);
    const bool sized = d->widthValid() || d->heightValid();
    if (sized != d->explicitlySized) {
        d->explicitlySized = sized;
        emit explicitlySizedChanged();
    }
}

void RenderSizedImage::itemChange(ItemChange change, const ItemChangeData& value)
{
    Q_D(RenderSizedImage);
    // QQuickImageBase reloads on any DPR change; skip it when the capped decode is the same
    const bool sameDecode = change == ItemDevicePixelRatioHasChanged && d->renderSized
            && d->status == Ready
            && RenderSizedImagePrivate::decodeBoxFor(d->sourcesize,
                                                     d->decodeRatioFor(value.realValue))
               == d->decodeBox;
    if (sameDecode) {
        // Qt 6.12's updatePolish() reloads when the ratio loaded for differs from the window's
        d->devicePixelRatioForLoading();
        QQuickItem::itemChange(change, value);
    } else
        QQuickImage::itemChange(change, value);
}
