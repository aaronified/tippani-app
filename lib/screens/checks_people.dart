/// The People tab of Import and checks (ADR-0164): the names several people share, waiting for the reader to say which.
library;

import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../people/choices.dart';
import '../theme/tabler.dart';
import '../widgets/large_text.dart';
import '../widgets/page_foot.dart';
import '../widgets/problem_note.dart';
import '../widgets/row_card.dart';
import 'choose_person_screen.dart';
import 'library_widgets.dart' show EmptyState;
import 'person_parts.dart' show NameDisc;
import 'role_name.dart';

class PeopleTab extends StatefulWidget {
  const PeopleTab({super.key, required this.choices});

  final PeopleChoices choices;

  @override
  State<PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<PeopleTab> {
  List<ChoiceRow>? _rows;
  String? _problem;
  int _read = 0;

  @override
  void initState() {
    super.initState();
    widget.choices.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.choices.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final read = ++_read;
    try {
      final rows = await widget.choices.waiting();
      if (!mounted || read != _read) return;
      setState(() {
        _rows = rows;
        _problem = null;
      });
    } on ServerException catch (e) {
      if (mounted && read == _read) setState(() => _problem = e.message);
    }
  }

  Future<void> _open(ChoiceRow r) async {
    final said = await openChooser(
      context,
      choices: widget.choices,
      name: r.name,
      load: () => widget.choices.choice(r.key),
    );
    if (!mounted) return;
    // an answered row goes at once, whether or not the list can be read again
    if (said != null) {
      setState(
        () => _rows = [
          for (final x in _rows ?? const <ChoiceRow>[])
            if (x.key != r.key) x,
        ],
      );
    }
    await _load();
  }

  Future<void> _refresh() {
    setState(() => _problem = null);
    return _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) {
      final problem = _problem;
      return problem == null
          ? const Center(child: CircularProgressIndicator())
          : ProblemState(
              cause: problem,
              onRetry: _refresh,
              retryLabel: context.tr('common.source.retry'),
            );
    }
    if (rows.isEmpty) {
      return EmptyState(
        icon: Ti.users,
        hint: context.tr('checks.people.empty'),
        foot: PageFoot.of(context),
      );
    }
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final size = MediaQuery.textScalerOf(context).scale(44);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: EdgeInsets.only(top: 12, bottom: PageFoot.of(context)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              RowCard.edge,
              0,
              RowCard.edge,
              8,
            ),
            child: Text(context.tr('checks.people.intro'), style: soft),
          ),
          for (final r in rows)
            RowCard(key: ValueKey(r.key), child: _row(context, r, size, soft)),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, ChoiceRow r, double size, TextStyle? soft) {
    final work = r.work;
    final role = roleName(context, work?.role ?? r.kind);
    final title = work == null
        ? ''
        : work.title.isEmpty
        ? context.tr('people.choice.work.loose')
        : work.title;
    final possible = context.tr('checks.people.possible', {'n': r.options});
    final painter = TextPainter(
      text: TextSpan(text: possible, style: soft),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final endWidth = painter.width;
    painter.dispose();
    final what = Text(title.isEmpty ? role : '$role · $title');
    // at large text the count goes under the words: at the end it leaves the name a column a few letters wide
    final under = isLargeText(context);
    return NamedTile(
      name: r.name,
      picture: NameDisc(r.name, size: size),
      pictureWidth: size,
      subtitle: under
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                what,
                Text(possible, style: soft),
              ],
            )
          : what,
      end: under ? null : Text(possible, style: soft),
      endWidth: under ? null : endWidth,
      onTap: () => _open(r),
    );
  }
}
