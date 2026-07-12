#if defined(__APPLE__)
#define GL_SILENCE_DEPRECATION 1
#endif

#include "levelviewport3d.h"
#include "ddsinfo.h"

#include <QMouseEvent>
#include <QWheelEvent>
#include <QMatrix4x4>
#include <QFile>
#include <QImage>
#include <QtMath>
#include <algorithm>
#include <cmath>

#if defined(__APPLE__)
#include <OpenGL/gl.h>
#else
#include <GL/gl.h>
#endif

namespace {

QVector3D faceTexCoordOrder[4] = {
    { 0, 0, 0 }, { 1, 0, 0 }, { 1, 1, 0 }, { 0, 1, 0 }
};

bool rayIntersectsAABB(const QVector3D &origin, const QVector3D &dir,
                        const QVector3D &bmin, const QVector3D &bmax, float &tOut)
{
    float tmin = -1e30f, tmax = 1e30f;
    const float o[3] = { origin.x(), origin.y(), origin.z() };
    const float d[3] = { dir.x(), dir.y(), dir.z() };
    const float mn[3] = { bmin.x(), bmin.y(), bmin.z() };
    const float mx[3] = { bmax.x(), bmax.y(), bmax.z() };

    for (int i = 0; i < 3; ++i) {
        if (std::fabs(d[i]) < 1e-8f) {
            if (o[i] < mn[i] || o[i] > mx[i]) return false;
        } else {
            float t1 = (mn[i] - o[i]) / d[i];
            float t2 = (mx[i] - o[i]) / d[i];
            if (t1 > t2) std::swap(t1, t2);
            tmin = std::max(tmin, t1);
            tmax = std::min(tmax, t2);
            if (tmin > tmax) return false;
        }
    }
    tOut = tmin;
    return true;
}

} // namespace

LevelViewport3D::LevelViewport3D(QWidget *parent)
    : QOpenGLWidget(parent)
{
    QSurfaceFormat fmt;
    fmt.setProfile(QSurfaceFormat::NoProfile); // legacy/immediate-mode GL, not core
    fmt.setVersion(2, 1);
    fmt.setDepthBufferSize(24);
    fmt.setSamples(4);
    setFormat(fmt);
    setFocusPolicy(Qt::StrongFocus);
    setMinimumHeight(120);
}

LevelViewport3D::~LevelViewport3D()
{
    makeCurrent();
    for (auto it = m_textureCache.constBegin(); it != m_textureCache.constEnd(); ++it) {
        GLuint tex = it.value();
        if (tex != m_checkerTexture)
            glDeleteTextures(1, &tex);
    }
    if (m_checkerTexture) glDeleteTextures(1, &m_checkerTexture);
    doneCurrent();
}

void LevelViewport3D::initializeGL()
{
    glClearColor(0.18f, 0.18f, 0.20f, 1.0f);
    glEnable(GL_DEPTH_TEST);
    glEnable(GL_TEXTURE_2D);
    glDisable(GL_CULL_FACE); // tolerate any face-winding edge cases rather than dropping faces
    m_checkerTexture = buildCheckerTexture();
}

void LevelViewport3D::resizeGL(int w, int h)
{
    Q_UNUSED(w); Q_UNUSED(h);
}

void LevelViewport3D::computeMatrices(QMatrix4x4 &view, QMatrix4x4 &proj) const
{
    const float yaw = qDegreesToRadians(m_yawDeg);
    const float pitch = qDegreesToRadians(m_pitchDeg);
    QVector3D forward(std::cos(pitch) * std::cos(yaw),
                       std::cos(pitch) * std::sin(yaw),
                       std::sin(pitch));
    QVector3D eye = m_target - forward * m_distance;

    view.setToIdentity();
    view.lookAt(eye, m_target, QVector3D(0.0f, 0.0f, 1.0f)); // Z-up, idTech convention

    const qreal aspect = height() > 0 ? qreal(width()) / qreal(height()) : 1.0;
    proj.setToIdentity();
    proj.perspective(60.0f, float(aspect), 1.0f, 16384.0f);
}

