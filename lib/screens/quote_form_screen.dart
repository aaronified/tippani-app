import 'dart:convert';

import 'package:flutter/material.dart';

import '../theme/danger.dart';

import '../account/prefs_effects.dart';
import '../capture/page_adjuster.dart';
import '../capture/photo_source.dart';
import '../capture/text_recogniser.dart';
import '../capture/voice_listener.dart';
import '../anthologies/anthologies.dart';
import '../harness/harness.dart' show BackupPicker;
import '../sync/quote_attach.dart';
import '../api/api_client.dart';
import '../l10n/server_words.dart';
import '../library/kind_fields.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../library/suggestions.dart';
import '../people/people_directory.dart';
import '../text/language_names.dart';
import '../widgets/date_field.dart';
import '../widgets/combo_field.dart';
import '../widgets/field_edge_fade.dart';
import '../widgets/form_keys.dart';
import 'add_kind.dart';
import 'attach_quote_screen.dart';
import 'capture_screen.dart';
import 'library_problem.dart';
import 'voice_screen.dart';
import 'quote_menu.dart' show deleteQuoteQuestion;
import 'work_form_screen.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/icon_sizes.dart';
import '../theme/material_surface.dart';
import '../widgets/field_pair.dart';
import '../widgets/problem_note.dart';
import '../text/text_direction.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/app_field.dart';
import '../widgets/toggles.dart';
import '../widgets/app_chip.dart';
import '../widgets/dialogs.dart';
import '../widgets/outcome.dart';

/// The colour a quote's name stands for, drawn in the theme's own tone so it works in light and dark.
Color quoteColour(String name) {
  final own = PrefsEffects.current.colourHex(name);
  final parsed = own.length == 7 && own.startsWith('#')
      ? int.tryParse(own.substring(1), radix: 16)
      : null;
  if (parsed != null) return Color(0xFF000000 | parsed);
  return switch (name) {
    'green' => const Color(0xFF6BAA75),
    'blue' => const Color(0xFF5B8FD6),
    'pink' => const Color(0xFFD97BA6),
    'orange' => const Color(0xFFE59A4A),
    'purple' => const Color(0xFF9A7BD6),
    _ => const Color(0xFFE5C34A),
  };
}

/// What a colour is called: the name the reader gave it in Settings, or its own.
String quoteColourName(String token) {
  final own = PrefsEffects.current.colourName(token);
  return own.isNotEmpty ? own : builtInColourName(token);
}

/// The colour's own word, before any name the reader gave it.
String builtInColourName(String token) {
  // an account that never named a colour holds no name: the web's own word for the slot, never the stored token
  // ("yellow"), which is a key and not a word
  final slot = token == quoteColors.first ? 'unset' : token;
  final word = tx('vocab.category.$slot.label');
  return word == 'vocab.category.$slot.label' ? token : word;
}

/// Adds a quote, or changes one. Pops `true` when something was saved or deleted.
class QuoteFormScreen extends StatefulWidget {
  const QuoteFormScreen({
    super.key,
    required this.store,
    this.quote,
    this.workId,
    this.boardId,
    this.initialText = '',
    this.source = 'manual',
    this.photos,
    this.recogniser = const TesseractRecogniser(),
    this.listener,
    this.adjuster,
    this.adjustPage = true,
    this.kind,
    this.startWith,
    this.picker,
    this.anthologies,
  });

  /// What the work opened from "Attach to a work" needs. Without a [picker] the form does not offer it.
  final BackupPicker? picker;
  final AnthologyService? anthologies;

  /// Which kind of quote is being added, from the Add sheet: a book's lines choose among books, a film's among films,
  /// shows and games, and a standalone quote has no work. Null: any.
  final AddKind? kind;

  /// Something to start straight away: scanning a page, or listening for spoken words.
  final AddKind? startWith;

  /// Straightens and crops a scanned page; null uses the phone's own. A test passes a stand-in, or turns it off.
  final PageAdjuster? adjuster;
  final bool adjustPage;

  /// Where a scanned page's picture comes from, how its text is read, and what listens when the reader speaks.
  /// Null uses the phone's own; a test passes stand-ins.
  final PhotoSource? photos;
  final TextRecogniser recogniser;
  final VoiceListener? listener;

