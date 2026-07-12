#include "ddsinfo.h"

namespace {

constexpr quint32 DDS_MAGIC        = 0x20534444; // "DDS " (little-endian dword)
constexpr quint32 DDPF_FOURCC      = 0x00000004;
constexpr quint32 DDSD_MIPMAPCOUNT = 0x00020000;

quint32 readU32(const QByteArray &data, int offset)
{
    const uchar *p = reinterpret_cast<const uchar*>(data.constData() + offset);
    return quint32(p[0]) | (quint32(p[1]) << 8) | (quint32(p[2]) << 16) | (quint32(p[3]) << 24);
}

QString dxgiFormatName(quint32 fmt, bool &isCompressed, quint32 &blockSize)
{
    isCompressed = false;
    blockSize = 0;
    switch (fmt) {
        case 71: case 72: isCompressed = true; blockSize = 8;  return QStringLiteral("BC1 (DXGI %1)").arg(fmt);
        case 74: case 75: isCompressed = true; blockSize = 16; return QStringLiteral("BC2 (DXGI %1)").arg(fmt);
        case 77: case 78: isCompressed = true; blockSize = 16; return QStringLiteral("BC3 (DXGI %1)").arg(fmt);
        case 80: case 81: isCompressed = true; blockSize = 8;  return QStringLiteral("BC4 (DXGI %1)").arg(fmt);
        case 83: case 84: isCompressed = true; blockSize = 16; return QStringLiteral("BC5 (DXGI %1)").arg(fmt);
        case 95: case 96: isCompressed = true; blockSize = 16; return QStringLiteral("BC6H (DXGI %1)").arg(fmt);
        case 98: case 99: isCompressed = true; blockSize = 16; return QStringLiteral("BC7 (DXGI %1)").arg(fmt);
        case 28: return QStringLiteral("R8G8B8A8_UNORM (DXGI 28)");
        case 87: return QStringLiteral("B8G8R8A8_UNORM (DXGI 87)");
        default: return QStringLiteral("DXGI format %1 (unrecognized)").arg(fmt);
    }
}

QRgb unpack565(quint16 c, int &r, int &g, int &b)
{
    r = ((c >> 11) & 0x1F) * 255 / 31;
    g = ((c >> 5)  & 0x3F) * 255 / 63;
    b = (c & 0x1F) * 255 / 31;
    return qRgb(r, g, b);
}

// Decodes one 8-byte BC1-style color block into 16 RGBA pixels.
// allowPunchThrough enables BC1's 1-bit "punch-through" alpha mode when
// color0 <= color1 - only valid for actual DXT1 blocks. DXT5's color block
// reuses this exact same layout but always means 4-color interpolation
// regardless of ordering (its alpha comes from a separate block instead),
// so callers decoding DXT5 must pass false.
void decodeColorBlock(const uchar *block, bool allowPunchThrough, QRgb out[16])
{
    quint16 c0 = quint16(block[0]) | (quint16(block[1]) << 8);
    quint16 c1 = quint16(block[2]) | (quint16(block[3]) << 8);

    int r0, g0, b0, r1, g1, b1;
    unpack565(c0, r0, g0, b0);
    unpack565(c1, r1, g1, b1);

    QRgb colors[4];
    colors[0] = qRgba(r0, g0, b0, 255);
    colors[1] = qRgba(r1, g1, b1, 255);

    bool punchThrough = allowPunchThrough && (c0 <= c1);
    if (!punchThrough) {
        colors[2] = qRgba((2 * r0 + r1) / 3, (2 * g0 + g1) / 3, (2 * b0 + b1) / 3, 255);
        colors[3] = qRgba((r0 + 2 * r1) / 3, (g0 + 2 * g1) / 3, (b0 + 2 * b1) / 3, 255);
    } else {
        colors[2] = qRgba((r0 + r1) / 2, (g0 + g1) / 2, (b0 + b1) / 2, 255);
        colors[3] = qRgba(0, 0, 0, 0);
    }

    quint32 indices = quint32(block[4]) | (quint32(block[5]) << 8) |
                       (quint32(block[6]) << 16) | (quint32(block[7]) << 24);
    for (int i = 0; i < 16; ++i)
        out[i] = colors[(indices >> (i * 2)) & 0x3];
}

// Decodes the 8-byte BC3/DXT5 explicit-alpha block into 16 alpha values.
void decodeAlphaBlockBC3(const uchar *block, quint8 outAlpha[16])
{
    quint8 a0 = block[0];
    quint8 a1 = block[1];
    quint8 alphas[8];
    alphas[0] = a0;
    alphas[1] = a1;

    if (a0 > a1) {
        for (int i = 1; i <= 6; ++i)
            alphas[1 + i] = quint8(((7 - i) * a0 + i * a1) / 7);
    } else {
        for (int i = 1; i <= 4; ++i)
            alphas[1 + i] = quint8(((5 - i) * a0 + i * a1) / 5);
        alphas[6] = 0;
        alphas[7] = 255;
    }

    quint64 bits = 0;
    for (int i = 0; i < 6; ++i)
        bits |= quint64(quint8(block[2 + i])) << (8 * i);

    for (int i = 0; i < 16; ++i)
        outAlpha[i] = alphas[(bits >> (i * 3)) & 0x7];
}

} // namespace

