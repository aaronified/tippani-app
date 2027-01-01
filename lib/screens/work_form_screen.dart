import 'package:flutter/material.dart';

import '../library/library_store.dart';
import '../api/server_call.dart';
import '../library/models.dart';
import '../library/series_put.dart';
import '../tools/work_edit_service.dart' show WorkEditScope;
import '../library/suggestions.dart';
import '../people/people_directory.dart';
import '../text/language_names.dart';
import '../text/partial_date.dart';
import '../widgets/date_field.dart';
import '../widgets/combo_field.dart';
import '../widgets/fitting_segments.dart';
import '../tools/work_lookup.dart';
import '../l10n/l10n.dart';
import '../widgets/form_keys.dart';
import '../widgets/outcome.dart';
import '../lookup/lookups.dart' show LookupProblem;
import '../lookup/notes.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import 'library_problem.dart';
import '../widgets/app_field.dart';

String workKindLabel(WorkKind k) => switch (k) {
  WorkKind.book => tx('vocab.kind.book.label'),
  WorkKind.film => tx('vocab.kind.movie.label'),
  WorkKind.show => tx('vocab.kind.show.label'),
  WorkKind.game => tx('vocab.kind.game.label'),
  WorkKind.other => tx('vocab.quote-kind.other.label'),
};

/// What the creator of a kind of work is called: whoever the reader would name.
String creatorLabel(WorkKind k) => switch (k) {
  WorkKind.book => tx('common.field.author.label'),
  WorkKind.film => tx('common.field.director.label'),
  WorkKind.show => tx('common.field.creator.label'),
  WorkKind.game => tx('common.field.studio.label'),
  WorkKind.other => tx('common.field.creator.label'),
};

/// Adds a work, or changes one. Pops the saved [Work].
class WorkFormScreen extends StatefulWidget {
  const WorkFormScreen({
    super.key,
    required this.store,
    this.work,
    this.lookup,
    this.initialKind = WorkKind.book,
    this.initialTitle,
    this.seriesName,
    this.seriesNumber,
  });

  /// The kind a new work starts as (a film when it is added from the Catalogue).
  final WorkKind initialKind;

  /// A title to start from, and a series the new book goes into when it is saved (ADR-0107).
  final String? initialTitle;
  final String? seriesName;
  final double? seriesNumber;

  final LibraryStore store;
  final Work? work;

  /// Finds details through the paired server; null (or not available) hides Look up details.
  final WorkLookup? lookup;

  @override
  State<WorkFormScreen> createState() => _WorkFormScreenState();
}

class _WorkFormScreenState extends State<WorkFormScreen> {
  late final _title = TextEditingController(
    text: widget.work?.title ?? widget.initialTitle,
  );
  late final _creator = TextEditingController(text: widget.work?.creator);
  late final _year = DateController(
    DateSpec.workDate,
    date:
        PartialDate.ofWork(
          widget.work?.year,
          widget.work?.monthDay ?? '',
        )?.stored ??
        '',
    circa: widget.work?.yearCirca ?? false,
  );

  /// The month and day a catalogue's match last put in the box: saved as they came, they are not the reader's own.
  (int, String)? _offered;

  /// The language by its name, as the work's page says it; [languageStored] turns it back into what is kept.
  late final _language = TextEditingController(
    text: languageName(widget.work?.language ?? ''),
  );
  String get _languageKept =>
      languageStored(_language.text, was: widget.work?.language ?? '');
  late WorkKind _kind = widget.work?.kind ?? widget.initialKind;
  late final _typed = Listenable.merge([_title, _creator, _year, _language]);

  /// A new work can be saved once it has a title; a work being edited, once something about it differs.
  bool get _savable {
    final w = widget.work;
    final title = _title.text.trim();
    if (title.isEmpty) return false;
    if (w == null) return true;
    if (_year.changed) return true;
    return title != w.title.trim() ||
        _creator.text.trim() != w.creator.trim() ||
        _languageKept != w.language.trim() ||
        _kind != w.kind;
  }

  String? _error;

  /// The [_error] a key typed on the keys screen would help with.
  String? _keyError;
  bool _saving = false;
  bool _looking = false;
  List<Work> _all = const [];

