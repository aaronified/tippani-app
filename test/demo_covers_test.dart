// The demo library's covers (test/fixtures/covers/, used by the README's pictures) are there, are pictures, are
// credited, and stay small: they are committed files, and a missing or broken one would only show as an empty tile in a
// picture nobody takes until the next release.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'support/demo_library.dart';

void main() {
  final folder = Directory(demoCoverFolder);
  final files = folder.listSync().whereType<File>().toList();
  String name(File f) => f.uri.pathSegments.last;

  test('every work of the demo library has its own cover file', () {
    final covers = [for (final w in demoWorks) w.cover];
    expect(covers.toSet(), hasLength(demoWorks.length));
    for (final c in covers) {
      expect(File('$demoCoverFolder/$c').existsSync(), isTrue, reason: c);
    }
  });

  test('every cover file is a picture that decodes', () async {
    expect(files, isNotEmpty);
    for (final f in files) {
      final codec = await ui.instantiateImageCodec(f.readAsBytesSync());
      final image = (await codec.getNextFrame()).image;
      expect(image.width, greaterThanOrEqualTo(200), reason: name(f));
      expect(image.height, greaterThanOrEqualTo(200), reason: name(f));
      image.dispose();
      codec.dispose();
    }
  });

  test('every cover file is credited, and the lot stays small', () {
    final credits = File('docs/screenshots/CREDITS.md').readAsStringSync();
    var bytes = 0;
    for (final f in files) {
      expect(credits, contains('`${name(f)}`'), reason: name(f));
      bytes += f.lengthSync();
    }
    expect(bytes, lessThan(1500 * 1000));
  });

  test('DemoCovers answers a known cover and nothing else', () async {
    final covers = DemoCovers();
    expect(await covers.fileFor(demoWorks.first.cover), isNotNull);
    expect(await covers.fileFor('../../pubspec.yaml'), isNull);
  });
}
