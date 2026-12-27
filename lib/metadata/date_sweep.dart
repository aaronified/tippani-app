/// THE DATE SWEEP (the server's ADR-0993): its job `dates` asks what each work with a year and no month and day is
/// linked to for the rest of the date. The server does the whole of it and keeps what became of each work; the phone
/// starts it, watches it, reads that list and pulls the new dates into its own copy (ADR-0160).
library;

import '../admin/admin_service.dart';
import '../api/capabilities.dart';
import '../api/job_result.dart';
import '../api/server_call.dart';
import '../app_controller.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../sync/fingerprint.dart' show Realm, realmOfKind;

/// What became of one work of a sweep, as the job's result says it.
class DatedWork {
  const DatedWork({
    required this.id,
    required this.title,
    required this.outcome,
    this.isBook = true,
    this.year = 0,
    this.md = '',
    this.source = '',
    this.sourceYear = 0,
    this.sourceMd = '',
    this.asked = const [],
    this.cannot = const [],
    this.problems = const [],
  });

  /// The server's id, which a book and a film may share.
  final int id;
  final bool isBook;
  final String title;

  /// `filled`, `disagree`, `failed`, `none` or `unlinked`.
  final String outcome;

  /// The work's own year, and the month and day the sweep wrote beside it.
  final int year;
  final String md;

  /// Who gave the date, or who gives another year, and that year's date.
  final String source;
  final int sourceYear;
  final String sourceMd;

  /// The sources asked, and the links the work has that can give no date.
  final List<String> asked, cannot;

  /// The sources that could not be asked, and why in the server's words.
  final List<({String source, String why})> problems;

  static DatedWork? fromJson(Object? j) {
    if (j is! Map) return null;
    String s(Object? v) => v is String ? v : '';
    int n(Object? v) => v is num ? v.toInt() : 0;
    List<String> list(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is String) x,
    ];
    final problems = j['problems'];
    return DatedWork(
      id: n(j['id']),
      isBook: j['type'] != 'movie',
      title: s(j['title']),
      outcome: s(j['outcome']),
      year: n(j['year']),
      md: s(j['md']),
      source: s(j['source']),
      sourceYear: n(j['source_year']),
      sourceMd: s(j['source_md']),
      asked: list(j['asked']),
      cannot: list(j['cannot']),
      problems: [
        if (problems is List)
          for (final p in problems)
            if (p is Map) (source: s(p['source']), why: s(p['why'])),
      ],
    );
  }
}

/// The paired server's date sweep.
class DateSweepService {
  DateSweepService(this._controller, {this.library})
    : _jobs = PairedAdminService(_controller);

  static const kind = 'dates';

  final AppController _controller;

  /// The phone's own copy, to say which of its works a line is about.
  final LibraryStore? library;

  /// The server's job routes, which any paired account may call for its own jobs.
  final AdminService _jobs;

  /// A server is paired and it has the job. With neither, the screen draws nothing of the sweep.
  bool get available =>
      _controller.paired && serverHasDateSweep(_controller.check?.capabilities);

  /// The reader's sweep that is waiting or running.
  Future<JobInfo?> current() async =>
      (await _jobs.jobs(view: 'current')).jobs
          .where((j) => j.kind == kind && j.own)
          .firstOrNull;

  /// The reader's last sweep that left a list: asked for by its kind, since the past jobs hold every lookup too.
  Future<JobInfo?> lastEnded() async {
    final r = await serverCall(
      _controller,
      (c) => c.getJson('/jobs?view=past&kind=$kind&limit=5'),
    );
    final list = r is Map ? r['jobs'] : null;
    if (list is! List) return null;
    return list
        .map(JobInfo.fromJson)
        .nonNulls
        .where(
          (j) =>
              j.kind == kind &&
              j.own &&
              (j.state == 'succeeded' || j.state == 'stopped'),
        )
        .firstOrNull;
  }

  Future<JobInfo?> start() => _jobs.startJob(kind, const {});

  Future<JobInfo?> job(int id) => _jobs.job(id);

  /// What became of each work of sweep [id], or null where the job kept no list.
  Future<List<DatedWork>?> works(int id) async {
    final list = (await jobResult(_controller, id))['works'];
    if (list is! List) return null;
    return list.map(DatedWork.fromJson).nonNulls.toList();
  }

  /// The phone's works that the server knows, by (book or not, the server's id).
  Future<Map<(bool, int), Work>> phoneWorks() async => {
    for (final w in await library?.works() ?? const <Work>[])
      if (w.serverId != null)
        (realmOfKind(w.kind) == Realm.book, w.serverId!): w,
  };
}
