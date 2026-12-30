/// "Which Bhagat Singh?" (ADR-0164): the reader's work that names them, everybody of that name with what the sources
/// have of each, "None of these", a link pasted by hand, and the tick and cross at the foot.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../detail/inline_edit.dart';
import '../l10n/l10n.dart';
import '../lookup/namesakes.dart' show PersonFamily, familyOf;
import '../lookup/people_doors.dart';
import '../people/choices.dart';
import '../people/people_service.dart';
import '../people/picture.dart';
import '../text/human_date.dart';
import '../theme/icon_sizes.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import '../widgets/app_field.dart';
import '../widgets/message_bar.dart';
import '../widgets/outcome.dart';
import '../widgets/page_foot.dart';
import '../widgets/problem_note.dart';
import '../widgets/toggles.dart';
import 'library_widgets.dart' show EmptyState;
import 'person_parts.dart' show NameDisc;
import 'role_name.dart';

/// Opens the chooser over what [load] gives, full screen, and says what was answered when it closes. Null where the
/// question was left waiting, or was no longer asked.
Future<ChoiceOutcome?> openChooser(
  BuildContext context, {
  required PeopleChoices choices,
  required String name,
  required Future<Choice?> Function() load,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final outcome = await Navigator.of(context, rootNavigator: true)
      .push<ChoiceOutcome>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) =>
              ChoosePersonScreen(choices: choices, name: name, load: load),
        ),
      );
  if (outcome != null) sayOutcome(messenger, choiceOutcomeWords(outcome));
  return outcome;
}

/// What a lookup's [asked] does on a screen: the chooser at once where the question waits, and where it was answered
/// "None of these", a line saying so with a way to open it again. [personId] is the record, for asking afresh.
Future<ChoiceOutcome?> showAsked(
  BuildContext context,
  PeopleChoices choices,
  ChoiceAsked asked, {
  required String name,
  int personId = 0,
  String kind = '',
  bool identified = false,
}) async {
  if (choices.queued(asked.key)) {
    sayOutcome(
      ScaffoldMessenger.of(context),
      choiceOutcomeWords(ChoiceOutcome.queued),
    );
    return null;
  }
  if (asked.ref.waiting) {
    return openChooser(
      context,
      choices: choices,
      name: name,
      load: () => choices.choice(asked.key),
    );
  }
  final messenger = ScaffoldMessenger.of(context);
  // the screen that asked may be gone when the reader presses, so the chooser is opened from the navigator's own
  // context, which outlives it
  final navigator = Navigator.of(context, rootNavigator: true);
  sayOutcome(
    messenger,
    context.tr('people.choice.answered-none'),
    action: SnackBarAction(
      label: context.tr('people.choice.reopen'),
      onPressed: () {
        if (!navigator.mounted) return;
        openChooser(
          navigator.context,
          choices: choices,
          name: name,
          load: () async {
            final q = await choices.choice(asked.key);
            // a "None of these" keeps nobody to offer once the phone has answered it: they are asked for again
            return q != null && q.options.isNotEmpty || !choices.canAskAgain
                ? q
                : choices.askAgain(
                    personId: personId,
                    name: name,
                    kind: kind,
                    identified: identified,
                  );
          },
        );
      },
    ),
  );
  return null;
}

/// A studio or a publisher is a company, and the words about it say so.
bool _company(String kind) => familyOf(kind) == PersonFamily.company;

String _year(String y) {
  final n = int.tryParse(y);
  return n == null ? y : yearText(n);
}

/// "1907 – 1931", "born 1965", "founded 1994".
String choiceYears(ChoiceOption o) {
  if (o.born.isNotEmpty && o.died.isNotEmpty) {
    return '${_year(o.born)} – ${_year(o.died)}';
  }
  if (o.born.isNotEmpty) {
    return tx('people.choice.born', {'year': _year(o.born)});
  }
  if (o.died.isNotEmpty) {
    return tx('people.choice.died', {'year': _year(o.died)});
  }
  return o.founded.isEmpty
      ? ''
      : tx('people.choice.founded', {'year': _year(o.founded)});
}

/// What a list of works is a list of: what its source lists, before what the role suggests, as on the website. IGDB
/// lists a publisher's games, TMDB a speaker's films.
String _listed(String kind, List<String> sources) {
  if (kind == 'studio' || sources.contains('igdb')) {
    return 'people.choice.works.games';
  }
  if (sources.contains('openlibrary')) return 'people.choice.works.books';
  final filmOrCompany =
      const {'actor', 'director', 'publisher', 'speaker'}.contains(kind) ||
      sources.contains('tmdb');
  return filmOrCompany
      ? 'people.choice.works.known'
      : 'people.choice.works.books';
}

/// The heading of the works listed under an option, saying how many there are where not all are listed.
String worksLabel(String kind, ChoiceOption o) {
  final label = tx(_listed(kind, o.sources));
  return o.worksTotal > o.works.length
      ? tx('people.choice.works.some', {
          'list': label,
          'n': o.works.length,
          'total': o.worksTotal,
        })
      : label;
}

