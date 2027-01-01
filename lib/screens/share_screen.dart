import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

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
import '../sync/fingerprint.dart' show realmOfQuote;
import '../share/share_people.dart';
import '../share/share_picture.dart';
import '../share/share_seen.dart';
import '../share/share_subject.dart';
import '../share/sharer.dart';
import 'quote_card.dart' show captureCard;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../detail/pickers.dart' show pickOne;
import '../widgets/chip_wrap.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/large_text.dart';
import '../widgets/fitting_segments.dart';
import '../theme/material_surface.dart';
import '../theme/elevation.dart';
import '../theme/icon_sizes.dart';
import '../text/text_direction.dart';
import '../widgets/message_bar.dart';
import '../widgets/app_field.dart';
import '../widgets/toggles.dart';
import '../widgets/app_chip.dart';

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
  TellShared? _tellShared;
  bool _told = false;
  late final _text = TextEditingController(text: _build());
  bool _busy = false;
  // the picture's height in the file, known once it has been laid out (its width is fixed)
  int? _pngHeight;

  /// A picture far taller than it is wide is shown folded, so its options are not pushed screens away; Show more
  /// unfolds it. The file is the whole picture either way.
  bool _wholePicture = false;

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
    _tellShared = ShareSeenScope.of(context);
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

  /// A quote shared is a quote seen, as in the web's share dialog: told once each time this screen is opened, on the
  /// first share, copy or save that went. Only for one quote the server has: several quotes and an anthology say
  /// nothing, and a quote not yet sent has no schedule there to lengthen.
  void _wentOut() {
    final tell = _tellShared;
    final quote = _quote;
    final id = quote?.serverId;
    if (_told || tell == null || quote == null || id == null) return;
    // without its work, a work's quote would be named in the standalone quotes' table
    if (quote.workId != null && _work == null) return;
    _told = true;
    unawaited(tell(entryKindOf(realmOfQuote(_work)), id));
  }

  Future<void> _shareText() async {
    final sender = ShareScope.of(context);
    try {
      if (await sender.text(_text.text, _subject.title)) _wentOut();
    } on Object {
      if (mounted) _say(context.tr('app.share.the_quote_could_not_be_shared'));
    }
  }

  Future<void> _copy() async {
    try {
      await widget.copy(_text.text);
      _wentOut();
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
      if (saved) _wentOut();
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
      final went = await sender.image(
        png,
        _fileName,
        buildShareText(quote, _work, _on, ShareFormat.plain),
      );
      if (went) _wentOut();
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
      if (ok) _wentOut();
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
      if (saved) _wentOut();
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

  /// What the header says under "Share": what is being sent, and where it is from.
  String _subline() {
    final s = _subject;
    if (s is QuoteShare) {
      final w = s.work;
      final from = w == null
          ? s.quote.speaker.trim()
          : _joined([w.title, w.creator.trim()].where((e) => e.isNotEmpty));
      final head = context.tr('common.field.quote.label');
      return from.isEmpty ? head : '$head · $from';
    }
    return s.summary.isEmpty ? '' : '${s.title} · ${s.summary}';
  }

  static String _joined(Iterable<String> names) => names.join(listComma(names));

  /// A chip of the share screen: the app's own pill, one of a set where [choice], else on or off.
  Widget _chip(
    String label,
    bool selected,
    ValueChanged<bool> onSelected, {
    String? tooltip,
    bool choice = false,
  }) => choice
      ? AppChip.choice(
          label: Text(label),
          selected: selected,
          onSelected: onSelected,
          tooltip: tooltip,
        )
      : AppChip.filter(
          label: Text(label),
          selected: selected,
          onSelected: onSelected,
          tooltip: tooltip,
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picture = _format == ShareFormat.picture;
    final book = _format == ShareFormat.epub;
    final look = _look ?? theme.brightness;
    final subline = _subline();
    return Scaffold(
      appBar: ShellAppBar(
        leading: IconButton(
          tooltip: context.tr('common.action.close.label'),
          icon: const Icon(Ti.x),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        titleSpacing: 0,
        // two lines in a bar one line high: set close, with air above and below that stays at any text size, so
        // neither line sits on the bar's edge (a title too tall for the bar is drawn smaller, air and all)
        title: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('common.action.share.label'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              if (subline.isNotEmpty)
                Text(
                  subline,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
      // THE PICTURE IS THE FIRST THING ON SCREEN AND THE ACTIONS NEVER SCROLL AWAY (the share mockup): the formats are
      // one row, the body scrolls, and Share / Copy / Save are pinned under it.
      body: AboveTheMessage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // the page's margin scrolls away inside the row, so no chip's shadow is cut at it
            EdgeFadeRow(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in _subject.formats)
                  _chip(
                    context.tr(f.label),
                    _format == f,
                    (_) => _choose(f),
                    choice: true,
                  ),
              ],
            ),
            Expanded(
              child: picture
                  ? LayoutBuilder(
                      builder: (context, box) => box.maxWidth >= _wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  flex: 46,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      8,
                                      12,
                                    ),
                                    child: _stage(theme, look, fill: true),
                                  ),
                                ),
                                Expanded(
                                  flex: 54,
                                  child: _faded(
                                    SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        0,
                                        16,
                                        12,
                                      ),
                                      child: _tune(theme, look),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          // Picture and options are packed one under the other and scroll together, so a small quote
                          // leaves no empty screen between them; the actions stay pinned below.
                          : _faded(
                              SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  children: [
                                    _stage(theme, look, fill: false),
                                    const SizedBox(height: 12),
                                    _tune(theme, look),
                                  ],
                                ),
                              ),
                            ),
                    )
                  : _faded(
                      ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        children: book ? _bookBody(theme) : _textBody(theme),
                      ),
                    ),
            ),
          ],
        ),
      ),
      // in the Scaffold's own slot so a message rises above the buttons instead of covering them
      bottomNavigationBar: _bar(context, picture: picture, book: book),
    );
  }

  /// A part that scrolls above the pinned actions fades where it has more, rather than ending on a cut line.
  Widget _faded(Widget scroller) =>
      VerticalEdgeFade(share: 0.04, child: scroller);

  /// The picture on a tinted stage, with what the file will be. [fill]: the stage takes the height it is given
  /// (the wide layout); otherwise it is as tall as its picture.
  Widget _stage(ThemeData theme, Brightness look, {required bool fill}) {
    final scheme = theme.colorScheme;
    // the file's height is the picture's, which is only known once it has been laid out
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _cardKey.currentContext?.findRenderObject();
      if (!mounted || box is! RenderBox || !box.hasSize) return;
      final h = (box.size.height * shareScale).round();
      if (h != _pngHeight) setState(() => _pngHeight = h);
    });
    final w = (shareWidth * shareScale).round();
    final h = _pngHeight;
    // past two of its widths a picture is mostly words most apps will shrink out of reading; one under the other, it
    // would also push the picture's options screens down
    final tall = !fill && h != null && h > w * 2;
    final folded = tall && !_wholePicture;
    Widget picture = ConstrainedBox(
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
    );
    if (folded) {
      final whole = picture;
      // the top of the picture, about as tall as it is wide, fading into the stage; laid out whole underneath, so
      // its height and the file stay the whole picture's
      picture = LayoutBuilder(
        builder: (context, box) {
          final shown = (box.maxWidth < 560 ? box.maxWidth : 560.0) * 1.3;
          return SizedBox(
            height: shown,
            child: Stack(
              children: [
                ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    maxHeight: double.infinity,
                    child: whole,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: shown * 0.25,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            scheme.surfaceContainerHighest.withValues(alpha: 0),
                            scheme.surfaceContainerHighest,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }
    final stage = Container(
      width: double.infinity,
      constraints: fill ? const BoxConstraints(minHeight: 220) : null,
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: fill ? 20 : 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(child: picture),
    );
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Column(
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fill) Expanded(child: stage) else stage,
        if (tall)
          Align(
            child: TextButton(
              onPressed: () => setState(() => _wholePicture = !_wholePicture),
              child: Text(
                context.tr(
                  _wholePicture
                      ? 'common.action.show-less.label'
                      : 'context.more',
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            h == null
                ? context.tr('app.share.png_wide', {'n': w})
                : context.tr('app.share.png_size', {'w': w, 'h': h}),
            textAlign: TextAlign.center,
            style: quiet,
          ),
        ),
        if (tall)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              context.tr('app.share.tall_picture'),
              textAlign: TextAlign.center,
              style: quiet,
            ),
          ),
      ],
    );
  }

  /// The picture's options: look, material, faces and the toggles (the share mockup). What the picture says is
  /// chosen under Include on the words formats, which share the same parts.
  Widget _tune(ThemeData theme, Brightness look) {
    final scheme = theme.colorScheme;
    final line = BorderSide(color: scheme.outlineVariant);
    // at large text a word outgrows the column beside the choice, so the label stands over it (ADR-0147)
    final large = isLargeText(context);
    Widget row(String label, Widget control) {
      final name = Text(
        label,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 13,
          color: scheme.onSurfaceVariant,
        ),
      );
      final choice = Align(
        alignment: AlignmentDirectional.centerEnd,
        child: control,
      );
      return Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: large ? const EdgeInsets.symmetric(vertical: 8) : null,
        decoration: BoxDecoration(border: Border(bottom: line)),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [name, const SizedBox(height: 4), choice],
              )
            : Row(
                children: [
                  SizedBox(width: 76, child: name),
                  Expanded(child: choice),
                ],
              ),
      );
    }

    ButtonStyle seg() => SegmentedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      side: line,
      foregroundColor: scheme.onSurface,
      selectedForegroundColor: scheme.onSecondaryContainer,
      selectedBackgroundColor: scheme.secondaryContainer,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        boxShadow: Elevation.boxShadowsOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row(
            context.tr('app.share.look'),
            FittingSegments<Brightness>(
              buttonStyle: seg(),
              values: const [Brightness.light, Brightness.dark],
              label: (v) => context.tr(
                v == Brightness.light
                    ? 'share.image.theme.light.label'
                    : 'share.image.theme.dark.label',
              ),
              selected: look,
              onChanged: (v) {
                setState(() => _look = v);
                _remember();
              },
            ),
          ),
          row(
            context.tr('app.share.material'),
            Builder(
              builder: (anchor) => OutlinedButton(
                key: const ValueKey('share-material'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: scheme.surface,
                  foregroundColor: scheme.onSurface,
                  side: line,
                  minimumSize: const Size(150, 36),
                  padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () async {
                  final v = await pickOne(
                    anchor,
                    title: context.tr('app.share.material'),
                    options: [
                      for (final m in ShareMaterial.values) context.tr(m.label),
                    ],
                    current: context.tr(_material.label),
                  );
                  if (v == null || v.isEmpty || !mounted) return;
                  setState(
                    () => _material = ShareMaterial.values.firstWhere(
                      (m) => context.tr(m.label) == v,
                    ),
                  );
                  _remember();
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 96),
                      child: Text(context.tr(_material.label)),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Ti.chevronDown, size: 16),
                  ],
                ),
              ),
            ),
          ),
          if (_people.faces.isNotEmpty && _people.characterFaces.isNotEmpty)
            row(
              context.tr('app.share.faces'),
              FittingSegments<bool>(
                buttonStyle: seg(),
                values: const [false, true],
                label: (v) => context.tr(
                  v
                      ? 'common.field.character.label'
                      : 'common.field.actor.label',
                ),
                selected: _characters,
                onChanged: (v) {
                  setState(() => _characters = v);
                  _remember();
                },
              ),
            ),
          if (_shownFields.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(border: Border(bottom: line)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('app.share.include'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _includeChips(),
                ],
              ),
            ),
          if (_faces.isNotEmpty || _signatureFace != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(border: Border(bottom: line)),
              child: ChipWrap(
                children: [
                  if (_faces.isNotEmpty) ...[
                    _chip(
                      context.tr('app.share.portrait_backdrop'),
                      _backdrop,
                      (v) {
                        setState(() => _backdrop = v);
                        _remember();
                      },
                      tooltip: context.tr(
                        'app.share.chip_a_small_round_photo_beside',
                      ),
                    ),
                    _chip(context.tr('app.share.swap_sides'), _swap, (v) {
                      setState(() => _swap = v);
                      _remember();
                    }, tooltip: context.tr('share.image.sides.info.body')),
                  ],
                  if (_signatureFace != null)
                    _chip(
                      context.tr('common.field.signature.label'),
                      _signature,
                      (v) {
                        setState(() => _signature = v);
                        _remember();
                      },
                      tooltip: context.tr(
                        'app.share.puts_the_credited_person_s_signature',
                      ),
                    ),
                ],
              ),
            ),
          // a switch says on or off by itself, with what it does under its name
          Material(
            type: MaterialType.transparency,
            child: AppSwitchRow(
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.tr('share.image.colour.info.title'),
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
              ),
              subtitle: Text(
                context.tr('app.share.adds_the_quote_s_colour_to'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              value: _tint,
              onChanged: (v) {
                setState(() => _tint = v);
                _remember();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _includeChips() => ChipWrap(
    children: [
      for (final f in _shownFields)
        _chip(
          context.tr(f.label),
          _on.contains(f.id),
          (v) => _rebuild(() {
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

  /// What a words format is, in a line, and a sample of its marks (the share mockup); null where there is none.
  (String, String)? _words(ShareFormat f) => switch (f) {
    ShareFormat.plain => (
      context.tr('app.share.what_plain'),
      context.tr('app.share.marks_plain'),
    ),
    ShareFormat.markdown => (
      context.tr('app.share.what_markdown'),
      context.tr('app.share.marks_markdown'),
    ),
    ShareFormat.whatsapp => (
      context.tr('app.share.what_whatsapp'),
      context.tr('app.share.marks_whatsapp'),
    ),
    ShareFormat.reddit => (
      context.tr('app.share.what_reddit'),
      context.tr('app.share.marks_reddit'),
    ),
    _ => null,
  };

  /// One quote's words: what the format is, the editable text, and a sample of its marks.
  Widget _wordsCard(ThemeData theme) {
    final scheme = theme.colorScheme;
    final (what, marks) = _words(_format)!;
    final muted = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        boxShadow: Elevation.boxShadowsOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(what, style: muted),
          const SizedBox(height: 8),
          AppTextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _text,
            minLines: 8,
            maxLines: 18,
            look: AppFieldLook.underline,
            contentPadding: const EdgeInsets.only(top: 2, bottom: 6),
            style: theme.textTheme.bodyLarge?.copyWith(
              fontFamily: 'SourceSerif4',
              fontSize: 15,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(marks, style: muted.copyWith(fontFamily: 'monospace')),
        ],
      ),
    );
  }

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
      if (_subject is QuoteShare && _words(_format) != null)
        _wordsCard(theme)
      else
        AppTextField(
          textCapitalization: TextCapitalization.sentences,
          controller: _text,
          minLines: 8,
          maxLines: 18,
          label: context.tr('app.share.the_text'),
          helper: context.tr('app.share.you_can_edit_it_before_sending'),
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
      String copyTip,
    ) {
      final labelStyle = Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600);
      final size = ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
        textStyle: WidgetStatePropertyAll(labelStyle),
      );
      // one of the app's bars, as the floating tabs and the mini player are (ADR-0130)
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: FloatingControl(
            key: const ValueKey('share-actions'),
            radius: TopBarUnit.radius,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: LayoutBuilder(
                builder: (context, box) {
                  final shareLabel = context.tr('common.action.share.label');
                  final copyLabel = context.tr('common.action.copy.label');
                  final saveLabel = context.tr('common.action.save.label');
                  // Copy and Save keep their words while all three buttons fit with theirs whole; past that they
                  // are their glyphs, named by a tooltip, and where even that leaves Share too little room it takes a
                  // row of its own, so it is never broken into "Shar / e"
                  final scaler = MediaQuery.textScalerOf(context);
                  double needs(String label) {
                    final painter = TextPainter(
                      text: TextSpan(text: label, style: labelStyle),
                      textDirection: Directionality.of(context),
                      textScaler: scaler,
                      maxLines: 1,
                    )..layout();
                    final w = painter.width;
                    painter.dispose();
                    // the padding, the gap and the glyph, which grows with the text (ADR-0127)
                    return w + 32 + 8 + scaler.scale(IconSizes.dense);
                  }

                  final all = [
                    shareLabel,
                    if (copy != null) copyLabel,
                    saveLabel,
                  ];
                  final worded =
                      all.map(needs).fold(0.0, (a, b) => a + b) +
                          8 * (all.length - 1) <=
                      box.maxWidth;
                  Widget side(
                    IconData icon,
                    String label,
                    VoidCallback? onPressed, {
                    bool named = true,
                  }) => worded
                      ? FilledButton.tonalIcon(
                          style: size,
                          onPressed: onPressed,
                          icon: Icon(icon),
                          label: Text(label),
                        )
                      : IconButton.filledTonal(
                          // Copy is named by the tooltip around it
                          tooltip: named ? label : null,
                          onPressed: onPressed,
                          icon: Icon(icon),
                        );
                  final primary = FilledButton.icon(
                    style: size,
                    onPressed: ready ? share : null,
                    icon: const Icon(Ti.share2),
                    label: Text(shareLabel),
                  );
                  final others = [
                    if (copy != null)
                      Tooltip(
                        message: copyTip,
                        child: side(
                          Ti.copy,
                          copyLabel,
                          ready ? copy : null,
                          named: false,
                        ),
                      ),
                    side(Ti.deviceFloppy, saveLabel, ready ? save : null),
                  ];
                  // a glyph button: its glyph and padding, never under a finger's 48
                  final glyph = math.max(
                    48.0,
                    scaler.scale(IconSizes.standard) + 16,
                  );
                  final oneRow =
                      worded ||
                      needs(shareLabel) + others.length * (glyph + 8) <=
                          box.maxWidth;
                  if (!oneRow) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        primary,
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 8,
                          children: others,
                        ),
                      ],
                    );
                  }
                  return Row(
                    spacing: 8,
                    children: [
                      Expanded(child: primary),
                      ...others,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
    }

    if (picture) {
      return bar(
        !_busy,
        _sharePicture,
        _copyPicture,
        _savePicture,
        context.tr('app.share.copy_picture'),
      );
    }
    if (book) {
      return bar(_book != null, _shareBook, null, _saveBook, '');
    }
    return ListenableBuilder(
      listenable: _text,
      builder: (context, _) => bar(
        !_fetching.contains(_format) && _text.text.trim().isNotEmpty,
        _shareText,
        _copy,
        _saveText,
        context.tr('common.action.copy.label'),
      ),
    );
  }
}
