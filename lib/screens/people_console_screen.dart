import 'package:flutter/material.dart';

import '../widgets/message_bar.dart';
import '../detail/detail_frame.dart';

import '../api/cached_read.dart';
import '../api/server_call.dart';
import '../library/quote_chips.dart';
import '../people/choices.dart';
import '../people/people_console.dart';
import '../widgets/outcome.dart';
import '../people/people_directory.dart';
import '../people/picture.dart';
import 'people_console_actions.dart';
import 'person_screen.dart';
import 'role_name.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/page_foot.dart';
import '../widgets/bar_search.dart';
import '../widgets/row_card.dart';
import '../widgets/sharing_tabs.dart';
import '../widgets/app_chip.dart';
import '../widgets/dialogs.dart';
import '../widgets/problem_note.dart';
import 'library_widgets.dart';

/// Every person and character the server keeps: search them, see which have no photo, open one, rename its
/// spellings, merge two that are the same, remove one, make a character, and ask the server to fetch the photos
/// that are missing. Press and hold to choose several.
class PeopleConsoleScreen extends StatefulWidget {
  const PeopleConsoleScreen({
    super.key,
    required this.console,
    required this.onFilter,
    this.start = 0,
  });

  final PeopleConsole console;

  /// Pressing "Show their quotes" on a page: the caller filters the library by the name.
  final ValueChanged<ChipFilter> onFilter;

  /// 0 opens People, 1 opens Characters.
  final int start;

  @override
  State<PeopleConsoleScreen> createState() => _PeopleConsoleScreenState();
}

enum _Show { all, noPhoto, noLinks }