/// What is chosen: an option's id, or "None of these".
const _noneChosen = 'none';

/// How many of the reader's own works show before the rest are asked for, as on the website.
const _worksShown = 3;

class ChoosePersonScreen extends StatefulWidget {
  const ChoosePersonScreen({
    super.key,
    required this.choices,
    required this.name,
    required this.load,
  });

  final PeopleChoices choices;

  /// The name asked about, known before the question has arrived.
  final String name;
  final Future<Choice?> Function() load;

  @override
  State<ChoosePersonScreen> createState() => _ChoosePersonScreenState();
}

class _ChoosePersonScreenState extends State<ChoosePersonScreen> {
  Choice? _choice;
  String? _problem;
  bool _loading = true;
  bool _answering = false;
  bool _titleCut = false;
  bool _answered = false;
  Object? _picked;
  bool _allWorks = false;
  final _link = TextEditingController();
  PeopleService? _service;
  bool _started = false;

  /// Whether the record already holds anything, and whether choosing takes the place of its facts.
  bool _hasDetails = false, _replaces = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _service = PeopleServiceScope.of(context);
    _load();
  }

  @override
  void dispose() {
    final c = _choice;
    if (c != null && !_answered) unawaited(widget.choices.left(c));
    _link.dispose();
    super.dispose();
  }

  /// What is already known of the person asked about: the server says it for its own questions; for this phone's, it
  /// is the server's record, else what this phone found.
  Future<void> _lookAtRecord(Choice c) async {
    if (!c.key.onPhone) {
      _hasDetails = c.filled;
      _replaces = c.replaces;
      return;
    }
    final s = _service;
    final kept = s is PersonLookups ? (s as PersonLookups).kept(c.name) : null;
    PersonDetail? record;
    if (c.personId > 0 && s != null && s.available) {
      try {
        record = await s.person(c.personId);
      } on ServerException {
        // unread, nothing is promised about it
      }
    }
    final held = record ?? kept?.asDetail();
    if (held == null) return;
    final facts =
        held.bio.isNotEmpty || held.born.isNotEmpty || held.died.isNotEmpty;
    final identified =
        held.sourceId.isNotEmpty || (kept != null && !kept.isEmpty);
    _hasDetails =
        facts ||
        identified ||
        held.image.isNotEmpty ||
        held.signature.isNotEmpty ||
        held.links.isNotEmpty;
    _replaces = identified && facts;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final c = await widget.load();
      if (c != null && mounted) await _lookAtRecord(c);
      // closed while the sources were being asked: nothing is left behind
      if (!mounted) {
        if (c != null) await widget.choices.left(c);
        return;
      }
      setState(() {
        _choice = c;
        _loading = false;
      });
    } on ServerException catch (e) {
      if (!mounted) return;
      setState(() {
        _problem = e.message;
        _loading = false;
      });
    }
  }

  ChoiceAnswer? get _answer {
    final link = _link.text.trim();
    if (link.isNotEmpty) return PastedLink(link);
    return switch (_picked) {
      _noneChosen => const NoneOfThese(),
      final int id => PickOption(id),
      _ => null,
    };
  }

  Future<void> _confirm() async {
    final c = _choice, a = _answer;
    if (c == null || a == null || _answering) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _answering = true);
    try {
      final said = await widget.choices.answer(c, a);
      _answered = true;
      if (mounted) {
        Navigator.of(context).pop(
          said == ChoiceOutcome.none && _hasDetails ? ChoiceOutcome.kept : said,
        );
      }
    } on ServerException catch (e) {
      if (!mounted) return;
      setState(() => _answering = false);
      sayOutcome(messenger, e.message);
    }
  }

  void _pick(Object? v) => setState(() {
    _picked = v;
    _link.clear();
  });

  @override
  Widget build(BuildContext context) {
    final c = _choice;
    final name = c?.name.isNotEmpty == true ? c!.name : widget.name;
    final title = context.tr('people.choice.title', {'name': name});
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(title),
        onTitleCut: (cut) {
          if (cut != _titleCut) setState(() => _titleCut = cut);
        },
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      context.tr('people.choice.asking'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            )
          : _problem != null
          ? ProblemState(
              cause: _problem!,
              onRetry: _load,
              retryLabel: context.tr('common.source.retry'),
            )
          : c == null
          ? EmptyState(icon: Ti.users, hint: context.tr('people.choice.gone'))
          // the tick and the cross stand above a message, such as why a link was refused
          : AboveTheMessage(
              child: Column(
                children: [
                  if (_answering) const LinearProgressIndicator(),
                  Expanded(child: _list(context, c, title)),
                  _foot(context),
                ],
              ),
            ),
    );
  }

  Widget _list(BuildContext context, Choice c, String title) {
    final theme = Theme.of(context);
    return RadioGroup<Object>(
      groupValue: _picked,
      onChanged: _pick,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, PageFoot.air),
        children: [
          // a name too long for the bar is said in full here
          if (_titleCut)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(title, style: theme.textTheme.headlineSmall),
            ),
          for (final w in _allWorks ? c.works : c.works.take(_worksShown))
            _WorkCard(w),
          if (!_allWorks && c.works.length > _worksShown)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => setState(() => _allWorks = true),
                child: Text(
                  context.tr('people.choice.works.all', {'n': c.works.length}),
                ),
              ),
            ),
          // nothing says whether the reader typed those, so it is said before the tick
          if (_replaces)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(context.tr('people.choice.replaces')),
            ),
          if (c.options.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                context.tr(
                  _company(c.kind)
                      ? 'people.choice.nobody-company'
                      : 'people.choice.nobody',
                ),
              ),
            ),
          for (final o in c.options)
            _Choosable(
              value: o.id,
              chosen: _picked == o.id,
              child: _OptionBody(option: o, kind: c.kind),
            ),
          _Choosable(
            value: _noneChosen,
            chosen: _picked == _noneChosen,
            child: Text(
              context.tr('people.choice.none'),
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (c.linkKinds.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              context.tr(
                _company(c.kind)
                    ? 'people.choice.link-company.label'
                    : 'people.choice.link.label',
              ),
              style: theme.textTheme.titleSmall,
            ),
            Text(
              context.tr('people.choice.link.hint', {
                'sources': linkSources(c.linkKinds),
              }),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            AppTextField(
              controller: _link,
              textCapitalization: TextCapitalization.none,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() => _picked = null),
            ),
          ],
        ],
      ),
    );
  }

  Widget _foot(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: EditKeys(
              label: _choice?.name ?? widget.name,
              saveTip: context.tr(
                _company(_choice?.kind ?? '')
                    ? 'people.choice.use-company.aria'
                    : 'people.choice.use.aria',
              ),
              discardTip: context.tr('app.choices.leave'),
              armed: _answer != null,
              count: 1,
              onSave: _confirm,
              onDiscard: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ),
    );
  }
}

