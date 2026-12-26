import 'dart:io';
import 'dart:typed_data';

/// Pure-Dart generator for official LILON desktop icons from `assets/branding/lilon_icon_512.png`:
/// - Windows multi-size `.ico` (`windows/runner/resources/app_icon.ico`:
///   16, 24, 32, 48, 64, 128 encoded as classic uncompressed 32-bit BGRA DIB
///   bitmaps for full Win32 `LoadIcon` / `LoadImage` / Explorer / Inno Setup
///   compatibility, plus 256 px PNG for HiDPI displays!)
/// - macOS AppIcon set (`macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{16,32,64,128,256,512,1024}.png`)
/// Zero external binaries required — uses Dart stdlib `zlib` + PNG/BMP-DIB codec.

class _RgbaImage {
  final int width;
  final int height;
  final Uint8List pixels; // RGBA8888

  _RgbaImage(this.width, this.height, this.pixels);
}

int _readU32BE(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

void _writeU32BE(BytesBuilder out, int v) {
  out.add([
    (v >> 24) & 0xFF,
    (v >> 16) & 0xFF,
    (v >> 8) & 0xFF,
    v & 0xFF,
  ]);
}

void _writeU16LE(BytesBuilder out, int v) {
  out.add([v & 0xFF, (v >> 8) & 0xFF]);
}

void _writeU32LE(BytesBuilder out, int v) {
  out.add([
    v & 0xFF,
    (v >> 8) & 0xFF,
    (v >> 16) & 0xFF,
    (v >> 24) & 0xFF,
  ]);
}

int _crc32(List<int> data) {
  int crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc ^= byte;
    for (int i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (0xEDB88320 ^ (crc >>> 1)) : (crc >>> 1);
    }
  }
  return crc ^ 0xFFFFFFFF;
}

int _paeth(int a, int b, int c) {
  final p = a + b - c;
  final pa = (p - a).abs();
  final pb = (p - b).abs();
  final pc = (p - c).abs();
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}

_RgbaImage _decodePng(Uint8List bytes) {
  int pos = 8; // skip 8-byte PNG signature
  int width = 0, height = 0, colorType = 6;
  final idat = BytesBuilder();

  while (pos + 12 <= bytes.length) {
    final len = _readU32BE(bytes, pos);
    final type = String.fromCharCodes(bytes.sublist(pos + 4, pos + 8));
    final chunkStart = pos + 8;
    if (type == 'IHDR') {
      width = _readU32BE(bytes, chunkStart);
      height = _readU32BE(bytes, chunkStart + 4);
      colorType = bytes[chunkStart + 9];
    } else if (type == 'IDAT') {
      idat.add(bytes.sublist(chunkStart, chunkStart + len));
    } else if (type == 'IEND') {
      break;
    }
    pos = chunkStart + len + 4;
  }

  final bpp = colorType == 6 ? 4 : 3;
  final raw = Uint8List.fromList(zlib.decode(idat.takeBytes()));
  final stride = width * bpp;
  final recon = Uint8List(height * stride);

  int src = 0;
  for (int y = 0; y < height; y++) {
    final filter = raw[src++];
    final rowOff = y * stride;
    for (int x = 0; x < stride; x++) {
      final v = raw[src++];
      final a = x >= bpp ? recon[rowOff + x - bpp] : 0;
      final b = y > 0 ? recon[rowOff - stride + x] : 0;
      final c = (x >= bpp && y > 0) ? recon[rowOff - stride + x - bpp] : 0;
      int outVal;
      switch (filter) {
        case 0:
          outVal = v;
        case 1:
          outVal = (v + a) & 0xFF;
        case 2:
          outVal = (v + b) & 0xFF;
        case 3:
          outVal = (v + ((a + b) >> 1)) & 0xFF;
        case 4:
          outVal = (v + _paeth(a, b, c)) & 0xFF;
        default:
          outVal = v;
      }
      recon[rowOff + x] = outVal;
    }
  }

  final rgba = Uint8List(width * height * 4);
  if (bpp == 4) {
    rgba.setAll(0, recon);
  } else {
    for (int i = 0, j = 0; i < recon.length; i += 3, j += 4) {
      rgba[j] = recon[i];
      rgba[j + 1] = recon[i + 1];
      rgba[j + 2] = recon[i + 2];
      rgba[j + 3] = 255;
    }
  }
  return _RgbaImage(width, height, rgba);
}

