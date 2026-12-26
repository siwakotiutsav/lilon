import 'dart:io';
import 'dart:typed_data';

/// Pure-Dart generator for official LILON desktop icons from `assets/branding/lilon_icon_512.png`:
/// - Windows multi-size `.ico` (`windows/runner/resources/app_icon.ico`: 16, 24, 32, 48, 64, 128, 256)
/// - macOS AppIcon set (`macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{16,32,64,128,256,512,1024}.png`)
/// Zero external binaries required — uses Dart stdlib `zlib` + PNG codec.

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

Uint8List _buildMultiSizeIco(List<(int size, Uint8List pngBytes)> frames) {
  final count = frames.length;
  final headerSize = 6 + count * 16;
  final out = BytesBuilder();

  void writeU16LE(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF]);
  void writeU32LE(int v) => out.add([
        v & 0xFF,
        (v >> 8) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 24) & 0xFF,
      ]);

  // ICONDIR
  writeU16LE(0); // reserved
  writeU16LE(1); // type = ICO
  writeU16LE(count);

  int offset = headerSize;
  for (final (size, png) in frames) {
    out.addByte(size >= 256 ? 0 : size); // width (0 means 256)
    out.addByte(size >= 256 ? 0 : size); // height
    out.addByte(0); // color palette
    out.addByte(0); // reserved
    writeU16LE(1); // color planes
    writeU16LE(32); // bits per pixel
    writeU32LE(png.length);
    writeU32LE(offset);
    offset += png.length;
  }

  for (final (_, png) in frames) {
    out.add(png);
  }
  return out.takeBytes();
}

void main() {
  final root = Directory.current.path;
  final sep = Platform.pathSeparator;
  final srcPath = '$root${sep}assets${sep}branding${sep}lilon_icon_512.png';
  final srcBytes = File(srcPath).readAsBytesSync();
  final baseImg = _decodePng(srcBytes);

  // 1. Windows multi-size .ico (16, 24, 32, 48, 64, 128, 256)
  const winSizes = [16, 24, 32, 48, 64, 128, 256];
  final winFrames = <(int, Uint8List)>[];
  for (final sz in winSizes) {
    winFrames.add((sz, _encodePng(_resizeBilinear(baseImg, sz, sz))));
  }
  final icoBytes = _buildMultiSizeIco(winFrames);
  final icoPath = '$root${sep}windows${sep}runner${sep}resources${sep}app_icon.ico';
  File(icoPath).writeAsBytesSync(icoBytes, flush: true);
  stdout.writeln('Generated Windows multi-size LILON icon: $icoPath (${icoBytes.length} bytes, sizes=$winSizes)');

  // 2. macOS AppIcon.appiconset PNGs (16, 32, 64, 128, 256, 512, 1024)
  const macSizes = [16, 32, 64, 128, 256, 512, 1024];
  final macDir =
      '$root${sep}macos${sep}Runner${sep}Assets.xcassets${sep}AppIcon.appiconset';
  for (final sz in macSizes) {
    final png = _encodePng(_resizeBilinear(baseImg, sz, sz));
    final outPath = '$macDir${sep}app_icon_$sz.png';
    File(outPath).writeAsBytesSync(png, flush: true);
  }
  stdout.writeln('Generated macOS LILON AppIcon PNGs in $macDir (sizes=$macSizes)');
}
