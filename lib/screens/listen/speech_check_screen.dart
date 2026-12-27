import 'package:flutter/material.dart';

import '../../api/speech_models.dart';
import '../../l10n/l10n.dart';
import '../../l10n/server_words.dart';
import '../../listen/listen_kit.dart';
import '../../listen/speech/speech_check.dart';
import '../../listen/speech/speech_model_engine.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import 'listen_format.dart';
import '../../api/server_standing.dart';
import '../../widgets/chip_wrap.dart';
import '../../widgets/app_chip.dart';

/// How a status pill is coloured, from the theme's own roles (Material You only).
enum _Tone { good, warn, bad, quiet }

/// Settings > Bookmarks > Speech check (ADR-0050): three rows, each answering for one way of putting words to a
/// bookmark clip (this phone's speech service, the same service online, Tippani's own model), each with a status pill,
/// words, one fix button and its own Test button. A test runs the saved speech sample through that route and the
/// result stays on the screen, and is kept for the next time. Nothing greys out and nothing locks: a test in
/// progress says so in its row while the others stay usable ([ADR-0041]). A route that cannot be tested has no
/// Test button.
class SpeechCheckScreen extends StatefulWidget {
  const SpeechCheckScreen({super.key, required this.kit, this.engine});

  final ListenKit kit;

  /// Tippani's own model. When null the kit's (the app's own, with a download behind it) is used, and a build without one
  /// says the model is not in this version.
  final SpeechModelEngine? engine;

  @override
  State<SpeechCheckScreen> createState() => _SpeechCheckScreenState();
}

