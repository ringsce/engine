#ifndef LEVELMAPIO_H
#define LEVELMAPIO_H

#include <QString>
#include <QVector>
#include "levelobject.h"

// Reads/writes the Level Editor's on-disk format: a classic Quake-style
// .map text file (one worldspawn entity containing one 6-plane brush per
// LevelObject - real GtkRadiant/TrenchBroom-readable geometry+texture-name
// syntax) plus a sidecar "<basename>.kobj.json" next to it carrying the
// KayteIDE-only metadata vanilla .map has no room for: object names, full
// .dds paths (the .map itself only stores bare texture names, same as a
// real Quake map), and attached scripts.
//
// The reader is intentionally narrow: it only understands brushes shaped
// exactly the way writeMapFile() produces them (exactly 6 axis-aligned
// planes per brush, in the fixed order this file writes them in). Loading
// a hand-edited or GtkRadiant-authored .map with non-box brushes is out of
// scope - that needs real plane-intersection CSG, which this tool does not
// implement. Such brushes are skipped with a warning rather than guessed at.
namespace LevelMapIO {

// filePath should end in ".map". Writes filePath and, alongside it,
// filePath with the extension swapped to ".kobj.json".
bool writeMapFile(const QString &filePath, const QVector<LevelObject> &objects, QString *error = nullptr);

// Reads filePath plus its sidecar "<basename>.kobj.json" (sidecar is
// optional - objects load with default names/no script if it's missing).
bool readMapFile(const QString &filePath, QVector<LevelObject> &outObjects, QString *error = nullptr);

} // namespace LevelMapIO

#endif // LEVELMAPIO_H
