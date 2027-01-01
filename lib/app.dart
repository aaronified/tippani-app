import 'screens/imports_waiting_card.dart' show ImportsScope;

import 'dart:async';
import 'dart:math' as math;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'widgets/floating_button.dart';
import 'widgets/large_text.dart';
import 'widgets/message_bar.dart';
import 'widgets/server_too_old.dart';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'account/account_service.dart';
import 'account/preferences.dart';
import 'app_controller.dart';
import 'translate/translate_service.dart';
import 'listen/listen_scope.dart';
import 'l10n/l10n.dart';
import 'l10n/flutter_words.dart';
import 'harness/harness.dart';
import 'library/cover_cache.dart';
import 'tools/quote_context.dart';
import 'tools/work_details_source.dart';
import 'tools/work_edit_service.dart';
import 'harness/update_ui.dart';
import 'library/library_store.dart';
import 'screens/abs_gateway_screen.dart' show openAbsServerSettings;
import 'screens/work_screen.dart' show showWorkSheet;
import 'screens/add_quote_sheet.dart';
import 'screens/source_files_screen.dart';
import 'sync/quote_attach.dart';
import 'sources/sources_service.dart' show SourcesScope;
import 'screens/boards_tab.dart';
import 'screens/dashboard_screen.dart';
import 'screens/refused_changes.dart';
import 'screens/server_link.dart';
import 'screens/home_screen.dart';
import 'screens/checks_screen.dart';
import 'screens/library_screen.dart';
import 'screens/listen/floating_player.dart';
import 'screens/downloads_tab.dart';
import 'screens/settings_screen.dart';
import 'screens/supplier_keys_screen.dart';
import 'lookup/notes.dart';
import 'boards/board_service.dart';
import 'metadata/metadata_service.dart';
import 'tools/koreader_service.dart';
import 'people/people_console.dart';
import 'people/people_directory.dart';
import 'sync/auto_sync.dart';
import 'tools/cover_search.dart';
import 'people/choices.dart';
import 'people/people_service.dart';
import 'tags/tag_service.dart';
import 'share/share_people.dart';
import 'share/share_seen.dart';
import 'theme/app_theme.dart';
import 'theme/material_surface.dart';
import 'theme/materials.dart';
import 'theme/tabler.dart';
import 'tour/tour.dart';
import 'tour/tour_steps.dart';
import 'theme/elevation.dart';

/// Tippani's own red, used as the seed where the phone gives no wallpaper colours (before Android 12,
/// and on devices that opt out). The web app's accent is the same colour.
export 'theme/theme_choice.dart' show tippaniSeed;

class TippaniApp extends StatefulWidget {
  const TippaniApp({
    super.key,
    required this.controller,
    required this.harness,
  });

  final AppController controller;
  final Harness harness;

  @override
  State<TippaniApp> createState() => _TippaniAppState();
}

