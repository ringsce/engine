#include "levelmapio.h"

#include <QFile>
#include <QFileInfo>
#include <QTextStream>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QVector3D>
#include <QDebug>
#include <cmath>
#include <algorithm>

namespace {

QString sidecarPathFor(const QString &mapFilePath)
{
    QFileInfo fi(mapFilePath);
    return fi.absolutePath() + QStringLiteral("/") + fi.completeBaseName() + QStringLiteral(".kobj.json");
}

QString bareTextureName(const QString &ddsPath)
{
    if (ddsPath.isEmpty())
        return QStringLiteral("notexture");
    return QFileInfo(ddsPath).completeBaseName();
}

void writePlaneLine(QTextStream &out, QVector3D p1, QVector3D p2, QVector3D p3, const QString &texPath)
{
    out << "( " << p1.x() << ' ' << p1.y() << ' ' << p1.z() << " ) "
        << "( " << p2.x() << ' ' << p2.y() << ' ' << p2.z() << " ) "
        << "( " << p3.x() << ' ' << p3.y() << ' ' << p3.z() << " ) "
        << bareTextureName(texPath) << " 0 0 0 1 1\n";
}

struct ParsedPlane {
    QVector3D p1, p2, p3;
    QString texture;
};

bool parsePlaneLine(const QString &line, ParsedPlane &out)
{
    // ( x y z ) ( x y z ) ( x y z ) texname xoff yoff rot xscale yscale
    int pos = 0;
    QVector3D pts[3];
    for (int i = 0; i < 3; ++i) {
        int open = line.indexOf('(', pos);
        int close = line.indexOf(')', open + 1);
        if (open < 0 || close < 0) return false;
        const QStringList parts = line.mid(open + 1, close - open - 1).split(' ', Qt::SkipEmptyParts);
        if (parts.size() != 3) return false;
        bool ok1, ok2, ok3;
        pts[i] = QVector3D(parts[0].toFloat(&ok1), parts[1].toFloat(&ok2), parts[2].toFloat(&ok3));
        if (!ok1 || !ok2 || !ok3) return false;
        pos = close + 1;
    }
    const QString rest = line.mid(pos).trimmed();
    const QStringList restParts = rest.split(' ', Qt::SkipEmptyParts);
    if (restParts.isEmpty()) return false;

    out.p1 = pts[0]; out.p2 = pts[1]; out.p3 = pts[2];
    out.texture = restParts.first();
    return true;
}

constexpr float kEps = 0.01f;

bool nearlyEqual(float a, float b) { return std::fabs(a - b) < kEps; }

// Classifies an axis-aligned plane (3 points, one coordinate constant across
// all of them) as one of the 6 box faces, given the brush's overall bounds.
// Returns -1 for anything not axis-aligned (i.e. not a brush this tool wrote).
int classifyFace(const ParsedPlane &pl, const QVector3D &bmin, const QVector3D &bmax)
{
    const float xs[3] = { pl.p1.x(), pl.p2.x(), pl.p3.x() };
    const float ys[3] = { pl.p1.y(), pl.p2.y(), pl.p3.y() };
    const float zs[3] = { pl.p1.z(), pl.p2.z(), pl.p3.z() };

    auto allEqual = [](const float v[3]) {
        return nearlyEqual(v[0], v[1]) && nearlyEqual(v[1], v[2]);
    };

    if (allEqual(xs)) {
        if (nearlyEqual(xs[0], bmin.x())) return FaceNegX;
        if (nearlyEqual(xs[0], bmax.x())) return FacePosX;
    } else if (allEqual(ys)) {
        if (nearlyEqual(ys[0], bmin.y())) return FaceNegY;
        if (nearlyEqual(ys[0], bmax.y())) return FacePosY;
    } else if (allEqual(zs)) {
        if (nearlyEqual(zs[0], bmin.z())) return FaceNegZ;
        if (nearlyEqual(zs[0], bmax.z())) return FacePosZ;
    }
    return -1;
}

} // namespace