  @override
  void initState() {
    super.initState();
    widget.store.works().then((ws) {
      if (mounted) setState(() => _all = ws);
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _creator.dispose();
    _year.dispose();
    _language.dispose();
    super.dispose();
  }

  Future<void> _lookUp() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(
        () => _error = context.tr('app.work_form.type_a_title_to_look_up'),
      );
      return;
    }
    setState(() {
      _looking = true;
      _error = null;
    });
    List<WorkMatch> found = const [];
    try {
      found = await widget.lookup!.find(_kind, title, creator: _creator.text);
    } on ServerException catch (e) {
      if (mounted) {
        setState(() {
          _error = notFetchedWords(e);
          _keyError = e is LookupProblem && e.needsKey ? _error : null;
        });
      }
    }
    if (!mounted) return;
    setState(() => _looking = false);
    if (found.isEmpty) {
      if (_error == null) {
        setState(
          () => _error = context.tr('app.work_form.nothing_matched_that_title'),
        );
      }
      return;
    }
    final chosen = await showDialog<WorkMatch>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.tr('app.work_form.which_one')),
        children: [
          PhoneNote(
            widget.lookup,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
          ),
          for (final m in found.take(8))
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(m),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.title),
                subtitle: m.summary.isEmpty ? null : Text(m.summary),
              ),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    final filled = <String>[];
    void fill(TextEditingController field, String value, String name) {
      if (value.isEmpty || field.text.trim() == value) return;
      field.text = value;
      filled.add(name);
    }

    setState(() {
      fill(_title, chosen.title, context.tr('common.field.title.label'));
      fill(
        _creator,
        chosen.creator,
        context.tr(
          _kind == WorkKind.film || _kind == WorkKind.show
              ? 'common.field.director.label'
              : 'common.field.author.label',
        ),
      );
      final before = _year.date;
      final found = chosen.year;
      if (found != null && found != 0) {
        // in the same year the box's month and day stay, and ones the reader cleared are not filled again
        final held = _year.value;
        final kept = held != null && held.signedYear == found
            ? held.monthDay
            : '';
        final w = widget.work;
        final cleared = w != null && w.monthDayMine && w.year == found;
        final md = kept.isNotEmpty || cleared ? kept : chosen.monthDay;
        if (md != kept) _offered = (found, md);
        _year.put(PartialDate.ofWork(found, md, circa: _year.circa)!);
      }
      if (_year.date != before) {
        filled.add(context.tr('common.field.year.label'));
      }
    });
    sayOutcome(ScaffoldMessenger.of(context), fetchedWords(filled));
  }

  /// Whether the month and day being saved are now the reader's own: typed, changed or taken out by hand. Null keeps
  /// what is known.
  bool? _readers(int? year, String monthDay) {
    final was = widget.work?.monthDay ?? '';
    if (year == widget.work?.year && monthDay == was) return null;
    final offered = _offered;
    if (monthDay.isNotEmpty) return offered != (year, monthDay);
    final declined = offered != null && offered.$1 == year;
    return was.isNotEmpty || declined ? true : null;
  }

  static String _seriesNumber(double n) =>
      n == n.truncateToDouble() ? '${n.toInt()}' : '$n';

  Future<void> _save() async {
    if (!_year.check()) {
      setState(() => _error = _year.fault);
      return;
    }
    final read = !_year.changed ? null : PartialDate.read(_year.date);
    final year = !_year.changed ? widget.work?.year : read?.signedYear;
    final monthDay = !_year.changed ? null : read?.monthDay ?? '';
    setState(() {
      _saving = true;
      _error = null;
    });
    final draft = WorkDraft(
      title: _title.text,
      kind: _kind,
      creator: _creator.text,
      year: year,
      yearCirca: year != null && _year.isCirca,
      language: _languageKept,
      monthDay: monthDay,
      monthDayMine: monthDay == null ? null : _readers(year, monthDay),
    );
    try {
      final saved = widget.work == null
          ? await widget.store.addWork(draft)
          : await widget.store.updateWork(widget.work!.id, draft);
      final series = widget.seriesName;
      if (widget.work == null && series != null && mounted) {
        await putInSeries(
          widget.store,
          WorkEditScope.of(context),
          saved,
          series,
          widget.seriesNumber ?? 1,
        );
      }
      if (mounted) Navigator.of(context).pop(saved);
    } on LibraryException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = libraryProblem(context, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(
          context.tr(
            widget.work == null
                ? 'app.work_form.add_a_work'
                : 'app.work_form.edit_work',
          ),
        ),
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
              LookupProblemNote(
                message: _error!,
                needsKey: _error == _keyError,
                again: _lookUp,
              ),
              const SizedBox(height: 12),
            ],
            FittingSegments<WorkKind>(
              values: WorkKind.values,
              label: workKindLabel,
              selected: _kind,
              onChanged: (k) => setState(() => _kind = k),
            ),
            if (widget.work == null && widget.seriesName != null) ...[
              const SizedBox(height: 12),
              Text(
                context.tr('app.work_form.into_series', {
                  'series': widget.seriesName!,
                  'n': _seriesNumber(widget.seriesNumber ?? 1),
                }),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            AppTextField(
              controller: _title,
              textCapitalization: TextCapitalization.words,
              minLines: 1,
              maxLines: null,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              label: context.tr('common.field.title.label'),
            ),
            if (widget.lookup?.available == true) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _looking ? null : _lookUp,
                  icon: _looking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Ti.worldSearch),
                  label: Text(context.tr('app.work_form.look_up_details')),
                ),
              ),
            ],
            const SizedBox(height: 12),
            // the people the server holds for this kind of work, and the credits already in the library
            ComboField(
              controller: _creator,
              multi: true,
              labelText: creatorLabel(_kind),
              options: () => creditOptions(
                _kind,
                _all,
                PeopleDirectoryScope.of(context)?.names ?? (_) => const [],
              ),
            ),
            const SizedBox(height: 12),
            DateBox(
              controller: _year,
              label: context.tr('common.field.year.label'),
              action: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            ComboField(
              controller: _language,
              textCapitalization: TextCapitalization.none,
              labelText: context.tr('common.field.language.label'),
              helperText: context.tr(
                'app.work_form.what_it_is_written_or_spoken',
              ),
              options: () => languageNameOptions(_all),
            ),
          ],
        ),
      ),
    );
  }
}
