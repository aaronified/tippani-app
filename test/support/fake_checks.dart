import 'dart:typed_data';

import 'package:tippani/api/server_call.dart';

import 'dart:async';

import 'package:tippani/checks/checks_service.dart';
import 'package:tippani/imports/import_picker.dart';
import 'package:tippani/imports/import_service.dart';

/// A file picker that hands back what the test gives it.
class FakePicker implements ImportPicker {
  ImportFile? next;
  bool tooBig = false;
  final asked = <List<String>?>[];

  @override
  Future<ImportFile?> pick({List<String>? extensions}) async {
    asked.add(extensions);
    if (tooBig) throw const ImportTooBig();
    return next;
  }
}

class FakeImports implements ImportService {
  FakeImports({this.available = true});

  @override
  bool available;

  Staging staging = Staging.empty;
  ImportOutcome outcome = const ImportOutcome(
    ok: true,
    source: 'kindle_clippings',
    staged: 2,
    works: 1,
    pending: 2,
  );
  final imported = <(String name, String? as)>[];

  /// While set, approve, discard and edit wait for it before they answer: a call that is still out.
  Completer<void>? hold;

  /// How many times the queue was read.
  int stagedReads = 0;

  final approved = <StagedSelector>[];
  final discarded = <StagedSelector>[];
  final edits = <(StagedSelector, StagedEdit)>[];
  final textEdits = <(int, StagedTextEdit)>[];
  final queuedOnce = <(String, String)>[];
  @override
  bool canEditText = true;
  final moves = <(StagedSelector, WorkChoice?, int?)>[];
  ApprovalOutcome approval = const ApprovalOutcome(ok: true, added: 1);
  ServerException? fail;
  List<WorkChoice> places = const [];

  void _check() {
    final f = fail;
    if (f != null) throw f;
  }

  @override
  Future<ImportOutcome> importFile(
    String name,
    Uint8List bytes, {
    String? as,
    void Function(int done, int total)? onProgress,
  }) async {
    _check();
    imported.add((name, as));
    onProgress?.call(1, 1);
    return outcome;
  }

  @override
  Future<int> pending() async {
    _check();
    return staging.pending;
  }

  @override
  Future<Staging> staged({
    int batchId = 0,
    int workId = 0,
    int limit = 0,
    int offset = 0,
  }) async {
    stagedReads++;
    _check();
    return staging;
  }

  @override
  Future<ApprovalOutcome> approve(
    StagedSelector selection, {
    void Function(int done, int total)? onProgress,
  }) async {
    await hold?.future;
    _check();
    approved.add(selection);
    onProgress?.call(1, 1);
    return approval;
  }

  @override
  Future<int> discard(StagedSelector selection) async {
    await hold?.future;
    _check();
    discarded.add(selection);
    return 1;
  }

  @override
  Future<int> edit(StagedSelector selection, StagedEdit change) async {
    await hold?.future;
    _check();
    edits.add((selection, change));
    return 1;
  }

  @override
  Future<bool> queueOnce(String name, String markdown) async {
    _check();
    if (queuedOnce.any((q) => q.$1 == name)) return false;
    queuedOnce.add((name, markdown));
    return true;
  }

  @override
  Future<void> editText(int id, StagedTextEdit change) async {
    _check();
    textEdits.add((id, change));
  }

  @override
  Future<void> move(
    StagedSelector selection, {
    WorkChoice? onto,
    int? mergeInto,
  }) async {
    _check();
    moves.add((selection, onto, mergeInto));
  }

  @override
  Future<List<WorkChoice>> destinations() async => places;
}

class FakeChecks implements ChecksService {
  FakeChecks({this.available = true});

  @override
  bool available;

  CleanupScan scan = const CleanupScan(
    rules: [],
    items: [],
    open: 0,
    ignored: 0,
    truncated: false,
  );
  CorrectionsScan corrected = CorrectionsScan.empty;
  List<LocatorProposal> located = const [];
  CheckCounts count = const CheckCounts();
  ServerException? fail;
  ChangeResult result = const ChangeResult(applied: 1);

  /// While set, an ignore is refused with it (after any [hold]).
  ServerException? refuseIgnore;

  /// While set, a change (ignore, accept) waits for it before it answers: a call that is still out.
  Completer<void>? hold;

  /// Called when the server takes a change, so the next read can leave the row out.
  void Function()? onTaken;

  /// How many times each list was read.
  int cleanupReads = 0, correctionReads = 0;

  final accepted = <List<CleanupTarget>>[];
  final ignoredTargets = <(List<CleanupTarget>, bool)>[];
  final correctionsAccepted = <(String, List<Correction>, bool)>[];
  final correctionsIgnored = <List<Correction>>[];
  final locatorsAccepted = <(String, List<LocatorProposal>)>[];
  final locatorsIgnored = <List<LocatorProposal>>[];

  void _check() {
    final f = fail;
    if (f != null) throw f;
  }

  @override
  Future<CleanupScan> cleanup({bool ignored = false}) async {
    cleanupReads++;
    _check();
    return scan;
  }

  @override
  Future<ChangeResult> cleanupAccept(List<CleanupTarget> targets) async {
    accepted.add(targets);
    return result;
  }

  @override
  Future<ChangeResult> cleanupIgnore(
    List<CleanupTarget> targets, {
    required bool ignore,
  }) async {
    await hold?.future;
    final no = refuseIgnore;
    if (no != null) throw no;
    ignoredTargets.add((targets, ignore));
    onTaken?.call();
    return ChangeResult(ignored: targets.length);
  }

  @override
  Future<CorrectionsScan> corrections() async {
    correctionReads++;
    _check();
    return corrected;
  }

  @override
  Future<ChangeResult> correctionsAccept(
    String bucket,
    List<Correction> items, {
    bool bulk = false,
  }) async {
    correctionsAccepted.add((bucket, items, bulk));
    return result;
  }

  @override
  Future<ChangeResult> correctionsIgnore(List<Correction> items) async {
    await hold?.future;
    correctionsIgnored.add(items);
    onTaken?.call();
    return ChangeResult(ignored: items.length);
  }

  @override
  Future<List<LocatorProposal>> locators() async {
    _check();
    return located;
  }

  @override
  Future<ChangeResult> locatorsAccept(
    String bucket,
    List<LocatorProposal> items,
  ) async {
    locatorsAccepted.add((bucket, items));
    return result;
  }

  @override
  Future<ChangeResult> locatorsIgnore(List<LocatorProposal> items) async {
    locatorsIgnored.add(items);
    return ChangeResult(ignored: items.length);
  }

  @override
  Future<CheckCounts> counts() async {
    _check();
    return count;
  }
}
