import 'package:flutter/material.dart';

import '../account/preferences.dart';
import '../api/offline_writes.dart';
import '../l10n/l10n.dart';
import '../library/models.dart';
import '../sync/fingerprint.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';

/// Home's note of the changes made offline that the server would not take (ADR-0146): which each was and why, until
/// the reader says they have read it. Draws nothing while there are none.
class RefusedChangesCard extends StatelessWidget {
  const RefusedChangesCard({
    super.key,
    required this.writes,
    this.works = const [],
  });

  final OfflineWrites writes;

  /// The works on the phone, to name the one a rating or a context setting was for.
  final Iterable<Work> works;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: writes.problems,
    builder: (context, refused, _) {
      if (refused.isEmpty) return const SizedBox.shrink();
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: SurfaceCard(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Icon(
                        Ti.alertCircle,
                        color: theme.colorScheme.error,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        trn('app.refused.title', refused.length),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                for (final r in refused) ...[
                  const SizedBox(height: 10),
                  Text(_what(context, r), style: theme.textTheme.bodyMedium),
                  Text(
                    _why(context, r),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                // at the words' start: the page's add button floats at the end
                TextButton(
                  onPressed: writes.dismiss,
                  child: Text(context.tr('common.action.done.label')),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  /// The server's reason; or, for a setting it was never sent, that it had changed there since.
  String _why(BuildContext context, RefusedWrite r) {
    if (r.path == PairedPreferences.route &&
        r.to == PairedPreferences.movedOn) {
      return context.tr('app.refused.settings_moved');
    }
    return r.reason.isEmpty
        ? context.tr('app.refused.no_reason')
        : context.tr('app.refused.why', {'reason': r.reason});
  }

  /// What was asked, in the reader's words. The route says what kind of change it was.
  String _what(BuildContext context, RefusedWrite r) {
    final name = _short(r.name);
    String said(String key, String keyUnnamed, [String? named]) {
      final n = named ?? name;
      return n.isEmpty
          ? context.tr(keyUnnamed)
          : context.tr(key, {'name': n, 'to': r.to});
    }

    if (r.path.startsWith('/tags/')) {
      if (r.method == 'DELETE') {
        return said(
          'app.refused.tag_deleted',
          'app.refused.tag_delete_unnamed',
        );
      }
      // a change queued before names were kept has only the name it asked for
      if (name.isEmpty) {
        return said('app.refused.tag', 'app.refused.other', r.to);
      }
      return said(
        r.to == r.name ? 'app.refused.tag_changed' : 'app.refused.tag_renamed',
        'app.refused.other',
      );
    }
    if (r.path == PairedPreferences.route) {
      return context.tr('app.refused.settings');
    }
    if (r.path == '/anthologies') {
      return r.method == 'POST'
          ? said(
              'app.refused.anthology_made',
              'app.refused.anthology_made_unnamed',
            )
          : said('app.refused.anthology', 'app.refused.anthology_unnamed');
    }
    if (RegExp(r'^/quotes/\d+/attach$').hasMatch(r.path)) {
      return said('app.refused.attach', 'app.refused.attach_unnamed');
    }
    if (r.path.startsWith('/trash/')) {
      return said('app.refused.restore', 'app.refused.restore_unnamed');
    }
    if (r.path == '/context-rules/global') {
      return context.tr('app.refused.context_all');
    }
    final rule = RegExp(r'^/context-rules/(book|movie)/(\d+)$')
        .firstMatch(r.path);
    if (rule != null) {
      return said(
        'app.refused.context_work',
        'app.refused.context_unnamed',
        _title(rule[1] == 'movie' ? Realm.screen : Realm.book, rule[2]!),
      );
    }
    final rating = RegExp(r'^/(books|movies)/(\d+)/ratings$')
        .firstMatch(r.path);
    if (rating != null) {
      return said(
        'app.refused.rating',
        'app.refused.rating_unnamed',
        _title(rating[1] == 'movies' ? Realm.screen : Realm.book, rating[2]!),
      );
    }
    return context.tr('app.refused.other');
  }

  String _title(Realm realm, String serverId) {
    final id = int.parse(serverId);
    for (final w in works) {
      if (w.serverId == id && realmOfKind(w.kind) == realm) return w.title;
    }
    return '';
  }

  /// A binned quote's words can run to a page: the start of them, ending between words, says which it was.
  static String _short(String words) {
    const most = 80;
    if (words.length <= most) return words;
    final at = words.lastIndexOf(' ', most);
    return '${words.substring(0, at > 0 ? at : most)}…';
  }
}

/// A message when the server turns a change down, so the reader hears of it on whichever screen they are; Home's
/// [RefusedChangesCard] keeps the list. It sits below the language scope, as [ServerLinkToast] does.
class RefusedChangesToast extends StatefulWidget {
  const RefusedChangesToast({
    super.key,
    required this.writes,
    required this.messenger,
    required this.child,
  });

  final OfflineWrites? writes;
  final GlobalKey<ScaffoldMessengerState> messenger;
  final Widget child;

  @override
  State<RefusedChangesToast> createState() => _RefusedChangesToastState();
}

class _RefusedChangesToastState extends State<RefusedChangesToast> {
  var _known = 0;

  @override
  void initState() {
    super.initState();
    // what was already listed when the app opened is on Home, not announced again
    _known = widget.writes?.problems.value.length ?? 0;
    widget.writes?.problems.addListener(_changed);
  }

  @override
  void dispose() {
    widget.writes?.problems.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final now = widget.writes!.problems.value.length;
    final more = now - _known;
    _known = now;
    if (more <= 0) return;
    // a notifier may change in the middle of a build; the message waits for the frame
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = widget.messenger.currentState;
      if (state == null || !mounted) return;
      state.showSnackBar(
        SnackBar(
          content: Builder(
            builder: (context) => Text(trn('app.refused.message', more)),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
