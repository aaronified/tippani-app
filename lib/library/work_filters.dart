import 'dart:convert';

import 'models.dart';

/// The filters of the Library and Catalogue screens (ADR-0074): which works to keep by what form they come in, where the
/// reader is with them, when they were made, how the reader rated them and, in the Catalogue, what kind they are.
///
/// Pure Dart with no widgets, so the rules are tested alone. Within one facet the choices add (audio or a book file);
/// between facets they narrow (audio, and reading, and 1950 or later).

/// One group of choices.
enum WorkFacet { form, state, era, rating, kind }

/// What form of a work the phone knows of. A work with none is notes only.
enum WorkForm { audio, file, notesOnly }

/// Where the reader is with a work, in the shelf's five states. [active] is reading, watching or playing, whichever
/// the work's kind says.
enum WorkState { active, paused, notStarted, finished, abandoned }

/// When a work was made, in seven steps from the oldest to the newest, and a last one for a work with no year.
enum WorkEra {
  ancient,
  medieval,
  earlyModern,
  c1800s,
  to1949,
  late1900s,
  since2000,
  noYear,
}

/// The lowest rating to keep, in the reader's own stars. A rating is kept in half stars, 0 (none) to 10 (five stars).
///
/// This is Tippani's own rating only. A book's and an audiobook's rating each, and a value inherited from Grimmory or
/// Audiobookshelf where the reader has none, need fields the server does not hold yet: they will come in by changing
/// [WorkFilters.ratingOf], which is the one place a work's rating is read.
enum WorkRatingFloor {
  any(0),
  three(6),
  threeHalf(7),
  four(8),
  fourHalf(9),
  unrated(0);

  const WorkRatingFloor(this.halves);

  /// The least rating, in half stars, a work must have; for [unrated] the most (none at all).
  final int halves;
}

WorkEra eraOfYear(int? year) {
  if (year == null) return WorkEra.noYear;
  if (year < 500) return WorkEra.ancient;
  if (year < 1500) return WorkEra.medieval;
  if (year < 1800) return WorkEra.earlyModern;
  if (year < 1900) return WorkEra.c1800s;
  if (year < 1950) return WorkEra.to1949;
  if (year < 2000) return WorkEra.late1900s;
  return WorkEra.since2000;
}

/// The shelf state a status word names: '' not started, 'paused', 'abandoned', 'completed', and reading, watching or
/// playing for in progress.
WorkState workStateOf(String status) => switch (status) {
  '' => WorkState.notStarted,
  'paused' => WorkState.paused,
  'abandoned' => WorkState.abandoned,
  'completed' => WorkState.finished,
  _ => WorkState.active,
};

/// Which works have which form on a source, read from the edition store.
class WorkFormSets {
  const WorkFormSets({
    this.audio = const {},
    this.file = const {},
    this.video = const {},
  });

  final Set<int> audio, file, video;

  static const none = WorkFormSets();

  /// The forms of [w]: audio, a book file, or notes only when it has neither (nor a video).
  Set<WorkForm> formsOf(Work w) => {
    if (audio.contains(w.id)) WorkForm.audio,
    if (file.contains(w.id)) WorkForm.file,
    if (!audio.contains(w.id) && !file.contains(w.id) && !video.contains(w.id))
      WorkForm.notesOnly,
  };
}

/// What is chosen. Empty in a facet means that facet keeps everything.
class WorkFilters {
  const WorkFilters({
    this.forms = const {},
    this.states = const {},
    this.eras = const {},
    this.kinds = const {},
    this.rating = WorkRatingFloor.any,
  });

  final Set<WorkForm> forms;
  final Set<WorkState> states;
  final Set<WorkEra> eras;
  final Set<WorkKind> kinds;
  final WorkRatingFloor rating;

  static const none = WorkFilters();

  /// The rating the filter reads for [w], in half stars. The one place it is read: see [WorkRatingFloor].
  static int ratingOf(Work w) => w.details.rating;

  bool get isEmpty =>
      forms.isEmpty &&
      states.isEmpty &&
      eras.isEmpty &&
      kinds.isEmpty &&
      rating == WorkRatingFloor.any;

  /// How many facets have something chosen.
  int get facetsSet =>
      (forms.isEmpty ? 0 : 1) +
      (states.isEmpty ? 0 : 1) +
      (eras.isEmpty ? 0 : 1) +
      (kinds.isEmpty ? 0 : 1) +
      (rating == WorkRatingFloor.any ? 0 : 1);

  /// How many choices are made in all (a chip each).
  int get choices =>
      forms.length +
      states.length +
      eras.length +
      kinds.length +
      (rating == WorkRatingFloor.any ? 0 : 1);