class _SpeechCheckScreenState extends State<SpeechCheckScreen>
    with WidgetsBindingObserver {
  PhoneSpeechStatus? _status;

  SpeechModelEngine get _engine =>
      widget.engine ??
      widget.kit.speechModels ??
      const UnavailableSpeechModelEngine();
  SpeechModelController? get _models => _engine is SpeechModelController
      ? _engine as SpeechModelController
      : null;
  final _running = <SpeechRoute>{};
  final _notes = <SpeechRoute, String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readStatus();
    _models?.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the phone's voice settings, where a model may have been installed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _readStatus();
      final m = _models;
      if (m != null && m.state != SpeechModelState.downloading) m.refresh();
    }
  }

  Future<void> _readStatus() async {
    final s = await widget.kit.player.speechStatus();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _test(SpeechRoute route) async {
    if (_running.contains(route)) return;
    final prefs = widget.kit.prefs;
    if (route == SpeechRoute.online && !prefs.allowOnlineSpeech) {
      setState(() => _notes[route] = 'app.speech.online_needs_allow');
      return;
    }
    setState(() {
      _running.add(route);
      _notes.remove(route);
    });
    SpeechCheckResult? result;
    try {
      if (route == SpeechRoute.own) {
        final r = await _engine.test();
        if (!r.available) {
          if (mounted) {
            setState(
              () => _notes[route] = _models == null
                  ? 'app.speech.own_not_available'
                  : 'app.speech.own_not_downloaded',
            );
          }
        } else {
          final ok = (r.text ?? '').trim().isNotEmpty;
          result = SpeechCheckResult(
            ok: ok,
            at: DateTime.now(),
            text: ok ? r.text : null,
            error: ok ? null : (r.error ?? 'no_speech'),
            seconds: r.seconds,
            sentences: r.sentences,
            loadSeconds: r.loadSeconds,
            peakMb: r.peakMb,
          );
        }
      } else {
        final o = await widget.kit.player.speechTest(
          online: route == SpeechRoute.online,
        );
        result = SpeechCheckResult(
          ok: o.ok,
          at: DateTime.now(),
          text: o.text,
          error: o.error,
          seconds: o.seconds,
        );
      }
      if (result != null) await prefs.setSpeechResult(route, result);
    } finally {
      if (mounted) setState(() => _running.remove(route));
    }
  }

  Future<void> _allowOnline() async {
    await widget.kit.prefs.setAllowOnlineSpeech(true);
    if (mounted) setState(() => _notes.remove(SpeechRoute.online));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.speech.title'))),
      body: UnderTheBar(
        builder: (context) => ListenableBuilder(
          listenable: Listenable.merge([widget.kit.prefs, ?_models]),
          builder: (context, _) => ListView(
            padding: PageHead.under(context, const EdgeInsets.all(16)),
            children: [
              Text(
                context.tr('app.speech.intro'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              _phoneCard(context),
              const SizedBox(height: 12),
              _ownCard(context),
              const SizedBox(height: 12),
              _onlineCard(context),
              const SizedBox(height: 16),
              _willUse(context),
            ],
          ),
        ),
      ),
    );
  }

  String _language() =>
      speechLanguageName((_status ?? PhoneSpeechStatus.unknown).language);

  Widget _phoneCard(BuildContext context) {
    final s = _status;
    final saved = widget.kit.prefs.speechResults[SpeechRoute.phone];
    final lines = <String>[];
    String pill;
    _Tone tone;
    if (s == null) {
      pill = context.tr('app.speech.pill_checking');
      tone = _Tone.quiet;
    } else if (s.availability == 'none') {
      pill = context.tr('app.speech.pill_no_service');
      tone = _Tone.bad;
      lines.add(context.tr('app.speech.no_service_words'));
    } else {
      lines.add(
        s.service == null
            ? context.tr('app.speech.service_present')
            : context.tr('app.speech.service_named', {'service': s.service!}),
      );
      final language = _language();
      if (s.availability == 'online_only') {
        pill = context.tr('app.speech.pill_online_only');
        tone = _Tone.warn;
        lines.add(context.tr('app.speech.online_only_words'));
      } else if (s.modelInstalled == true) {
        pill = context.tr('app.speech.pill_model_ok', {'language': language});
        tone = _Tone.good;
        lines.add(
          context.tr('app.speech.model_installed', {'language': language}),
        );
      } else if (s.modelInstalled == false) {
        pill = context.tr('app.speech.pill_no_model', {'language': language});
        tone = _Tone.warn;
        lines.add(
          context.tr('app.speech.model_missing', {'language': language}),
        );
      } else {
        pill = context.tr('app.speech.pill_model_unknown');
        tone = _Tone.quiet;
        lines.add(
          context.tr('app.speech.model_unknown', {'language': language}),
        );
      }
    }
    if (saved != null) {
      pill = context.tr(
        saved.ok ? 'app.speech.pill_works' : 'app.speech.pill_failed',
      );
      tone = saved.ok ? _Tone.good : _Tone.bad;
    }
    return _RouteCard(
      key: const ValueKey('speech-phone'),
      title: context.tr('app.speech.row_phone'),
      pill: pill,
      tone: tone,
      lines: lines,
      result: _result(context, SpeechRoute.phone, saved),
      fixLabel: context.tr('app.speech.btn_voice_settings'),
      onFix: widget.kit.player.openVoiceSettings,
      testLabel: context.tr(
        saved == null ? 'app.speech.btn_test' : 'app.speech.btn_test_again',
      ),
      onTest: () => _test(SpeechRoute.phone),
    );
  }

  Widget _onlineCard(BuildContext context) {
    final allowed = widget.kit.prefs.allowOnlineSpeech;
    final saved = widget.kit.prefs.speechResults[SpeechRoute.online];
    var pill = context.tr(
      allowed ? 'app.speech.pill_on' : 'app.speech.pill_off',
    );
    var tone = allowed ? _Tone.good : _Tone.quiet;
    if (saved != null) {
      pill = context.tr(
        saved.ok ? 'app.speech.pill_works' : 'app.speech.pill_failed',
      );
      tone = saved.ok ? _Tone.good : _Tone.bad;
    }
    return _RouteCard(
      key: const ValueKey('speech-online'),
      title: context.tr('app.speech.row_online'),
      pill: pill,
      tone: tone,
      lines: [
        context.tr('app.speech.online_words'),
        context.tr(
          allowed ? 'app.speech.allowed_on' : 'app.speech.allowed_off',
        ),
      ],
      result: _result(context, SpeechRoute.online, saved),
      // Allowed in the app but refused by Android: the switch is in Android's settings, not here.
      fixLabel: !allowed
          ? context.tr('app.speech.btn_allow_online')
          : saved != null && !saved.ok && saved.error == 'permission'
          ? context.tr('app.speech.btn_app_settings')
          : null,
      onFix: allowed ? widget.kit.player.openAppSettings : _allowOnline,
      testLabel: context.tr(
        saved == null ? 'app.speech.btn_test' : 'app.speech.btn_test_again',
      ),
      onTest: () => _test(SpeechRoute.online),
    );
  }

  Widget _ownCard(BuildContext context) {
    final saved = widget.kit.prefs.speechResults[SpeechRoute.own];
    final models = _models;
    final state = _engine.state;
    var (pill, tone) = switch (state) {
      SpeechModelState.unavailable => (
        context.tr(
          models == null
              ? 'app.speech.pill_coming'
              : 'app.speech.pill_not_on_server',
        ),
        _Tone.quiet,
      ),
      SpeechModelState.notDownloaded => (
        context.tr('app.speech.pill_not_downloaded'),
        _Tone.quiet,
      ),
      SpeechModelState.downloading => (
        context.tr('app.speech.pill_downloading'),
        _Tone.warn,
      ),
      SpeechModelState.ready => (
        context.tr('app.speech.pill_ready'),
        _Tone.good,
      ),
    };
    final unavailable = state == SpeechModelState.unavailable;
    // A result kept from a version that had a model is not shown by one that has none, nor after the model is removed.
    final shown =
        unavailable || (models != null && state != SpeechModelState.ready)
        ? null
        : saved;
    if (shown != null) {
      pill = context.tr(
        shown.ok ? 'app.speech.pill_works' : 'app.speech.pill_failed',
      );
      tone = shown.ok ? _Tone.good : _Tone.bad;
    }
    final lines = <String>[];
    Widget? body;
    final actions = <Widget>[];
    if (models == null) {
      if (unavailable) lines.add(context.tr('app.speech.own_words'));
    } else {
      lines.add(context.tr('app.speech.own_words_real'));
      if (state == SpeechModelState.ready) {
        lines.add(
          context.tr('app.speech.model_ready_words', {
            'size': bytesLabel(models.sizeBytes),
          }),
        );
      }
      final issue = _issueWords(context, models);
      if (issue != null) lines.add(issue);
      body = _modelBody(context, models, state);
      if (state == SpeechModelState.downloading) {
        actions.add(
          OutlinedButton(
            onPressed: models.cancel,
            child: Text(context.tr('app.speech.btn_cancel_download')),
          ),
        );
      } else if (state == SpeechModelState.ready) {
        actions.add(
          OutlinedButton(
            onPressed: models.remove,
            child: Text(context.tr('app.speech.btn_remove_model')),
          ),
        );
      } else if (unavailable ||
          models.issue == SpeechModelIssue.unreachable ||
          models.issue == SpeechModelIssue.notPaired) {
        actions.add(
          OutlinedButton(
            onPressed: models.refresh,
            child: Text(context.tr('app.speech.btn_check_again')),
          ),
        );
      } else {
        actions.add(
          FilledButton.tonal(
            onPressed: models.download,
            child: Text(context.tr('app.speech.btn_download')),
          ),
        );
      }
    }
    return _RouteCard(
      key: const ValueKey('speech-own'),
      title: context.tr('app.speech.row_own'),
      pill: pill,
      tone: tone,
      lines: lines,
      body: body,
      actions: actions,
      result: _result(context, SpeechRoute.own, shown),
      testLabel: context.tr(
        shown == null ? 'app.speech.btn_test' : 'app.speech.btn_test_again',
      ),
      onTest: unavailable ? null : () => _test(SpeechRoute.own),
    );
  }

  /// The choice of model, and the download's progress.
  Widget _modelBody(
    BuildContext context,
    SpeechModelController models,
    SpeechModelState state,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final o in models.options) _modelRow(context, models, o),
        Text(
          context.tr('app.speech.model_chips_note'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          context.tr('app.speech.model_choice_note'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (state != SpeechModelState.ready)
          Text(
            context.tr('app.speech.model_size', {
              'size': bytesLabel(models.sizeBytes),
            }),
            style: theme.textTheme.bodySmall,
          ),
        if (state == SpeechModelState.downloading) ...[
          LinearProgressIndicator(
            key: const ValueKey('speech-model-progress'),
            value: models.progress > 0 ? models.progress : null,
          ),
          Text(
            context.tr('app.speech.downloading_progress', {
              'percent': (models.progress * 100).floor(),
              'size': bytesLabel(models.sizeBytes),
            }),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  String _modelName(BuildContext context, String id) => switch (id) {
    whisperTinyId => context.tr('app.speech.model_small'),
    whisperBaseId => context.tr('app.speech.model_big'),
    'whisper-tiny-attention-int8' => context.tr('app.speech.model_small_timed'),
    'whisper-base-attention-int8' => context.tr('app.speech.model_big_timed'),
    _ => id,
  };

  /// One model the server lists: its name, its languages and size from the list, and, once it is on the phone, what its
  /// files give (the chips) or that it needs an update.
  Widget _modelRow(
    BuildContext context,
    SpeechModelController models,
    SpeechModelOption o,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chosen = o.id == models.chosenId;
    final languages = o.features.multilingual
        ? context.tr('app.speech.lang_many')
        : o.language == 'en' || o.language.isEmpty
        ? context.tr('app.speech.lang_en')
        : context.tr('app.speech.lang_code', {'code': o.language}).trim();
    final detail = [languages, if (o.sizeBytes > 0) bytesLabel(o.sizeBytes)];
    return Semantics(
      selected: chosen,
      button: true,
      child: InkWell(
        key: ValueKey('speech-model-${o.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => models.choose(o.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Icon(
                chosen ? Ti.circleCheck : Ti.circle,
                color: chosen ? scheme.primary : scheme.onSurfaceVariant,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(_modelName(context, o.id)),
                    Text(
                      detail.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (o.installed)
                      ChipWrap(
                        compact: true,
                        children: [
                          if (o.features.wordTimes)
                            AppChip(
                              controlKey: ValueKey('speech-chip-times-${o.id}'),
                              label: Text(
                                context.tr('app.speech.chip_word_times'),
                              ),
                              compact: true,
                            ),
                          if (o.features.speakers)
                            AppChip(
                              controlKey: ValueKey(
                                'speech-chip-speakers-${o.id}',
                              ),
                              label: Text(
                                context.tr('app.speech.chip_speakers'),
                              ),
                              compact: true,
                            ),
                        ],
                      ),
                    if (o.needsUpdate) ...[
                      Text(
                        context.tr('app.speech.update_needed', {
                          'size': bytesLabel(o.updateBytes),
                        }),
                        style: theme.textTheme.bodySmall,
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.tonal(
                          key: ValueKey('speech-update-${o.id}'),
                          onPressed: () => models.update(o.id),
                          child: Text(context.tr('app.speech.btn_update')),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What stops the model being on the phone, in plain words; null when nothing does.
  String? _issueWords(BuildContext context, SpeechModelController m) {
    final detail = m.issueDetail ?? '';
    return switch (m.issue) {
      null => null,
      SpeechModelIssue.serverTooOld => context.tr('app.speech.issue_too_old', {
        'version': versionToUpdateTo(
          ServerFeature.speechModels,
          widget.kit.abs.gateway.capabilities(),
        ),
      }),
      SpeechModelIssue.unreachable => context.tr(
        'app.speech.issue_unreachable',
      ),
      SpeechModelIssue.notPaired => context.tr('app.speech.issue_not_paired'),
      SpeechModelIssue.notFetched => context.tr('app.speech.issue_not_fetched'),
      SpeechModelIssue.fetching => context.tr('app.speech.issue_fetching'),
      SpeechModelIssue.serverFailed => context.tr(
        'app.speech.issue_server_failed',
        {'message': detail.isEmpty ? '-' : serverWords(detail)},
      ),
      SpeechModelIssue.noSpace => context.tr('app.speech.issue_no_space', {
        'size': bytesLabel(m.neededBytes ?? m.sizeBytes),
      }),
      SpeechModelIssue.checksum => context.tr('app.speech.issue_checksum'),
      SpeechModelIssue.failed => context.tr('app.speech.issue_failed', {
        'message': detail.isEmpty ? '-' : detail,
      }),
    };
  }

  Widget? _result(
    BuildContext context,
    SpeechRoute route,
    SpeechCheckResult? saved,
  ) {
    final style = Theme.of(context).textTheme.bodySmall;
    final mono = style?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final lines = <Widget>[];
    if (_running.contains(route)) {
      lines.add(Text(context.tr('app.speech.testing')));
    } else if (_notes[route] case final note?) {
      lines.add(Text(context.tr(note)));
    } else if (saved != null) {
      if (saved.ok) {
        lines.add(
          Text(
            context.tr('app.speech.heard', {'text': saved.text ?? ''}),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
        final seconds = saved.seconds;
        if (seconds != null && seconds > 0) {
          final n = saved.sentences;
          lines.add(
            Text(
              n != null && n > 0
                  ? context.tr('app.speech.took_sentences', {
                      'seconds': seconds.toStringAsFixed(1),
                      'n': n,
                    })
                  : context.tr('app.speech.took', {
                      'seconds': seconds.toStringAsFixed(1),
                    }),
              style: mono,
            ),
          );
        }
      } else {
        lines.add(Text(_errorWords(context, route, saved.error)));
        lines.add(
          Text(
            context.tr('app.speech.code', {'code': saved.error ?? 'unknown'}),
            style: mono,
          ),
        );
      }
      final peak = saved.peakMb;
      if (saved.loadSeconds != null && peak != null && peak > 0) {
        lines.add(
          Text(
            context.tr('app.speech.own_stats', {
              'load': saved.loadSeconds!.toStringAsFixed(1),
              'mb': peak,
            }),
            style: mono,
          ),
        );
      }
      lines.add(
        Text(
          context.tr('app.speech.tested_at', {'when': _when(saved.at)}),
          style: style?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    if (lines.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: lines,
    );
  }

  String _errorWords(BuildContext context, SpeechRoute route, String? code) {
    final token = switch (code) {
      'no_speech' =>
        route == SpeechRoute.online
            ? 'app.speech.err_online_no_speech'
            : 'app.speech.err_no_speech',
      'language' => 'app.speech.err_language',
      'online_not_allowed' => 'app.speech.err_online_not_allowed',
      'no_recogniser' => 'app.speech.err_no_recogniser',
      'network' => 'app.speech.err_network',
      'permission' => 'app.speech.err_permission',
      'unsupported' => 'app.speech.err_unsupported',
      'timeout' => 'app.speech.err_timeout',
      'decode' => 'app.speech.err_decode',
      'too_short' => 'app.speech.err_too_short',
      'model_load' => 'app.speech.err_model_load',
      'model_files' => 'app.speech.err_model_files',
      _ => 'app.speech.err_other',
    };
    return context.tr(token, {'language': _language()});
  }

  static String _when(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
  }

  Widget _willUse(BuildContext context) {
    final prefs = widget.kit.prefs;
    final route = speechWillUse(
      results: {for (final r in SpeechRoute.values) r: prefs.speechResults[r]},
      ownReady: _engine.state == SpeechModelState.ready,
      allowOnline: prefs.allowOnlineSpeech,
    );
    final s = _status;
    final words = switch (route) {
      SpeechRoute.own => context.tr('app.speech.will_use_own'),
      SpeechRoute.phone => context.tr('app.speech.will_use_phone'),
      SpeechRoute.online => context.tr('app.speech.will_use_online'),
      null =>
        s != null && s.availability == 'ondevice' && s.modelInstalled == false
            ? context.tr('app.speech.will_use_nothing_model', {
                'language': _language(),
              })
            : context.tr('app.speech.will_use_nothing'),
    };
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('speech-will-use'),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
      child: Text(context.tr('app.speech.will_use', {'route': words})),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    super.key,
    required this.title,
    required this.pill,
    required this.tone,
    required this.lines,
    required this.result,
    required this.testLabel,
    this.onTest,
    this.fixLabel,
    this.onFix,
    this.body,
    this.actions = const [],
  });

  final String title;
  final String pill;
  final _Tone tone;
  final List<String> lines;
  final Widget? result;
  final String testLabel;

  /// Null where the test cannot run at all (a version with no model of its own): there is no Test button, so a
  /// row that says it is not here yet does not offer to try it.
  final VoidCallback? onTest;
  final String? fixLabel;
  final VoidCallback? onFix;

  /// Extra content between the words and the result (the model's choice and progress), and extra buttons before Test.
  final Widget? body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (bg, fg) = switch (tone) {
      _Tone.good => (scheme.primaryContainer, scheme.onPrimaryContainer),
      _Tone.warn => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      _Tone.bad => (scheme.errorContainer, scheme.onErrorContainer),
      _Tone.quiet => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    // the app's card, as every settings group is drawn: a plain one was nearly the page's own colour in the dark
    return SurfaceCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
                Container(
                  key: ValueKey('$title pill'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    pill,
                    style: theme.textTheme.labelSmall?.copyWith(color: fg),
                  ),
                ),
              ],
            ),
            for (final l in lines)
              Text(
                l,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ?body,
            if (result != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.bodySmall,
                  child: result!,
                ),
              ),
            if (fixLabel != null || actions.isNotEmpty || onTest != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (fixLabel != null)
                    OutlinedButton(onPressed: onFix, child: Text(fixLabel!)),
                  ...actions,
                  if (onTest != null)
                    FilledButton(onPressed: onTest, child: Text(testLabel)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
