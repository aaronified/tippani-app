import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/share/picture_cut.dart';

// Where a share picture cuts a long passage (ADR-0125): the function is the observable unit, since what it decides is
// which words a picture prints, and the share screen test covers the picture itself.
void main() {
  test('a passage that fits is printed whole', () {
    final c = cutForPicture('Simplify, simplify.');
    expect(c.cut, isFalse);
    expect(c.text, 'Simplify, simplify.');
  });

  test('a long passage stops at a space, ending in an ellipsis', () {
    final c = cutForPicture(List.filled(400, 'word').join(' '));
    expect(c.cut, isTrue);
    expect(c.text, endsWith('word…'));
    expect(c.text.length, lessThanOrEqualTo(pictureMostLetters + 1));
  });

  test('a poem of short lines is bounded by its lines', () {
    final c = cutForPicture(List.filled(200, 'a line').join('\n'));
    expect(c.cut, isTrue);
    expect('\n'.allMatches(c.text).length, pictureMostLines - 1);
  });

  test('a Bengali passage with no spaces is never cut inside a letter', () {
    final c = cutForPicture('ক্ষ' * 2000);
    expect(c.cut, isTrue);
    expect(c.text, endsWith('ক্ষ…'));
  });
}
