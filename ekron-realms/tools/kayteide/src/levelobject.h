#ifndef LEVELOBJECT_H
#define LEVELOBJECT_H

#include <QString>
#include <QVector3D>
#include <QVector>

// One face of an axis-aligned box object, in the fixed order this whole
// feature writes/reads/renders faces - keep any new code consistent with
// this order rather than re-deriving it.
enum LevelFace {
    FacePosX = 0, // east
    FaceNegX = 1, // west
    FacePosY = 2, // north
    FaceNegY = 3, // south
    FacePosZ = 4, // top
    FaceNegZ = 5, // bottom
    FaceCount = 6
};

inline const char *levelFaceName(int face)
{
    static const char *names[FaceCount] = { "+X", "-X", "+Y", "-Y", "+Z", "-Z" };
    return (face >= 0 && face < FaceCount) ? names[face] : "?";
}

// A single placed "object" in the level editor: an axis-aligned box, sized
// and positioned in world units (Quake/idTech convention: Z is up), with an
// independent .dds texture per face and an optional attached authoring
// script. The script is metadata only for now - KayteIDE neither executes
// it nor does the engine read it back; it's a place to keep per-object
// Kayte/C/C++/Pascal logic alongside the geometry while editing.
struct LevelObject {
    QString name;
    QVector3D position { 0.0f, 0.0f, 0.0f };  // center, world units
    QVector3D size     { 64.0f, 64.0f, 64.0f }; // full width (X), depth (Y), height (Z)

    QString faceTextures[FaceCount]; // absolute/relative .dds paths, empty = untextured

    QString scriptLanguage { QStringLiteral("Kayte") }; // "Kayte" | "C" | "C++" | "Pascal"
    QString scriptCode;

    QVector3D halfExtents() const { return size * 0.5f; }
};

#endif // LEVELOBJECT_H
