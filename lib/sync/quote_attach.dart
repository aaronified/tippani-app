/// Moving a standalone quote onto a work (ADR-0165), on this phone and on the server it is paired with.
///
/// The phone applies the move at once, with or without a server. A quote the server holds is moved there by
/// `POST /quotes/{id}/attach`, asked through the queue of offline changes ([OfflineWrites]); while that waits, the
/// sync leaves both ends alone ([moving], [movingRow]). The move is owed to the server even after the phone is
/// unpaired, and what the reader changes meanwhile is carried onto the moved quote: another work aims the move
/// anew, and no work cancels it.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../account/prefs_effects.dart';
import '../api/api_client.dart';
import '../api/offline_writes.dart';
import '../app_controller.dart';
import '../library/attach.dart';
import '../library/bulk_ops.dart' show QuoteAsDraft;
import '../library/library_store.dart';
import '../library/models.dart';
import '../settings/settings_store.dart';
import 'fingerprint.dart';
import 'pull_sync.dart' show draftFromServer, quoteBody;

/// What pressing the tick came to.
sealed class AttachOutcome {
  const AttachOutcome();
}

/// The quote is on [work] now.
class Attached extends AttachOutcome {
  const Attached(this.work);
  final Work work;
}

/// [work] already holds the same words, so nothing was changed.
class AlreadyOnWork extends AttachOutcome {
  const AlreadyOnWork(this.work);
  final Work work;
}

/// The quote or the work is no longer there to move.
class AttachGone extends AttachOutcome {
  const AttachGone();
}

class QuoteAttach implements QueuedChange {
  QuoteAttach(this._store, {this._controller, this._writes, this._settings}) {
    _writes?.kinds[_do] = this;
    if (_writes != null) _store.changes.listen((_) => _cancelCleared());
    _controller?.addListener(_remember);
    _remember();
    _controller?.offline.whenCleared.add(() async {
      await _settings?.remove(_offeredKey);
    });
  }

  static const feature = 'quote-attach';
  static const _do = 'attach';
  static const _offeredKey = 'server_quote_attach';
  static const _ownerKey = 'quote_attach_owner';

  final LibraryStore _store;
  final AppController? _controller;
  final OfflineWrites? _writes;
  final SettingsStore? _settings;

  /// The quotes (by their id here) and the server's rows being moved by a request that is out right now.
  final _sending = <int>{}, _sendingRows = <int>{};

  /// The rows a sync passed over while they were being moved: the change feed will not send them again.
  final _passedOver = <int>{};

  bool get _paired => _controller?.paired ?? false;

  /// The library the phone's server ids are of: the one paired now, or the one paired last.
  String? get _owner => _controller?.owner ?? _settings?.read(_ownerKey);

  /// Keeps what the server last said, so a phone that starts where the server cannot be reached still offers it,
  /// and which library it is paired to, so a move made after unpairing is still that library's.
  void _remember() {
    final kept = _settings;
    if (kept == null) return;
    final owner = _controller?.owner;
    if (owner != null && kept.read(_ownerKey) != owner) {
      kept.write(_ownerKey, owner);
    }
    final caps = _controller?.check?.capabilities;
    if (caps == null) return;
    final said = caps.has(feature) ? 'yes' : 'no';
    if (kept.read(_offeredKey) != said) kept.write(_offeredKey, said);
  }

  /// Whether the action is offered: always with no server, and with one only when it can move a quote too, so the
  /// phone and the server never disagree about where a quote is.
  bool get available {
    final c = _controller;
    if (c == null || c.serverUrl == null) return true;
    if (!c.loaded) return false;
    if (!c.paired) return true;
    if (_writes == null) return false;
    final caps = c.check?.capabilities;
    if (caps != null) return caps.has(feature);
    return _settings?.read(_offeredKey) == 'yes';
  }

  static String _account(String owner) =>
      owner.substring(owner.indexOf('|') + 1);

  /// Whether a kept move concerns the account paired now. One made for another account waits for that account.
  bool _ours(Map<String, Object?> op) {
    final then = op['owner'], now = _controller?.owner;
    return then is! String || now == null || _account(then) == _account(now);
  }

  Iterable<Map<String, Object?>> get _waiting =>
      _writes?.queued(_do).where(_ours) ?? const [];