  final LibraryStore store;

  /// The quote being changed; null adds a new one.
  final Quote? quote;

  /// The work a new quote starts in (opened from a work's page).
  final int? workId;

  /// The board a new standalone quote starts on (opened from a board's page).
  final int? boardId;

  /// The words a new quote starts with (read from a photographed page).
  final String initialText;

  /// How a new quote was captured: "manual" or "ocr". A quote being changed keeps its own.
  final String source;

  @override
  State<QuoteFormScreen> createState() => _QuoteFormScreenState();
}

class _QuoteFormScreenState extends State<QuoteFormScreen> {
  late final _text = TextEditingController(
    text: widget.quote?.text ?? widget.initialText,
  );
  late final _translation = TextEditingController(
    text: widget.quote?.translation,
  );
  late final _speaker = TextEditingController(text: widget.quote?.speaker);
  late final _chapter = TextEditingController(text: widget.quote?.chapter);
  late final _location = TextEditingController(text: widget.quote?.location);
  late final _note = TextEditingController(text: widget.quote?.note);

  /// The language by its name, as the pages say it; [languageStored] turns it back into what is kept.
  late final _language = TextEditingController(
    text: languageName(widget.quote?.language ?? ''),
  );
  late final _tags = TextEditingController(text: widget.quote?.tags.join(', '));
  // A quote of no work holds every kind field, and its kind only decides which are drawn: change the kind by mistake
  // and nothing typed is lost.
  late final _kf0 = widget.quote?.kindFields ?? KindFields.none;
  late String _kind = _kf0.kind;
  late final _date = DateController(
    DateSpec.said,
    date: _kf0.occasionDate,
    circa: _kf0.occasionCirca,
  );
  late final _region = TextEditingController(text: _kf0.region);
  late final _recipient = TextEditingController(text: _kf0.recipient);
  late final _workTitle = TextEditingController(text: _kf0.workTitle);
  late final _locator = TextEditingController(text: _kf0.locator);
  late final _sourceAuthor = TextEditingController(text: _kf0.sourceAuthor);
  late int? _workId = widget.quote?.workId ?? widget.workId;
  late String _color = widget.quote?.color ?? 'yellow';
  late bool _favourite = widget.quote?.favorite ?? false;
  late String _source = widget.quote?.source ?? widget.source;
  List<Work> _works = const [];
  List<Board> _boards = const [];

  /// What the form offers to fill the boxes with: the cast of the chosen work, the chapters already used in it, and
  /// the tags the library already has.
  List<Quote> _inWork = const [];

  /// The quotes of every work in the chosen work's series (or of the work alone, with no series): who has spoken there.
  List<Quote> _inSeries = const [];
  List<String> _knownTags = const [];
  late int? _boardId = widget.quote?.boardId ?? widget.boardId;
  String? _error;
  bool _saving = false;

  /// What the form held as it opened, to tell whether a quote being changed differs from what is stored.
  late final String _opened;

  late final _typed = Listenable.merge([
    _text,
    _translation,
    _speaker,
    _chapter,
    _location,
    _note,
    _language,
    _tags,
    _date,
    _region,
    _recipient,
    _workTitle,
    _locator,
    _sourceAuthor,
  ]);

  /// There is something to save: a new quote once it has words, a quote being changed once it also differs from what
  /// is stored.
  bool get _savable =>
      _text.text.trim().isNotEmpty &&
      // a date that cannot be kept still counts as a change: Save then says what is wrong with it
      (widget.quote == null || _held() != _opened || _date.fault != null);

  /// What a save would write, as the store trims it.
  String _held() {
    final d = _draft();
    return jsonEncode([
      d.text.trim(),
      _workId,
      d.translation.trim(),
      d.language.trim(),
      d.speaker.trim(),
      d.chapter.trim(),
      d.location.trim(),
      d.note.trim(),
      d.color,
      d.favorite,
      [
        for (final t in d.tags)
          if (t.trim().isNotEmpty) t.trim(),
      ],
      d.boardId,
      d.kindFields?.toServer(),
    ]);
  }