/// A card of the chooser with a radio at its end.
class _Choosable extends StatelessWidget {
  const _Choosable({
    required this.value,
    required this.chosen,
    required this.child,
  });

  final Object value;
  final bool chosen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SurfaceCard(
        margin: EdgeInsets.zero,
        color: chosen ? scheme.secondaryContainer : null,
        child: ListTileTheme.merge(
          titleAlignment: ListTileTitleAlignment.top,
          child: AppRadioRow<Object>(
            value: value,
            title: child,
            trailing: true,
            contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          ),
        ),
      ),
    );
  }
}

/// One person: picture, names and years, signature, a few works and where it all came from; whatever there is.
class _OptionBody extends StatelessWidget {
  const _OptionBody({required this.option, required this.kind});

  final ChoiceOption option;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final o = option;
    final years = choiceYears(o);
    const size = 56.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: size,
              child: StoredPicture(
                name: o.image,
                width: size,
                height: size,
                circle: true,
                fallback: NameDisc(o.name, size: size),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.name, style: theme.textTheme.titleMedium),
                  if (years.isNotEmpty)
                    Text(years, style: theme.textTheme.bodyMedium),
                  if (o.about.isNotEmpty) Text(o.about, style: soft),
                ],
              ),
            ),
          ],
        ),
        if (o.signature.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              label: '${context.tr('common.field.signature.label')}: ${o.name}',
              image: true,
              // a signature is dark ink, so it lies on paper in either theme
              child: StoredPicture(
                name: o.signature,
                height: 44,
                fit: BoxFit.contain,
                tint: const Color(0xFF221C16),
                paper: const Color(0xFFFFFEF9),
              ),
            ),
          ),
        if (o.works.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(worksLabel(kind, o), style: soft),
          for (final w in o.works) Text(w, style: theme.textTheme.bodyMedium),
        ],
        if (o.sources.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            o.sources.map(sourceWords).join(' · '),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// The reader's own work that names the person asked about.
class _WorkCard extends StatelessWidget {
  const _WorkCard(this.work);

  final ChoiceWork work;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final w = work;
    final loose = w.kind == 'quote';
    final glyph = Container(
      width: 44,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(
        loose
            ? Ti.quote
            : w.kind == 'book'
            ? Ti.book2
            : Ti.movie,
        size: IconSizes.inline,
        color: scheme.onSurfaceVariant,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StoredPicture(
                name: w.cover,
                width: 44,
                height: 64,
                radius: 6,
                fallback: glyph,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('people.choice.in-library', {
                        'role': roleName(context, w.role),
                      }),
                      style: soft,
                    ),
                    Text(
                      w.title.isEmpty
                          ? context.tr('people.choice.work.loose')
                          : w.title,
                      style: theme.textTheme.titleSmall,
                    ),
                    if (w.quotes > 0)
                      Text(countWords('quote', w.quotes), style: soft),
                    if (w.quote.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '“${w.quote}”',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
