import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/account/prefs_effects.dart';
import 'package:tippani/share/share_people.dart';

/// Cases from the server's own table (`internal/metadata/credits_test.go`): the two must split a credit alike.
void main() {
  tearDown(() => PrefsEffects.apply(ServerPrefs.empty));

  final table = <String, List<String>>{
    'Neil Gaiman & Terry Pratchett': ['Neil Gaiman', 'Terry Pratchett'],
    'Smith, Jones and Lee': ['Smith', 'Jones', 'Lee'],
    'Smith, Jones, and Lee': ['Smith', 'Jones', 'Lee'],
    'Daniels and Sons': ['Daniels and Sons'],
    'William and Mary': ['William and Mary'],
    'Neil Gaiman and Terry Pratchett': ['Neil Gaiman', 'Terry Pratchett'],
    'Martin Luther King, Jr.': ['Martin Luther King, Jr.'],
    'Henry Ford, 2nd': ['Henry Ford, 2nd'],
    'Pratchett; Gaiman; et al.': ['Pratchett', 'Gaiman'],
    'Gaiman, gaiman': ['Gaiman'],
    '': <String>[],
  };

  test('a credit splits as the server splits it', () {
    table.forEach(
      (credit, names) => expect(splitCredits(credit), names, reason: credit),
    );
  });

  test('the separators the reader chose are the ones used, and none keeps it whole', () {
    PrefsEffects.apply(ServerPrefs({'creditSeparators': 'amp,and'}));
    expect(splitCredits('Le Guin, Ursula'), ['Le Guin, Ursula']);
    expect(splitCredits('Gaiman & Pratchett'), ['Gaiman', 'Pratchett']);
    PrefsEffects.apply(ServerPrefs({'creditSeparators': 'none'}));
    expect(splitCredits('Gaiman & Pratchett'), ['Gaiman & Pratchett']);
  });
}