class _TippaniAppState extends State<TippaniApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _themes = ThemeMemo();

  AppController get controller => widget.controller;

  /// Opens the keys a source needs, from a screen that could not ask it (ADR-0156); null where there are none.
  Future<void> Function(BuildContext)? get _openKeys {
    final keys = widget.harness.keys;
    if (keys == null) return null;
    return (context) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SupplierKeysScreen(keys: keys, controller: widget.controller),
      ),
    );
  }

  Harness get harness => widget.harness;

  late final _translate = TranslateService.forServer(
    paired: () => controller.paired,
    capabilities: () => controller.check?.capabilities,
    withClient: controller.withClient,
  );

  @override
  Widget build(BuildContext context) {
    // THE PHONE'S OWN COLOURS WHERE IT HAS THEM (Material You), and Tippani's red where it does not.
    // The light and dark schemes come as a pair so the app follows the system setting.
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => ListenableBuilder(
        // the look follows the account's materials too, so choosing one on the web shows here after the next sync
        listenable: Listenable.merge([
          harness.themeChoice,
          if (harness.prefs != null) harness.prefs!,
          if (harness.l10n != null) harness.l10n!,
        ]),
        builder: (context, _) {
          final prefsNow = harness.prefs?.prefs;
          final look = prefsNow == null
              ? MaterialLook.none
              : MaterialLook.fromPrefs(prefsNow);
          // built again only when a colour, a seed or the look changed: an unrelated preference arriving makes no theme
          final (light, dark) = _themes.resolve(
            harness.themeChoice,
            lightDynamic,
            darkDynamic,
            look,
          );
          // Flutter's own words follow the app's language (ADR-0154)
          final words = flutterLocale(harness.l10n?.code);
          return MaterialApp(
            title: 'Tippani',
            locale: words,
            supportedLocales: [words],
            localizationsDelegates: flutterWords,
            theme: light,
            darkTheme: dark,
            builder: (context, child) => OfflineScope(
              offline: controller.offline,
              onRetry: () => retryServer(
                controller,
                harness.auto,
                _messenger.currentState,
              ),
              child: PrefsScope(
                source: harness.prefs,
                child: L10nScope(
                  l10n: harness.l10n,
                  // inside the language scope, so the toast speaks the reader's language
                  // every message goes through this one messenger (ADR-0141)
                  child: AppMessenger(
                    key: _messenger,
                    child: ServerLinkToast(
                      offline: controller.offline,
                      messenger: _messenger,
                      child: Builder(
                        builder: (context) {
                          // the reader's text size scales every word the app draws
                          final media = MediaQuery.of(context);
                          final factor = PrefsScope.of(context).sizeUi / 100;
                          final scaler = TextScaler.linear(
                            media.textScaler.scale(1) * factor,
                          );
                          // the surfaces and the quotes are told by value (ADR-0028): only a change to what they draw with
                          return DerivedPrefsScopes(
                            child: MediaQuery(
                              data: media.copyWith(textScaler: scaler),
                              // a chip's glyph slot grows with the glyph (ADR-0127)
                              child: Theme(
                                data: forTextScale(Theme.of(context), scaler),
                                child: ContextRulesScope(
                                  rules: harness.contextRules,
                                  child: CoverScope(
                                    source: harness.covers,
                                    child: DetailsScope(
                                      source: harness.details,
                                      child: ContextScope(
                                        source: harness.contexts,
                                        child: PeopleScope(
                                          source: harness.people,
                                          child: PeopleDirectoryScope(
                                            directory: harness.directory,
                                            child: BoardScope(
                                              service: harness.boards,
                                              child: PeopleServiceScope(
                                                service: harness.peopleService,
                                                child: PeopleChoicesScope(
                                                  choices: harness.choices,
                                                  openList: (context) =>
                                                      openImports(
                                                        context,
                                                        harness,
                                                        tab: ChecksTab.people,
                                                      ),
                                                  child: TagServiceScope(
                                                    service: harness.tags,
                                                    child: PeopleConsoleScope(
                                                      console:
                                                          harness.peopleConsole,
                                                      child: CoverSearchScope(
                                                        search:
                                                            harness.coverSearch,
                                                        child: MetadataScope(
                                                          service:
                                                              harness.metadata,
                                                          child: AutoSyncScope(
                                                            auto: harness.auto,
                                                            child: ImportsScope(
                                                              service: harness
                                                                  .imports,
                                                              open: (c) =>
                                                                  openImports(
                                                                    c,
                                                                    harness,
                                                                  ),
                                                              child: WorkEditScope(
                                                                service: harness
                                                                    .workEdit,
                                                                child: ListenScope(
                                                                  kit: harness
                                                                      .listen,
                                                                  editions: harness
                                                                      .editions,
                                                                  bookFiles: harness
                                                                      .bookFiles,
                                                                  controller:
                                                                      controller,
                                                                  openAbsSettings:
                                                                      (
                                                                        c,
                                                                      ) => openAbsServerSettings(
                                                                        c,
                                                                        controller,
                                                                        harness
                                                                            .listen
                                                                            ?.abs,
                                                                      ),
                                                                  openBookmarks:
                                                                      (
                                                                        c,
                                                                      ) => openImports(
                                                                        c,
                                                                        harness,
                                                                        tab: ChecksTab
                                                                            .bookmarks,
                                                                      ),
                                                                  openWork:
                                                                      harness.library ==
                                                                          null
                                                                      ? null
                                                                      : (
                                                                          c,
                                                                          id,
                                                                        ) => showWorkSheet<void>(
                                                                          c,
                                                                          store:
                                                                              harness.library!,
                                                                          workId:
                                                                              id,
                                                                          picker:
                                                                              harness.picker,
                                                                          anthologies:
                                                                              harness.anthologies,
                                                                          lookup:
                                                                              harness.lookup,
                                                                        ),
                                                                  child: TranslateScope(
                                                                    service:
                                                                        _translate,
                                                                    child: KoreaderScope(
                                                                      service:
                                                                          harness
                                                                              .koreader,
                                                                      opener: harness
                                                                          .koreaderOpener,
                                                                      child: ShareSeenScope(
                                                                        tell: harness
                                                                            .tellShared,
                                                                        child: SourcesScope(
                                                                          open: sourceFilesOpener(
                                                                            harness,
                                                                          ),
                                                                          child: KeysDoor(
                                                                            open:
                                                                                _openKeys,
                                                                            child: QuoteAttachScope(
                                                                              attach: harness.attach,
                                                                              // the way to Server updates, for a page whose feature the server lacks
                                                                              child: ServerUpdateScope(
                                                                                admin: harness.admin,
                                                                                isAdmin: () => controller.isAdmin,
                                                                                child: child!,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            home: RefusedChangesToast(
              writes: harness.writes,
              messenger: _messenger,
              child: Shell(controller: controller, harness: harness),
            ),
          );
        },
      ),
    );
  }
}

/// The frame every screen lives in: a bottom bar with one destination per screen the app has. A later
/// phase adds its screen here (Capture, Quotes) rather than the app starting with empty tabs.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.controller, required this.harness});

  final AppController controller;
  final Harness harness;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  /// The tabs as last drawn: which are there depends on the sections the reader hid, so "open the Library" asks here
  /// for where it is rather than counting.
  List<({Widget screen, NavigationDestination destination})> _tabsNow =
      const [];

  /// Brings a board of the Boards tab into view, from outside it (a button on Home).
  final _boardsGoTo = ValueNotifier<BoardKind?>(null);
  final _searchTo = ValueNotifier<String?>(null);

  /// The first-run tour: the controls it points at, the run in progress, and whether the boards had Anthologies.
  final _tourKeys = TourKeys();
  TourRun? _tour;
  bool _hasAnthologies = false;

  /// How tall the mini player is, which a message stands over.
  final _playerHeight = ValueNotifier<double>(0);

  /// The Boards page last shown, so the tour can put the reader back on it.
  BoardKind? _board;

  void _openTabOf(GlobalKey tab) {
    final i = _tabsNow.indexWhere((t) => t.destination.key == tab);
    if (i >= 0 && i != _index) setState(() => _index = i);
  }

  void _startTour() {
    if (_tour != null || !mounted) return;
    // which tab it was, not its place: the list can change under the tour (pairing finishing, a section hidden)
    final startedOn = _index < _tabsNow.length
        ? _tabsNow[_index].screen.runtimeType
        : null;
    final boardWas = _board;
    final run = startTour(
      context,
      store: widget.harness.tour,
      restAbove: [_tourKeys.add, _tourKeys.bar],
      steps: tourSteps(
        context,
        keys: _tourKeys,
        openTabOf: _openTabOf,
        openBoard: ({required anthologies}) => _boardsGoTo.value = anthologies
            ? BoardKind.anthologies
            : BoardKind.library,
        hasAnthologies: _hasAnthologies,
        canSync: widget.controller.paired && widget.harness.auto != null,
      ),
    );
    _tour = run;
    run.done.then((_) {
      _tour = null;
      if (mounted && boardWas != _board) {
        _boardsGoTo.value = boardWas ?? BoardKind.library;
      }
      // the stops open the tabs they point at; the reader goes back to where they were
      final back = _tabsNow.indexWhere(
        (t) => t.screen.runtimeType == startedOn,
      );
      if (mounted && back >= 0 && back != _index) setState(() => _index = back);
    });
  }

  /// Offered once, on the first run on a phone with a library; someone upgrading finds it in Settings.
  Future<void> _offerTour() async {
    final tour = widget.harness.tour;
    if (tour == null || widget.harness.library == null) return;
    if (!widget.harness.freshInstall || await tour.outcome() != null) return;
    _startTour();
  }

  @override
  void dispose() {
    _tour?.cancel();
    _playerHeight.dispose();
    super.dispose();
  }

  /// The tabs that have been opened, by the kind of screen each is: built from then on (and kept, with their place),
  /// and not before. A tab never opened never reads the library; at ten thousand works that was every tab's whole
  /// load at once, on one database, when the app opened.
  final _opened = <Type>{};

  Widget _builtTab(Widget screen, bool open) {
    final kind = screen.runtimeType;
    if (open) _opened.add(kind);
    return _opened.contains(kind) ? screen : const SizedBox.shrink();
  }

  void _goTo(LibrarySection part) {
    final i = _tabsNow.indexWhere((t) => t.screen is BoardsTab);
    if (i < 0) return;
    setState(() => _index = i);
    _boardsGoTo.value = switch (part) {
      LibrarySection.catalogue => BoardKind.catalogue,
      LibrarySection.quotes => BoardKind.quotes,
      _ => BoardKind.library,
    };
  }

  Future<void> _openImports(BuildContext context) =>
      openImports(context, widget.harness);

  /// The add sheet: what Home's add button opens, and the Add of an empty library's first steps.
  void _add(BuildContext context, LibraryStore library) => showAddQuoteSheet(
    context,
    store: library,
    onImport: () => _openImports(context),
  );

  @override
  void initState() {
    super.initState();
    // The token is read first (a screen builds its client from it), then the server is asked.
    widget.controller.load().then((_) {
      widget.controller.refresh();
      widget.harness.refreshAccountSettings();
    });
    // Keeping the library in step with the server starts with the app (and stays off in tests).
    if (widget.harness.runAutoSync) {
      widget.harness.auto?.start(widget.harness.library?.changes);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerTour());
  }

  /// The tabs and, on a phone on its side with a book loaded, the mini player beside them: stacked, the two would
  /// leave a page no height (ADR-0149).
  Widget _foot(BuildContext context, Widget Function(double taken) tabs) {
    final kit = widget.harness.listen;
    Widget padded(Widget child) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: child,
      ),
    );
    if (kit == null || !isSideways(context)) return padded(tabs(0));
    final media = MediaQuery.of(context);
    // half the foot each: any narrower and the tabs drop their names
    final player = math.min(
      360.0,
      (media.size.width - media.padding.horizontal - 24) / 2,
    );
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) => kit.player.state == null
          ? padded(tabs(0))
          : padded(
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: tabs(player + 8)),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: player,
                    child: HeldMiniPlayer(kit: kit, compact: true),
                  ),
                ],
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The library comes first: the app works with no server, so what it opens on is the reader's own books.
    // The sections are the web app's own (Library, Catalogue, Quotes, Anthologies), each with its icon. Anthologies
    // live on the server, so that one is there only where the app has the means to reach them. A harness with no
    // library (a test of the server screens alone) has none of these.
    final library = widget.harness.library;
    // Which sections show is the reader's choice (Settings, Sections), as on the web. The server refuses to hide all
    // three of Library, Catalogue and Quotes; a phone that has never heard from it shows everything.
    final prefs = PrefsScope.of(context);
    final hideAll =
        prefs.hideLibrary && prefs.hideCatalogue && prefs.hideQuotes;
    bool shown(LibrarySection part) =>
        hideAll ||
        !switch (part) {
          LibrarySection.books => prefs.hideLibrary,
          LibrarySection.catalogue => prefs.hideCatalogue,
          LibrarySection.quotes => prefs.hideQuotes,
          LibrarySection.all => false,
        };
    final quiz = widget.harness.quiz;
    final boardKinds = [
      if (library != null && shown(LibrarySection.books)) BoardKind.library,
      if (library != null && shown(LibrarySection.catalogue))
        BoardKind.catalogue,
      if (library != null && shown(LibrarySection.quotes)) BoardKind.quotes,
      if (library != null &&
          widget.harness.anthologies != null &&
          (prefs.showAnthologies || !prefs.known))
        BoardKind.anthologies,
    ];
    final tabs = <({Widget screen, NavigationDestination destination})>[
      // Home comes first where the app has the quiz to put on it: the day's cards, the favourites, a line at random.
      if (library != null && quiz != null)
        (
          screen: Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButtonLocation: FloatingButton.location,
            floatingActionButton: FloatingButton(
              key: _tourKeys.add,
              heroTag: 'add-anything',
              onPressed: () => _add(context, library),
              icon: const Icon(Ti.plus),
              tooltip: context.tr('app.add.title'),
            ),
            // no bar: the page runs up under the status bar, and the shadow at the top of the screen keeps its icons
            // readable over what scrolls there (ADR-0119)
            body: UnderTopBar(
              // nothing floats at Home's top but the note that the server is gone (ADR-0122)
              bar: const OfflineStrip.alone(),
              child: DashboardScreen(
                store: library,
                quiz: quiz,
                controller: widget.controller,
                picker: widget.harness.picker,
                anthologies: widget.harness.anthologies,
                auto: widget.harness.auto,
                onOpenLibrary: () => _goTo(LibrarySection.books),
                onSearch: (words) {
                  _goTo(LibrarySection.books);
                  _searchTo.value = words;
                },
                onOpenCatalogue: () => _goTo(LibrarySection.catalogue),
                imports: widget.harness.imports,
                onOpenImports: () => _openImports(context),
                onAdd: () => _add(context, library),
                listen: widget.harness.listen,
                writes: widget.harness.writes,
              ),
            ),
          ),
          destination: NavigationDestination(
            key: _tourKeys.home,
            icon: const Icon(Ti.home),
            selectedIcon: const Icon(Ti.homeFilled),
            label: context.tr('nav.tab.home.label'),
          ),
        ),
      if (library != null && boardKinds.isNotEmpty)
        (
          screen: BoardsTab(
            store: library,
            picker: widget.harness.picker,
            boards: boardKinds,
            goTo: _boardsGoTo,
            onBoard: (k) => _board = k,
            nameKey: _tourKeys.boardName,
            searchTo: _searchTo,
            anthologies: widget.harness.anthologies,
            lookup: widget.harness.lookup,
            auto: widget.harness.auto,
            quiz: widget.harness.quiz,
            controller: widget.controller,
          ),
          destination: NavigationDestination(
            key: _tourKeys.boards,
            icon: const Icon(Ti.layoutBoard),
            label: context.tr('tour.step.boards.name'),
          ),
        ),
      // everything downloaded, from every source, grouped
      if (widget.harness.listen != null)
        (
          screen: DownloadsTab(kit: widget.harness.listen!),
          destination: NavigationDestination(
            key: _tourKeys.downloads,
            icon: const Icon(Ti.headphones),
            label: context.tr('app.nav.listen'),
          ),
        ),
      // Without a library (a test of the server screens alone) there is nothing else to open on, so the server
      // screen stands in; with one, the server is a section of Settings.
      if (library == null)
        (
          screen: HomeScreen(controller: widget.controller),
          destination: NavigationDestination(
            icon: const Icon(Ti.home),
            selectedIcon: const Icon(Ti.homeFilled),
            label: context.tr('nav.tab.home.label'),
          ),
        ),
      // the app's own settings
      (
        screen: SettingsScreen(
          controller: widget.controller,
          harness: widget.harness,
          onTakeTour: widget.harness.tour == null
              ? null
              : () {
                  // asked for from a page over the tabs, which would cover everything the stops point at
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  _startTour();
                },
          serverKey: _tourKeys.server,
          syncKey: _tourKeys.sync,
        ),
        destination: NavigationDestination(
          key: _tourKeys.settings,
          icon: const ServerLinkBadge(child: Icon(Ti.settings)),
          selectedIcon: const ServerLinkBadge(child: Icon(Ti.settingsFilled)),
          label: context.tr('nav.tab.settings.label'),
        ),
      ),
    ];
    _tabsNow = tabs;
    _hasAnthologies = boardKinds.contains(BoardKind.anthologies);
    return UpdateHost(
      harness: widget.harness,
      child: _OverThePlayer(
        height: _playerHeight,
        child: Scaffold(
          // the page runs under the floating tabs, so no flat band sits behind the rounded bar; the bar's height reaches
          // every list as the bottom padding to leave
          extendBody: true,
          body: FloatingPlayer(
            // on a phone on its side the player stands beside the tabs instead ([_foot])
            kit: isSideways(context) ? null : widget.harness.listen,
            height: _playerHeight,
            // the pages run up to the top of the screen as they run down under the tabs: each draws its own top
            // (ADR-0119), and the status bar's icons are the theme's
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: statusBarStyle(Theme.of(context).brightness),
              child: _UnderTheTabs(
                child: IndexedStack(
                  index: _index.clamp(0, tabs.length - 1),
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      _builtTab(
                        tabs[i].screen,
                        i == _index.clamp(0, tabs.length - 1),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Floats above the page as a rounded card with a shadow, so the tabs read as a layer over the screen and not a strip of it.
          bottomNavigationBar: _foot(
            context,
            (taken) => Container(
              key: const ValueKey('floating-tabs'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: Elevation.boxShadowsOf(context, Lift.floating),
              ),
              // a hairline of light along the edge: a shadow alone cannot be seen on a dark page
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant
                      .withValues(alpha: 0.6),
                ),
              ),
              child: ClipRRect(
                key: _tourKeys.bar,
                borderRadius: BorderRadius.circular(28),
                child: MaterialSurface(
                  slot: 'shell',
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  child: Builder(
                    builder: (context) {
                      final scale = _labelScale(context, [
                        for (final t in tabs) t.destination.label,
                      ], inset: 24 + taken);
                      return MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: scale ?? MediaQuery.textScalerOf(context),
                        ),
                        child: NavigationBar(
                          // Every tab keeps its name, at a smaller size where the reader's large text would cut one
                          // off. Only where even the bar's normal size cannot fit them (many tabs, a narrow phone)
                          // does the open tab alone keep its label: a word broken in two reads as broken.
                          labelBehavior: scale != null
                              ? NavigationDestinationLabelBehavior.alwaysShow
                              : NavigationDestinationLabelBehavior
                                    .onlyShowSelected,
                          selectedIndex: _index.clamp(0, tabs.length - 1),
                          onDestinationSelected: (i) =>
                              setState(() => _index = i),
                          destinations: [for (final t in tabs) t.destination],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stands the shell's messages over the mini player: a message is drawn at the foot of the shell, just over the tabs,
/// which is where the player is.
class _OverThePlayer extends StatelessWidget {
  const _OverThePlayer({required this.height, required this.child});

  final ValueListenable<double> height;
  final Widget child;

  /// What is left to the message however tall the player is, so it is never lifted off the top of the screen.
  static const double _forTheMessage = 220;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: height,
    child: child,
    builder: (context, player, child) {
      final theme = Theme.of(context);
      final media = MediaQuery.of(context);
      final most = media.size.height - media.viewInsets.bottom - _forTheMessage;
      final bars = theme.snackBarTheme;
      final inset = bars.insetPadding ?? const EdgeInsets.all(16);
      return Theme(
        data: theme.copyWith(
          snackBarTheme: bars.copyWith(
            insetPadding: inset.copyWith(
              bottom: inset.bottom + math.max(0.0, math.min(player, most)),
            ),
          ),
        ),
        child: child!,
      );
    },
  );
}

/// Fades the page out where it runs under the floating tabs, so no row shows in the margins beside the bar or in the
/// strip between it and the foot of the screen; the bar is a card over the page, and a line of text peeking out
/// around it reads as the page leaking. How far the bar reaches is the bottom padding the shell gives its body.
class _UnderTheTabs extends StatelessWidget {
  const _UnderTheTabs({required this.child});

  final Widget child;

  /// How far above the bar's top edge the page starts to fade, and how far under it the fade is complete: the same
  /// measure the top of a page fades by under its bar.
  static const double _ease = Elevation.edgeEase;

  @override
  Widget build(BuildContext context) {
    final foot = MediaQuery.paddingOf(context).bottom;
    // always the mask, an opaque one where there is no bar to fade under: a page whose tree changed shape when the
    // keyboard rose (and took the bar's padding with it) would be built anew, and its search box would lose the cursor
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final h = math.max(bounds.height, 1.0);
        if (foot <= 0) {
          return const LinearGradient(colors: [Colors.black, Colors.black])
              .createShader(bounds);
        }
        final top = h - foot;
        double at(double y) => (y / h).clamp(0.0, 1.0);
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Colors.black,
            Colors.black,
            Colors.transparent,
            Colors.transparent,
          ],
          stops: [0, at(top - _ease), at(top + _ease), 1],
        ).createShader(bounds);
      },
      child: child,
    );
  }
}

/// The text size the bar draws its labels at so that every tab's label fits on one line in one tab: the reader's own
/// size as far as the bar allows (Material holds a bar's labels to 1.3 times), smaller where that cuts the widest
/// label off, but never smaller than the bar's own size at normal text. Null when even that does not fit: then the
/// bar keeps only the open tab's label, since a label that wraps into two lines or breaks inside a word looks broken.
TextScaler? _labelScale(
  BuildContext context,
  List<String> labels, {
  double inset = 0,
}) {
  final theme = Theme.of(context);
  final style =
      theme.navigationBarTheme.labelTextStyle?.resolve({
        WidgetState.selected,
      }) ??
      theme.textTheme.labelMedium ??
      const TextStyle(fontSize: 11);
  final size = style.fontSize ?? 11;
  final reader = MediaQuery.textScalerOf(context).scale(size) / size;
  final wanted = math.min(reader, _barLabelMostScale);
  final direction = Directionality.of(context);
  // a little room each side, as the bar keeps
  final room = (MediaQuery.sizeOf(context).width - inset) / labels.length - 12;
  var widest = 0.0;
  for (final l in labels) {
    final p = TextPainter(
      text: TextSpan(text: l, style: style),
      textDirection: direction,
      maxLines: 1,
    )..layout();
    if (p.width > widest) widest = p.width;
    p.dispose();
  }
  if (widest <= 0) return TextScaler.linear(wanted);
  final fits = room / widest;
  if (fits >= wanted) return TextScaler.linear(wanted);
  if (fits >= 1) return TextScaler.linear(fits);
  return null;
}

/// The largest text scale Material's navigation bar draws a label at, however large the reader's text is.
const _barLabelMostScale = 1.3;

/// The way to Source files for the screens far from the harness; null where there is no server to attach a file on.
Future<void> Function(BuildContext context)? sourceFilesOpener(Harness h) {
  final sources = h.sources;
  final library = h.library;
  if (sources == null || library == null) return null;
  return (context) => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => SourceFilesScreen(
        service: sources,
        library: library,
        picker: h.sourcePicker,
      ),
    ),
  );
}

/// The pending imports, on the screen where they are looked over.
Future<void> openImports(
  BuildContext context,
  Harness h, {
  ChecksTab tab = ChecksTab.imports,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => ChecksScreen(
      imports: h.imports,
      checks: h.checks,
      library: h.library,
      picker: h.importPicker,
      auto: h.auto,
      initialTab: tab,
    ),
  ),
);
