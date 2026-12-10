#include "roundedrectnode.h"

#include <QSGVertexColorMaterial>

#include <array>
#include <cmath>

namespace {
QSGGeometry::ColoredPoint2D vertex(QPointF point, const QColor& color)
{
    // QSGVertexColorMaterial takes premultiplied colours.
    const qreal a = color.alphaF();
    QSGGeometry::ColoredPoint2D v;
    v.set(float(point.x()), float(point.y()),
          uchar(qRound(color.red() * a)), uchar(qRound(color.green() * a)),
          uchar(qRound(color.blue() * a)), uchar(color.alpha()));
    return v;
}
} // namespace

QSGGeometryNode* createRoundedRectNode(const QRectF& rect, qreal radius, qreal border,
                                       const QColor& fill, const QColor& borderColor,
                                       qreal devicePixelRatio, Qt::Edges roundedEdges)
{
    constexpr int segmentsPerCorner = 8;
    constexpr int pointsPerContour = 4 * (segmentsPerCorner + 1);

    // The angular subdivisions are identical for every frame and contour.
    static const auto directions = [] {
        std::array<QPointF, pointsPerContour> result;
        int index = 0;
        for (int corner = 0; corner < 4; ++corner) {
            for (int step = 0; step <= segmentsPerCorner; ++step) {
                const qreal angle = M_PI * (1 + corner * 0.5 + 0.5 * step / segmentsPerCorner);
                result[index++] = QPointF(std::cos(angle), std::sin(angle));
            }
        }
        return result;
    }();

    const qreal r = qBound<qreal>(0, radius, qMin(rect.width(), rect.height()) / 2);
    const qreal left = roundedEdges.testFlag(Qt::LeftEdge) ? r : 0;
    const qreal right = roundedEdges.testFlag(Qt::RightEdge) ? r : 0;
    const qreal radii[4] = {left, right, right, left};

    struct Contour { qreal inset; QColor color; };
    std::array<Contour, 4> contours;
    int contourCount;
    const QColor clear(0, 0, 0, 0);
    const qreal aa = 0.5 / qMax<qreal>(1, devicePixelRatio);
    if (border > 0 && borderColor.alpha() > 0) {
        contours = {{{-aa, clear}, {aa, borderColor},
                     {qMax<qreal>(aa, border - aa), borderColor}, {border + aa, fill}}};
        contourCount = 4;
    } else {
        contours[0] = {-aa, clear};
        contours[1] = {aa, fill};
        contourCount = 2;
    }

    const QPointF centres[4] = {
        {rect.left() + left, rect.top() + left},       // top left, angles 180..270
        {rect.right() - right, rect.top() + right},    // top right, 270..360
        {rect.right() - right, rect.bottom() - right}, // bottom right, 0..90
        {rect.left() + left, rect.bottom() - left},    // bottom left, 90..180
    };

    const int vertexCount = contourCount * pointsPerContour + 1;
    const int indexCount = (contourCount - 1) * pointsPerContour * 6 + pointsPerContour * 3;

    auto* geometry = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(),
                                     vertexCount, indexCount, QSGGeometry::UnsignedShortType);
    geometry->setDrawingMode(QSGGeometry::DrawTriangles);

    auto* vertices = geometry->vertexDataAsColoredPoint2D();
    int v = 0;
    for (int contourIndex = 0; contourIndex < contourCount; ++contourIndex) {
        const Contour& contour = contours[contourIndex];
        for (int corner = 0; corner < 4; ++corner) {
            const qreal cornerRadius = qMax<qreal>(0, radii[corner] - contour.inset);
            const qreal shrink = qMax<qreal>(0, contour.inset - radii[corner]);
            // Each corner centre moves inward when the radius is used up.
            const QPointF centre = centres[corner]
                    + QPointF(corner == 0 || corner == 3 ? shrink : -shrink,
                              corner < 2 ? shrink : -shrink);
            const int firstDirection = corner * (segmentsPerCorner + 1);
            for (int step = 0; step <= segmentsPerCorner; ++step) {
                vertices[v++] = vertex(centre + cornerRadius * directions[firstDirection + step],
                                       contour.color);
            }
        }
    }

    const int centre = v;
    vertices[v++] = vertex(rect.center(), contours[contourCount - 1].color);

    auto* indices = geometry->indexDataAsUShort();
    int i = 0;
    for (int c = 0; c + 1 < contourCount; ++c) {
        const int outer = c * pointsPerContour;
        const int inner = outer + pointsPerContour;
        for (int p = 0; p < pointsPerContour; ++p) {
            const int q = (p + 1) % pointsPerContour;
            indices[i++] = ushort(outer + p);
            indices[i++] = ushort(outer + q);
            indices[i++] = ushort(inner + p);
            indices[i++] = ushort(outer + q);
            indices[i++] = ushort(inner + q);
            indices[i++] = ushort(inner + p);
        }
    }
    const int innermost = (contourCount - 1) * pointsPerContour;
    for (int p = 0; p < pointsPerContour; ++p) {
        indices[i++] = ushort(centre);
        indices[i++] = ushort(innermost + p);
        indices[i++] = ushort(innermost + (p + 1) % pointsPerContour);
    }

    auto* node = new QSGGeometryNode;
    node->setGeometry(geometry);
    node->setMaterial(new QSGVertexColorMaterial);
    node->setFlags(QSGNode::OwnsGeometry | QSGNode::OwnsMaterial);
    return node;
}