DdsInfo parseDdsHeader(const QByteArray &data)
{
    DdsInfo info;

    if (data.size() < 128) {
        info.error = QStringLiteral("File is too small to be a valid DDS "
                                     "(need at least 128 bytes, got %1).").arg(data.size());
        return info;
    }
    if (readU32(data, 0) != DDS_MAGIC) {
        info.error = QStringLiteral("Missing 'DDS ' magic header - not a DDS file.");
        return info;
    }
    quint32 headerSize = readU32(data, 4);
    if (headerSize != 124) {
        info.error = QStringLiteral("Unexpected DDS header size (%1, expected 124).").arg(headerSize);
        return info;
    }

    quint32 flags = readU32(data, 8);
    info.height = readU32(data, 12);
    info.width  = readU32(data, 16);
    quint32 mipMapCount = readU32(data, 28);
    info.mipMapCount = ((flags & DDSD_MIPMAPCOUNT) && mipMapCount > 0) ? mipMapCount : 1;

    // DDS_PIXELFORMAT starts at offset 76 within the header (4 magic + 72), is 32 bytes.
    quint32 pfFlags = readU32(data, 76 + 4);
    quint32 fourCC  = readU32(data, 76 + 8);
    quint32 rgbBits = readU32(data, 76 + 12);

    info.dataOffset = 128;

    if (pfFlags & DDPF_FOURCC) {
        char bytes[4] = {
            char(fourCC & 0xFF), char((fourCC >> 8) & 0xFF),
            char((fourCC >> 16) & 0xFF), char((fourCC >> 24) & 0xFF)
        };
        info.fourCC = QString::fromLatin1(bytes, 4);

        if (info.fourCC == QStringLiteral("DX10")) {
            if (data.size() < 128 + 20) {
                info.error = QStringLiteral("DX10 extended header truncated.");
                return info;
            }
            quint32 dxgiFormat = readU32(data, 128);
            quint32 arraySize  = readU32(data, 128 + 12);
            info.arraySize = arraySize > 0 ? arraySize : 1;
            info.formatName = dxgiFormatName(dxgiFormat, info.isCompressed, info.blockSize);
            info.dataOffset = 128 + 20;
        } else if (info.fourCC == QStringLiteral("DXT1")) {
            info.formatName = QStringLiteral("BC1 / DXT1");
            info.isCompressed = true; info.blockSize = 8;
        } else if (info.fourCC == QStringLiteral("DXT2")) {
            info.formatName = QStringLiteral("BC2 / DXT2 (premultiplied alpha)");
            info.isCompressed = true; info.blockSize = 16;
        } else if (info.fourCC == QStringLiteral("DXT3")) {
            info.formatName = QStringLiteral("BC2 / DXT3");
            info.isCompressed = true; info.blockSize = 16;
        } else if (info.fourCC == QStringLiteral("DXT4")) {
            info.formatName = QStringLiteral("BC3 / DXT4 (premultiplied alpha)");
            info.isCompressed = true; info.blockSize = 16;
        } else if (info.fourCC == QStringLiteral("DXT5")) {
            info.formatName = QStringLiteral("BC3 / DXT5");
            info.isCompressed = true; info.blockSize = 16;
        } else if (info.fourCC == QStringLiteral("ATI1") || info.fourCC == QStringLiteral("BC4U")) {
            info.formatName = QStringLiteral("BC4");
            info.isCompressed = true; info.blockSize = 8;
        } else if (info.fourCC == QStringLiteral("ATI2") || info.fourCC == QStringLiteral("BC5U")) {
            info.formatName = QStringLiteral("BC5");
            info.isCompressed = true; info.blockSize = 16;
        } else {
            info.formatName = QStringLiteral("Unknown FourCC '%1'").arg(info.fourCC);
        }
    } else {
        info.formatName = QStringLiteral("Uncompressed (%1-bit)").arg(rgbBits);
    }

    info.valid = true;
    return info;
}

