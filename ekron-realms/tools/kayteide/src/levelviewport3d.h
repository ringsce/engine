#ifndef LEVELVIEWPORT3D_H
#define LEVELVIEWPORT3D_H

#include <QOpenGLWidget>
#include <QHash>
#include <QVector3D>
#include "levelobject.h"

// GtkRadiant-style "camera view": an orbiting 3D viewport over the level's
// box objects, textured per-face from .dds files. Deliberately uses a
// legacy/immediate-mode GL 2.1 context (glBegin/glVertex, fixed-function
// texturing) rather than a shader/VBO pipeline - this keeps a first version
// of the feature tractable. Revisit if this ever needs to render more than
// a handful of objects at interactive framerates.
//
// Does not own the object list - LevelEditorWidget remains the single
// source of truth; call setObjects() once and update()/repaint after any
// edit. Click-to-select is reported via objectClicked() rather than
// mutating anything here directly.
class LevelViewport3D : public QOpenGLWidget
{
    Q_OBJECT
public:
    explicit LevelViewport3D(QWidget *parent = nullptr);
    ~LevelViewport3D() override;

    void setObjects(const QVector<LevelObject> *objects) { m_objects = objects; }
    void setSelectedIndex(int index) { m_selectedIndex = index; update(); }

signals:
    void objectClicked(int index); // -1 = clicked empty space

protected:
    void initializeGL() override;
    void resizeGL(int w, int h) override;
    void paintGL() override;

    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;

private:
    void computeMatrices(QMatrix4x4 &view, QMatrix4x4 &proj) const;
    void drawGrid() const;
    void drawObject(const LevelObject &obj, bool selected) const;
    unsigned int loadOrGetTexture(const QString &ddsPath);
    unsigned int buildCheckerTexture();
    void pickAt(const QPoint &pos);

    const QVector<LevelObject> *m_objects { nullptr };
    int m_selectedIndex { -1 };

    // Orbit camera state.
    float m_yawDeg   { -45.0f };
    float m_pitchDeg { 30.0f };
    float m_distance { 512.0f };
    QVector3D m_target { 0.0f, 0.0f, 0.0f };

    QPoint m_lastMousePos;
    bool m_orbiting { false };
    bool m_panning  { false };
    bool m_mouseMoved { false };

    QHash<QString, unsigned int> m_textureCache;
    unsigned int m_checkerTexture { 0 };
};

#endif // LEVELVIEWPORT3D_H
