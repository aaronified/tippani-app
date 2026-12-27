import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../listen/listen_kit.dart';
import '../../text/human_date.dart';
import '../../theme/material_surface.dart';
import '../../widgets/row_card.dart';
import 'play_item.dart';
import 'abs_browse_screen.dart' show AbsProblem;
import 'abs_cover.dart';
import 'listen_format.dart';
import '../library_widgets.dart';
import '../../theme/tabler.dart';

/// The play history kept on the Audiobookshelf server: every listening session, newest first, with the book, the
/// day, how long was listened and where in the book it went from and to. It is the server's, so it holds what was
/// listened to in other apps and before this one. A tap opens the book.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  AbsClient? _client;
  final _sessions = <AbsSession>[];
  int _total = 0;
  int _page = 0;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final c = _client ??= widget.kit.abs.client();
    if (c == null) {
      setState(() {
        _loading = false;
        _error = const AbsException(AbsFailure.unauthorised);
      });
      return;
    }
    try {
      final page = await c.listeningSessions(page: _page);
      if (!mounted) return;
      setState(() {
        _sessions.addAll(page.sessions);
        _total = page.total;
        _page++;
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  /// The day as the rest of the app writes one ("14 November 2023").
  static String _day(int ms) {
    if (ms <= 0) return '';
    return humanDay(DateTime.fromMillisecondsSinceEpoch(ms));
  }

  @override
  Widget build(BuildContext context) {
    final c = _client;
    final theme = Theme.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.listen.history'))),
      body: UnderTheBar(
        builder: (context) => _error != null && _sessions.isEmpty
            ? AbsProblem(error: _error!, onRetry: _load)
            : _loading && _sessions.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _sessions.isEmpty
            ? EmptyState(
                icon: Ti.history,
                title: context.tr('app.listen.history_empty'),
              )
            : ListView(
                padding: PageHead.under(
                  context,
                  const EdgeInsets.only(bottom: 32),
                ),
                children: [
                  for (final s in _sessions)
                    RowCard(
                      child: ListTile(
                        key: ValueKey('session-${s.id}'),
                        leading: c == null
                            ? null
                            : AbsCover(uri: c.coverUri(s.itemId, width: 160)),
                        title: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            _day(s.startedAt),
                            context.tr('app.listen.history_row', {
                              'listened': clock(s.listened),
                              'from': clock(s.from),
                              'to': clock(s.to),
                            }),
                          ].where((x) => x.isNotEmpty).join('\n'),
                          style: theme.textTheme.bodySmall,
                        ),
                        isThreeLine: true,
                        onTap: s.itemId.isEmpty
                            ? null
                            : () => openBookById(context, widget.kit, s.itemId),
                      ),
                    ),
                  if (_sessions.length < _total)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: _loading
                            ? const CircularProgressIndicator()
                            : OutlinedButton(
                                onPressed: _load,
                                child: Text(
                                  context.tr('app.listen.history_more'),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
