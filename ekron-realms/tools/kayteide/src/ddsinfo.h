#ifndef DDSINFO_H
#define DDSINFO_H

#include <QString>
#include <QByteArray>
#include <QImage>

// Parsed metadata from a DDS (DirectDraw Surface) texture file's header -
// the same classic-FourCC (S3TC/BC1-3) and DX10-extension (BC4-7/BPTC)
// layouts the engine's renderer already loads via gl_image.pas. Used by
// EditorTabWidget to show a real, human-readable summary (and, for the two
// simplest formats, a decoded thumbnail) instead of dumping raw compressed
// bytes into a text editor, where it looks like an empty/garbage file.
struct DdsInfo {
    bool valid = false;
    QString error;

    quint32 width = 0;
    quint32 height = 0;
    quint32 mipMapCount = 1;
    quint32 arraySize = 1;
    QString formatName;
    bool isCompressed = false;
    quint32 blockSize = 0;   // bytes per 4x4 block (compressed formats only)
    quint32 dataOffset = 0;  // byte offset of mip level 0 within the file
    QString fourCC;          // classic FourCC ("DXT1"/"DXT3"/"DXT5"/...), empty for DX10/uncompressed

    QString summary() const;
};

DdsInfo parseDdsHeader(const QByteArray &data);

// Decodes mip level 0 to RGBA8888 for preview. Only the classic BC1/DXT1
// and BC3/DXT5 FourCCs are supported - returns a null QImage for anything
// else (BC2/4/5/6/7, DX10, uncompressed, or invalid/truncated input).
QImage decodeDdsPreview(const QByteArray &data, const DdsInfo &info);

#endif // DDSINFO_H
