import '../api/api_client.dart';
import '../sync/pull_sync.dart';
import '../l10n/l10n.dart';

/// What a sync did, in plain words. Counts only: it never repeats what anything said. A screen that has already said
/// why it stopped leaves that line out ([why]).
List<String> describePull(PullResult r, {bool why = true}) {
  final lines = <String>[];
  if (r.brought == 0 &&
      r.sent == 0 &&
      r.conflicts.isEmpty &&
      r.refused.isEmpty &&
      r.stoppedBy == null) {
    lines.add(tx('app.pull.your_phone_and_your_server_already'));
  }
  final down = [
    if (r.worksAdded > 0) countWords('new work', r.worksAdded),
    if (r.quotesAdded > 0) countWords('new quote', r.quotesAdded),
    if (r.worksUpdated > 0) countWords('changed work', r.worksUpdated),
    if (r.quotesUpdated > 0) countWords('changed quote', r.quotesUpdated),
  ];
  if (down.isNotEmpty) {
    lines.add(tx('app.pull.brought_down', {'x': down.join(', ')}));
  }
  final up = [
    if (r.worksSent > 0) countWords('work', r.worksSent),
    if (r.quotesSent > 0) countWords('quote', r.quotesSent),
  ];
  if (up.isNotEmpty) {
    lines.add(tx('app.pull.sent_up_your_changes_to_x', {'x': andList(up)}));
  }
  if (r.conflicts.isNotEmpty) {
    lines.add(trn('app.pull.conflicts', r.conflicts.length));
  }
  if (r.skipped > 0) {
    lines.add(trn('app.pull.skipped', r.skipped));
  }
  if (r.goneOnServer > 0) {
    lines.add(trn('app.pull.gone_on_server', r.goneOnServer));
  }
  if (r.deletedThere > 0) {
    lines.add(trn('app.pull.deleted_there', r.deletedThere));
  }
  if (r.deletedHere > 0) {
    lines.add(trn('app.pull.deleted_here', r.deletedHere));
  }
  if (r.relinked > 0) {
    lines.add(trn('app.pull.relinked', r.relinked));
  }
  if (r.linked > 0) {
    lines.add(trn('app.pull.linked', r.linked));
  }
  if (r.heldBack > 0) {
    lines.add(tx('app.pull.held_back', {'n': r.heldBack}));
  }
  for (final x in r.refused) {
    lines.add(tx('app.pull.refused', {'what': x.what, 'reason': x.reason}));
  }
  switch (why ? r.stoppedBy : null) {
    case null:
      break;
    case ApiFailure.network || ApiFailure.timeout:
      lines.add(tx('app.pull.unreachable'));
    case ApiFailure.unauthorised:
      lines.add(tx('app.pull.the_server_does_not_accept_this'));
    case ApiFailure.rateLimited:
      lines.add(tx('app.pull.the_server_asked_the_app_to'));
    case ApiFailure.forbidden:
      lines.add(tx('app.pull.this_account_is_not_allowed_to'));
    case ApiFailure.server || ApiFailure.badResponse:
      lines.add(tx('app.pull.the_server_answered_with_an_error'));
  }
  return lines;
}
