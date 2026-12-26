import 'package:flutter/material.dart';

import '../speech/speaker.dart';
import '../speech/speech_settings.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../widgets/problem_note.dart';
import 'listen/listen_format.dart' show speedLabel;
import 'prefs_widgets.dart';
import '../widgets/toggles.dart';

/// Chooses how the app reads aloud: which voice, how fast, how high. The voices are the ones Android's speech
/// service offers, so the natural-sounding ones appear after installing them in Android's own settings.
class ReadAloudSettingsScreen extends StatefulWidget {
  const ReadAloudSettingsScreen({super.key, this.speaker, this.settings});

  final Speaker? speaker;
  final SpeechSettings? settings;

  @override
  State<ReadAloudSettingsScreen> createState() =>
      _ReadAloudSettingsScreenState();
}

class _ReadAloudSettingsScreenState extends State<ReadAloudSettingsScreen> {
  late final Speaker _speaker = widget.speaker ?? PlatformSpeaker();
  late final SpeechSettings _settings =
      widget.settings ?? SpeechSettings.instance;
  List<SpeechVoice>? _voices;
  SpeechPrefs _prefs = const SpeechPrefs();
  String? _language;
  bool _testing = false;
  String? _problem;

  /// The phone would not say which voices it has: said once, where the voices would be, and not again as "no voices".
  bool _listFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _speaker.stop();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await _settings.load();
    List<SpeechVoice> voices = const [];
    try {
      voices = [
        for (final v in await _speaker.voices())
          if (v.installed) v,
      ];
    } on Object {
      _listFailed = true;
    }
    if (!mounted) return;
    final languages = {for (final v in voices) v.language}.toList()..sort();
    setState(() {
      _prefs = prefs;
      _voices = voices;
      _language = prefs.voiceLocale != null && prefs.voiceName != null
          ? languageOf(prefs.voiceLocale!)
          : languages.contains('en')
          ? 'en'
          : (languages.isEmpty ? null : languages.first);
    });
  }

  /// Asks the phone for its voices again, after it would not list them.
  Future<void> _retry() async {
    setState(() {
      _voices = null;
      _listFailed = false;
    });
    await _load();
  }

  Future<void> _save(SpeechPrefs next) async {
    setState(() => _prefs = next);
    await _settings.save(next);
  }

  Future<void> _test() async {
    if (_testing) {
      await _speaker.stop();
      return;
    }
    setState(() => _testing = true);
    try {
      final ok = await _speaker.speak(
        context.tr('app.read_aloud_settings.simplicity_simplicity_simplicity'),
        _language ?? 'en',
      );
      if (!ok && mounted) {
        setState(
          () => _problem = context.tr(
            'app.read_aloud_settings.this_phone_has_no_voice_for',
          ),
        );
      }
    } on Object {
      if (mounted) {
        setState(
          () => _problem = context.tr(
            'app.read_aloud_settings.the_voice_could_not_be_tried',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final voices = _voices;
    final languages = voices == null
        ? <String>[]
        : ({for (final v in voices) v.language}.toList()..sort());
    final shown = voices == null
        ? <SpeechVoice>[]
        : ([
            for (final v in voices)
              if (v.language == _language) v,
          ]..sort((a, b) {
            final q = b.quality.compareTo(a.quality);
            if (q != 0) return q;
            if (a.networkRequired != b.networkRequired) {
              return a.networkRequired ? -1 : 1;
            }
            return a.name.compareTo(b.name);
          }));
    // drawn as every settings page is: groups on cards under the one heading style (F-048)
    return PrefPage(
      title: context.tr('speech.play.aria'),
      children: [
        PrefGroup(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Heading(
                    context.tr('app.read_aloud_settings.speed'),
                    _speed(_prefs.rate),
                  ),
                  CardSliders(
                    child: Slider(
                      value: _prefs.rate.clamp(0.1, 1.0),
                      min: 0.1,
                      max: 1.0,
                      divisions: 9,
                      label: _speed(_prefs.rate),
                      semanticFormatterCallback: _speed,
                      onChanged: (v) => _save(_prefs.copyWith(rate: v)),
                    ),
                  ),
                  _Heading(
                    context.tr('app.read_aloud_settings.pitch'),
                    _prefs.pitch.clamp(0.5, 2.0).toStringAsFixed(1),
                  ),
                  CardSliders(
                    child: Slider(
                      value: _prefs.pitch.clamp(0.5, 2.0),
                      min: 0.5,
                      max: 2.0,
                      divisions: 15,
                      label: _prefs.pitch.toStringAsFixed(1),
                      onChanged: (v) => _save(_prefs.copyWith(pitch: v)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: prefInset),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      // greyed while the voices load and where the phone has none to try: "this voice" names nothing
                      child: FilledButton.tonalIcon(
                        onPressed: voices == null || voices.isEmpty
                            ? null
                            : _test,
                        icon: Icon(_testing ? Ti.playerStopFilled : Ti.volume),
                        label: Text(
                          _testing
                              ? context.tr('settings.jobs.current.stop.label')
                              : context.tr(
                                  'app.read_aloud_settings.try_this_voice',
                                ),
                        ),
                      ),
                    ),
                  ),
                  // why the button is greyed, where the phone has answered and there is nothing to try
                  if (voices != null && voices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        prefInset,
                        8,
                        prefInset,
                        0,
                      ),
                      child: Text(
                        context.tr('app.read_aloud_settings.no_voice_to_try'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (_problem != null) ...[
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: prefInset,
                      ),
                      child: Text(
                        _problem!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        PrefGroup(
          title: context.tr('app.read_aloud_settings.voice'),
          footer: context.tr(
            'app.read_aloud_settings.the_app_uses_android_s_own',
          ),
          children: [
            // one radio group, drawn as the app's radios everywhere else: Automatic, or one of the phone's voices
            RadioGroup<String>(
              groupValue: _prefs.voiceName == null
                  ? ''
                  : _key(_prefs.voiceLocale ?? '', _prefs.voiceName!),
              onChanged: (k) {
                if (k == null) return;
                if (k.isEmpty) {
                  _save(_prefs.copyWith(automatic: true));
                  return;
                }
                for (final v in voices ?? const <SpeechVoice>[]) {
                  if (_key(v.locale, v.name) == k) {
                    _save(
                      _prefs.copyWith(voiceName: v.name, voiceLocale: v.locale),
                    );
                  }
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppRadioRow<String>(
                    value: '',
                    title: Text(
                      context.tr('app.read_aloud_settings.automatic'),
                    ),
                    subtitle: Text(
                      context.tr(
                        'app.read_aloud_settings.the_best_voice_installed_for_each',
                      ),
                    ),
                  ),
                  if (voices == null)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (voices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        prefInset,
                        4,
                        prefInset,
                        8,
                      ),
                      child: _listFailed
                          ? ProblemNote(
                              message: context.tr(
                                'app.read_aloud_settings.the_phone_would_not_list_its',
                              ),
                              onRetry: _retry,
                            )
                          : Text(
                              context.tr(
                                'app.read_aloud_settings.the_phone_lists_no_voices',
                              ),
                            ),
                    )
                  else ...[
                    DropdownButtonFormField<String>(
                      icon: const Icon(Ti.chevronDown),
                      initialValue: _language,
                      decoration: InputDecoration(
                        labelText: context.tr('common.field.language.label'),
                      ),
                      items: [
                        for (final l in languages)
                          DropdownMenuItem(value: l, child: Text(l)),
                      ],
                      onChanged: (v) => setState(() => _language = v),
                    ),
                    for (final v in shown)
                      AppRadioRow<String>(
                        value: _key(v.locale, v.name),
                        title: Text(
                          context.tr('app.read_aloud_settings.locale_name', {
                            'locale': v.locale,
                            'name': v.name,
                          }),
                        ),
                        subtitle: Text(v.description),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _key(String locale, String name) => '$locale|$name';

/// The speed as the player writes it. The speech plugin's scale puts normal at 0.5, so it is doubled: 1x.
String _speed(double rate) => speedLabel(rate.clamp(0.1, 1.0) * 2);

/// A setting's name with its value at the other end of the line, so a slider says where it stands without being moved.
class _Heading extends StatelessWidget {
  const _Heading(this.label, this.value);

  final String label, value;

  @override
  Widget build(BuildContext context) {
    // the name of a setting reads as every row's title does, and its value as a value beside it (F-048)
    final style = settingTitleStyle(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: prefInset),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(
            value,
            style: style?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
