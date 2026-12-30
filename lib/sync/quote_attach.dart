/// Moving a standalone quote onto a work (ADR-0165), on this phone and on the server it is paired with.
///
/// The phone applies the move at once, with or without a server. A quote the server holds is moved there by
/// `POST /quotes/{id}/attach`, asked through the queue of offline changes ([OfflineWrites]); while that waits, the
/// sync leaves both ends alone ([moving], [movingRow]). The move is owed to the server even after the phone is
/// unpaired, and what the reader changes meanwhile is carried onto the moved quote.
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

  /// Moves [asked] to [to]. Throws the server's [ApiException] where it was asked at once and would not.
  Future<AttachOutcome> attach(Quote asked, Work to) async {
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
    final had = moved.split(_spaces);
    return [
      now,
      for (final w in theirs.split(_spaces))
        if (!had.remove(w)) w,
    ].where((w) => w.isNotEmpty).join(' ');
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
    final caps = _controller?.check?.capabilities;
    if (caps != null &&
        !caps.has(feature) &&
        op['owner'] == _controller?.owner) {
      return false;
    }
    final work = await _store.work(op['work']! as int);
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

  @override
  Future<Object?> send(ApiClient client, Map<String, Object?> op) async {
    final row = op['row']! as int;
    final before = _before(op);
    final local = await _store.quote(op['quote']! as int);
    final work = await _store.work(op['work']! as int);
    // (asked at once, it is not moved here yet: that is done when the answer comes)
    final movedHere = local != null && work != null && local.workId == work.id;
    final notYet = local != null && local.serverId == row;
    // deleted here while it waited, or filed somewhere else
    final gone = !movedHere && !notYet;
    // made while paired to another address, or to a server not known: the id alone does not say which quote
    final elsewhere = op['owner'] != _controller?.owner;
    final agreed = before.syncedHash;
    final mine = fingerprint(quoteFields(before, Realm.loose));
    final theirs = gone || elsewhere || agreed != mine
        ? await _looseRow(client, row)
        : null;
    if (elsewhere &&
        theirs != null &&
        foldWords('${theirs['quote']}') != foldWords(before.text)) {
      // not this server's quote: nothing here is moved or deleted, and the phone's goes up as a new one
      await _store.forgetSyncCursor();
      return null;
    }
    final sid = work?.serverId;
    // no longer wanted: still standalone there, it is deleted there, and whatever the phone holds is sent as it is.
    // Not standalone there, it was moved and the answer lost: the same key says which row it became, to delete that.
    if (gone) {
      if (theirs != null) {
        await _drop(before.toDraft(), row);
        return null;
      }
      if (sid == null) return null;
    }
    if (sid == null) {
      throw const ApiException(ApiFailure.server, 'work not found', 404);
    }
    // what was edited here and not yet sent goes first, so the server moves the words the reader sees
    var differs = false;
    if (!gone && agreed != mine) {
      if (theirs == null) {
        // moved already: whether the two agreed cannot be asked any more, so the sync compares them
        differs = true;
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
      }
    }
    final answer = await client.postJson('/quotes/$row/attach', {
      realmOfKind(work!.kind) == Realm.book ? 'book_id' : 'movie_id': sid,
    }, idempotencyKey: op['key'] as String?);
    return (answer: answer, differs: differs, gone: gone);
  }

  @override
  Future<void> taken(Map<String, Object?> op, Object? said) async {
    if (said is! ({Object? answer, bool differs, bool gone})) return;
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
    final workId = op['work']! as int;
    Quote? unwanted;
    await _store.bulk(() async {
      var local = await _store.quote(quoteId);
      final work = await _store.work(workId);
      if (work == null) return;
      final twin = await _holding(id, realm, quoteId);
      // deleted while the request was out, or filed somewhere else: the row it became is not wanted
      if (said.gone || local == null) {
        unwanted =
            twin ??
            await _store.adoptQuote(
              draftFromServer(fields, theirs, workId, null),
              id,
              fingerprint(fields),
            );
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

  @override
  Future<bool> refused(Map<String, Object?> op, ApiException e) async {
    // gone from the server: the moved quote stays and is sent as a new one, unless it is already there
    if (e.status == 404 && e.detail == 'quote not found') {
      await _arrived(op);
      return false;
    }
    await _undo(op);
    // the standalone quote was passed over by every sync while the move waited: the next one reads it all again
    await _store.forgetSyncCursor();
    return true;
  }

  /// The move was made, its answer lost and its key since forgotten: the sync has brought the new row down as a
  /// second quote, which the phone's takes (or, deleted here, which goes too).
  Future<void> _arrived(Map<String, Object?> op) async {
    final quoteId = op['quote']! as int;
    final workId = op['work']! as int;
    final work = await _store.work(workId);
    if (work == null) return;
    final words = foldWords(_before(op).text);
    final twin = (await _store.quotes(workId: workId))
        .where(
          (q) =>
              q.id != quoteId &&
              q.serverId != null &&
              q.syncedHash != null &&
              foldWords(q.text) == words,
        )
        .firstOrNull;
    if (twin == null) return;
    final local = await _store.quote(quoteId);
    if (local == null || local.workId != workId) {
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
      ),
    );
  }

  /// Puts the quote back on its own, as it was, keeping what the reader has changed in it since.
  Future<void> _undo(Map<String, Object?> op) async {
    final quoteId = op['quote']! as int;
    final before = _before(op);
    final local = await _store.quote(quoteId);
    if (local == null) return _drop(before.toDraft(), op['row']! as int);
    if (local.workId != op['work'] || local.serverId != null) return;
    final moved = Map<String, Object?>.from(op['moved']! as Map);
    final work = await _store.work(local.workId!);
    final now = quoteFields(local, realmOfKind(work!.kind));
    bool changed(String k) => jsonEncode(now[k]) != jsonEncode(moved[k]);
    var note = _noteNow(before.note, '${moved['note']}', local.note.trim());
    // a chapter typed on the work is the quote's occasion on its own; where that is taken, it goes in the note
    var occasion = before.chapter;
    if (local.chapter.isNotEmpty) {
      if (occasion.isEmpty) {
        occasion = local.chapter;
      } else {
        note = '$note ${local.chapter}'.trim();
      }
    }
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
          boardId: before.boardId,
          // a work's location is the standalone quote's locator, not its place
          kindFields: changed('location')
              ? before.kindFields.copyWith(locator: local.location)
              : before.kindFields,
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