QString DdsInfo::summary() const
{
    if (!valid)
        return QStringLiteral("Not a valid DDS file.\n\n%1").arg(error);

    QString s;
    s += QStringLiteral("DDS texture\n");
    s += QStringLiteral("  Dimensions:  %1 x %2\n").arg(width).arg(height);
    s += QStringLiteral("  Mip levels:  %1\n").arg(mipMapCount);
    if (arraySize > 1)
        s += QStringLiteral("  Array size:  %1\n").arg(arraySize);
    s += QStringLiteral("  Format:      %1\n").arg(formatName);
    if (isCompressed)
        s += QStringLiteral("  Block size:  %1 bytes / 4x4 block\n").arg(blockSize);
    return s;
}

QImage decodeDdsPreview(const QByteArray &data, const DdsInfo &info)
{
    if (!info.valid || info.width == 0 || info.height == 0)
        return QImage();

    const bool isDxt1 = info.fourCC == QStringLiteral("DXT1");
    const bool isDxt5 = info.fourCC == QStringLiteral("DXT5") || info.fourCC == QStringLiteral("DXT4");
    if (!isDxt1 && !isDxt5)
        return QImage();

    const quint32 blocksWide = (info.width + 3) / 4;
    const quint32 blocksHigh = (info.height + 3) / 4;
    const quint32 blockBytes = isDxt1 ? 8 : 16;
    const quint64 needed = quint64(blocksWide) * quint64(blocksHigh) * blockBytes;
    if (quint64(data.size()) < quint64(info.dataOffset) + needed)
        return QImage();

    QImage image(int(info.width), int(info.height), QImage::Format_RGBA8888);
    const uchar *base = reinterpret_cast<const uchar*>(data.constData()) + info.dataOffset;

    for (quint32 by = 0; by < blocksHigh; ++by) {
        for (quint32 bx = 0; bx < blocksWide; ++bx) {
            const uchar *block = base + (quint64(by) * blocksWide + bx) * blockBytes;
            QRgb colors[16];
            quint8 alphas[16];

            if (isDxt1) {
                decodeColorBlock(block, /*allowPunchThrough=*/true, colors);
            } else {
                decodeAlphaBlockBC3(block, alphas);
                decodeColorBlock(block + 8, /*allowPunchThrough=*/false, colors);
            }

            for (int py = 0; py < 4; ++py) {
                quint32 y = by * 4 + py;
                if (y >= info.height) continue;
                for (int px = 0; px < 4; ++px) {
                    quint32 x = bx * 4 + px;
                    if (x >= info.width) continue;
                    int i = py * 4 + px;
                    int a = isDxt1 ? qAlpha(colors[i]) : int(alphas[i]);
                    image.setPixel(int(x), int(y),
                        qRgba(qRed(colors[i]), qGreen(colors[i]), qBlue(colors[i]), a));
                }
            }
        }
    }

    return image;
}