  /// Whether the quote with this id here waits to be moved: the sync must not send it as a new one.
  bool moving(int quoteId) =>
      _sending.contains(quoteId) ||
      _waiting.any((op) => op['quote'] == quoteId);

  /// Whether the server's standalone quote with this id is being moved: the sync must not bring it down again.
  bool movingRow(int serverId) {
    final held =
        _sendingRows.contains(serverId) ||
        _waiting.any((op) => op['row'] == serverId);
    if (held) _passedOver.add(serverId);
    return held;
  }

  Map<String, Object?>? _waitingFor(int quoteId) =>
      _waiting.where((op) => op['quote'] == quoteId).firstOrNull;

  /// Whether the reader has taken [q] off the work it was moved to, so that it is standalone again.
  static bool _cleared(Quote? q, Object? row) =>
      q != null &&
      q.workId == null &&
      (q.serverId == null || q.serverId == row);

  /// Whether the waiting move [op] was cancelled by the reader, who cleared the work.
  bool _cancelled(Map<String, Object?> op, Quote? local) =>
      op['cancelled'] == true ||
      // (asked at once, the phone has not moved it yet)
      (!_sending.contains(op['quote']) && _cleared(local, op['row']));

  /// The work a waiting move goes to now: the one the reader has put the quote on since, else the one first chosen.
  static int _aim(Map<String, Object?> op, Quote? local) =>
      local != null && local.serverId == null && local.workId != null
      ? local.workId!
      : op['work']! as int;

  /// A work cleared while its move waits puts the standalone quote back at once, and nothing is moved. The change
  /// stays in the queue until the server has been looked at: an answer may have been lost, and the move made.
  Future<void> _cancelCleared() async {
    for (final op in _waiting.toList()) {
      final id = op['quote']! as int;
      if (op['cancelled'] == true || _sending.contains(id)) continue;
      final q = await _store.quote(id);
      if (q == null || q.workId != null || q.serverId != null) continue;
      await _writes!.learned(op, {'cancelled': true});
      await _undo(op);
    }
  }

  /// Moves [asked] to [to]. Throws the server's [ApiException] where it was asked at once and would not.
  Future<AttachOutcome> attach(Quote asked, Work to) async {
    // a move of this quote that was cancelled and still waits is settled first, where the server can be reached
    if (_paired && _waitingFor(asked.id) != null) await _writes?.flush();
    final quote = await _store.quote(asked.id);
    final work = await _store.work(to.id);
    if (quote == null || work == null || quote.workId != null) {
      return const AttachGone();
    }
    final words = foldWords(quote.text);
    final there = await _store.quotes(workId: work.id);
    if (there.any((q) => foldWords(q.text) == words)) {
      return AlreadyOnWork(work);
    }
    final draft = attachedDraft(quote, work, board: await _boardName(quote));
    final row = quote.serverId;
    final writes = _writes;
    final waiting = _waitingFor(quote.id);
    if (waiting != null && writes != null) {
      // still waiting: the one move is aimed anew, keeping the key and the work it was first asked with, which say
      // what became of it if the server has made it already
      await writes.learned(waiting, {
        'cancelled': false,
        'before': {...quote.toJson(), 'server_id': waiting['row']},
        'moved': quoteFields(_asMoved(quote, draft), realmOfKind(work.kind)),
      });
      await _move(quote.id, draft);
      return Attached(work);
    }
    if (row == null || writes == null) {
      await _move(quote.id, draft);
      return Attached(work);
    }
    // the server holds the standalone quote, so the move is owed to it, paired or not
    final path = '/quotes/$row/attach';
    final key = _newKey();
    final more = <String, Object?>{
      'do': _do,
      'outlives': true,
      'owner': ?_owner,
      'quote': quote.id,
      'row': row,
      'work': work.id,
      'before': quote.toJson(),
      'moved': quoteFields(_asMoved(quote, draft), realmOfKind(work.kind)),
    };
    Future<void> local() => _move(quote.id, draft);
    Future<void> hold() => writes.keep(
      'POST',
      path,
      name: quote.text,
      idempotencyKey: key,
      more: more,
      local: local,
    );
    if (!_paired) {
      await hold();
      return Attached(work);
    }
    _sending.add(quote.id);
    _sendingRows.add(row);
    _passedOver.remove(row);
    try {
      await writes.write(
        'POST',
        path,
        null,
        name: quote.text,
        idempotencyKey: key,
        local: local,
        more: more,
      );
    } on ApiException catch (e) {
      // the pairing ended while it was asked: owed to the server still
      if (e.failure == ApiFailure.unauthorised) {
        await hold();
        return Attached(work);
      }
      // the server no longer has the standalone quote: the moved one goes up as a new one
      if (e.status == 404 && e.detail == 'quote not found') {
        await local();
        return Attached(work);
      }
      // nothing was moved, so what a sync passed over meanwhile is read again
      if (_passedOver.remove(row)) await _store.forgetSyncCursor();
      final about = e.body;
      if (e.status == 409 && about is Map && about['work'] != null) {
        return AlreadyOnWork(work);
      }
      rethrow;
    } finally {
      _sending.remove(quote.id);
      _sendingRows.remove(row);
    }
    return Attached(work);
  }

