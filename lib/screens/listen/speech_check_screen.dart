import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/speech/speech_check.dart';
import '../../listen/speech/speech_model_engine.dart';
import '../../theme/material_surface.dart';

/// How a status pill is coloured, from the theme's own roles (Material You only).
enum _Tone { good, warn, bad, quiet }

/// Settings > Bookmarks > Speech check (ADR-0050): three rows, each answering for one way of putting words to a
/// bookmark clip (this phone's speech service, the same service online, Tippani's own model), each with a status pill,
/// words, one fix button and its own Test button. A test runs the saved speech sample through that route and the
/// result stays on the screen, and is kept for the next time. Nothing greys out and nothing locks: a test in
/// progress says so in its row while the others stay usable ([ADR-0041]).
class SpeechCheckScreen extends StatefulWidget {
  const SpeechCheckScreen({
    super.key,
    required this.kit,
    this.engine = const UnavailableSpeechModelEngine(),
  });

  final ListenKit kit;

  /// Tippani's own model; this version has none.
  final SpeechModelEngine engine;

  @override
  State<SpeechCheckScreen> createState() => _SpeechCheckScreenState();
}

class _SpeechCheckScreenState extends State<SpeechCheckScreen>
    with WidgetsBindingObserver {
  PhoneSpeechStatus? _status;
  final _running = <SpeechRoute>{};
  final _notes = <SpeechRoute, String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the phone's voice settings, where a model may have been installed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readStatus();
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
        final r = await widget.engine.test();
        if (!r.available) {
          if (mounted) {
            setState(() => _notes[route] = 'app.speech.own_not_available');
          }
        } else {
          final ok = (r.text ?? '').trim().isNotEmpty;
          result = SpeechCheckResult(
            ok: ok,
            at: DateTime.now(),
            text: ok ? r.text : null,
            error: ok ? null : 'no_speech',
            seconds: r.seconds,
            sentences: r.sentences,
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
      appBar: ShellAppBar(title: Text(context.tr('app.speech.title'))),
      body: ListenableBuilder(
        listenable: widget.kit.prefs,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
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
      fixLabel: allowed ? null : context.tr('app.speech.btn_allow_online'),
      onFix: _allowOnline,
      testLabel: context.tr(
        saved == null ? 'app.speech.btn_test' : 'app.speech.btn_test_again',
      ),
      onTest: () => _test(SpeechRoute.online),
    );
  }

  Widget _ownCard(BuildContext context) {
    final saved = widget.kit.prefs.speechResults[SpeechRoute.own];
    final state = widget.engine.state;
    var (pill, tone) = switch (state) {
      SpeechModelState.unavailable => (
        context.tr('app.speech.pill_coming'),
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
    // A result kept from a version that had a model is not shown by one that has none.
    final shown = unavailable ? null : saved;
    if (shown != null) {
      pill = context.tr(
        shown.ok ? 'app.speech.pill_works' : 'app.speech.pill_failed',
      );
      tone = shown.ok ? _Tone.good : _Tone.bad;
    }
    return _RouteCard(
      key: const ValueKey('speech-own'),
      title: context.tr('app.speech.row_own'),
      pill: pill,
      tone: tone,
      lines: [if (unavailable) context.tr('app.speech.own_words')],
      result: _result(context, SpeechRoute.own, shown),
      testLabel: context.tr(
        shown == null ? 'app.speech.btn_test' : 'app.speech.btn_test_again',
      ),
      onTest: () => _test(SpeechRoute.own),
    );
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
      ownReady: widget.engine.state == SpeechModelState.ready,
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
    required this.onTest,
    this.fixLabel,
    this.onFix,
  });

  final String title;
  final String pill;
  final _Tone tone;
  final List<String> lines;
  final Widget? result;
  final String testLabel;
  final VoidCallback onTest;
  final String? fixLabel;
  final VoidCallback? onFix;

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
    return Card(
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (fixLabel != null)
                  OutlinedButton(onPressed: onFix, child: Text(fixLabel!)),
                FilledButton(onPressed: onTest, child: Text(testLabel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
