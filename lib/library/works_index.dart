import '../account/prefs_effects.dart';
import 'models.dart';
import 'quote_chips.dart' show creditNames;

/// Every work on the phone, by title, with what the screens look up in it: a work by its id, the names credited on
/// the works (for the search box's suggestions and the people a search finds), and the works each name is on.
///
/// One is shared by every screen and the search ([LibraryStore.worksIndex]): the store reads the works once and keeps
/// the index until a work is written, so ten screens over a shelf of ten thousand works read it once, not ten times.
/// It is never changed in place: a write makes the next call read a new one.
class WorksIndex {
  WorksIndex(Iterable<Work> works)
    : works = List.unmodifiable(works),
      byId = Map.unmodifiable({for (final w in works) w.id: w});

  /// Every work, by title (as [LibraryStore.works] gives them). Not to be changed: copy it to sort it.
  final List<Work> works;
  final Map<int, Work> byId;

  /// Every name credited on a work (the creators, split as the reader chose), each once in any letter case, in the
  /// order of the works. Worked out on first use and kept, until the reader's separators change.
  List<String> get people => _credits().people;

  /// The works each credited name is on, by the name in lower case.
  Map<String, List<Work>> get byPerson => _credits().byPerson;

  /// The titles, in order: what the search box suggests after `in:`.
  late final List<String> titles = List.unmodifiable([
    for (final w in works) w.title,
  ]);

  ({List<String> people, Map<String, List<Work>> byPerson})? _made;
  Object? _madeWith;

  ({List<String> people, Map<String, List<Work>> byPerson}) _credits() {
    final pattern = PrefsEffects.creditPattern();
    final made = _made;
    if (made != null && identical(_madeWith, pattern)) return made;
    final people = <String>[];
    final byPerson = <String, List<Work>>{};
    for (final w in works) {
      for (final n in creditNames(w.creator)) {
        final key = n.toLowerCase();
        final on = byPerson[key];
        if (on == null) {
          people.add(n);
          byPerson[key] = [w];
        } else {
          on.add(w);
        }
      }
    }
    _madeWith = pattern;
    return _made = (
      people: List.unmodifiable(people),
      byPerson: Map.unmodifiable(byPerson),
    );
  }
}