  /// The name of the board [q] was filed on, where that was the reader's choice and not the usual one.
  Future<String> _boardName(Quote q) async {
    final id = q.boardId;
    if (id == null) return '';
    final boards = await _store.boards();
    final wanted = PrefsEffects.current.integer('defaultBoardId', 0);
    if (usualBoard(boards, wanted)?.id == id) return '';
    return boards.where((b) => b.id == id).firstOrNull?.name ?? '';
  }

  /// The reader's edit, on this phone alone: the quote hangs on the work and is linked to no row of the server's.
  Future<void> _move(int quoteId, QuoteDraft draft) => _store.bulk(() async {
    await _store.updateQuote(quoteId, draft);
    await _store.unlinkQuote(quoteId);
  }, edit: true);

  static Quote _asMoved(Quote q, QuoteDraft d) => Quote(
    id: q.id,
    workId: d.workId,
    text: d.text.trim(),
    translation: d.translation.trim(),
    language: d.language.trim(),
    speaker: d.speaker.trim(),
    chapter: d.chapter.trim(),
    location: d.location.trim(),
    note: d.note.trim(),
    color: d.color,
    favorite: d.favorite,
    notedAt: q.notedAt,
    source: q.source,
    createdAt: q.createdAt,
    updatedAt: q.updatedAt,
    tags: q.tags,
  );

  static String _newKey() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  // ---- what the reader changed while a move waited -------------------------------------------------

  /// The note as it stands once the move is settled: [theirs] is the note the other side holds, [moved] the one this
  /// phone wrote when it moved the quote, [now] what the reader has there. Their words are kept either way.
  static String _noteNow(String theirs, String moved, String now) {
    if (now == moved) return theirs;
    final padded = ' $now ';
    if (moved.isNotEmpty && padded.contains(' $moved ')) {
      return padded.replaceFirst(' $moved ', ' $theirs ').trim();
    }
    // what they hold that the phone never wrote goes after the reader's note
    return '$now ${_added(theirs, moved)}'.trim();
  }

  /// The words of [theirs] that are not among [moved]: what the other side added to the note.
  static String _added(String theirs, String moved) {
    final had = moved.split(_spaces);
    return [
      for (final w in theirs.split(_spaces))
        if (w.isNotEmpty && !had.remove(w)) w,
    ].join(' ');
  }

  static final _spaces = RegExp(r'\s+');

  /// [onto] with what the reader has changed in [local] since the move, told apart from [moved].
  static QuoteDraft _changedSince(
    QuoteDraft onto,
    Quote local,
    Map<String, Object?> moved,
    Realm realm,
  ) {
    final now = quoteFields(local, realm);
    bool changed(String k) => jsonEncode(now[k]) != jsonEncode(moved[k]);
    return QuoteDraft(
      text: changed('text') ? local.text : onto.text,
      workId: onto.workId,
      translation: changed('translation')
          ? local.translation
          : onto.translation,
      language: changed('language') ? local.language : onto.language,
      speaker: changed('speaker') ? local.speaker : onto.speaker,
      // the move writes no chapter, and the server holds none for a line on screen
      chapter: local.chapter.isEmpty ? onto.chapter : local.chapter,
      location: changed('location') ? local.location : onto.location,
      note: _noteNow(onto.note, '${moved['note']}', local.note.trim()),
      color: changed('color') ? local.color : onto.color,
      favorite: changed('favorite') ? local.favorite : onto.favorite,
      notedAt: onto.notedAt,
      source: onto.source,
      tags: changed('tags') ? local.tags : onto.tags,
      audio: onto.audio,
    );
  }

