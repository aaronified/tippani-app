import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../harness/files.dart' show ChannelAppFiles;
import '../anthologies/anthologies.dart';
import '../harness/harness.dart' show BackupPicker, SystemBackupPicker;
import '../library/models.dart';
import '../settings/preference_scope.dart';
import '../library/quote_text.dart' show workShareText;
import '../library/share_format.dart';
import '../share/share_people.dart';
import '../share/share_picture.dart';
import '../share/share_subject.dart';
import '../share/sharer.dart';
import 'quote_card.dart' show captureCard;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../detail/pickers.dart' show pickOne;
import '../widgets/edge_fade_row.dart';
import '../theme/material_surface.dart';

/// Puts text on the clipboard. A function so a test can stand in for the clipboard.
typedef CopyText = Future<void> Function(String text);

Future<void> copyToClipboard(String text) =>
    Clipboard.setData(ClipboardData(text: text));

/// Puts a picture on the clipboard (true when it did). A function so a test can stand in for the clipboard.
typedef CopyImage = Future<bool> Function(Uint8List png, String fileName);

/// Flutter's own clipboard holds text only, so the picture goes through the app's Android channel
/// (`MainActivity.copyImage`), which puts a link to the file on the clipboard.
Future<bool> copyImageToClipboard(Uint8List png, String fileName) async {
  try {
    final ok = await ChannelAppFiles.channel.invokeMethod<bool>('copyImage', {
      'name': fileName,
      'bytes': png,
    });
    return ok == true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Opens the share screen for [subject]. Every share in the app goes through here.
Future<void> openShare(
  BuildContext context,
  ShareSubject subject, {
  BackupPicker picker = const SystemBackupPicker(),
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => ShareScreen(subject: subject, picker: picker),
  ),
);

/// The one place anything is sent from, whatever it is: a quote (as a picture, plain text, Markdown, WhatsApp or
/// Reddit), several quotes (the same, without the picture), or an anthology (plain text, its Markdown file or its
/// EPUB book). The reader sees what will be sent, switches parts on and off where there are parts (the same parts,
/// with the same defaults, as the web app's share dialog), and shares, copies or saves it. Only an anthology's
/// Markdown and EPUB reach the server (the file is made there); everything else is made on the phone.
class ShareScreen extends StatefulWidget {
  const ShareScreen({
    super.key,
    required this.subject,
    this.picker = const SystemBackupPicker(),
    this.copy = copyToClipboard,
    this.copyImage = copyImageToClipboard,
  });

  final ShareSubject subject;
  final BackupPicker picker;
  final CopyText copy;
  final CopyImage copyImage;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _cardKey = GlobalKey();
  ShareSubject get _subject => widget.subject;

  // the picture, and the faces on it, belong to one quote
  Quote? get _quote => switch (_subject) {
    QuoteShare(:final quote) => quote,
    _ => null,
  };
  Work? get _work => switch (_subject) {
    QuoteShare(:final work) => work,
    _ => null,
  };

  late final List<ShareField> _fields = switch (_subject) {
    QuoteShare(:final quote, :final work) => shareFieldsOf(quote, work),
    final QuotesShare many => shareFieldsOfMany(many.quotes, many.workOf),
    AnthologyShare() => const [],
  };
  late Set<String> _on = switch (_subject) {
    final QuotesShare many => many.defaultOn(_fields),
    _ => shareDefaults(_fields),
  };
  late ShareFormat _format = _subject.firstFormat;

  // an anthology's Markdown and EPUB are made by the server, once each
  // Each format is fetched and fails on its own: choosing EPUB while Markdown is still on its way must fetch
  // the EPUB too, and one format's refusal is not the plain text's to show.
  final _docs = <ShareFormat, ExportedFile>{};
  final _fetching = <ShareFormat>{};
  final _problems = <ShareFormat, String>{};
  String? get _problem => _problems[_format];
  Brightness? _look;
  ShareMaterial _material = ShareMaterial.manuscript;
  bool _tint = false;
  bool _backdrop = false;
  bool _swap = false;
  bool _signature = false;
  bool _characters = false;
  SharePeople _people = SharePeople.none;
  bool _asked = false;
  late final _text = TextEditingController(text: _build());
  bool _busy = false;

  // What the reader picked last time for the picture, kept on the phone (the web keeps the same three).
  String _pref(String bare) => PreferenceScope.instance.key(bare);

  static const _kTheme = PrefKeys.shareTheme;
  static const _kMaterial = PrefKeys.shareMaterial;
  static const _kTint = PrefKeys.shareTint;
  static const _kBackdrop = PrefKeys.shareBackdrop;
  static const _kSwap = PrefKeys.shareSwap;
  static const _kSignature = PrefKeys.shareSignature;
  static const _kFace = PrefKeys.shareFace;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final source = PeopleScope.of(context);
    if (source == null || !source.available) return;
    final quote = _quote;
    if (quote == null) return;
    source.forQuote(quote, _work).then((p) {
      if (mounted) setState(() => _people = p);
    });
  }

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final t = p.getString(_pref(_kTheme));
      if (!mounted) return;
      setState(() {
        if (t == 'light') _look = Brightness.light;
        if (t == 'dark') _look = Brightness.dark;
        _material = ShareMaterial.named(p.getString(_pref(_kMaterial)));
        _tint = p.getBool(_pref(_kTint)) ?? false;
        _backdrop = p.getBool(_pref(_kBackdrop)) ?? false;
        _swap = p.getBool(_pref(_kSwap)) ?? false;
        _signature = p.getBool(_pref(_kSignature)) ?? false;
        _characters = p.getString(_pref(_kFace)) == 'character';
      });
    } on Object {
      // nothing remembered: the defaults stand
    }
  }

  Future<void> _remember() async {
    final dark = (_look ?? Theme.of(context).brightness) == Brightness.dark;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_pref(_kTheme), dark ? 'dark' : 'light');
      await p.setString(_pref(_kMaterial), _material.name);
      await p.setBool(_pref(_kTint), _tint);
      await p.setBool(_pref(_kBackdrop), _backdrop);
      await p.setBool(_pref(_kSwap), _swap);
      await p.setBool(_pref(_kSignature), _signature);
      await p.setString(_pref(_kFace), _characters ? 'character' : 'actor');
    } on Object {
      // not remembered this time
    }
  }

  /// The parts offered for the chosen format. A whole work's plain text is laid out by chapter and honours only
  /// these four; a switch that changed nothing would be a lie.
  List<ShareField> get _shownFields {
    final s = _subject;
    if (s is QuotesShare && s.work != null && _format == ShareFormat.plain) {
      return [
        for (final f in _fields)
          if (const {
            'translation',
            'chapter',
            'location',
            'note',
          }.contains(f.id))
            f,
      ];
    }
    return _fields;
  }

  /// What the text box holds for the chosen format: what will be sent.
  String _build() {
    final f = _format == ShareFormat.picture ? ShareFormat.plain : _format;
    return switch (_subject) {
      QuoteShare(:final quote, :final work) => buildShareText(
        quote,
        work,
        _on,
        f,
      ),
      final QuotesShare many =>
        f == ShareFormat.markdown
            ? many.markdown
            : many.work != null && f == ShareFormat.plain
            // a whole work reads as the reading page lays it out: each chapter named once, then its quotes
            ? workShareText(
                many.work!,
                many.quotes,
                translations: _on.contains('translation'),
                notes: _on.contains('note'),
                chapters: _on.contains('chapter'),
                locations: _on.contains('location'),
              )
            : buildQuotesText(
                many.quotes,
                many.workOf,
                _on,
                f,
                heading: _heading(many.work),
              ),
      final AnthologyShare a =>
        f == ShareFormat.plain
            ? anthologyShareText(a.detail)
            : _docs[f] == null
            ? ''
            : utf8.decode(_docs[f]!.bytes, allowMalformed: true),
    };
  }

  /// A whole work is headed by its name and maker, once.
  static String _heading(Work? w) {
    if (w == null) return '';
    return w.creator.trim().isEmpty ? w.title : '${w.title} — ${w.creator}';
  }

  void _choose(ShareFormat f) {
    _rebuild(() => _format = f);
    final s = _subject;
    if (s is AnthologyShare &&
        (f == ShareFormat.markdown || f == ShareFormat.epub)) {
      _fetch(s, f);
    }
  }

  /// Asks the server for the anthology's file in [f]. The text box shows the Markdown; the EPUB is a file.
  Future<void> _fetch(AnthologyShare a, ShareFormat f) async {
    if (_docs.containsKey(f) || _fetching.contains(f)) return;
    setState(() {
      _fetching.add(f);
      _problems.remove(f);
    });
    try {
      final file = await a.service.export(
        a.detail.anthology.id,
        epub: f == ShareFormat.epub,
      );
      _docs[f] = file;
    } on AnthologyException catch (e) {
      _problems[f] = e.message;
    } on Object {
      _problems[f] = tx('app.share.the_file_could_not_be_made');
    }
    if (!mounted) return;
    setState(() {
      _fetching.remove(f);
      if (_format == f) _text.text = _build();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _rebuild(void Function() change) {
    setState(() {
      change();
      _text.text = _build();
    });
  }

  void _say(String message) {
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(content: Text(message)));
  }

  String get _fileName => '${_subject.fileStem}.png';

  Future<void> _shareText() async {
    final sender = ShareScope.of(context);
    try {
      await sender.text(_text.text, _subject.title);
    } on Object {
      if (mounted) _say(context.tr('app.share.the_quote_could_not_be_shared'));
    }
  }

  Future<void> _copy() async {
    try {
      await widget.copy(_text.text);
      if (mounted) _say(context.tr('app.share.copied'));
    } on Object {
      if (mounted) _say(context.tr('app.share.the_quote_could_not_be_copied'));
    }
  }

  /// The words as a file: Markdown ones are `.md`, the rest `.txt`.
  Future<void> _saveText() async {
    final md = _format == ShareFormat.markdown || _format == ShareFormat.reddit;
    final name = '${_subject.fileStem}.${md ? 'md' : 'txt'}';
    try {
      final saved = await widget.picker.save(
        name,
        Uint8List.fromList(utf8.encode(_text.text)),
      );
      if (mounted) {
        _say(
          saved
              ? context.tr('app.share.saved')
              : context.tr('app.library.nothing_was_saved'),
        );
      }
    } on Object {
      if (mounted) _say(context.tr('app.share.the_file_could_not_be_saved'));
    }
  }

  ExportedFile? get _book => _docs[ShareFormat.epub];

  Future<void> _shareBook() async {
    final book = _book;
    if (book == null) return;
    final sender = ShareScope.of(context);
    try {
      await sender.file(book.bytes, book.name);
    } on Object {
      if (mounted) _say(context.tr('app.share.the_file_could_not_be_shared'));
    }
  }

  Future<void> _saveBook() async {
    final book = _book;
    if (book == null) return;
    try {
      final saved = await widget.picker.save(book.name, book.bytes);
      if (mounted) {
        _say(
          saved
              ? context.tr('app.admin_backup.saved_name', {'name': book.name})
              : context.tr('app.library.nothing_was_saved'),
        );
      }
    } on Object {
      if (mounted) _say(context.tr('app.share.the_file_could_not_be_saved'));
    }
  }

  Future<Uint8List?> _picture() async {
    final png = await captureCard(_cardKey, width: shareWidth * shareScale);
    if (png == null && mounted) {
      _say(context.tr('app.share.the_picture_could_not_be_made'));
    }
    return png;
  }

  Future<void> _sharePicture() async {
    if (_busy) return;
    final sender = ShareScope.of(context);
    final quote = _quote;
    if (quote == null) return;
    setState(() => _busy = true);
    try {
      final png = await _picture();
      if (png == null) return;
      await sender.image(
        png,
        _fileName,
        buildShareText(quote, _work, _on, ShareFormat.plain),
      );
    } on Object {
      if (mounted) {
        _say(context.tr('app.share.the_picture_could_not_be_shared'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyPicture() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _picture();
      if (png == null) return;
      final ok = await widget.copyImage(png, _fileName);
      if (mounted) {
        _say(
          ok
              ? context.tr('app.share.picture_copied')
              : context.tr('app.share.the_picture_could_not_be_copied'),
        );
      }
    } on Object {
      if (mounted) {
        _say(context.tr('app.share.the_picture_could_not_be_copied'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePicture() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _picture();
      if (png == null) return;
      final saved = await widget.picker.save(_fileName, png);
      if (mounted) {
        _say(
          saved
              ? context.tr('app.share.saved')
              : context.tr('app.library.nothing_was_saved'),
        );
      }
    } on Object {
      if (mounted) _say(context.tr('app.share.the_picture_could_not_be_saved'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _screenWork {
    final w = _work;
    return w != null &&
        (w.kind == WorkKind.film ||
            w.kind == WorkKind.show ||
            w.kind == WorkKind.game);
  }

  /// Faces and the signature ride with the credit they belong to: switch the author (or the speaker, or the
  /// character) off and they go.
  bool get _creditOn =>
      _on.contains(_work == null || _screenWork ? 'speaker' : 'author');

  bool get _useCharacters =>
      _people.characterFaces.isNotEmpty &&
      (_characters || _people.faces.isEmpty);

  List<ShareFace> get _faces => !_creditOn
      ? const []
      : _useCharacters
      ? _people.characterFaces
      : _people.faces;

  /// A character signed nothing, so a character's face has no signature.
  ShareFace? get _signatureFace =>
      !_creditOn || _useCharacters ? null : _people.signature;

  /// Below this width the picture sits above its options; at or past it the picture stands beside them.
  static const double _wide = 720;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picture = _format == ShareFormat.picture;
    final book = _format == ShareFormat.epub;
    final look = _look ?? theme.brightness;
    final summary = _subject.summary.isEmpty
        ? ''
        : '${_subject.title} · ${_subject.summary}';
    return Scaffold(
      appBar: ShellAppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('common.action.share.label')),
            if (summary.isNotEmpty)
              Text(
                summary,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      // THE PICTURE IS THE FIRST THING ON SCREEN AND THE ACTIONS NEVER SCROLL AWAY (the share mockup): the formats are
      // one row, the body scrolls, and Share / Copy / Save are pinned under it.
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: EdgeFadeRow(
              children: [
                for (final f in _subject.formats)
                  ChoiceChip(
                    label: Text(context.tr(f.label)),
                    selected: _format == f,
                    onSelected: (_) => _choose(f),
                  ),
              ],
            ),
          ),
          Expanded(
            child: picture
                ? LayoutBuilder(
                    builder: (context, box) => box.maxWidth >= _wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 46,
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    8,
                                    12,
                                  ),
                                  children: [_stage(theme, look)],
                                ),
                              ),
                              Expanded(
                                flex: 54,
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    0,
                                    16,
                                    12,
                                  ),
                                  children: [_tune(theme, look)],
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            children: [
                              _stage(theme, look),
                              const SizedBox(height: 12),
                              _tune(theme, look),
                            ],
                          ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    children: book ? _bookBody(theme) : _textBody(theme),
                  ),
          ),
        ],
      ),
      // in the Scaffold's own slot so a message rises above the buttons instead of covering them
      bottomNavigationBar: _bar(context, picture: picture, book: book),
    );
  }

  /// The picture on a tinted stage, with what the file will be.
  Widget _stage(ThemeData theme, Brightness look) {
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              // Drawn at its own width and scaled to fit; the file is made from the unscaled picture.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RepaintBoundary(
                  key: _cardKey,
                  child: SharePicture(
                    quote: _quote!,
                    work: _work,
                    on: _on,
                    dark: look == Brightness.dark,
                    material: _material,
                    tint: _tint,
                    faces: _faces,
                    facesInMeta: _screenWork,
                    backdrop: _backdrop,
                    swap: _swap,
                    signature: _signature ? _signatureFace : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            context.tr('app.share.png_wide', {
              'n': (shareWidth * shareScale).round(),
            }),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  /// The picture's options: what it says, then look, material, faces and the toggles.
  Widget _tune(ThemeData theme, Brightness look) {
    Widget row(String label, Widget control) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: control,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row(
            context.tr('app.share.look'),
            SegmentedButton<Brightness>(
              segments: [
                ButtonSegment(
                  value: Brightness.light,
                  label: Text(context.tr('share.image.theme.light.label')),
                ),
                ButtonSegment(
                  value: Brightness.dark,
                  label: Text(context.tr('share.image.theme.dark.label')),
                ),
              ],
              selected: {look},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                setState(() => _look = s.single);
                _remember();
              },
            ),
          ),
          row(
            context.tr('app.share.material'),
            Builder(
              builder: (anchor) => OutlinedButton(
                key: const ValueKey('share-material'),
                onPressed: () async {
                  final v = await pickOne(
                    anchor,
                    title: context.tr('app.share.material'),
                    options: [for (final m in ShareMaterial.values) m.label],
                    current: _material.label,
                  );
                  if (v == null || v.isEmpty || !mounted) return;
                  setState(
                    () => _material = ShareMaterial.values.firstWhere(
                      (m) => m.label == v,
                    ),
                  );
                  _remember();
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_material.label),
                    const SizedBox(width: 8),
                    const Icon(Ti.chevronDown, size: 16),
                  ],
                ),
              ),
            ),
          ),
          if (_people.faces.isNotEmpty && _people.characterFaces.isNotEmpty)
            row(
              context.tr('share.image.facekind.info.title'),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(context.tr('common.field.actor.label')),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(context.tr('common.field.character.label')),
                  ),
                ],
                selected: {_characters},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  setState(() => _characters = s.single);
                  _remember();
                },
              ),
            ),
          if (_shownFields.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                context.tr('app.share.include'),
                style: theme.textTheme.labelLarge,
              ),
            ),
            _includeChips(),
          ],
          const Divider(height: 16),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (_faces.isNotEmpty) ...[
                  FilterChip(
                    label: Text(
                      context.tr('share.image.portrait.backdrop.label'),
                    ),
                    tooltip: context.tr(
                      'app.share.chip_a_small_round_photo_beside',
                    ),
                    selected: _backdrop,
                    onSelected: (v) {
                      setState(() => _backdrop = v);
                      _remember();
                    },
                  ),
                  FilterChip(
                    label: Text(context.tr('share.image.sides.swap.label')),
                    tooltip: context.tr('share.image.sides.info.body'),
                    selected: _swap,
                    onSelected: (v) {
                      setState(() => _swap = v);
                      _remember();
                    },
                  ),
                ],
                if (_signatureFace != null)
                  FilterChip(
                    label: Text(context.tr('common.field.signature.label')),
                    tooltip: context.tr(
                      'app.share.puts_the_credited_person_s_signature',
                    ),
                    selected: _signature,
                    onSelected: (v) {
                      setState(() => _signature = v);
                      _remember();
                    },
                  ),
                FilterChip(
                  label: Text(context.tr('share.image.colour.info.title')),
                  tooltip: context.tr('app.share.adds_the_quote_s_colour_to'),
                  selected: _tint,
                  onSelected: (v) {
                    setState(() => _tint = v);
                    _remember();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _includeChips() => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final f in _shownFields)
        FilterChip(
          label: Text(context.tr(f.label)),
          selected: _on.contains(f.id),
          onSelected: (v) => _rebuild(() {
            _on = {..._on};
            v ? _on.add(f.id) : _on.remove(f.id);
          }),
        ),
    ],
  );

  /// An anthology's EPUB: the file that was made, or what is wrong.
  List<Widget> _bookBody(ThemeData theme) => [
    if (_fetching.contains(_format))
      const Center(child: CircularProgressIndicator())
    else if (_problem != null)
      Text(context.tr(_problem!))
    else if (_book != null)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Ti.fileText),
        title: Text(_book!.name),
        subtitle: Text(
          context.tr('app.share.n_kb', {
            'n': (_book!.bytes.length / 1024).ceil(),
          }),
        ),
      ),
  ];

  /// The words that will be sent, with the parts that can be switched on and off.
  List<Widget> _textBody(ThemeData theme) {
    // Markdown of several quotes is Tippani's import file: it keeps everything, so there is nothing to switch
    final keepsAll = _subject is QuotesShare && _format == ShareFormat.markdown;
    return [
      if (keepsAll) ...[
        Text(context.tr('app.share.the_file_keeps_everything')),
        const SizedBox(height: 16),
      ] else if (_shownFields.isNotEmpty) ...[
        Text(
          context.tr('app.share.include'),
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        _includeChips(),
        const SizedBox(height: 16),
      ],
      if (_fetching.contains(_format))
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LinearProgressIndicator(),
        ),
      if (_problem != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(context.tr(_problem!)),
        ),
      TextField(
        textCapitalization: TextCapitalization.sentences,
        controller: _text,
        minLines: 8,
        maxLines: 18,
        decoration: InputDecoration(
          labelText: context.tr('app.share.the_text'),
          helperText: context.tr('app.share.you_can_edit_it_before_sending'),
          alignLabelWithHint: true,
        ),
      ),
    ];
  }

  /// Share, Copy and Save, pinned under the body. Nothing to send while the server's file is on its way, after it
  /// refused, or with the box emptied: an empty Share would send nothing and an empty Save would write an empty file
  /// and say it saved.
  Widget _bar(
    BuildContext context, {
    required bool picture,
    required bool book,
  }) {
    Widget bar(
      bool ready,
      VoidCallback share,
      VoidCallback? copy,
      VoidCallback save,
      String saveTip,
      String copyTip,
    ) => Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: ready ? share : null,
                  icon: const Icon(Ti.share2),
                  label: Text(context.tr('common.action.share.label')),
                ),
              ),
              if (copy != null) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: copyTip,
                  child: FilledButton.tonalIcon(
                    onPressed: ready ? copy : null,
                    icon: const Icon(Ti.copy),
                    label: Text(context.tr('common.action.copy.label')),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: saveTip,
                onPressed: ready ? save : null,
                icon: const Icon(Ti.deviceFloppy),
              ),
            ],
          ),
        ),
      ),
    );
    if (picture) {
      return bar(
        !_busy,
        _sharePicture,
        _copyPicture,
        _savePicture,
        context.tr('app.share.save_picture'),
        context.tr('app.share.copy_picture'),
      );
    }
    if (book) {
      return bar(
        _book != null,
        _shareBook,
        null,
        _saveBook,
        context.tr('common.action.save.label'),
        '',
      );
    }
    return ListenableBuilder(
      listenable: _text,
      builder: (context, _) => bar(
        !_fetching.contains(_format) && _text.text.trim().isNotEmpty,
        _shareText,
        _copy,
        _saveText,
        context.tr('common.action.save.label'),
        context.tr('common.action.copy.label'),
      ),
    );
  }
}
