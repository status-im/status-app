#pragma once

#include <QColor>
#include <QRectF>
#include <QSGGeometryNode>

// An antialiased rounded rectangle with an inner border, from public scene
// graph API: QQuickRectangle's node (QSGInternalRectangleNode) is private,
// and QSGRectangleNode has neither radius nor border.
//
// The shape is a set of concentric contours, each some distance inside the
// outer edge. Neighbouring contours are joined into strips and the innermost is
// filled as a fan -- a rounded rectangle is convex, so a fan from its centre
// covers it. Every edge gets a one-device-pixel ramp to transparent (or from
// border to fill) across it, which is what antialiases it: ramps in logical
// pixels would leave a 1 px border no solid band on a high-DPI screen.
//
// Only the corners on `roundedEdges` are rounded; the others are square, as a
// wrapped inline link's line ends are.
QSGGeometryNode* createRoundedRectNode(const QRectF& rect, qreal radius, qreal border,
                                       const QColor& fill, const QColor& borderColor,
                                       qreal devicePixelRatio,
                                       Qt::Edges roundedEdges = Qt::LeftEdge | Qt::RightEdge);