  /// The quote on the phone that is the server's row [id] on a work of [realm], but not [besides].
  Future<Quote?> _holding(int id, Realm realm, int besides) async {
    for (final q in await _store.quotesByServerId(id)) {
      final on = q.workId == null ? null : await _store.work(q.workId!);
      if (q.id != besides && on != null && realmOfKind(on.kind) == realm) {
        return q;
      }
    }
    return null;
  }

  /// The server holds the moved quote as its row [id], which says [theirs]: this phone's quote [local] takes it,
  /// with what the reader changed since. [twin] is that row where a sync has brought it down already; it goes. Where
  /// the two sides [differs] from before the move, the phone's words stay and no agreement is recorded, so the sync
  /// shows both and asks which to keep.
  Future<void> _land(
    Map<String, Object?> op,
    Quote local, {
    required int id,
    required Realm realm,
    required QuoteDraft theirs,
    required String? agreed,
    Quote? twin,
    bool differs = false,
  }) async {
    if (twin != null) await _store.dropQuote(twin.id);
    if (!differs) {
      final moved = Map<String, Object?>.from(op['moved']! as Map);
      await _store.updateQuote(
        local.id,
        _changedSince(theirs, local, moved, realm),
      );
    }
    await _store.setQuoteServerId(local.id, id);
    if (!differs && agreed != null) {
      await _store.markQuoteSynced(local.id, agreed);
    }
  }

  // ---- the queued half -----------------------------------------------------------------------------

  /// A work the server has not been sent yet has no id to move the quote to, a server without the route cannot be
  /// asked, and a move made for another account is that account's: the change waits.
  @override
  Future<bool> ready(Map<String, Object?> op) async {
    if (!_ours(op)) return false;
    final local = await _store.quote(op['quote']! as int);
    // nothing is moved for a cancelled one, so neither the route nor a work has to be there
    if (_cancelled(op, local)) return true;
    final caps = _controller?.check?.capabilities;
    if (caps != null &&
        !caps.has(feature) &&
        op['owner'] == _controller?.owner) {
      return false;
    }
    final work = await _store.work(_aim(op, local));
    return work == null || work.serverId != null;
  }

  /// The server's standalone quote [row], or null when it has none by that id.
  static Future<Map<String, Object?>?> _looseRow(
    ApiClient client,
    int row,
  ) async {
    final got = await client.getJson('/quotes?id=$row');
    final list = got is Map ? got['utterances'] : null;
    final hit = list is List
        ? list.whereType<Map>().where((r) => r['id'] == row).firstOrNull
        : null;
    return hit == null ? null : Map<String, Object?>.from(hit);
  }

  static Future<Object?> _ask(
    ApiClient client,
    int row,
    Work work,
    int sid,
    String? key,
  ) => client.postJson('/quotes/$row/attach', {
    realmOfKind(work.kind) == Realm.book ? 'book_id' : 'movie_id': sid,
  }, idempotencyKey: key);

  @override
  Future<Object?> send(ApiClient client, Map<String, Object?> op) async {
    final quoteId = op['quote']! as int;
    // already there when asked at once: the phone moves it when the answer comes
    final atOnce = _sending.contains(quoteId);
    if (!atOnce) _sending.add(quoteId);
    try {
      return await _send(client, op, atOnce);
    } finally {
      if (!atOnce) _sending.remove(quoteId);
    }
  }