class _PeopleConsoleScreenState extends State<PeopleConsoleScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.start,
  );
  List<PersonRecord>? _people;
  List<CharacterRecord>? _characters;
  Orphans _orphans = const Orphans();
  String? _problem;
  String _query = '';
  _Show _show = _Show.all;
  String _kind = '';
  final _picked = <int>{};

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_tabs.indexIsChanging) return;
      setState(() {
        _picked.clear();
        _show = _Show.all;
        _kind = '';
      });
    });
    _read();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  bool get _onCharacters => _tabs.index == 1;

  /// After a write here: the faces and chips elsewhere in the app read the same people, so they are told too.
  Future<void> _changed() async {
    await PeopleDirectoryScope.of(context)?.refresh();
    if (!mounted) return;
    setState(_picked.clear);
    await _read(live: true);
  }

  final _reads = CachedRead();

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032). [live] is the read
  /// that follows a change here, which never answers from the phone, so the old name cannot come back.
  Future<void> _read({bool live = false}) =>
      _reads.run<({List<PersonRecord> p, List<CharacterRecord> c, Orphans o})>(
        load: () async {
          final p = await widget.console.people();
          final c = await widget.console.characters();
          var o = const Orphans();
          try {
            o = await widget.console.orphans();
          } on ServerException {
            // the tidy-up count is a nicety
          }
          return (p: p, c: c, o: o);
        },
        alive: () => mounted,
        haveCopy: _people != null,
        live: live,
        draw: (v) => setState(() {
          _people = v.p;
          _characters = v.c;
          _orphans = v.o;
          _problem = null;
          _picked.removeWhere(
            (id) => !v.p.any((x) => x.id == id) && !v.c.any((x) => x.id == id),
          );
        }),
        fail: (e) => setState(() => _problem = problemText(e)),
      );

  void _open(String name, int id, {required bool character}) {
    showDetailSheet<void>(
      context,
      (_) => character
          ? CharacterScreen(
              id: id,
              name: name,
              onFilter: (f) {
                widget.onFilter(f);
                Navigator.of(context).pop();
              },
            )
          : PersonScreen(
              id: id,
              name: name,
              onFilter: (f) {
                widget.onFilter(f);
                Navigator.of(context).pop();
              },
            ),
    ).then((_) => _read(live: true));
  }

  Future<void> _merge() async {
    final rows = _onCharacters
        ? [
            for (final c in _characters!)
              if (_picked.contains(c.id))
                PickRow(
                  id: c.id,
                  name: c.name,
                  hint: countsHint(c.works, c.quotes),
                ),
          ]
        : [
            for (final p in _people!)
              if (_picked.contains(p.id))
                PickRow(
                  id: p.id,
                  name: p.name,
                  hint: countsHint(p.works, p.quotes),
                ),
          ];
    if (rows.length != 2) return;
    if (await mergeTwo(
      context,
      widget.console,
      character: _onCharacters,
      a: rows[0],
      b: rows[1],
    )) {
      await _changed();
    }
  }

  Future<void> _fetch() async {
    if (await consoleCall(
          context,
          widget.console.fetchMissing,
          fetching: true,
        ) &&
        mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'app.people_console.the_server_is_fetching_photos_and',
              ),
            ),
          ),
        );
      await _sayWhatWaits();
    }
  }

  /// Follows the fetch the reader started to its end, and says how many names are left for them to tell apart, with
  /// the way to them. Only of a server that keeps those questions.
  Future<void> _sayWhatWaits() async {
    final Object console = widget.console;
    final choices = PeopleChoicesScope.of(context);
    final open = PeopleChoicesScope.listOf(context);
    if (console is! FollowsFetch || !(choices?.offeredNow ?? false)) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final n = await console.peopleToChoose(alive: () => mounted);
    if (n <= 0 || !mounted) return;
    sayOutcome(
      messenger,
      trn('app.choices.need', n),
      action: open == null
          ? null
          : SnackBarAction(
              label: context.tr('people.choice.go'),
              onPressed: () {
                if (navigator.mounted) open(navigator.context);
              },
            ),
    );
  }

  Future<void> _prune() async {
    final n = _orphans.total;
    final ok = await confirmDialog(
      context,
      title: context.tr('app.people_console.remove_what_nothing_uses'),
      body: context.tr('app.people_console.orphans', {
        'people': countWords('person', _orphans.people),
        'characters': countWords('character', _orphans.characters),
        'n': n,
      }),
      yes: context.tr('common.action.remove.label'),
      danger: true,
    );
    if (ok != true || !mounted) return;
    if (await consoleCall(context, widget.console.prune)) await _changed();
  }

  Future<void> _addCharacter() async {
    final e = await characterForm(
      context,
      title: context.tr('app.people_console.a_new_character'),
      yes: context.tr('common.action.add.label'),
    );
    if (e == null || !mounted) return;
    var id = 0;
    final ok = await consoleCall(context, () async {
      id = await widget.console.createCharacter(
        e.name!,
        description: e.description ?? '',
      );
      if (id != 0 &&
          ((e.born ?? '').isNotEmpty ||
              (e.links ?? '').isNotEmpty ||
              (e.note ?? '').isNotEmpty)) {
        await widget.console.saveCharacter(id, e);
      }
    });
    if (ok) await _changed();
  }

  Future<void> _rowMenu(
    String v, {
    required int id,
    required String name,
    required List<String> spellings,
    required bool character,
  }) async {
    switch (v) {
      case 'names':
        if (await editSpellings(
          context,
          widget.console,
          character: character,
          id: id,
          names: [name, ...spellings],
        )) {
          await _changed();
        }
      case 'delete':
        if (await removeRecord(
          context,
          widget.console,
          character: character,
          id: id,
          name: name,
        )) {
          await _changed();
        }
    }
  }

  bool _matches(String name, List<String> spellings) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return name.toLowerCase().contains(q) ||
        spellings.any((s) => s.toLowerCase().contains(q));
  }

  Widget _face(String image, String name) {
    final scheme = Theme.of(context).colorScheme;
    return StoredPicture(
      name: image,
      width: 48,
      height: 48,
      circle: true,
      fallback: CircleAvatar(
        radius: 24,
        backgroundColor: scheme.secondaryContainer,
        child: Text(
          name.trim().isEmpty
              ? '?'
              : name.trim().characters.first.toUpperCase(),
          style: TextStyle(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }

  Widget _row({
    required int id,
    required String name,
    required String image,
    required String sub,
    required List<String> spellings,
    required bool character,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final picked = _picked.contains(id);
    return RowCard(
      color: picked ? scheme.secondaryContainer : null,
      buttonAtEnd: _picked.isEmpty,
      child: NamedTile(
        name: name,
        pictureWidth: 48,
        picture: picked
            ? CircleAvatar(
                radius: 24,
                backgroundColor: scheme.primary,
                child: Icon(Ti.check, color: scheme.onPrimary),
              )
            : _face(image, name),
        subtitle: Text(
          [
            if (sub.isNotEmpty) sub,
            if (spellings.isNotEmpty)
              context.tr('app.people_console.also', {
                'names': spellings.take(3).join(', '),
              }),
          ].join('\n'),
          // a fourth line so the counts are not cut at large text on a narrow phone
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () {
          if (_picked.isNotEmpty) {
            setState(() => picked ? _picked.remove(id) : _picked.add(id));
          } else {
            _open(name, id, character: character);
          }
        },
        onLongPress: () => setState(() => _picked.add(id)),
        endIsButton: true,
        end: _picked.isNotEmpty
            ? null
            : PopupMenuButton<String>(
                icon: const Icon(Ti.dotsVertical),
                tooltip: context.tr('settings.appearance.contrast.more.label'),
                onSelected: (v) => _rowMenu(
                  v,
                  id: id,
                  name: name,
                  spellings: spellings,
                  character: character,
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'names',
                    child: Text(
                      context.tr(
                        'app.people_console_actions.names_and_spellings',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(context.tr('common.action.remove.label')),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _filters(List<Widget> extra) => EdgeFade(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          for (final w in extra)
            Padding(padding: const EdgeInsets.only(right: 8), child: w),
        ],
      ),
    ),
  );

  Widget _peopleList() {
    final all = _people!;
    final kinds = {for (final p in all) ...p.kinds}.toList()..sort();
    final shown = [
      for (final p in all)
        if (_matches(p.name, p.spellings) &&
            (_show != _Show.noPhoto || p.noPhoto) &&
            (_show != _Show.noLinks || p.noLinks) &&
            (_kind.isEmpty || p.kinds.contains(_kind)))
          p,
    ];
    return Column(
      children: [
        _filters([
          for (final k in kinds)
            AppChip.filter(
              label: Text(_kindName(k)),
              selected: _kind == k,
              onSelected: (v) => setState(() => _kind = v ? k : ''),
            ),
          AppChip.filter(
            label: Text(
              context.tr('app.people_console.no_photo_n', {
                'n': all.where((p) => p.noPhoto).length,
              }),
            ),
            selected: _show == _Show.noPhoto,
            onSelected: (v) =>
                setState(() => _show = v ? _Show.noPhoto : _Show.all),
          ),
          AppChip.filter(
            label: Text(
              context.tr('app.people_console.no_links_n', {
                'n': all.where((p) => p.noLinks).length,
              }),
            ),
            selected: _show == _Show.noLinks,
            onSelected: (v) =>
                setState(() => _show = v ? _Show.noLinks : _Show.all),
          ),
        ]),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _read,
            child: shown.isEmpty
                ? ListView(
                    children: [
                      EmptyState(
                        icon: Ti.users,
                        hint: all.isEmpty
                            ? context.tr(
                                'app.people_console.no_one_is_saved_yet_people',
                              )
                            : context.tr('app.people_console.no_one_matches'),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      for (final p in shown)
                        _row(
                          id: p.id,
                          name: p.name,
                          image: p.image,
                          sub: [
                            if (p.kinds.isNotEmpty)
                              p.kinds
                                  .map((k) => roleName(context, k))
                                  .join(', '),
                            countsHint(p.works, p.quotes),
                          ].where((s) => s.isNotEmpty).join('\u00A0· '),
                          spellings: p.spellings,
                          character: false,
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _charactersList() {
    final all = _characters!;
    final shown = [
      for (final c in all)
        if (_matches(c.name, const []) &&
            (_show != _Show.noPhoto || c.image.isEmpty))
          c,
    ];
    return Column(
      children: [
        _filters([
          AppChip.filter(
            label: Text(
              context.tr('app.people_console.no_picture_n', {
                'n': all.where((c) => c.image.isEmpty).length,
              }),
            ),
            selected: _show == _Show.noPhoto,
            onSelected: (v) =>
                setState(() => _show = v ? _Show.noPhoto : _Show.all),
          ),
        ]),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _read,
            child: shown.isEmpty
                ? ListView(
                    children: [
                      EmptyState(
                        icon: Ti.users,
                        hint: all.isEmpty
                            ? context.tr(
                                'app.people_console.no_character_is_saved_yet_add',
                              )
                            : context.tr('app.people_console.no_one_matches'),
                      ),
                    ],
                  )
                : ListView(
                    padding: EdgeInsets.only(bottom: PageFoot.of(context)),
                    children: [
                      for (final c in shown)
                        _row(
                          id: c.id,
                          name: c.name,
                          image: c.image,
                          sub: [
                            if (c.worksIn.isNotEmpty)
                              c.worksIn.take(2).map((w) => w.title).join(', '),
                            countsHint(c.works, c.quotes),
                          ].where((s) => s.isNotEmpty).join('\u00A0· '),
                          spellings: const [],
                          character: true,
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  String _kindName(String k) => switch (k) {
    'author' => context.tr('stats.breakdown.authors.label'),
    'actor' => context.tr('stats.breakdown.actors.label'),
    'director' => context.tr('stats.breakdown.directors.label'),
    'speaker' => context.tr('stats.breakdown.speakers.label'),
    'creator' => context.tr('app.people_console.creators'),
    'translator' => context.tr('app.people_console.translators'),
    'editor' => context.tr('app.people_console.editors'),
    'studio' => context.tr('metadata.people.kind.studio.label'),
    'publisher' => context.tr('metadata.people.kind.publisher.label'),
    // a role the app has no word for is the server's own
    _ => roleName(context, k),
  };

  @override
  Widget build(BuildContext context) {
    final people = _people, characters = _characters;
    final selecting = _picked.isNotEmpty;
    return Scaffold(
      appBar: ShellAppBar(
        leading: selecting
            ? IconButton(
                tooltip: context.tr('app.metadata_tools.clear_the_choice'),
                icon: const Icon(Ti.x),
                onPressed: () => setState(_picked.clear),
              )
            : null,
        title: Text(
          selecting
              ? '${_picked.length} chosen'
              : context.tr('app.settings.people_and_characters'),
        ),
        actions: [
          if (selecting && _picked.length == 2)
            TextButton.icon(
              onPressed: _merge,
              icon: const Icon(Ti.arrowsJoin),
              label: Text(context.tr('staging.move.merge.button.label')),
            ),
          // in the top bar: a floating button lay on the characters' own menus (ADR-0128)
          if (_onCharacters && !selecting)
            IconButton(
              tooltip: context.tr('cast.add.aria'),
              icon: const Icon(Ti.plus),
              onPressed: _addCharacter,
            ),
          if (!selecting)
            PopupMenuButton<String>(
              icon: const Icon(Ti.dotsVertical),
              tooltip: context.tr('settings.appearance.contrast.more.label'),
              onSelected: (v) => v == 'fetch' ? _fetch() : _prune(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'fetch',
                  child: Text(
                    context.tr(
                      'app.people_console.fetch_missing_photos_and_details',
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'prune',
                  enabled: _orphans.total > 0,
                  child: Text(
                    _orphans.total > 0
                        ? context.tr(
                            'app.people_console.remove_what_nothing_uses_total',
                            {'total': _orphans.total},
                          )
                        : context.tr(
                            'app.people_console.nothing_unused_to_remove',
                          ),
                  ),
                ),
              ],
            ),
        ],
        bottom: PreferredSize(
          // the search and the tabs: what the bar's surface holds under the title
          preferredSize: Size.fromHeight(
            BarSearch.heightFor(
                  context,
                  context.tr('app.people_console.search_names_and_spellings'),
                ) +
                kTextTabBarHeight,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BarSearch(
                hintText: context.tr(
                  'app.people_console.search_names_and_spellings',
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              // the tabs under the search, on the bar's one surface (ADR-0121)
              SharingTabs(
                controller: _tabs,
                labels: [
                  people == null
                      ? context.tr('common.field.people.label')
                      : context.tr('app.people_console.people_n', {
                          'n': people.length,
                        }),
                  characters == null
                      ? context.tr('stats.breakdown.characters.label')
                      : context.tr('app.people_console.characters_n', {
                          'n': characters.length,
                        }),
                ],
              ),
            ],
          ),
        ),
      ),
      body: AboveTheMessage(
        child: Column(
          children: [
            Expanded(
              child: _problem != null && people == null
                  ? ProblemState(
                      cause: _problem!,
                      onRetry: _read,
                      retryLabel: context.tr('common.source.retry'),
                    )
                  : people == null || characters == null
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabs,
                      children: [_peopleList(), _charactersList()],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