  WorkFilters copyWith({
    Set<WorkForm>? forms,
    Set<WorkState>? states,
    Set<WorkEra>? eras,
    Set<WorkKind>? kinds,
    WorkRatingFloor? rating,
  }) => WorkFilters(
    forms: forms ?? this.forms,
    states: states ?? this.states,
    eras: eras ?? this.eras,
    kinds: kinds ?? this.kinds,
    rating: rating ?? this.rating,
  );

  static Set<T> _flip<T>(Set<T> set, T v) =>
      set.contains(v) ? ({...set}..remove(v)) : {...set, v};

  WorkFilters toggleForm(WorkForm v) => copyWith(forms: _flip(forms, v));
  WorkFilters toggleState(WorkState v) => copyWith(states: _flip(states, v));
  WorkFilters toggleEra(WorkEra v) => copyWith(eras: _flip(eras, v));
  WorkFilters toggleKind(WorkKind v) => copyWith(kinds: _flip(kinds, v));

  /// Choosing the rating already chosen clears it.
  WorkFilters toggleRating(WorkRatingFloor v) =>
      copyWith(rating: rating == v ? WorkRatingFloor.any : v);

  /// Everything but what [facet] chooses: what a count for that facet is worked out against.
  WorkFilters without(WorkFacet facet) => switch (facet) {
    WorkFacet.form => copyWith(forms: const {}),
    WorkFacet.state => copyWith(states: const {}),
    WorkFacet.era => copyWith(eras: const {}),
    WorkFacet.kind => copyWith(kinds: const {}),
    WorkFacet.rating => copyWith(rating: WorkRatingFloor.any),
  };

  /// Whether [w] passes the choices of [facet] alone.
  bool passes(
    WorkFacet facet,
    Work w, {
    required Set<WorkForm> formsOfWork,
    required bool hasAudio,
  }) {
    switch (facet) {
      case WorkFacet.form:
        return forms.isEmpty || formsOfWork.any(forms.contains);
      case WorkFacet.state:
        return states.isEmpty ||
            statesOf(w, hasAudio: hasAudio).any(states.contains);
      case WorkFacet.era:
        return eras.isEmpty || eras.contains(eraOfYear(w.year));
      case WorkFacet.kind:
        return kinds.isEmpty || kinds.contains(w.kind);
      case WorkFacet.rating:
        return ratingPasses(ratingOf(w));
    }
  }

  bool ratingPasses(int halves) => switch (rating) {
    WorkRatingFloor.any => true,
    WorkRatingFloor.unrated => halves == 0,
    _ => halves >= rating.halves,
  };

  /// The states [w] is in: its book's, and its audiobook's where it has one the reader has started. A work whose book
  /// is untouched but whose audiobook is being listened to is in the audiobook's state only, not "not started".
  static Set<WorkState> statesOf(Work w, {required bool hasAudio}) {
    final out = <WorkState>{
      if (w.details.status.isNotEmpty) workStateOf(w.details.status),
      if (hasAudio && w.details.audioStatus.isNotEmpty)
        workStateOf(w.details.audioStatus),
    };
    return out.isEmpty ? {WorkState.notStarted} : out;
  }

  /// Whether [w] passes every facet.
  bool keeps(Work w, WorkFormSets sets) {
    if (isEmpty) return true;
    final forms = sets.formsOf(w);
    final audio = sets.audio.contains(w.id);
    for (final f in WorkFacet.values) {
      if (!passes(f, w, formsOfWork: forms, hasAudio: audio)) return false;
    }
    return true;
  }

  /// [works] that pass every facet, in their order.
  List<Work> apply(List<Work> works, WorkFormSets sets) => isEmpty
      ? works
      : [
          for (final w in works)
            if (keeps(w, sets)) w,
        ];

  /// How many works each choice would give if it were pressed, with every other facet as it stands (the facet's own
  /// choices are left out, so a button shows what it would bring in alone). One pass over [works] for all facets.
  WorkTally tally(Iterable<Work> works, WorkFormSets sets) {
    final form = {for (final v in WorkForm.values) v: 0};
    final state = {for (final v in WorkState.values) v: 0};
    final era = {for (final v in WorkEra.values) v: 0};
    final kind = {for (final v in WorkKind.values) v: 0};
    final rate = {for (final v in WorkRatingFloor.values) v: 0};
    var kept = 0;
    for (final w in works) {
      final forms = sets.formsOf(w);
      final audio = sets.audio.contains(w.id);
      final ok = {
        for (final f in WorkFacet.values)
          f: passes(f, w, formsOfWork: forms, hasAudio: audio),
      };
      final failing = ok.values.where((v) => !v).length;
      if (failing == 0) kept++;
      // a work counts for a facet when every OTHER facet passes it
      bool othersPass(WorkFacet f) => failing == 0 || (failing == 1 && !ok[f]!);
      if (othersPass(WorkFacet.form)) {
        for (final v in forms) {
          form[v] = form[v]! + 1;
        }
      }
      if (othersPass(WorkFacet.state)) {
        for (final v in statesOf(w, hasAudio: audio)) {
          state[v] = state[v]! + 1;
        }
      }
      if (othersPass(WorkFacet.era)) {
        final v = eraOfYear(w.year);
        era[v] = era[v]! + 1;
      }
      if (othersPass(WorkFacet.kind)) kind[w.kind] = kind[w.kind]! + 1;
      if (othersPass(WorkFacet.rating)) {
        final h = ratingOf(w);
        rate[WorkRatingFloor.any] = rate[WorkRatingFloor.any]! + 1;
        for (final v in const [
          WorkRatingFloor.three,
          WorkRatingFloor.threeHalf,
          WorkRatingFloor.four,
          WorkRatingFloor.fourHalf,
        ]) {
          if (h >= v.halves) rate[v] = rate[v]! + 1;
        }
        if (h == 0) {
          rate[WorkRatingFloor.unrated] = rate[WorkRatingFloor.unrated]! + 1;
        }
      }
    }
    return WorkTally(
      kept: kept,
      forms: form,
      states: state,
      eras: era,
      kinds: kind,
      ratings: rate,
    );
  }