  Future<_Said?> _send(
    ApiClient client,
    Map<String, Object?> op,
    bool atOnce,
  ) async {
    final row = op['row']! as int;
    final before = _before(op);
    final local = await _store.quote(op['quote']! as int);
    final cancelled =
        op['cancelled'] == true || (!atOnce && _cleared(local, row));
    // the reader may have put the quote on another work since: it goes there
    final target = _aim(op, local);
    final work = await _store.work(target);
    final reaimed = target != op['work'];
    final movedHere = local != null && work != null && local.workId == work.id;
    final notYet = local != null && local.serverId == row;
    // deleted here while it waited, or linked to another row
    final gone = !cancelled && !movedHere && !notYet;
    // made while paired to another address, or to a server not known: the id alone does not say which quote
    final elsewhere = op['owner'] != _controller?.owner;
    final agreed = before.syncedHash;
    final mine = fingerprint(quoteFields(before, Realm.loose));
    final theirs = cancelled || gone || elsewhere || reaimed || agreed != mine
        ? await _looseRow(client, row)
        : null;
    if (elsewhere &&
        theirs != null &&
        foldWords('${theirs['quote']}') != foldWords(before.text)) {
      // not this server's quote: nothing here is moved or deleted, and the phone's goes up as a new one
      if (cancelled && local?.serverId == row) {
        await _store.unlinkQuote(local!.id);
      }
      await _store.forgetSyncCursor();
      return null;
    }
    if (cancelled && (theirs != null || elsewhere)) {
      // nothing was moved, and nothing will be
      return const _Said.cancelled();
    }
    // the move was made before the reader cancelled it or chose another work: the key it was first asked with says
    // which row it became, and that row is set aside
    final late = (cancelled || reaimed) && theirs == null && !elsewhere;
    // no longer wanted: still standalone there, it is deleted there, and whatever the phone holds is sent as it is.
    // Not standalone there, it was moved and the answer lost: the same key says which row it became, to delete that.
    if (gone && theirs != null) {
      await _drop(before.toDraft(), row);
      return null;
    }
    if (late) {
      final first = await _store.work(op['work']! as int);
      const missing = ApiException(ApiFailure.server, 'quote not found', 404);
      if (first?.serverId == null) throw missing;
      try {
        return _Said(
          await _ask(
            client,
            row,
            first!,
            first.serverId!,
            op['key'] as String?,
          ),
          work: first.id,
          setAside: true,
        );
      } on ApiException catch (e) {
        // the work it was first moved to is gone, and the line with it
        if (e.status == 404) throw missing;
        rethrow;
      }
    }
    final sid = work?.serverId;
    if (gone && sid == null) return null;
    if (sid == null) {
      throw const ApiException(ApiFailure.server, 'work not found', 404);
    }
    // what was edited here and not yet sent goes first, so the server moves the words the reader sees
    var differs = false;
    if (!gone && agreed != mine) {
      if (theirs == null) {
        // moved already: what was found when it was first asked still holds
        differs = op['differs'] == true;
      } else {
        final held = fingerprint(serverQuoteFields(theirs, Realm.loose));
        if (agreed != null && held == agreed) {
          await client.putJson(
            '/quotes/$row',
            quoteBody(before, Realm.loose, theirs),
          );
        } else {
          // changed on both, or never agreed: the reader is asked, by the sync, once it is moved
          differs = held != mine;
        }
        await _writes?.learned(op, {'differs': differs});
      }
    }
    final key = reaimed
        ? '${op['key']}-${realmOfKind(work!.kind).name}-$sid'
        : op['key'] as String?;
    return _Said(
      await _ask(client, row, work!, sid, key),
      work: target,
      differs: differs,
      gone: gone,
    );
  }

  @override
  Future<void> taken(Map<String, Object?> op, Object? said) async {
    if (said is! _Said) return;
    if (said.work == null) {
      // cancelled before anything was done there
      await _undo(op);
      await _store.forgetSyncCursor();
      return;
    }
    final answer = said.answer;
    if (answer is! Map) return;
    final kind = answer['kind'];
    final got = answer[kind];
    if (got is! Map || got['id'] is! int) return;
    final realm = kind == 'annotation' ? Realm.book : Realm.screen;
    final theirs = Map<String, Object?>.from(got);
    final id = theirs['id']! as int;
    final fields = serverQuoteFields(theirs, realm);
    final quoteId = op['quote']! as int;
    final workId = said.work!;
    Quote? unwanted;
    await _store.bulk(() async {
      var local = await _store.quote(quoteId);
      final work = await _store.work(workId);
      if (work == null) return;
      final twin = await _holding(id, realm, quoteId);
      // deleted while the request was out, or cancelled or aimed elsewhere: the row it became is not wanted
      final astray =
          local != null &&
          (said.setAside || (local.serverId == null && local.workId != workId));
      if (said.gone || local == null || astray) {
        final row =
            twin ??
            await _store.adoptQuote(
              draftFromServer(fields, theirs, workId, null),
              id,
              fingerprint(fields),
            );
        if (astray && !said.gone) await _setAside(op, row);
        unwanted = row;
        return;
      }
      // the request was made at once: the phone moves it now
      if (local.workId == null && local.serverId == op['row']) {
        await _move(
          quoteId,
          attachedDraft(local, work, board: await _boardName(local)),
        );
        local = (await _store.quote(quoteId))!;
      }
      // a sync may have brought the new row down already, and what the web did to it since with it
      await _land(
        op,
        local,
        id: id,
        realm: realm,
        theirs:
            twin?.toDraft() ?? draftFromServer(fields, theirs, workId, local),
        agreed: twin == null ? fingerprint(fields) : twin.syncedHash,
        twin: twin,
        differs: said.differs,
      );
    });
    final drop = unwanted;
    if (drop != null) await _store.deleteQuote(drop.id);
  }