_RgbaImage _resizeBilinear(_RgbaImage src, int dstW, int dstH) {
  if (src.width == dstW && src.height == dstH) return src;
  final out = Uint8List(dstW * dstH * 4);
  for (int y = 0; y < dstH; y++) {
    final fy = (y + 0.5) * src.height / dstH - 0.5;
    final y0 = fy.floor().clamp(0, src.height - 1);
    final y1 = (y0 + 1).clamp(0, src.height - 1);
    final dy = (fy - y0).clamp(0.0, 1.0);
    for (int x = 0; x < dstW; x++) {
      final fx = (x + 0.5) * src.width / dstW - 0.5;
      final x0 = fx.floor().clamp(0, src.width - 1);
      final x1 = (x0 + 1).clamp(0, src.width - 1);
      final dx = (fx - x0).clamp(0.0, 1.0);

      final i00 = (y0 * src.width + x0) * 4;
      final i10 = (y0 * src.width + x1) * 4;
      final i01 = (y1 * src.width + x0) * 4;
      final i11 = (y1 * src.width + x1) * 4;
      final dstIdx = (y * dstW + x) * 4;

      for (int c = 0; c < 4; c++) {
        final top = src.pixels[i00 + c] * (1 - dx) + src.pixels[i10 + c] * dx;
        final bot = src.pixels[i01 + c] * (1 - dx) + src.pixels[i11 + c] * dx;
        out[dstIdx + c] = (top * (1 - dy) + bot * dy).round().clamp(0, 255);
      }
    }
  }
  return _RgbaImage(dstW, dstH, out);
}

Uint8List _encodePng(_RgbaImage img) {
  final out = BytesBuilder();
  out.add([137, 80, 78, 71, 13, 10, 26, 10]); // PNG signature

  void writeChunk(String type, List<int> data) {
    _writeU32BE(out, data.length);
    final typeBytes = type.codeUnits;
    out.add(typeBytes);
    out.add(data);
    _writeU32BE(out, _crc32([...typeBytes, ...data]));
  }

  final ihdr = BytesBuilder();
  _writeU32BE(ihdr, img.width);
  _writeU32BE(ihdr, img.height);
  ihdr.add([8, 6, 0, 0, 0]); // 8-bit RGBA
  writeChunk('IHDR', ihdr.takeBytes());

  final raw = BytesBuilder();
  final stride = img.width * 4;
  for (int y = 0; y < img.height; y++) {
    raw.addByte(0); // filter None
    raw.add(img.pixels.sublist(y * stride, (y + 1) * stride));
  }
  writeChunk('IDAT', zlib.encode(raw.takeBytes()));
  writeChunk('IEND', const []);
  return out.takeBytes();
}