  /// Kept as text, to be read back by [WorkFilters.decode].
  String encode() => jsonEncode({
    'forms': [for (final v in forms) v.name],
    'states': [for (final v in states) v.name],
    'eras': [for (final v in eras) v.name],
    'kinds': [for (final v in kinds) v.name],
    'rating': rating.name,
  });

  /// What [encode] wrote; anything unreadable gives no filters, and a name this version does not know is left out.
  static WorkFilters decode(String? text) {
    if (text == null || text.isEmpty) return none;
    try {
      final j = jsonDecode(text);
      if (j is! Map) return none;
      Set<T> read<T extends Enum>(String key, List<T> all) => {
        for (final n in (j[key] as List? ?? const []))
          for (final v in all)
            if (v.name == n) v,
      };
      return WorkFilters(
        forms: read('forms', WorkForm.values),
        states: read('states', WorkState.values),
        eras: read('eras', WorkEra.values),
        kinds: read('kinds', WorkKind.values),
        rating:
            WorkRatingFloor.values
                .where((v) => v.name == j['rating'])
                .firstOrNull ??
            WorkRatingFloor.any,
      );
    } on Object {
      return none;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is WorkFilters &&
      other.rating == rating &&
      _same(other.forms, forms) &&
      _same(other.states, states) &&
      _same(other.eras, eras) &&
      _same(other.kinds, kinds);

  static bool _same<T>(Set<T> a, Set<T> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  int get hashCode => Object.hash(
    rating,
    Object.hashAllUnordered(forms),
    Object.hashAllUnordered(states),
    Object.hashAllUnordered(eras),
    Object.hashAllUnordered(kinds),
  );
}

/// What [WorkFilters.tally] counted.
class WorkTally {
  const WorkTally({
    required this.kept,
    required this.forms,
    required this.states,
    required this.eras,
    required this.kinds,
    required this.ratings,
  });

  /// Works that pass every facet.
  final int kept;
  final Map<WorkForm, int> forms;
  final Map<WorkState, int> states;
  final Map<WorkEra, int> eras;
  final Map<WorkKind, int> kinds;
  final Map<WorkRatingFloor, int> ratings;
}

/// A ready-made set of filters pressed from the row at the top. A lens is on while the filters are exactly its own,
/// so changing any choice turns it off, and pressing it again clears them.
enum WorkLens {
  readingNow(true),
  audiobooks(true),
  notesOnly(true),
  wellRatedUnread(true),
  ancientMedieval(true),
  watchingNow(false),
  unwatched(false),
  highlyRated(false);

  const WorkLens(this.forBooks);

  /// On the Library screen (true) or on the Catalogue (false).
  final bool forBooks;

  /// The lenses of one screen, in order.
  static List<WorkLens> of({required bool catalogue}) => [
    for (final l in values)
      if (l.forBooks != catalogue) l,
  ];

  WorkFilters get filters => switch (this) {
    WorkLens.readingNow ||
    WorkLens.watchingNow => const WorkFilters(states: {WorkState.active}),
    WorkLens.audiobooks => const WorkFilters(forms: {WorkForm.audio}),
    WorkLens.notesOnly => const WorkFilters(forms: {WorkForm.notesOnly}),
    WorkLens.wellRatedUnread => const WorkFilters(
      states: {WorkState.notStarted},
      rating: WorkRatingFloor.four,
    ),
    WorkLens.ancientMedieval => const WorkFilters(
      eras: {WorkEra.ancient, WorkEra.medieval},
    ),
    WorkLens.unwatched => const WorkFilters(states: {WorkState.notStarted}),
    WorkLens.highlyRated => const WorkFilters(rating: WorkRatingFloor.four),
  };

  /// What a press does: the lens's filters, or none when they are already on.
  WorkFilters pressed(WorkFilters now) =>
      now == filters ? WorkFilters.none : filters;
}