  /// The server's row [there] is not where the reader wants the quote: the phone's quote lets go of it, to be sent as
  /// a new one, with what only the server had added to the note. The caller deletes [there].
  Future<void> _setAside(Map<String, Object?> op, Quote there) async {
    final id = op['quote']! as int;
    var local = await _store.quote(id);
    if (local == null) return;
    // (cleared while the request was out)
    if (_cleared(local, null)) {
      await _undo(op);
      local = (await _store.quote(id))!;
    }
    final moved = Map<String, Object?>.from(op['moved']! as Map);
    final extra = _added(there.note, '${moved['note']}');
    if (extra.isNotEmpty) {
      await _store.updateQuote(
        id,
        local.toDraft(note: '${local.note} $extra'.trim()),
      );
    }
    await _store.unlinkQuote(id);
  }

  @override
  Future<bool> refused(Map<String, Object?> op, ApiException e) async {
    final cancelled = _cancelled(op, await _store.quote(op['quote']! as int));
    // gone from the server: the moved quote stays and is sent as a new one, unless it is already there
    if (e.status == 404 && e.detail == 'quote not found') {
      await _arrived(op);
      if (cancelled) await _store.forgetSyncCursor();
      return false;
    }
    await _undo(op);
    // the standalone quote was passed over by every sync while the move waited: the next one reads it all again
    await _store.forgetSyncCursor();
    // of a cancelled move, nothing the reader wanted was refused
    return !cancelled;
  }

  /// The move was made, its answer lost and its key since forgotten: the sync has brought the new row down as a
  /// second quote, which the phone's takes (or, deleted here, which goes too).
  Future<void> _arrived(Map<String, Object?> op) async {
    final quoteId = op['quote']! as int;
    final workId = op['work']! as int;
    final work = await _store.work(workId);
    if (work == null) return;
    final before = _before(op);
    final local = await _store.quote(quoteId);
    // cancelled, or aimed at another work: the phone's quote does not take the row
    final astray =
        _cancelled(op, local) ||
        (local != null && local.serverId == null && local.workId != workId);
    final words = foldWords(before.text);
    final twin = (await _store.quotes(workId: workId))
        .where(
          (q) =>
              q.id != quoteId &&
              q.serverId != null &&
              q.syncedHash != null &&
              foldWords(q.text) == words &&
              // then only the row that carries this quote's own date, never a line the work already had
              (!astray || q.notedAt == before.notedAt),
        )
        .firstOrNull;
    if (twin == null) return;
    if (local == null || (!astray && local.workId != workId)) {
      await _store.deleteQuote(twin.id);
      return;
    }
    if (astray) {
      await _store.bulk(() => _setAside(op, twin));
      await _store.deleteQuote(twin.id);
      return;
    }
    await _store.bulk(
      () => _land(
        op,
        local,
        id: twin.serverId!,
        realm: realmOfKind(work.kind),
        theirs: twin.toDraft(),
        agreed: twin.syncedHash,
        twin: twin,
        differs: op['differs'] == true,
      ),
    );
  }

