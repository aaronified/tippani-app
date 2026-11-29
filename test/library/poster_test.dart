import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/poster.dart';

void main() {
  group('posterBand', () {
    test('a square picture in a 2:3 frame leaves a sixth above and below', () {
      // 200 wide, 300 high: the square is 200 high, so 50 is left above and 50 below
      expect(posterBand(1, 200, 300), closeTo(50, 0.001));
    });

    test('a picture as tall as the frame, or taller, has no band', () {
      expect(posterBand(2 / 3, 200, 300), 0);
      expect(posterBand(0.5, 200, 300), 0);
    });

    test('a shape that is not known has no band', () {
      expect(posterBand(0, 200, 300), 0);
      expect(posterBand(1, 0, 300), 0);
    });
  });
}