/// Encodes a classic uncompressed 32-bit BGRA DIB (BITMAPINFOHEADER + bottom-up
/// XOR pixel data + 1-bpp AND mask) required by Win32 `LoadIcon` / `LoadImage`,
/// Windows Explorer, Taskbar, and Inno Setup for sizes <= 128px.
Uint8List _encodeBmpDib(_RgbaImage img) {
  final w = img.width;
  final h = img.height;
  final xorBytes = w * h * 4;
  final andRowBytes = ((w + 31) ~/ 32) * 4; // 4-byte aligned 1-bit mask rows
  final andBytes = andRowBytes * h;

  final out = BytesBuilder();
  // BITMAPINFOHEADER (40 bytes)
  _writeU32LE(out, 40); // biSize
  _writeU32LE(out, w); // biWidth
  _writeU32LE(out, h * 2); // biHeight (XOR + AND)
  _writeU16LE(out, 1); // biPlanes
  _writeU16LE(out, 32); // biBitCount (BGRA)
  _writeU32LE(out, 0); // biCompression (BI_RGB)
  _writeU32LE(out, xorBytes + andBytes); // biSizeImage
  _writeU32LE(out, 0); // biXPelsPerMeter
  _writeU32LE(out, 0); // biYPelsPerMeter
  _writeU32LE(out, 0); // biClrUsed
  _writeU32LE(out, 0); // biClrImportant

  // Bottom-up BGRA XOR bitmap
  final xor = Uint8List(xorBytes);
  int dst = 0;
  for (int y = h - 1; y >= 0; y--) {
    for (int x = 0; x < w; x++) {
      final src = (y * w + x) * 4;
      xor[dst++] = img.pixels[src + 2]; // B
      xor[dst++] = img.pixels[src + 1]; // G
      xor[dst++] = img.pixels[src]; // R
      xor[dst++] = img.pixels[src + 3]; // A
    }
  }
  out.add(xor);

  // Bottom-up 1-bpp AND mask (1 = transparent where alpha == 0)
  final andMask = Uint8List(andBytes);
  for (int y = h - 1; y >= 0; y--) {
    final dstRow = (h - 1 - y) * andRowBytes;
    for (int x = 0; x < w; x++) {
      final alpha = img.pixels[(y * w + x) * 4 + 3];
      if (alpha < 16) {
        andMask[dstRow + (x >> 3)] |= (0x80 >> (x & 7));
      }
    }
  }
  out.add(andMask);
  return out.takeBytes();
}

Uint8List _buildMultiSizeIco(List<(int size, Uint8List payload)> frames) {
  final count = frames.length;
  final headerSize = 6 + count * 16;
  final out = BytesBuilder();

  // ICONDIR
  _writeU16LE(out, 0); // reserved
  _writeU16LE(out, 1); // type = ICO
  _writeU16LE(out, count);

  int offset = headerSize;
  for (final (size, data) in frames) {
    out.addByte(size >= 256 ? 0 : size); // width (0 means 256)
    out.addByte(size >= 256 ? 0 : size); // height
    out.addByte(0); // color palette
    out.addByte(0); // reserved
    _writeU16LE(out, 1); // color planes
    _writeU16LE(out, 32); // bits per pixel
    _writeU32LE(out, data.length);
    _writeU32LE(out, offset);
    offset += data.length;
  }

  for (final (_, data) in frames) {
    out.add(data);
  }
  return out.takeBytes();
}

void main() {
  final srcFile = File('assets/branding/lilon_icon_512.png');
  if (!srcFile.existsSync()) {
    stderr.writeln('Missing ${srcFile.path}');
    exit(1);
  }
  final master = _decodePng(srcFile.readAsBytesSync());
  stdout.writeln('Loaded official LILON logo (${master.width}x${master.height})');

  // 1. Windows multi-size .ico:
  //    16, 24, 32, 48, 64, 128 -> classic 32-bit BGRA DIB (100% Win32 LoadIcon/Inno Setup safe!)
  //    256 -> PNG compressed (Vista+ HiDPI standard)
  const winSizes = [16, 24, 32, 48, 64, 128, 256];
  final icoFrames = <(int, Uint8List)>[];
  for (final s in winSizes) {
    final resized = _resizeBilinear(master, s, s);
    final payload = s >= 256 ? _encodePng(resized) : _encodeBmpDib(resized);
    icoFrames.add((s, payload));
  }
  final icoFile = File('windows/runner/resources/app_icon.ico');
  icoFile.writeAsBytesSync(_buildMultiSizeIco(icoFrames), flush: true);
  stdout.writeln(
    'Wrote ${icoFile.path} (${icoFile.lengthSync()} bytes; 6 DIB + 1 PNG frames: ${winSizes.join(", ")})',
  );

  // 2. macOS AppIcon.appiconset (16, 32, 64, 128, 256, 512, 1024)
  const macSizes = [16, 32, 64, 128, 256, 512, 1024];
  for (final s in macSizes) {
    final outFile = File(
      'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$s.png',
    );
    outFile.writeAsBytesSync(_encodePng(_resizeBilinear(master, s, s)), flush: true);
  }
  stdout.writeln('Updated macOS AppIcon.appiconset (${macSizes.join(", ")})');
}
