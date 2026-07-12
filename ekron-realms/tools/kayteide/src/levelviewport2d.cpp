#include "levelviewport2d.h"

#include <QPainter>
#include <QColor>
#include <QPen>
#include <QMouseEvent>
#include <QWheelEvent>
#include <algorithm>
#include <cmath>

LevelViewport2D::LevelViewport2D(QWidget *parent)
    : QWidget(parent)
{
    setFocusPolicy(Qt::StrongFocus);
    setMouseTracking(true);
}

QPointF LevelViewport2D::worldToScreen(const QPointF &world) const
{
    const QPointF c(width() * 0.5, height() * 0.5);
    return {
        c.x() + (world.x() - m_centerWorld.x()) * m_zoom,
        c.y() - (world.y() - m_centerWorld.y()) * m_zoom // screen Y grows down, world Y grows "north"
    };
}

QPointF LevelViewport2D::screenToWorld(const QPointF &screen) const
{
    const QPointF c(width() * 0.5, height() * 0.5);
    return {
        m_centerWorld.x() + (screen.x() - c.x()) / m_zoom,
        m_centerWorld.y() - (screen.y() - c.y()) / m_zoom
    };
}

int LevelViewport2D::hitTest(const QPointF &world) const
{
    if (!m_objects) return -1;
    for (int i = m_objects->size() - 1; i >= 0; --i) {
        const LevelObject &obj = (*m_objects)[i];
        const QVector3D half = obj.halfExtents();
        if (world.x() >= obj.position.x() - half.x() && world.x() <= obj.position.x() + half.x() &&
            world.y() >= obj.position.y() - half.y() && world.y() <= obj.position.y() + half.y())
            return i;
    }
    return -1;
}

void LevelViewport2D::paintEvent(QPaintEvent *event)
{
    Q_UNUSED(event);
    QPainter p(this);
    p.fillRect(rect(), QColor(40, 40, 44));

    // Grid.
    p.setPen(QColor(60, 60, 66));
    const float step = 64.0f;
    const QPointF topLeftWorld = screenToWorld(QPointF(0, 0));
    const QPointF botRightWorld = screenToWorld(QPointF(width(), height()));
    const float xStart = std::floor(std::min(topLeftWorld.x(), botRightWorld.x()) / step) * step;
    const float xEnd   = std::ceil (std::max(topLeftWorld.x(), botRightWorld.x()) / step) * step;
    const float yStart = std::floor(std::min(topLeftWorld.y(), botRightWorld.y()) / step) * step;
    const float yEnd   = std::ceil (std::max(topLeftWorld.y(), botRightWorld.y()) / step) * step;
    for (float x = xStart; x <= xEnd; x += step) {
        QPointF a = worldToScreen(QPointF(x, yStart));
        QPointF b = worldToScreen(QPointF(x, yEnd));
        p.drawLine(a, b);
    }
    for (float y = yStart; y <= yEnd; y += step) {
        QPointF a = worldToScreen(QPointF(xStart, y));
        QPointF b = worldToScreen(QPointF(xEnd, y));
        p.drawLine(a, b);
    }

    // Origin crosshair.
    p.setPen(QColor(90, 90, 98));
    QPointF origin = worldToScreen(QPointF(0, 0));
    p.drawLine(QPointF(origin.x(), 0), QPointF(origin.x(), height()));
    p.drawLine(QPointF(0, origin.y()), QPointF(width(), origin.y()));

    if (!m_objects) return;

    for (int i = 0; i < m_objects->size(); ++i) {
        const LevelObject &obj = (*m_objects)[i];
        const QVector3D half = obj.halfExtents();
        QPointF tl = worldToScreen(QPointF(obj.position.x() - half.x(), obj.position.y() + half.y()));
        QPointF br = worldToScreen(QPointF(obj.position.x() + half.x(), obj.position.y() - half.y()));
        QRectF screenRect(tl, br);

        const bool selected = (i == m_selectedIndex);
        p.setBrush(selected ? QColor(90, 110, 70) : QColor(70, 80, 95));
        p.setPen(QPen(selected ? QColor(255, 217, 25) : QColor(120, 130, 150), selected ? 2.0 : 1.0));
        p.drawRect(screenRect);

        p.setPen(QColor(220, 220, 220));
        p.drawText(screenRect.adjusted(2, 2, -2, -2), Qt::AlignTop | Qt::AlignLeft, obj.name);
    }
}

void LevelViewport2D::mousePressEvent(QMouseEvent *event)
{
    m_lastMousePos = event->pos();
    if (event->button() == Qt::LeftButton) {
        const QPointF world = screenToWorld(event->pos());
        const int hit = hitTest(world);
        emit selectionRequested(hit);
        if (hit >= 0) {
            m_dragIndex = hit;
            m_dragStartWorld = world;
            m_dragStartObjPos = (*m_objects)[hit].position;
        }
    } else if (event->button() == Qt::MiddleButton || event->button() == Qt::RightButton) {
        m_panning = true;
    }
}

void LevelViewport2D::mouseMoveEvent(QMouseEvent *event)
{
    if (m_dragIndex >= 0 && m_objects && m_dragIndex < m_objects->size()) {
        const QPointF world = screenToWorld(event->pos());
        const QPointF delta = world - m_dragStartWorld;
        QVector3D newPos = m_dragStartObjPos + QVector3D(float(delta.x()), float(delta.y()), 0.0f);
        emit objectMoved(m_dragIndex, newPos);
    } else if (m_panning) {
        const QPoint delta = event->pos() - m_lastMousePos;
        m_centerWorld -= QPointF(delta.x() / m_zoom, -delta.y() / m_zoom);
        update();
    }
    m_lastMousePos = event->pos();
}

void LevelViewport2D::mouseReleaseEvent(QMouseEvent *event)
{
    Q_UNUSED(event);
    m_panning = false;
    m_dragIndex = -1;
}

void LevelViewport2D::wheelEvent(QWheelEvent *event)
{
    const float factor = std::pow(1.1f, event->angleDelta().y() / 120.0f);
    m_zoom = std::clamp(m_zoom * factor, 0.05f, 20.0f);
    update();
}
