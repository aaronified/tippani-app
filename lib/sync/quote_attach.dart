/// Moving a standalone quote onto a work (ADR-0165), on this phone and on the server it is paired with.
///
/// The phone applies the move at once, with or without a server. A quote the server holds is moved there by
/// `POST /quotes/{id}/attach`, asked through the queue of offline changes ([OfflineWrites]); while that waits, the
/// sync leaves both ends alone ([moving], [movingRow]).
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

  final LibraryStore _store;
  final AppController? _controller;
  final OfflineWrites? _writes;
  final SettingsStore? _settings;

  /// The quotes (by their id here) and the server's rows being moved by a request that is out right now.
  final _sending = <int>{}, _sendingRows = <int>{};

  bool get _paired => _controller?.paired ?? false;

  /// Keeps what the server last said, so a phone that starts where the server cannot be reached still offers it.
  void _remember() {
    final caps = _controller?.check?.capabilities;
    if (caps == null) return;
    final said = caps.has(feature) ? 'yes' : 'no';
    final kept = _settings;
    if (kept != null && kept.read(_offeredKey) != said) {
      kept.write(_offeredKey, said);
    }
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

  /// Whether the quote with this id here waits to be moved: the sync must not send it as a new one.
  bool moving(int quoteId) =>
      _sending.contains(quoteId) ||
      (_writes?.queued(_do).any((op) => op['quote'] == quoteId) ?? false);

  /// Whether the server's standalone quote with this id is being moved: the sync must not bring it down again.
  bool movingRow(int serverId) =>
      _sendingRows.contains(serverId) ||
      (_writes?.queued(_do).any((op) => op['row'] == serverId) ?? false);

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
    if (!_paired || row == null || writes == null) {
      await _move(quote.id, draft);
      return Attached(work);
    }
    _sending.add(quote.id);
    _sendingRows.add(row);
    try {
      await writes.write(
        'POST',
        '/quotes/$row/attach',
        null,
        name: quote.text,
        idempotencyKey: _newKey(),
        local: () => _move(quote.id, draft),
        more: {
          'do': _do,
          'quote': quote.id,
          'row': row,
          'work': work.id,
          'before': quote.toJson(),
          'moved': quoteFields(_asMoved(quote, draft), realmOfKind(work.kind)),
        },
      );
    } on ApiException catch (e) {
      final about = e.body;
      if (e.status == 409 && about is Map && about['work'] != null) {
        return AlreadyOnWork(work);
      }
      // the server no longer has the standalone quote: the moved one goes up as a new one
      if (e.status == 404 && e.detail == 'quote not found') {
        await _move(quote.id, draft);
        return Attached(work);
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

  // ---- the queued half -----------------------------------------------------------------------------

  /// A work the server has not been sent yet has no id to move the quote to: the change waits for the sync.
  @override
  Future<bool> ready(Map<String, Object?> op) async {
    final work = await _store.work(op['work']! as int);
    return work == null || work.serverId != null;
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
    // deleted here while it waited, or filed somewhere else: the server's standalone quote goes, and whatever the
    // phone still holds is sent as it is
    if (!movedHere && !notYet) {
      await _drop(before.toDraft(), row);
      return null;
    }
    final sid = work?.serverId;
    if (sid == null) {
      throw const ApiException(ApiFailure.server, 'work not found', 404);
    }
    // what was edited here and not yet sent goes first, so the server moves the words the reader sees
    var differs = false;
    final agreed = before.syncedHash;
    final mine = fingerprint(quoteFields(before, Realm.loose));
    if (agreed != null && agreed != mine) {
      final got = await client.getJson('/quotes?id=$row');
      final list = got is Map ? got['utterances'] : null;
      final theirs = list is List
          ? list.whereType<Map>().where((r) => r['id'] == row).firstOrNull
          : null;
      if (theirs != null) {
        final held = fingerprint(serverQuoteFields(theirs, Realm.loose));
        if (held == agreed) {
          await client.putJson(
            '/quotes/$row',
            quoteBody(before, Realm.loose, Map<String, Object?>.from(theirs)),
          );
        } else {
          // changed on both: the reader is asked, by the sync, once it is moved
          differs = held != mine;
        }
      }
    }
    final answer = await client.postJson('/quotes/$row/attach', {
      realmOfKind(work!.kind) == Realm.book ? 'book_id' : 'movie_id': sid,
    }, idempotencyKey: op['key'] as String?);
    return (answer: answer, differs: differs);
  }

  @override
  Future<void> taken(Map<String, Object?> op, Object? said) async {
    if (said is! ({Object? answer, bool differs})) return;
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
    await _store.bulk(() async {
      var local = await _store.quote(quoteId);
      final work = await _store.work(workId);
      if (local == null || work == null) return;
      // the request was made at once: the phone moves it now
      if (local.workId == null && local.serverId == op['row']) {
        await _move(
          quoteId,
          attachedDraft(local, work, board: await _boardName(local)),
        );
        local = (await _store.quote(quoteId))!;
      }
      // a sync that ran while the request was out has brought the new row down already
      for (final q in await _store.quotesByServerId(id)) {
        final on = q.workId == null ? null : await _store.work(q.workId!);
        if (q.id != quoteId && on != null && realmOfKind(on.kind) == realm) {
          await _store.dropQuote(quoteId);
          return;
        }
      }
      final edited =
          jsonEncode(quoteFields(local, realm)) != jsonEncode(op['moved']);
      if (!edited && !said.differs) {
        await _store.updateQuote(
          quoteId,
          draftFromServer(fields, theirs, workId, local),
        );
      }
      await _store.setQuoteServerId(quoteId, id);
      // left without an agreement, the sync shows both and asks which to keep
      if (!said.differs) {
        await _store.markQuoteSynced(quoteId, fingerprint(fields));
      }
    });
  }

  @override
  Future<bool> refused(Map<String, Object?> op, ApiException e) async {
    // gone from the server: the moved quote stays and is sent as a new one
    if (e.status == 404 && e.detail == 'quote not found') return false;
    await _undo(op);
    return true;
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
    bool changed(String k) => '${now[k]}' != '${moved[k]}';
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
          speaker: before.speaker,
          chapter: before.chapter,
          location: before.location,
          note: changed('note') ? local.note : before.note,
          color: changed('color') ? local.color : before.color,
          favorite: changed('favorite') ? local.favorite : before.favorite,
          notedAt: before.notedAt,
          source: before.source,
          tags: changed('tags') ? local.tags : before.tags,
          boardId: before.boardId,
          kindFields: before.kindFields,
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

  /// The service, when a quote can be attached now; null otherwise.
  static QuoteAttach? of(BuildContext context) {
    final a = context
        .dependOnInheritedWidgetOfExactType<QuoteAttachScope>()
        ?.attach;
    return a != null && a.available ? a : null;
  }

  @override
  bool updateShouldNotify(QuoteAttachScope oldWidget) =>
      attach != oldWidget.attach;
}
