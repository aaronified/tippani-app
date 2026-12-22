import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// KOReader's name for a file: the MD5 of up to eleven 1 KiB samples, taken at offsets 0, 1 KiB, 4 KiB, 16 KiB … 1 GiB, stopping at
/// the first that is past the end. (Its `util.partialMD5`; the first offset is 0 because its shift by -2 wraps to nothing.)
Future<String?> partialMd5(File file) async {
  if (!await file.exists()) return null;
  final raf = await file.open();
  try {
    final samples = BytesBuilder(copy: false);
    final length = await raf.length();
    for (var i = -1; i <= 10; i++) {
      final offset = i < 0 ? 0 : 1024 << (2 * i);
      if (offset >= length) break;
      await raf.setPosition(offset);
      final sample = await raf.read(1024);
      if (sample.isEmpty) break;
      samples.add(sample);
    }
    return md5.convert(samples.takeBytes()).toString();
  } finally {
    await raf.close();
  }
}
