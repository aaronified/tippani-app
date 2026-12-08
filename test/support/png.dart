import 'dart:io';
import 'dart:typed_data';

/// A real PNG of [width] by [height], its pixels a pattern drawn from [seed] that does not compress away, so a picture's
/// size in bytes grows with its pixels as a photograph's does. Written here, with no image library, for the fake server
/// to answer a cover at the size it was asked for (Tippani ADR-0951).
Uint8List noisePng(int width, int height, {int seed = 1}) {
  final raw = BytesBuilder(copy: false);
  var x = seed * 2654435761 & 0xffffffff;
  for (var y = 0; y < height; y++) {
    final row = Uint8List(1 + width * 3); // filter byte 0, then RGB
    for (var i = 1; i < row.length; i++) {
      x = (x * 1103515245 + 12345) & 0x7fffffff;
      row[i] = x >> 16;
    }
    raw.add(row);
  }
  final out = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  void chunk(String type, List<int> data) {
    final body = Uint8List.fromList([...type.codeUnits, ...data]);
    out
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc(body)));
  }

  chunk('IHDR', [..._u32(width), ..._u32(height), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibCodec(level: 6).encode(raw.takeBytes()));
  chunk('IEND', const []);
  return out.takeBytes();
}

/// The width and height a PNG says it is, read from its header.
(int, int) pngSize(List<int> png) {
  final b = ByteData.sublistView(Uint8List.fromList(png.sublist(16, 24)));
  return (b.getUint32(0), b.getUint32(4));
}

List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];

final _table = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc(List<int> data) {
  var c = 0xffffffff;
  for (final b in data) {
    c = _table[(c ^ b) & 255] ^ (c >> 8);
  }
  return c ^ 0xffffffff;
}
