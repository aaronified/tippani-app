// How many works a person has where several records count them (ADR-0164): a book two records list is one book. It
// knows the lookup service's calls and the fake suppliers' addresses, since the count offered is what is being held.
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/phone_choices.dart';

import '../support/memory_library.dart';
import 'doors_test.dart' show phone;
import 'namesake_shapes.dart';

const _name = 'Ann Writer';

/// Her Wikidata item, naming [notable] as her notable works.
Map<String, Map<String, Object?>> _items(List<String> notable) {
  final her = item(_name, 'writer', born: 1907, died: 1931);
  (her['claims']! as Map<String, Object?>)['P800'] = [
    for (var i = 0; i < notable.length; i++)
      {
        'mainsnak': {
          'datavalue': {
            'value': {'id': 'Q9$i'},
          },
        },
      },
  ];
  return {
    'Q1': her,
    for (var i = 0; i < notable.length; i++)
      'Q9$i': {
        'labels': {
          'en': {'language': 'en', 'value': notable[i]},
        },
      },
  };
}

/// How many works the option for her says she has.
Future<int> _total(
  List<Held> records, [
  List<String> notable = const [],
]) async {
  final choices = PhoneChoices(
    phone(shape(records, _items(notable))),
    MemoryLibrary(),
    kept: KeptPeople(),
  );
  final q = await choices.askAgain(personId: 0, name: _name, kind: 'author');
  return q.options.singleWhere((o) => o.born == '1907').worksTotal;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Held hers(List<String> works) =>
      held('OL1A', _name, born: 1907, died: 1931, item: 'Q1', works: works);

  test(
    'Wikidata\'s notable works are not added to Open Library\'s count',
    () async {
      final works = [for (var i = 0; i < 25; i++) 'Letters $i'];
      expect(await _total([hers(works)], ['Letters 0', 'Letters 1']), 25);
      // one it lists that the other does not: still no sum, the larger count
      expect(await _total([hers(works)], ['Another Book']), 25);
    },
  );

  test('a book two records of one person list is counted once', () async {
    final copy = held('OL2A', _name, died: 1931, works: ['Two', 'Three']);
    expect(
      await _total([
        hers(['One', 'Two']),
        copy,
      ]),
      3,
    );
  });
}
