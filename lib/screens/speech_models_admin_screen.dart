import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/problem_note.dart';

import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../api/speech_models.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../widgets/outcome.dart';
import '../l10n/server_words.dart';
import '../widgets/page_foot.dart';
import '../theme/material_surface.dart';
import '../theme/success.dart';
import '../api/server_standing.dart';
import 'connect_screen.dart' show serverNeedsWords;

/// Runs one call on the server's speech model routes. The screen asks through this so a test can answer without a
/// network.
typedef SpeechModelsCall = Future<T> Function<T>(
  Future<T> Function(SpeechModelsApi api) run,
);

/// The call the app makes: the paired phone's own client. A refused device token unpairs the phone, as everywhere.
SpeechModelsCall speechModelsCallFor(AppController controller) =>
    <T>(Future<T> Function(SpeechModelsApi api) run) async {
      if (!controller.paired) {
        throw const ApiException(ApiFailure.unauthorised, 'not paired');
      }
      final r = await controller.withClient((c) => run(SpeechModelsApi(c)));
      return r as T;
    };

/// How often the list is read again, quietly, while a model is being fetched.
const Duration speechModelsPollEvery = Duration(seconds: 4);

/// Settings > Server > Speech models (ADR-0054): where an admin tells the server to fetch Tippani's own speech models,
/// once, so phones can download them from it. Anyone signed in sees the states; only an admin has the buttons. Nothing
/// is greyed or locked while a request runs and every message stays on the screen (ADR-0041).
class SpeechModelsAdminScreen extends StatefulWidget {
  const SpeechModelsAdminScreen({
    super.key,
    required this.call,
    required this.capabilities,
    required this.admin,
    this.pollEvery = speechModelsPollEvery,
  });

  final SpeechModelsCall call;

  /// What the server said it can do; the screen needs the `speech-models` feature.
  final Capabilities? capabilities;

  /// Whether the signed-in account is an admin, as the server last said.
  final bool admin;

  final Duration pollEvery;

  @override
  State<SpeechModelsAdminScreen> createState() =>
      _SpeechModelsAdminScreenState();
}

class _SpeechModelsAdminScreenState extends State<SpeechModelsAdminScreen> {
  List<SpeechModelInfo>? _models;
  bool _loading = true;

  /// The server's words when the list could not be read.
  String? _loadProblem;

  /// The server's own words behind [_loadProblem], shown only on asking.
  String _loadDetail = '';

  /// Per model: the words of the last refused action, kept until the next action on that model.
  final Map<String, String> _problems = {};

  /// Models whose fetch was asked for here, to say how each one went.
  final Set<String> _asked = {};

  /// Models with an action in flight: a second tap on the same model is ignored (ADR-0041).
  final Set<String> _running = {};

  Timer? _poll;

  bool get _supported => serverHasSpeechModels(widget.capabilities);