namespace LevelMapIO {

bool writeMapFile(const QString &filePath, const QVector<LevelObject> &objects, QString *error)
{
    QFile mapFile(filePath);
    if (!mapFile.open(QIODevice::WriteOnly | QIODevice::Text)) {
        if (error) *error = mapFile.errorString();
        return false;
    }

    QTextStream out(&mapFile);
    out << "// Game: EkronRealms\n";
    out << "// Format: Standard\n";
    out << "// entity 0\n";
    out << "{\n";
    out << "\"classname\" \"worldspawn\"\n";

    for (int i = 0; i < objects.size(); ++i) {
        const LevelObject &obj = objects[i];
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

        out << "// brush " << i << "\n{\n";
        // Outward-facing winding verified by hand for each face (see
        // levelmapio.h's class comment for the convention this assumes on read).
        writePlaneLine(out, v001, v101, v111, obj.faceTextures[FacePosZ]); // top
        writePlaneLine(out, v000, v010, v110, obj.faceTextures[FaceNegZ]); // bottom
        writePlaneLine(out, v010, v011, v111, obj.faceTextures[FacePosY]); // north
        writePlaneLine(out, v000, v100, v101, obj.faceTextures[FaceNegY]); // south
        writePlaneLine(out, v100, v110, v111, obj.faceTextures[FacePosX]); // east
        writePlaneLine(out, v000, v001, v011, obj.faceTextures[FaceNegX]); // west
        out << "}\n";
    }

    out << "}\n";
    mapFile.close();

    QJsonArray arr;
    for (const LevelObject &obj : objects) {
        QJsonObject o;
        o["name"] = obj.name;
        o["position"] = QJsonArray{ obj.position.x(), obj.position.y(), obj.position.z() };
        o["size"]     = QJsonArray{ obj.size.x(), obj.size.y(), obj.size.z() };
        QJsonArray faceTex;
        for (int f = 0; f < FaceCount; ++f) faceTex.append(obj.faceTextures[f]);
        o["faceTextures"] = faceTex;
        o["scriptLanguage"] = obj.scriptLanguage;
        o["scriptCode"] = obj.scriptCode;
        arr.append(o);
    }

    QFile sidecar(sidecarPathFor(filePath));
    if (!sidecar.open(QIODevice::WriteOnly | QIODevice::Text)) {
        if (error) *error = QStringLiteral(".map written, but sidecar metadata failed: %1").arg(sidecar.errorString());
        return false;
    }
    sidecar.write(QJsonDocument(arr).toJson(QJsonDocument::Indented));
    sidecar.close();

    return true;
}

bool readMapFile(const QString &filePath, QVector<LevelObject> &outObjects, QString *error)
{
    QFile mapFile(filePath);
    if (!mapFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
        if (error) *error = mapFile.errorString();
        return false;
    }

    outObjects.clear();

    int depth = 0;
    QStringList currentBrushLines;
    bool inBrush = false;

    QTextStream in(&mapFile);
    while (!in.atEnd()) {
        QString line = in.readLine().trimmed();
        if (line.isEmpty() || line.startsWith(QStringLiteral("//")))
            continue;

        if (line == QStringLiteral("{")) {
            ++depth;
            if (depth == 2) { inBrush = true; currentBrushLines.clear(); }
            continue;
        }
        if (line == QStringLiteral("}")) {
            if (depth == 2 && inBrush) {
                // End of one brush - parse its accumulated plane lines.
                QVector<ParsedPlane> planes;
                for (const QString &pl : currentBrushLines) {
                    ParsedPlane parsed;
                    if (parsePlaneLine(pl, parsed))
                        planes.append(parsed);
                }
                if (planes.size() != FaceCount) {
                    qWarning() << "levelmapio: skipping brush with" << planes.size()
                               << "planes (expected" << FaceCount << "- not a brush this tool wrote)";
                } else {
                    QVector3D bmin = planes[0].p1, bmax = planes[0].p1;
                    for (const ParsedPlane &pl : planes) {
                        for (const QVector3D &p : { pl.p1, pl.p2, pl.p3 }) {
                            bmin.setX(std::min(bmin.x(), p.x())); bmax.setX(std::max(bmax.x(), p.x()));
                            bmin.setY(std::min(bmin.y(), p.y())); bmax.setY(std::max(bmax.y(), p.y()));
                            bmin.setZ(std::min(bmin.z(), p.z())); bmax.setZ(std::max(bmax.z(), p.z()));
                        }
                    }

                    LevelObject obj;
                    obj.position = (bmin + bmax) * 0.5f;
                    obj.size = bmax - bmin;

                    bool axisAligned = true;
                    for (const ParsedPlane &pl : planes) {
                        int face = classifyFace(pl, bmin, bmax);
                        if (face < 0) { axisAligned = false; break; }
                        obj.faceTextures[face] = (pl.texture == QStringLiteral("notexture")) ? QString() : pl.texture;
                    }

                    if (axisAligned)
                        outObjects.append(obj);
                    else
                        qWarning() << "levelmapio: skipping non-axis-aligned brush (not authored by this tool)";
                }
                inBrush = false;
            }
            --depth;
            continue;
        }

        if (depth == 2 && inBrush) {
            currentBrushLines.append(line);
        }
        // depth == 1 lines (e.g. "classname" "worldspawn") are ignored - we
        // only ever write/read a single worldspawn entity.
    }
    mapFile.close();

    // Overlay sidecar metadata (names, full .dds paths, scripts) by index.
    // Geometry above is always trusted from the .map itself; the sidecar is
    // purely cosmetic/authoring metadata and may be absent or stale.
    QFile sidecar(sidecarPathFor(filePath));
    if (sidecar.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QJsonParseError perr;
        QJsonDocument doc = QJsonDocument::fromJson(sidecar.readAll(), &perr);
        sidecar.close();
        if (perr.error == QJsonParseError::NoError && doc.isArray()) {
            QJsonArray arr = doc.array();
            if (arr.size() != outObjects.size()) {
                qWarning() << "levelmapio: sidecar object count" << arr.size()
                           << "does not match .map brush count" << outObjects.size()
                           << "- names/scripts/texture paths will use defaults";
            } else {
                for (int i = 0; i < outObjects.size(); ++i) {
                    QJsonObject o = arr[i].toObject();
                    outObjects[i].name = o.value("name").toString(outObjects[i].name);
                    outObjects[i].scriptLanguage = o.value("scriptLanguage").toString(QStringLiteral("Kayte"));
                    outObjects[i].scriptCode = o.value("scriptCode").toString();
                    QJsonArray faceTex = o.value("faceTextures").toArray();
                    for (int f = 0; f < FaceCount && f < faceTex.size(); ++f) {
                        const QString path = faceTex[f].toString();
                        if (!path.isEmpty())
                            outObjects[i].faceTextures[f] = path;
                    }
                }
            }
        }
    }

    for (int i = 0; i < outObjects.size(); ++i) {
        if (outObjects[i].name.isEmpty())
            outObjects[i].name = QStringLiteral("object_%1").arg(i);
    }

    return true;
}

} // namespace LevelMapIO