void LevelViewport3D::paintGL()
{
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);

    QMatrix4x4 view, proj;
    computeMatrices(view, proj);

    glMatrixMode(GL_PROJECTION);
    glLoadMatrixf(proj.constData());
    glMatrixMode(GL_MODELVIEW);
    glLoadMatrixf(view.constData());

    drawGrid();

    if (m_objects) {
        for (int i = 0; i < m_objects->size(); ++i)
            drawObject((*m_objects)[i], i == m_selectedIndex);
    }
}

void LevelViewport3D::drawGrid() const
{
    glDisable(GL_TEXTURE_2D);
    glColor3f(0.35f, 0.35f, 0.38f);
    const float extent = 2048.0f;
    const float step = 64.0f;
    glBegin(GL_LINES);
    for (float v = -extent; v <= extent; v += step) {
        glVertex3f(v, -extent, 0.0f); glVertex3f(v, extent, 0.0f);
        glVertex3f(-extent, v, 0.0f); glVertex3f(extent, v, 0.0f);
    }
    glEnd();
    glEnable(GL_TEXTURE_2D);
}

void LevelViewport3D::drawObject(const LevelObject &obj, bool selected) const
{
    const QVector3D half = obj.halfExtents();
    const QVector3D bmin = obj.position - half;
    const QVector3D bmax = obj.position + half;

    const QVector3D v000(bmin.x(), bmin.y(), bmin.z());
    const QVector3D v100(bmax.x(), bmin.y(), bmin.z());
    const QVector3D v010(bmin.x(), bmax.y(), bmin.z());
    const QVector3D v110(bmax.x(), bmax.y(), bmin.z());
    const QVector3D v001(bmin.x(), bmin.y(), bmax.z());
    const QVector3D v101(bmax.x(), bmin.y(), bmax.z());
    const QVector3D v011(bmin.x(), bmax.y(), bmax.z());
    const QVector3D v111(bmax.x(), bmax.y(), bmax.z());

    struct Quad { QVector3D a, b, c, d; int face; };
    const Quad quads[FaceCount] = {
        { v100, v110, v111, v101, FacePosX }, // east
        { v000, v001, v011, v010, FaceNegX }, // west
        { v010, v011, v111, v110, FacePosY }, // north
        { v000, v100, v101, v001, FaceNegY }, // south
        { v001, v101, v111, v011, FacePosZ }, // top
        { v000, v010, v110, v100, FaceNegZ }, // bottom
    };

    glColor3f(1.0f, 1.0f, 1.0f);
    for (const Quad &q : quads) {
        GLuint tex = const_cast<LevelViewport3D*>(this)->loadOrGetTexture(obj.faceTextures[q.face]);
        glBindTexture(GL_TEXTURE_2D, tex);
        const QVector3D verts[4] = { q.a, q.b, q.c, q.d };
        glBegin(GL_QUADS);
        for (int i = 0; i < 4; ++i) {
            glTexCoord2f(faceTexCoordOrder[i].x(), faceTexCoordOrder[i].y());
            glVertex3f(verts[i].x(), verts[i].y(), verts[i].z());
        }
        glEnd();
    }

    if (selected) {
        glDisable(GL_TEXTURE_2D);
        glDisable(GL_DEPTH_TEST);
        glColor3f(1.0f, 0.85f, 0.1f);
        glLineWidth(2.0f);
        const QVector3D corners[8] = { v000, v100, v110, v010, v001, v101, v111, v011 };
        const int edges[12][2] = {
            {0,1},{1,2},{2,3},{3,0}, // bottom loop
            {4,5},{5,6},{6,7},{7,4}, // top loop
            {0,4},{1,5},{2,6},{3,7}  // verticals
        };
        glBegin(GL_LINES);
        for (auto &e : edges) {
            glVertex3f(corners[e[0]].x(), corners[e[0]].y(), corners[e[0]].z());
            glVertex3f(corners[e[1]].x(), corners[e[1]].y(), corners[e[1]].z());
        }
        glEnd();
        glEnable(GL_DEPTH_TEST);
        glEnable(GL_TEXTURE_2D);
    }
}

unsigned int LevelViewport3D::buildCheckerTexture()
{
    const int n = 64;
    QImage img(n, n, QImage::Format_RGBA8888);
    for (int y = 0; y < n; ++y) {
        for (int x = 0; x < n; ++x) {
            bool a = ((x / 8) + (y / 8)) % 2 == 0;
            img.setPixel(x, y, a ? qRgba(255, 0, 255, 255) : qRgba(0, 0, 0, 255));
        }
    }
    GLuint tex;
    glGenTextures(1, &tex);
    glBindTexture(GL_TEXTURE_2D, tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, n, n, 0, GL_RGBA, GL_UNSIGNED_BYTE, img.constBits());
    return tex;
}