  @override
  void initState() {
    super.initState();
    if (widget.kind == AddKind.loose) _workId = null;
    _opened = _held();
    _loadWorks();
    final go = widget.startWith;
    if (go != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (go == AddKind.scan) _scan();
        if (go == AddKind.voice) _speak();
      });
    }
  }

  /// A new line from a book, or from a film, show or game, belongs to a work: its form is the work's (who said it,
  /// chapter, page) and wants a work chosen. Only a quote from anywhere is standalone.
  bool get _fromWork =>
      widget.quote == null &&
      (widget.kind == AddKind.book || widget.kind == AddKind.screen);

  /// A quote of no work being changed. Its fields stay its own whatever "From" says: choosing a work there is the
  /// same move as "Attach to a work" (ADR-0165), which carries them over.
  bool get _standalone => widget.quote != null && widget.quote!.workId == null;

  bool get _moves => _standalone && _workId != null;

  /// Drawn and saved as a quote of no work.
  bool get _loose => (_workId == null || _moves) && !_fromWork;

  /// Who moves a standalone quote; null where it cannot be moved now (a paired server without the route, and a
  /// quote that server holds).
  QuoteAttach? _mover(BuildContext context) {
    final a = QuoteAttachScope.find(context) ?? QuoteAttach(widget.store);
    return a.available || widget.quote?.serverId == null ? a : null;
  }

  /// The works the box offers: those of the kind being added.
  List<Work> get _offered => switch (widget.kind) {
    AddKind.book => [
      for (final w in _works)
        if (w.kind == WorkKind.book || w.kind == WorkKind.other) w,
    ],
    AddKind.screen => [
      for (final w in _works)
        if (w.kind == WorkKind.film ||
            w.kind == WorkKind.show ||
            w.kind == WorkKind.game)
          w,
    ],
    AddKind.loose => const [],
    _ => _works,
  };

  @override
  void dispose() {
    for (final c in [
      _text,
      _translation,
      _speaker,
      _chapter,
      _location,
      _note,
      _language,
      _tags,
      _date,
      _region,
      _recipient,
      _workTitle,
      _locator,
      _sourceAuthor,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadWorks() async {
    final ws = await widget.store.works();
    // in the reader's order; a hidden board is not offered (unless the quote is already on it)
    final bs = await widget.store.boards()
      ..sort((x, y) {
        final p = (x.pos ?? 1 << 30).compareTo(y.pos ?? 1 << 30);
        return p != 0
            ? p
            : x.name.toLowerCase().compareTo(y.name.toLowerCase());
      });
    final tags = await widget.store.tags();
    if (mounted) {
      setState(() {
        _works = ws;
        _boards = bs;
        _knownTags = tags;
      });
    }
    await _loadWorkHints();
  }

  Future<void> _loadWorkHints() async {
    final id = _workId;
    final qs = id == null
        ? const <Quote>[]
        : await widget.store.quotes(workId: id);
    final scope = seriesOf(_works.where((w) => w.id == id).firstOrNull, _works);
    final inSeries = <Quote>[...qs];
    for (final w in scope) {
      if (w.id != id) {
        inSeries.addAll(await widget.store.quotes(workId: w.id));
      }
    }
    if (mounted) {
      setState(() {
        _inWork = qs;
        _inSeries = inSeries;
      });
    }
  }

  /// The characters (or, for a book, the speakers already used) the chosen work offers for Speaker.
  List<String> get _speakerHints {
    final w = _works.where((w) => w.id == _workId).firstOrNull;
    final seen = <String>{};
    final out = <String>[];
    void add(String s) {
      final n = s.trim();
      if (n.isNotEmpty && seen.add(n.toLowerCase())) out.add(n);
    }

    // the work's own cast first, then the cast of the rest of its series (Azkaban offers the Chamber's characters)
    for (final s in seriesOf(w, _works)) {
      for (final c in s.details.cast) {
        add(c.character);
      }
    }
    final dir = PeopleDirectoryScope.of(context);
    if (w == null) {
      for (final n in dir?.names('speaker') ?? const <String>[]) {
        add(n);
      }
    }
    for (final q in _inSeries) {
      for (final n in q.speaker.split(RegExp(r'\s*[,;&]\s*'))) {
        add(n);
      }
    }
    return out;
  }

  /// The chapters already used in the chosen work, in chapter order where they start with a number. A chapter is kept as
  /// one piece of text ("12. The Whale"), so choosing it by its name or by its number fills in both.
  List<String> get _chapterHints {
    final seen = <String>{};
    final out = [
      for (final q in _inWork)
        if (q.chapter.trim().isNotEmpty && seen.add(q.chapter.trim()))
          q.chapter.trim(),
    ];
    return sortChapters(out);
  }

  List<String> get _languageHints => languageNameOptions(_works);

  Future<void> _newWork() async {
    final w = await Navigator.of(context).push<Work>(
      MaterialPageRoute(builder: (_) => WorkFormScreen(store: widget.store)),
    );
    if (w == null) return;
    await _loadWorks();
    if (mounted) setState(() => _workId = w.id);
    await _loadWorkHints();
  }

  /// Puts [t] in the words: replacing them if they are empty, otherwise added after what is there, so a second
  /// page or a second thing said does not wipe the first.
  void _put(CapturedText t) {
    if (t.text.isEmpty) return;
    setState(() {
      _text.text = _text.text.trim().isEmpty
          ? t.text
          : '${_text.text.trimRight()}\n\n${t.text}';
      // a quote being changed keeps the way it was first captured
      // dictated text marks a new quote `voice` unless a page was scanned into it first (the camera wins: it is the
      // harder thing to do again)
      if (widget.quote == null) {
        if (t.source == 'ocr') {
          _source = 'ocr';
        } else if (t.source == 'voice' && _source != 'ocr') {
          _source = 'voice';
        }
      }
    });
  }

  Future<void> _scan() async {
    final t = await Navigator.of(context).push<CapturedText>(
      MaterialPageRoute(
        builder: (_) => CaptureScreen(
          photos: widget.photos,
          recogniser: widget.recogniser,
          adjuster: widget.adjuster,
          adjust: widget.adjustPage,
        ),
      ),
    );
    if (t != null) _put(t);
  }

  Future<void> _speak() async {
    final t = await Navigator.of(context).push<CapturedText>(
      MaterialPageRoute(builder: (_) => VoiceScreen(listener: widget.listener)),
    );
    if (t != null) _put(t);
  }

  KindFields _kindFields() => KindFields(
    kind: _kind,
    occasionDate: _date.date,
    occasionCirca: _date.date.isNotEmpty && _date.isCirca,
    region: _region.text.trim(),
    recipient: _recipient.text.trim(),
    workTitle: _workTitle.text.trim(),
    locator: _locator.text.trim(),
    sourceAuthor: _sourceAuthor.text.trim(),
  );

  QuoteDraft _draft() => QuoteDraft(
    kindFields: _loose ? _kindFields() : null,
    text: _text.text,
    workId: _moves ? null : _workId,
    translation: _translation.text,
    language: languageStored(_language.text, was: widget.quote?.language ?? ''),
    speaker: _speaker.text,
    chapter: _chapter.text,
    location: _location.text,
    note: _note.text,
    color: _color,
    favorite: _favourite,
    notedAt: widget.quote?.notedAt,
    source: _source,
    tags: _tags.text.split(','),
    boardId: _loose ? _boardId : null,
  );

  Future<void> _save() async {
    if (_fromWork && _workId == null) {
      setState(() => _error = context.tr('app.quote_form.choose_the_work'));
      return;
    }
    if (_loose && !_date.check()) {
      setState(() => _error = _date.fault);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_moves) return await _move();
      if (widget.quote == null) {
        await widget.store.addQuote(_draft());
      } else {
        await widget.store.updateQuote(widget.quote!.id, _draft());
      }
      if (mounted) Navigator.of(context).pop(true);
    } on LibraryException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = libraryProblem(context, e);
        });
      }
    }
  }

  /// Save with a work chosen in "From": what was typed is kept, then the quote is moved there.
  Future<void> _move() async {
    final mover = _mover(context);
    final work = _works.where((w) => w.id == _workId).firstOrNull;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    // the server turned out, after the work was chosen, to be unable to move it: what was typed is kept (the draft
    // of a move is a standalone quote's), and it is said that the work was not
    if (mover == null || work == null) {
      await widget.store.updateQuote(widget.quote!.id, _draft());
      sayOutcome(messenger, tx('app.quote_form.saved_but_not_moved'));
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    try {
      await widget.store.updateQuote(widget.quote!.id, _draft());
      final outcome = await mover.attach(widget.quote!, work);
      sayAttached(
        messenger,
        navigator,
        outcome,
        store: widget.store,
        picker: widget.picker,
        anthologies: widget.anthologies,
      );
      if (!mounted) return;
      if (outcome is AlreadyOnWork) {
        setState(() => _saving = false);
      } else {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = serverWords(e.detail);
      });
    }
  }

  /// Moves this standalone quote onto a work (ADR-0165), keeping what has been typed here first.
  Future<void> _attach(QuoteAttach attach) async {
    // words the form would not save are said here, not behind the panel
    if (_text.text.trim().isEmpty) return _save();
    if (!_date.check()) {
      setState(() => _error = _date.fault);
      return;
    }
    final moved = await attachQuote(
      context,
      attach: attach,
      store: widget.store,
      quote: widget.quote!,
      picker: widget.picker!,
      anthologies: widget.anthologies,
      before: () async {
        await widget.store.updateQuote(widget.quote!.id, _draft());
        return true;
      },
    );
    if (moved && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final sure = await confirmDialog(
      context,
      title: context.tr(deleteQuoteQuestion(widget.quote!)),
      body: context.tr('app.quote_form.it_is_removed_from_this_phone'),
      yes: context.tr('common.action.delete.label'),
      no: context.tr('app.anthologies.keep_it'),
      danger: true,
    );
    if (sure != true) return;
    await widget.store.deleteQuote(widget.quote!.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  /// The speaker, then the chapter and page, for a quote that belongs to a work.
  List<Widget> _workFieldWidgets(BuildContext context) => [
    // the speaker: the characters of this work and of the rest of its series, and who has spoken there before
    ComboField(
      controller: _speaker,
      multi: true,
      labelText: context.tr('common.field.speaker.label'),
      options: () => _speakerHints,
    ),
    const SizedBox(height: 12),
    FieldPair(
      startLabel: context.tr('app.quote_form.chapter'),
      endLabel: context.tr('app.quote_form.page_or_position'),
      start: ComboField(
        controller: _chapter,
        labelText: context.tr('app.quote_form.chapter'),
        textCapitalization: TextCapitalization.sentences,
        options: () => _chapterHints,
      ),
      end: AppTextField(
        controller: _location,
        textCapitalization: TextCapitalization.none,
        label: context.tr('app.quote_form.page_or_position'),
      ),
    ),
    const SizedBox(height: 12),
  ];

  /// A quote of its own: what kind of thing it is, then only the fields that kind asks for.
  List<Widget> _kindFieldWidgets(BuildContext context) {
    Widget box(
      TextEditingController c,
      String label, {
      TextCapitalization caps = TextCapitalization.sentences,
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppTextField(
        controller: c,
        textCapitalization: caps,
        minLines: 1,
        maxLines: null,
        keyboardType: keyboard ?? TextInputType.text,
        textInputAction: TextInputAction.next,
        label: label,
      ),
    );
    return [
      // the same field as From and Board above it: one kind of control, drawn one way (F-047)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppDropdown<String>(
          controlKey: const ValueKey('form-kind'),
          value: quoteKinds.contains(_kind) ? _kind : '',
          label: context.tr('app.detail.kind'),
          items: [
            for (final k in quoteKinds)
              DropdownMenuItem<String>(
                value: k,
                child: Text(context.tr(quoteKindToken(k))),
              ),
          ],
          onChanged: (k) => setState(() => _kind = k ?? ''),
        ),
      ),
      for (final f in fieldsOfKind(_kind))
        switch (f) {
          KindField.speaker => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ComboField(
              controller: _speaker,
              multi: true,
              labelText: context.tr('common.field.speaker.label'),
              options: () => _speakerHints,
            ),
          ),
          KindField.occasion => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ComboField(
              controller: _chapter,
              labelText: context.tr('common.field.occasion.label'),
              textCapitalization: TextCapitalization.sentences,
              options: () => _chapterHints,
            ),
          ),
          KindField.place => box(
            _location,
            context.tr('common.field.place.label'),
          ),
          KindField.region => box(
            _region,
            context.tr('common.field.region.label'),
          ),
          KindField.recipient => box(
            _recipient,
            context.tr('common.field.recipient.label'),
            caps: TextCapitalization.words,
          ),
          KindField.workTitle => box(
            _workTitle,
            context.tr('common.field.work-title.label'),
            caps: TextCapitalization.words,
          ),
          KindField.locator => box(
            _locator,
            context.tr('common.field.locator.label'),
            caps: TextCapitalization.none,
          ),
          KindField.sourceAuthor => box(
            _sourceAuthor,
            context.tr('common.field.source-author.label'),
            caps: TextCapitalization.words,
          ),
          KindField.when => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DateBox(
              controller: _date,
              label: context.tr('app.detail.date'),
              action: TextInputAction.next,
            ),
          ),
        },
    ];
  }

  /// How wide a colour's name may be in a chip on a row [row] wide. A chip measures its label's height before it has
  /// taken the swatch's room from the width, so a name that just fitted the row was given one line's height and its
  /// second line was cut off; held to this width, both measures agree.
  double _labelWidth(BuildContext context, double row) {
    final theme = Theme.of(context);
    final chip = theme.chipTheme;
    // the swatch's slot; with none set it is as wide as the label is tall, three lines at most
    final slot =
        chip.avatarBoxConstraints?.maxWidth ??
        3 * MediaQuery.textScalerOf(context).scale(20);
    // the label's own padding is 8 a side at most, the chip's 8 a side unless the theme says otherwise, and a hairline
    final taken = slot + 16 + (chip.padding?.horizontal ?? 16) + 2;
    return row > taken ? row - taken : row;
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.quote != null;
    final movable = !_standalone || _mover(context) != null;
    // where the quote cannot be moved no work is offered, and none is made to be chosen
    final choosable = movable ? _offered : const <Work>[];
    final attach =
        editing && widget.quote!.workId == null && widget.picker != null
        ? QuoteAttachScope.of(context)
        : null;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(
          editing
              ? context.tr('common.quote.edit.title')
              : context.tr('app.work.add_a_quote'),
        ),
        // the delete is at the foot of the form, as on the quote's own page: beside Save, a slip of the thumb lost a quote
        actions: [
          ListenableBuilder(
            listenable: _typed,
            builder: (context, _) => FormKeys(
              label: context.tr('common.action.save.label'),
              armed: !_saving && _savable,
              onSave: _saving || !_savable ? null : _save,
            ),
          ),
        ],
      ),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(context, const EdgeInsets.all(16)),
          children: [
            if (_error != null) ...[
              ProblemNote(message: _error!),
              const SizedBox(height: 12),
            ],
            TypedDirection(
              controller: _text,
              languageField: _language,
              builder: (context, direction) => FieldEdgeFade(
                child: AppTextField(
                  controller: _text,
                  textDirection: direction,
                  minLines: 3,
                  maxLines: 10,
                  textCapitalization: TextCapitalization.sentences,
                  label: context.tr('app.quote_form.the_words'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _scan,
                  icon: const Icon(Ti.scan),
                  label: Text(context.tr('app.capture.scan_a_page')),
                ),
                OutlinedButton.icon(
                  onPressed: _speak,
                  icon: const Icon(Ti.microphone),
                  label: Text(context.tr('app.quote_form.speak')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppDropdown<int?>(
              value: choosable.any((w) => w.id == _workId) ? _workId : null,
              label: context.tr('anthologies.fill.from.label'),
              items: [
                if (!_fromWork)
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(
                      context.tr('app.quote_form.no_work_a_standalone_quote'),
                    ),
                  ),
                for (final w in choosable)
                  DropdownMenuItem<int?>(
                    value: w.id,
                    child: Text(
                      w.creator.isEmpty
                          ? w.title
                          : context.tr('app.quote_form.title_creator', {
                              'title': w.title,
                              'creator': w.creator,
                            }),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) {
                setState(() => _workId = v);
                _loadWorkHints();
              },
            ),
            if (_moves)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(context.tr('quote.attach.note')),
              ),
            if (movable)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _newWork,
                  icon: const Icon(Ti.plus),
                  label: Text(context.tr('app.quote_form.new_work')),
                ),
              ),
            if (_loose && _boards.isNotEmpty) ...[
              AppDropdown<int?>(
                value: _boards.any((b) => b.id == _boardId) ? _boardId : null,
                label: context.tr('common.field.board.label'),
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(context.tr('app.bulk_bar.no_board')),
                  ),
                  for (final b in _boards.where(
                    (b) => !b.hidden || b.id == _boardId,
                  ))
                    DropdownMenuItem<int?>(value: b.id, child: Text(b.name)),
                ],
                onChanged: (v) => setState(() => _boardId = v),
              ),
              const SizedBox(height: 12),
            ],
            if (_loose)
              ..._kindFieldWidgets(context)
            else
              ..._workFieldWidgets(context),
            TypedDirection(
              controller: _translation,
              builder: (context, direction) => FieldEdgeFade(
                child: AppTextField(
                  controller: _translation,
                  textDirection: direction,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  label: context.tr('common.field.translation.label'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ComboField(
              controller: _language,
              labelText: context.tr('app.quote_form.language_of_the_words'),
              textCapitalization: TextCapitalization.none,
              options: () => _languageHints,
            ),
            const SizedBox(height: 12),
            TypedDirection(
              controller: _note,
              builder: (context, direction) => FieldEdgeFade(
                child: AppTextField(
                  controller: _note,
                  textDirection: direction,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  label: context.tr('identity.field.note'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ComboField(
              controller: _tags,
              multi: true,
              labelText: context.tr('common.field.tags.label'),
              helperText: context.tr('app.quote_form.separated_by_commas'),
              textCapitalization: TextCapitalization.none,
              options: () => _knownTags,
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('common.field.colour.label'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, box) {
                final widest = _labelWidth(context, box.maxWidth);
                return ChipWrap(
                  children: [
                    for (final c in quoteColors)
                      if (c == _color || !PrefsEffects.current.colourHidden(c))
                        AppChip.choice(
                          controlKey: ValueKey('colour-$c'),
                          // a long category name wraps (a chip's label is one unwrapped line by default) and, past three lines, ends in
                          // an ellipsis rather than mid-letter
                          label: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: widest),
                            child: Text(
                              quoteColourName(c),
                              softWrap: true,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // the chip's own check would dim the swatch it sits on (yellow reads as olive), so the swatch
                          // keeps its colour and carries the check itself
                          showCheckmark: false,
                          avatar: CircleAvatar(
                            backgroundColor: quoteColour(c),
                            child: _color == c
                                ? Icon(
                                    Ti.check,
                                    size: IconSizes.inline,
                                    color:
                                        ThemeData.estimateBrightnessForColor(
                                              quoteColour(c),
                                            ) ==
                                            Brightness.dark
                                        ? Colors.white
                                        : Colors.black,
                                  )
                                : null,
                          ),
                          selected: _color == c,
                          onSelected: (_) => setState(() => _color = c),
                        ),
                  ],
                );
              },
            ),
            AppSwitchRow(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('common.field.favourite.label')),
              value: _favourite,
              onChanged: (v) => setState(() => _favourite = v),
            ),
            if (editing) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (_workId == null && attach != null)
                    OutlinedButton.icon(
                      onPressed: () => _attach(attach),
                      icon: const Icon(Ti.arrowRight),
                      label: Text(context.tr('common.action.attach.label')),
                    ),
                  OutlinedButton.icon(
                    style: dangerOutlinedStyle(context),
                    onPressed: _delete,
                    icon: const Icon(Ti.trash),
                    label: Text(context.tr('app.quote.delete_this')),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