  /// Puts the quote back on its own, as it was, keeping what the reader has changed in it since.
  Future<void> _undo(Map<String, Object?> op) async {
    final quoteId = op['quote']! as int;
    final before = _before(op);
    final local = await _store.quote(quoteId);
    if (local == null) return _drop(before.toDraft(), op['row']! as int);
    if (local.serverId != null) return;
    final moved = Map<String, Object?>.from(op['moved']! as Map);
    final work = await _store.work(local.workId ?? op['work']! as int);
    final now = quoteFields(
      local,
      work == null ? Realm.book : realmOfKind(work.kind),
    );
    bool changed(String k) => jsonEncode(now[k]) != jsonEncode(moved[k]);
    var note = _noteNow(before.note, '${moved['note']}', local.note.trim());
    // a chapter typed on the work is the quote's occasion on its own; where that is taken, it goes in the note
    var occasion = before.chapter;
    if (local.chapter.isNotEmpty && local.chapter != occasion) {
      if (occasion.isEmpty) {
        occasion = local.chapter;
      } else {
        note = '$note ${local.chapter}'.trim();
      }
    }
    // a work's location is the standalone quote's locator, not its place; and what was typed on the standalone
    // form as the work was cleared stands
    final typed = local.kindFields;
    String? said(String v) => v.isEmpty ? null : v;
    final kindFields = before.kindFields.copyWith(
      locator:
          said(typed.locator) ?? (changed('location') ? local.location : null),
      kind: said(typed.kind),
      occasionDate: said(typed.occasionDate),
      occasionCirca: typed.occasionDate.isEmpty ? null : typed.occasionCirca,
      region: said(typed.region),
      recipient: said(typed.recipient),
      workTitle: said(typed.workTitle),
      sourceAuthor: said(typed.sourceAuthor),
    );
    await _store.bulk(() async {
      await _store.updateQuote(
        quoteId,
        // toDraft cannot say "no work", so the draft is written out
        QuoteDraft(
          text: changed('text') ? local.text : before.text,
          translation: changed('translation')
              ? local.translation
              : before.translation,
          language: changed('language') ? local.language : before.language,
          speaker: changed('speaker') ? local.speaker : before.speaker,
          chapter: occasion,
          location: before.location,
          note: note,
          color: changed('color') ? local.color : before.color,
          favorite: changed('favorite') ? local.favorite : before.favorite,
          notedAt: before.notedAt,
          source: before.source,
          tags: changed('tags') ? local.tags : before.tags,
          boardId: local.boardId ?? before.boardId,
          kindFields: kindFields,
        ),
      );
      await _store.setQuoteServerId(quoteId, before.serverId!);
      if (before.syncedHash != null) {
        await _store.markQuoteSynced(quoteId, before.syncedHash!);
      }
    });
  }

  /// Deletes the server's standalone quote [row], by the phone's own way of deleting.
  Future<void> _drop(QuoteDraft as, int row) async {
    final kept = await _store.adoptQuote(as, row, '');
    await _store.deleteQuote(kept.id);
  }

  static Quote _before(Map<String, Object?> op) =>
      quoteFromJson(Map<String, Object?>.from(op['before']! as Map));
}

/// What came of asking: the server's [answer] about the work [work] (by its id here), or, with no work, nothing was
/// asked because the move was cancelled.
class _Said {
  const _Said(
    this.answer, {
    required int this.work,
    this.differs = false,
    this.gone = false,
    this.setAside = false,
  });

  const _Said.cancelled()
    : answer = null,
      work = null,
      differs = false,
      gone = false,
      setAside = false;

  final Object? answer;
  final int? work;

  /// The two sides had both changed the quote before it was moved.
  final bool differs;

  /// The quote was deleted here, or linked elsewhere, while the move waited.
  final bool gone;

  /// The server moved it before the reader cancelled the move or chose another work.
  final bool setAside;
}

/// Hands the screens the one [QuoteAttach]. Where there is none, nothing offers to attach.
class QuoteAttachScope extends InheritedWidget {
  const QuoteAttachScope({
    super.key,
    required this.attach,
    required super.child,
  });

  final QuoteAttach? attach;

  /// The service, whether or not the server lets a quote be attached.
  static QuoteAttach? find(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QuoteAttachScope>()?.attach;

  /// The service, when a quote can be attached now; null otherwise.
  static QuoteAttach? of(BuildContext context) {
    final a = find(context);
    return a != null && a.available ? a : null;
  }

  @override
  bool updateShouldNotify(QuoteAttachScope oldWidget) =>
      attach != oldWidget.attach;
}