unsigned int LevelViewport3D::loadOrGetTexture(const QString &ddsPath)
{
    if (ddsPath.isEmpty())
        return m_checkerTexture;

    auto it = m_textureCache.constFind(ddsPath);
    if (it != m_textureCache.constEnd())
        return it.value();

    QImage image;
    QFile file(ddsPath);
    if (file.open(QIODevice::ReadOnly)) {
        const QByteArray raw = file.readAll();
        DdsInfo info = parseDdsHeader(raw);
        image = decodeDdsPreview(raw, info);
    }

    if (image.isNull()) {
        m_textureCache.insert(ddsPath, m_checkerTexture);
        return m_checkerTexture;
    }

    image = image.convertToFormat(QImage::Format_RGBA8888);
    GLuint tex;
    glGenTextures(1, &tex);
    glBindTexture(GL_TEXTURE_2D, tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, image.width(), image.height(), 0,
                 GL_RGBA, GL_UNSIGNED_BYTE, image.constBits());

    m_textureCache.insert(ddsPath, tex);
    return tex;
}

void LevelViewport3D::mousePressEvent(QMouseEvent *event)
{
    m_lastMousePos = event->pos();
    m_mouseMoved = false;
    if (event->button() == Qt::LeftButton) m_orbiting = true;
    else if (event->button() == Qt::MiddleButton || event->button() == Qt::RightButton) m_panning = true;
}

void LevelViewport3D::mouseMoveEvent(QMouseEvent *event)
{
    const QPoint delta = event->pos() - m_lastMousePos;
    if (delta.manhattanLength() > 0) m_mouseMoved = true;

    if (m_orbiting) {
        m_yawDeg += delta.x() * 0.4f;
        m_pitchDeg = std::clamp(m_pitchDeg - delta.y() * 0.4f, -89.0f, 89.0f);
        update();
    } else if (m_panning) {
        const float yaw = qDegreesToRadians(m_yawDeg);
        QVector3D right(-std::sin(yaw), std::cos(yaw), 0.0f);
        QVector3D up(0.0f, 0.0f, 1.0f);
        const float scale = m_distance * 0.0015f;
        m_target += right * (-delta.x() * scale) + up * (delta.y() * scale);
        update();
    }
    m_lastMousePos = event->pos();
}

void LevelViewport3D::mouseReleaseEvent(QMouseEvent *event)
{
    const bool wasClick = !m_mouseMoved && event->button() == Qt::LeftButton;
    m_orbiting = false;
    m_panning = false;
    if (wasClick)
        pickAt(event->pos());
}

void LevelViewport3D::wheelEvent(QWheelEvent *event)
{
    const float factor = std::pow(0.9f, event->angleDelta().y() / 120.0f);
    m_distance = std::clamp(m_distance * factor, 32.0f, 8192.0f);
    update();
}

void LevelViewport3D::pickAt(const QPoint &pos)
{
    if (!m_objects) { emit objectClicked(-1); return; }

    QMatrix4x4 view, proj;
    computeMatrices(view, proj);
    const QRect vp(0, 0, width(), height());

    const float wy = float(height() - pos.y() - 1);
    bool ok1 = true, ok2 = true;
    QVector3D nearPt = QVector3D(float(pos.x()), wy, 0.0f).unproject(view, proj, vp);
    QVector3D farPt  = QVector3D(float(pos.x()), wy, 1.0f).unproject(view, proj, vp);
    Q_UNUSED(ok1); Q_UNUSED(ok2);
    QVector3D dir = (farPt - nearPt).normalized();

    int bestIndex = -1;
    float bestT = 1e30f;
    for (int i = 0; i < m_objects->size(); ++i) {
        const LevelObject &obj = (*m_objects)[i];
        const QVector3D half = obj.halfExtents();
        float t;
        if (rayIntersectsAABB(nearPt, dir, obj.position - half, obj.position + half, t)) {
            if (t >= 0.0f && t < bestT) { bestT = t; bestIndex = i; }
        }
    }
    emit objectClicked(bestIndex);
}
