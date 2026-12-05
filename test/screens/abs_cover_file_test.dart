import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/listen/abs_cover.dart';

void main() {
  testWidgets('a cover on the phone is read from disk, not fetched', (t) async {
    final dir = Directory.systemTemp.createTempSync('cover');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/cover.jpg')..writeAsBytesSync([1, 2, 3]);
    await t.pumpWidget(MaterialApp(home: AbsCover(uri: Uri.file(f.path))));
    final image = t.widget<Image>(find.byType(Image));
    expect(image.image, isA<ResizeImage>());
    expect((image.image as ResizeImage).imageProvider, isA<FileImage>());
  });

  testWidgets('a cover at an address is fetched', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: AbsCover(uri: Uri.parse('https://example.test/cover.jpg')),
      ),
    );
    final image = t.widget<Image>(find.byType(Image));
    expect((image.image as ResizeImage).imageProvider, isA<NetworkImage>());
  });
}
