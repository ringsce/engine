#ifndef LEVELVIEWPORT2D_H
#define LEVELVIEWPORT2D_H

#include <QWidget>
#include <QVector3D>
#include <QPointF>
#include "levelobject.h"

// GtkRadiant-style top-down 2D ortho view: world X/Y on screen, height (Z)
// ignored. Like LevelViewport3D, this doesn't own the object list - it only
// renders through a borrowed pointer and reports intent (selection, drag)
// via signals for LevelEditorWidget to apply to its own data.
class LevelViewport2D : public QWidget
{
    Q_OBJECT
public:
    explicit LevelViewport2D(QWidget *parent = nullptr);

    void setObjects(const QVector<LevelObject> *objects) { m_objects = objects; }
    void setSelectedIndex(int index) { m_selectedIndex = index; update(); }

signals:
    void selectionRequested(int index); // -1 = clicked empty space
    void objectMoved(int index, const QVector3D &newPosition);

protected:
    void paintEvent(QPaintEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    QSize sizeHint() const override { return { 480, 320 }; }

private:
    QPointF worldToScreen(const QPointF &world) const;
    QPointF screenToWorld(const QPointF &screen) const;
    int hitTest(const QPointF &world) const;

    const QVector<LevelObject> *m_objects { nullptr };
    int m_selectedIndex { -1 };

    float m_zoom { 1.0f }; // screen pixels per world unit
    QPointF m_centerWorld { 0.0, 0.0 };

    QPoint m_lastMousePos;
    bool m_panning { false };
    int m_dragIndex { -1 };
    QPointF m_dragStartWorld;
    QVector3D m_dragStartObjPos;
};

#endif // LEVELVIEWPORT2D_H
