#pragma once

#include "StatusQ/roundedimagebase.h"

#include <QtQuick/private/qquickanimatedimage_p.h>

class QMovie;
class QNetworkReply;
class QQuickAnimatedImagePrivate;

/*!
    An animated image (AnimatedImage, with its whole API) with rounded
    corners, a border and a background (RoundedImageBase). Each frame is
    drawn by the same node as a still RoundedRenderSizedImage.

    \c keepNetworkData keeps a network source's data in memory, so it loops
    and restarts with \c cache off. \c maxSourceSize, when set, replaces
    \c sourceSize: an image larger than it is scaled down to fit inside it,
    keeping its aspect ratio, and a smaller one decodes at its own size. A
    zero width or height leaves that dimension unbounded.
*/
class RoundedAnimatedImage : public QQuickAnimatedImage, public RoundedImageBase
{
    Q_OBJECT
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY shapeChanged)
    Q_PROPERTY(qreal topLeftRadius READ topLeftRadius WRITE setTopLeftRadius
               RESET resetTopLeftRadius NOTIFY shapeChanged)
    Q_PROPERTY(qreal topRightRadius READ topRightRadius WRITE setTopRightRadius
               RESET resetTopRightRadius NOTIFY shapeChanged)
    Q_PROPERTY(qreal bottomRightRadius READ bottomRightRadius WRITE setBottomRightRadius
               RESET resetBottomRightRadius NOTIFY shapeChanged)
    Q_PROPERTY(qreal bottomLeftRadius READ bottomLeftRadius WRITE setBottomLeftRadius
               RESET resetBottomLeftRadius NOTIFY shapeChanged)
    Q_PROPERTY(RoundedImageBorder* border READ border CONSTANT)
    Q_PROPERTY(qreal unsetBorderWidth READ unsetBorderWidth WRITE setUnsetBorderWidth
               NOTIFY shapeChanged)
    Q_PROPERTY(QColor backgroundColor READ backgroundColor WRITE setBackgroundColor
               NOTIFY shapeChanged)
    Q_PROPERTY(QPointF cutoutCenter READ cutoutCenter WRITE setCutoutCenter NOTIFY shapeChanged)
    Q_PROPERTY(qreal cutoutRadius READ cutoutRadius WRITE setCutoutRadius NOTIFY shapeChanged)
    Q_PROPERTY(RoundedArea roundedArea READ roundedArea WRITE setRoundedArea NOTIFY shapeChanged)
    Q_PROPERTY(bool keepNetworkData READ keepNetworkData WRITE setKeepNetworkData
               NOTIFY keepNetworkDataChanged)
    Q_PROPERTY(QSize maxSourceSize READ maxSourceSize WRITE setMaxSourceSize
               NOTIFY maxSourceSizeChanged)

public:
    enum RoundedArea { PaintedArea = RoundedImageBase::PaintedArea, ItemArea = RoundedImageBase::ItemArea };
    Q_ENUM(RoundedArea)

    explicit RoundedAnimatedImage(QQuickItem* parent = nullptr);

    RoundedArea roundedArea() const;
    void setRoundedArea(RoundedArea area);

    bool keepNetworkData() const;
    void setKeepNetworkData(bool keep);

    QSize maxSourceSize() const;
    void setMaxSourceSize(const QSize& size);

    void setCurrentFrame(int frame) override;

signals:
    // any of the rounding's properties
    void shapeChanged();
    void keepNetworkDataChanged();
    void maxSourceSizeChanged();

protected:
    void load() override;
    QSGNode* updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data) override;
    void notifyShapeChanged() override;

private:
    QQuickAnimatedImagePrivate* animatedImagePrivate();
    bool hasMaxSourceSize() const;
    QSize boundedSize(const QSize& imageSize) const;
    void boundSourceSize(const QSize& imageSize);
    bool boundFromFirstFrame();
    void replyFinished(QNetworkReply* reply);
    void startMovie();
    void rebuildMovie();

    bool m_keepNetworkData = false;
    QSize m_maxSourceSize;
    QSize m_imageSize;
};