  @override
  void initState() {
    super.initState();
    if (_supported) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  String _words(Object e, {String? fallback, bool plain = false}) {
    if (!plain && e is ApiException && e.detail.trim().isNotEmpty) {
      return serverWords(e.detail.trim());
    }
    if (e is ApiException && e.status == 503) {
      return context.tr('app.speech_admin.offline');
    }
    if (e is ApiException && e.failure == ApiFailure.forbidden) {
      return context.tr('app.speech_admin.not_admin');
    }
    return fallback ?? context.tr('app.speech_admin.refused');
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadProblem = null;
    });
    try {
      final list = await widget.call((a) => a.list());
      if (!mounted) return;
      setState(() {
        _models = list;
        _loading = false;
      });
      _schedule();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // a plain sentence; the server's raw words wait behind Details
        _loadProblem = _words(e, fallback: causeWords(context, e), plain: true);
        _loadDetail = serverWordsOf(e);
      });
    }
  }

  /// The quiet read: the screen stays as it is until the answer lands, and a failed read keeps what is shown.
  Future<void> _refresh() async {
    try {
      final list = await widget.call((a) => a.list());
      if (!mounted) return;
      setState(() => _models = list);
      _sayFetched(list);
    } on Object {
      // keep what is shown; the next read tries again
    }
    if (mounted) _schedule();
  }

  /// Says how a fetch asked for here went, once the server has finished with it.
  void _sayFetched(List<SpeechModelInfo> list) {
    for (final m in list) {
      final ready = m.state == ServerModelState.ready;
      if (!ready && m.state != ServerModelState.failed) continue;
      if (!_asked.remove(m.id)) continue;
      final why = serverWords(m.message.trim());
      sayOutcome(
        ScaffoldMessenger.of(context),
        ready
            ? fetchedWords([_name(context, m)])
            : notFetchedWords(
                why.isEmpty ? context.tr('app.outcome.unknown') : why,
              ),
      );
    }
  }

  /// Reads again in a few seconds while any model is being fetched; with none being fetched, nothing is scheduled.
  void _schedule() {
    _poll?.cancel();
    _poll = null;
    final fetching =
        _models?.any((m) => m.state == ServerModelState.fetching) ?? false;
    if (fetching) _poll = Timer(widget.pollEvery, _refresh);
  }

  void _set(String id, ServerModelState state) {
    final list = _models;
    if (list == null) return;
    _models = [
      for (final m in list)
        if (m.id == id) _withState(m, state) else m,
    ];
  }

  SpeechModelInfo _withState(SpeechModelInfo m, ServerModelState state) =>
      SpeechModelInfo(
        id: m.id,
        language: m.language,
        sizeBytes: m.sizeBytes,
        state: state,
        message: '',
        files: m.files,
        licence: m.licence,
        source: m.source,
      );

  /// A button press: the card changes at once, the server is asked, and the list is read again. A refusal puts the
  /// server's words under the card and the list back as the server has it.
  Future<void> _act(
    SpeechModelInfo m,
    ServerModelState now,
    Future<void> Function(SpeechModelsApi api) run,
  ) async {
    final fetching = now == ServerModelState.fetching;
    if (!_running.add(m.id)) return;
    setState(() {
      _problems.remove(m.id);
      _set(m.id, now);
    });
    try {
      await widget.call(run);
      if (fetching) _asked.add(m.id);
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => _problems[m.id] = fetching
              ? notFetchedWords(_words(e))
              : _words(e),
        );
      }
    } finally {
      _running.remove(m.id);
    }
    if (mounted) await _refresh();
  }

  void _fetch(SpeechModelInfo m) =>
      _act(m, ServerModelState.fetching, (a) => a.adminFetch(m.id));

  void _remove(SpeechModelInfo m) =>
      _act(m, ServerModelState.absent, (a) => a.adminRemove(m.id));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.speech_admin.title'))),
      body: UnderTheBar(
        builder: (context) => _supported && !_loading && _loadProblem != null
            ? ProblemState(
                title: context.tr('app.speech_admin.cannot_read'),
                cause: _loadProblem!,
                detail: _loadDetail,
                onRetry: _load,
                retryLabel: context.tr('app.speech_admin.try_again'),
              )
            : ListView(
                padding: PageHead.under(
                  context,
                  // the last line ends clear of the gesture bar
                  EdgeInsets.fromLTRB(16, 16, 16, PageFoot.of(context)),
                ),
                children: [
                  if (!_supported) ..._tooOld(context) else ..._body(context),
                ],
              ),
      ),
    );
  }

  List<Widget> _tooOld(BuildContext context) => [
    Text(serverNeedsWords(ServerFeature.speechModels, widget.capabilities)),
  ];

  List<Widget> _body(BuildContext context) {
    final models = _models;
    if (_loading || models == null) return const [LinearProgressIndicator()];
    return [
      Text(context.tr('app.speech_admin.intro')),
      const SizedBox(height: 16),
      for (final m in models) ...[
        _card(context, m),
        const SizedBox(height: 12),
      ],
      Text(context.tr('app.speech_admin.disk_note')),
      if (widget.admin) ...[
        const SizedBox(height: 8),
        Text(context.tr('app.speech_admin.removing_note')),
      ],
    ];
  }

  String _name(BuildContext context, SpeechModelInfo m) => switch (m.id) {
    whisperTinyId => context.tr('app.speech_admin.name_tiny'),
    whisperBaseId => context.tr('app.speech_admin.name_base'),
    _ => m.id,
  };

  String? _note(BuildContext context, SpeechModelInfo m) => switch (m.id) {
    whisperTinyId => context.tr('app.speech_admin.note_tiny'),
    whisperBaseId => context.tr('app.speech_admin.note_base'),
    _ => null,
  };

  int _mb(SpeechModelInfo m) =>
      ((m.filesBytes > 0 ? m.filesBytes : m.sizeBytes) / 1048576).round();

  Widget _card(BuildContext context, SpeechModelInfo m) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // ready and failed are told apart as the Jobs screen does it: the app's green, and the danger red itself. The
    // theme's own containers are one pink under a red accent.
    final done = successScheme(context);
    final (pillKey, pillBg, pillFg) = switch (m.state) {
      ServerModelState.absent => (
        'app.speech_admin.pill_absent',
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      ServerModelState.fetching => (
        'app.speech_admin.pill_fetching',
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      ServerModelState.ready => (
        'app.speech_admin.pill_ready',
        done.primaryContainer,
        done.onPrimaryContainer,
      ),
      ServerModelState.failed => (
        'app.speech_admin.pill_failed',
        scheme.error,
        scheme.onError,
      ),
    };
    final note = _note(context, m);
    final mb = _mb(m);
    final problem = _problems[m.id];
    final failed = m.state == ServerModelState.failed;
    return SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _name(context, m),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Text(
                      context.tr(pillKey),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: pillFg,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (m.state == ServerModelState.fetching) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(context.tr('app.speech_admin.fetching_line')),
              if (m.message.trim().isNotEmpty)
                Text(serverWords(m.message.trim())),
            ] else if (m.state == ServerModelState.ready)
              Text(context.tr('app.speech_admin.ready_line', {'mb': mb}))
            else ...[
              if (mb > 0 || note != null)
                Text(
                  [
                    if (mb > 0)
                      context.tr('app.speech_admin.about_size', {'mb': mb}),
                    ?note,
                  ].join(' · '),
                ),
              if (failed && m.message.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  serverWords(m.message.trim()),
                  style: TextStyle(color: scheme.error),
                ),
              ],
              if (!widget.admin) ...[
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    failed
                        ? 'app.speech_admin.reader_failed'
                        : 'app.speech_admin.reader_absent',
                  ),
                ),
              ],
            ],
            if (problem != null) ...[
              const SizedBox(height: 8),
              Text(problem, style: TextStyle(color: scheme.error)),
            ],
            if (widget.admin && m.state != ServerModelState.fetching) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: m.state == ServerModelState.ready
                    ? OutlinedButton(
                        onPressed: () => _remove(m),
                        child: Text(context.tr('app.speech_admin.remove')),
                      )
                    : FilledButton(
                        onPressed: () => _fetch(m),
                        child: Text(context.tr('app.speech_admin.fetch')),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
