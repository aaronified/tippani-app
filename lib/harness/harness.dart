import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../library/series_put.dart';
import '../library/book_files.dart';
import '../dictionary/dictionary_service.dart';
import '../dictionary/pack_downloads.dart';
import '../dictionary/saved_words.dart';
import '../dictionary/wiki_lookup.dart';

import '../admin/admin_service.dart';
import '../listen/abs/abs_account.dart';
import '../listen/abs/gateway_abs_client.dart';
import '../api/api_client.dart';
import '../listen/listen_kit.dart';
import '../listen/mirror/abs_mirror.dart';
import '../listen/mirror/edition_store.dart';
import '../listen/mirror/mirror_controller.dart';
import '../listen/player/bookmark_moves.dart';
import '../listen/player/bookmark_pipeline.dart';
import '../listen/portion/quote_audio_waiting.dart';
import '../listen/player/listen_backend.dart';
import '../listen/player/listen_controller.dart';
import '../listen/player/listen_prefs.dart';
import '../listen/speech/speech_check.dart';
import '../listen/speech/speech_model_manager.dart';
import '../api/speech_models.dart';
import '../admin/server_files.dart';
import '../checks/checks_service.dart';
import '../imports/import_picker.dart';
import '../imports/import_service.dart';
import '../account/account_service.dart';
import '../account/preferences.dart';
import '../l10n/l10n.dart';
import '../lookup/check.dart';
import '../lookup/doors.dart';
import '../lookup/kept_people.dart';
import '../lookup/lookups.dart';
import '../lookup/people_doors.dart';
import '../lookup/phone_choices.dart';
import '../people/choices.dart';
import '../metadata/metadata_service.dart';
import '../metadata/supplier_keys.dart';
import '../koreader/koreader_folder.dart';
import '../koreader/koreader_folder_sync.dart';
import '../koreader/koreader_opener.dart';
import '../tools/koreader_service.dart';
import '../people/people_console.dart';
import '../people/people_directory.dart';
import '../tools/cover_search.dart';
import '../sources/source_picker.dart';
import '../sources/sources_service.dart';
import '../people/people_service.dart';
import '../quiz/quiz.dart';
import '../share/share_people.dart';
import '../share/share_seen.dart';
import '../anthologies/anthologies.dart';
import '../anthologies/offline_anthologies.dart';
import '../boards/board_service.dart';
import '../library/cover_cache.dart';
import '../library/work_keeper.dart';
import '../api/offline_writes.dart';
import '../tools/context_store.dart';
import '../tools/quote_context.dart';
import '../tools/work_details_source.dart';
import '../tools/work_edit_service.dart';
import '../tags/tag_service.dart';
import '../tour/tour_store.dart';
import '../tools/server_tools.dart';
import '../tools/work_lookup.dart';
import '../app_controller.dart';
import '../library/library_backup.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../sync/auto_sync.dart';
import '../sync/fingerprint.dart';
import '../sync/pull_sync.dart';
import '../sync/push_sync.dart';
import '../sync/quote_attach.dart';
import '../settings/settings_backup.dart';
import '../settings/settings_store.dart';
import '../theme/theme_choice.dart';
import 'apk_install.dart';
import 'app_log.dart';
import 'backup.dart';
import 'changelog.dart';
import 'files.dart';
import 'update_check.dart';
import 'update_controller.dart';
import 'version.dart';

/// A file the reader chose to restore.
class PickedFile {
  const PickedFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Saving and choosing the backup file with the system's own pickers. Tests hand the harness a fake.
abstract interface class BackupPicker {
  /// Saves [bytes] as [fileName] where the reader chooses; true when it was, false when cancelled.
  Future<bool> save(String fileName, Uint8List bytes);

  /// Lets the reader choose a file; null when cancelled. Throws [BackupException] for a file too big.
  Future<PickedFile?> pick();
}

class SystemBackupPicker implements BackupPicker {
  const SystemBackupPicker();

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: tx('app.harness.save_your_backup'),
      fileName: fileName,
      bytes: bytes,
    );
    return saved != null;
  }

  @override
  Future<PickedFile?> pick() async {
    final f = await FilePicker.pickFile(
      dialogTitle: tx('app.harness.choose_a_tippani_backup'),
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (f == null) return null;
    final size = await f.length();
    if (size != null && size > maxBackupBytes) {
      throw const BackupException(BackupProblem.tooBig);
    }
    return PickedFile(f.name, await f.readAsBytes());
  }
}

/// Everything every screen of the app can rely on, built once: the log, the update check, the backups,
/// the changelog. It is the base the feature screens (pairing, capture, quotes) stand on, so a new screen
/// gets a log line, a backup section and an update toast without writing any of them.
class Harness {
  Harness({
    required this.files,
    required this.log,
    required this.updates,
    required this.backup,
    required this.picker,
    required this.settings,
    this.library,
    this.sync,
    this.pull,
    this.auto,
    this.runAutoSync = false,
    this.covers,
    this.people,
    this.directory,
    this.imports,
    this.checks,
    this.importPicker = const SystemImportPicker(),
    this.prefs,
    this.l10n,
    this.localeFetch,
    this.account,
    this.contextRules,
    this.peopleService,
    this.choices,
    this.coverSearch,
    this.metadata,
    this.keys,
    this.koreader,
    this.koreaderOpener,
    this.koreaderSync,
    this.sources,
    this.sourcePicker = const SystemSourcePicker(),
    this.peopleConsole,
    this.admin,
    this.serverFiles = const SystemServerFiles(),
    this.quiz,
    this.details,
    this.workEdit,
    this.bookFiles,
    this.contexts,
    this.anthologies,
    this.tools,
    this.tags,
    this.tellShared,
    this.writes,
    this.attach,
    this.lookup,
    this.boards,
    this.tour,
    this.abs,
    this.listen,
    this.editions,
    Future<List<ChangelogEntry>> Function()? changelogLoader,
    this.showWhatsNew = true,
    this.freshInstall = false,
  }) : _changelogLoader = changelogLoader ?? loadChangelog;

  /// Whether Audiobookshelf is available through the Tippani server, for the account in use. Null in a test about
  /// something else.
  final AbsAccount? abs;

  /// The listening player with its sign-in and settings; null where there is no native player (a test).
  final ListenKit? listen;

  /// The forms of each work that a source holds (an audiobook, a file); null in a test about something else.
  final EditionStore? editions;

  final AppFiles files;
  final AppLog log;
  final UpdateController updates;
  final BackupService backup;
  final BackupPicker picker;
  final SettingsStore settings;

  /// Where the app's colours come from (the phone's, a photo, or a palette); kept on this phone.
  late final ThemeChoice themeChoice = ThemeChoice(settings);

  /// The phone's own library of works and quotes, which is what lets the app work with no server. Null
  /// only in a test that is about something else.
  final LibraryStore? library;

  /// Sends the library to the paired server. One for the whole app, so leaving its screen mid-push and
  /// coming back cannot start a second push that sends the same items again.
  final PushSync? sync;

  /// Brings the server's library down and sends the phone's edits up. One for the whole app, for the same
  /// reason as [sync].
  final PullSync? pull;

  /// Keeps the phone and the server in step by itself and holds the conflicts it finds. Null in a test that is
  /// about something else.
  final AutoSync? auto;

  /// Whether the app starts [auto] when it opens. Off in tests, where a timer left running fails the test.
  final bool runAutoSync;

  /// Fetches and keeps cover pictures from the paired server. Null in a test that is about something else.
  final CoverSource? covers;

  /// Where the pictures of people (portraits, characters, signatures) for a shared quote come from.
  final SharePeopleSource? people;

  /// Everyone with a face on the server, kept on the phone, for the round portraits on a quote's chips.
  final PeopleDirectory? directory;

  /// Importing files on the server and reviewing what they staged. Null in a test about something else.
  final ImportService? imports;

  /// The server's checks: stray marks, corrections, times and places. Null in a test about something else.
  final ChecksService? checks;

  /// Choosing a file to import with the system's picker.
  final ImportPicker importPicker;

  /// The account's preferences (text size, colours, sections, language...), kept in step with the server's. Null
  /// in a test about something else.
  final PreferencesSource? prefs;

  /// The app's words in the language the reader chose. Null in a test about something else (English).
  final L10n? l10n;

  /// Reads the server's language files (`GET /locales`).
  final Future<Object?> Function()? localeFetch;

  /// The reader's account on the server: avatar, password, notifications, widget key.
  final AccountService? account;

  /// How much of a quote's source is shown around it, for everything and for one work.
  final ContextRules? contextRules;

  /// The pages of people and characters (and edits to a person) from the paired server.
  final PeopleService? peopleService;

  /// The questions of which person a shared name means: the server's and this phone's.
  final PeopleChoices? choices;

  /// Finds pictures that could be a work's cover or poster, online. Null in a test about something else.
  final CoverSearch? coverSearch;

  /// What the server could still find out about the library's works, and the works saved twice. Null in a test
  /// about something else.
  final MetadataService? metadata;

  /// The metadata suppliers' keys kept on this phone, in step with the server's for an admin (ADR-0155). Null in a
  /// test about something else.
  final SupplierKeys? keys;

  /// The reader's KOReader devices: the plugin's setup and each device's shelf (ADR-0098). Null in a test about
  /// something else.
  final KoreaderService? koreader;

  /// Hands a downloaded book to KOReader (ADR-0099); null in a test about something else, and then no button is drawn.
  final KoreaderOpener? koreaderOpener;

  /// Reads the sidecars the KOReader plugin leaves in a local folder; null in a test about something else.
  final KoreaderFolderSync? koreaderSync;

  /// The source files (ebooks, subtitles) works' quotes were found in, on the paired server. Null in a test about
  /// something else.
  final SourcesService? sources;

  /// Choosing a source file from the phone.
  final SourcePicker sourcePicker;

  /// Every person and character the server keeps, for the metadata console and the editing on their pages.
  final PeopleConsole? peopleConsole;

  /// Running the server (users, jobs, backups, updates, folders, sources), for an admin account. Null in a test about
  /// something else.
  final AdminService? admin;

  /// The system's file pickers for the server's big backup files.
  final ServerFiles serverFiles;

  /// Fetches a work's description, genres and cast from the paired server. Null in a test about something else.
  final WorkDetailsSource? details;

  /// Writes a work's cast (and its details, cover) through to the paired server. Null in a test about something else.
  final WorkEditService? workEdit;

  /// A book's files on this phone and their downloads from Grimmory (ADR-0968); null in a test about something else.
  final BookFiles? bookFiles;

  /// Fetches the stored context of a quote from the paired server. Null in a test about something else.
  final QuoteContextSource? contexts;

  /// The paired server's Daily Quiz and Practice. Null in a test that is about something else; without it the app
  /// has no Home tab.
  final QuizService? quiz;

  /// The paired server's anthologies. Null in a test that is about something else.
  final AnthologyService? anthologies;

  /// The paired server's bin and statistics. Null in a test that is about something else.
  final ServerTools? tools;

  /// The server's tags (their colours and styles) for the Tags page. Null in a test about something else.
  final TagService? tags;

  /// Tells the server a quote was shared, so it counts as seen. Null in a test about something else.
  final TellShared? tellShared;

  /// The small changes that wait for the server, and those it would not take (Home says which). Null in a test about
  /// something else.
  final OfflineWrites? writes;

  /// Moves a standalone quote onto a work (ADR-0165); null where there is no library.
  final QuoteAttach? attach;

  /// Finds a work's details through the paired server. Null in a test that is about something else.
  final WorkLookup? lookup;

  /// What the server holds for a board beyond its name and colour (picture, kind, order, hidden). Null in a test
  /// about something else.
  final BoardService? boards;

  /// Whether the first-run tour was seen, kept on this phone. Null in a test about something else, so no tour
  /// is offered over the screen under test.
  final TourStore? tour;

  /// Whether the first start of a new version shows what changed. Tests that are about something else
  /// turn it off so a dialog does not cover the screen under test.
  final bool showWhatsNew;

  /// True when this is the first time the app has run on the phone (no version was ever recorded), read before the
  /// what's-new pass records one. Only then is the tour offered of itself: someone upgrading has the app already and
  /// the What's new dialog to read, and the tour stays in Settings for them.
  final bool freshInstall;

  final Future<List<ChangelogEntry>> Function() _changelogLoader;
  List<ChangelogEntry>? _changelog;

  Future<List<ChangelogEntry>> changelog() async =>
      _changelog ??= await _changelogLoader();

  /// The real harness, for the app.
  static Harness open(
    SettingsStore settings,
    AppController controller, {
    LibraryStore? library,
    EditionStore? editions,
  }) {
    const files = ChannelAppFiles();
    // what a bookmark quote waiting in Pending imports will need once it is approved (ADR-0057); both lists belong
    // to the pairing, so a forgotten server forgets them
    final audioWaiting = QuoteAudioWaiting(settings);
    final moveQueue = BookmarkMoveQueue(settings);
    controller.offline.whenCleared.addAll([
      audioWaiting.clear,
      moveQueue.clear,
    ]);
    // set once the bookmark pipeline exists; the sync's after-list runs it when the server answers again
    Future<Object?> Function()? retryBookmarkMoves;
    // the changes made with no server, kept to be sent: built first, because the sync and the work page ask it whether a
    // rating of the reader's is still on its way before they take the server's (ADR-0075)
    final writes = OfflineWrites(controller, settings, log: appLog);
    bool ratingWaiting(int serverId) =>
        writes.hasPending('/books/$serverId/ratings');
    final push = library == null
        ? null
        : PushSync(library, controller, log: appLog);
    final pull = library == null
        ? null
        : PullSync(
            library,
            controller,
            log: appLog,
            waiting: audioWaiting,
            ratingWaiting: ratingWaiting,
          );
    final attach = _attaching(
      library,
      controller,
      writes,
      settings,
      push,
      pull,
    );
    final covers = CoverCache(controller);
    final workDetails = PairedWorkDetails(
      controller,
      ratingWaiting: ratingWaiting,
      castWaiting: (serverId) => castIsWaiting(writes, serverId),
      castOnlyHere: (work) async {
        final id = work.serverId;
        if (id != null) {
          await sendFoundCast(writes, id, heldCast(work), name: work.title);
        }
      },
    );
    // covers the server could not serve are not asked for again until the app is next opened
    final missedCovers = <String>{};
    // pictures kept for the last account are not shown to the next
    controller.offline.whenCleared.add(() async {
      missedCovers.clear();
      await covers.clear();
    });
    // the sync's place in the last server's change log is not this pairing's (ADR-0073); the place is kept per server
    // and account as well, so this is the second lock, not the only one
    if (library != null) {
      controller.offline.whenCleared.add(library.forgetSyncCursor);
    }
    // what this phone looked up about people, shown from here until the server has it (ADR-0157)
    final keptPeople = KeptPeople(
      file: () async => File(
        '${(await getApplicationSupportDirectory()).path}/kept_people.json',
      ),
      read: (name) async => (await covers.fileFor(name))?.readAsBytes(),
    );
    controller.offline.whenCleared.add(keptPeople.clear);
    final directory = PairedPeopleDirectory(
      controller,
      covers,
      kept: keptPeople,
    );
    pull?.onFaces = directory.rememberFaces;
    // a setting or an anthology change the server will not take is listed with the other refused changes
    final prefs = PairedPreferences(
      controller,
      settings,
      dropped: writes.refuse,
    );
    final keys = SupplierKeys(
      controller,
      SecureKeyVault(),
      dropped: writes.refuse,
      log: appLog,
    );
    // the lookups this phone makes itself, with no server or one that cannot (ADR-0156)
    final phone = PhoneLookups(keys, controller: controller);
    final checks = library == null
        ? null
        : PhoneChecks(phone, library, covers, faces: directory.rememberFaces);
    // a work this phone first sends to the server takes the cast looked up for it along
    push?.created = (work, serverId) async {
      if (work.kind != WorkKind.book) {
        await sendFoundCast(writes, serverId, heldCast(work), name: work.title);
      }
    };
    final pairedPeople = PairedPeopleService(controller);
    // which person a shared name means: the server's questions, and those this phone's own lookups raise (ADR-0164)
    final serverChoices = ServerChoices(controller, writes: writes);
    final phoneChoices = library == null
        ? null
        : PhoneChoices(
            phone,
            library,
            kept: keptPeople,
            covers: covers,
            discard: covers.discard,
            file: () async => File(
              '${(await getApplicationSupportDirectory()).path}/person_choices.json',
            ),
          );
    if (phoneChoices != null) {
      controller.offline.whenCleared.add(phoneChoices.clear);
    }
    Future<void> sendPeople() async {
      if (!pairedPeople.available) return;
      // answers given on this phone first: what was found by name is filed only where nothing is being asked
      await phoneChoices?.sendTo(
        pairedPeople,
        serverChoices,
        dropped: writes.refuse,
      );
      final before = keptPeople.unsent;
      await keptPeople.send(pairedPeople, dropped: writes.refuse);
      if (keptPeople.unsent != before) await directory.refresh();
    }

    final anthologies = OfflineAnthologies(
      ServerAnthologies(controller),
      controller.offline,
      settings,
      lookup: library == null
          ? null
          : (kind, id) => passageOf(library, kind, id),
      keepPicture: covers.keepLocal,
      discardPicture: covers.discard,
      dropped: writes.refuse,
    );
    final contextStore = FileContextStore(
      () async => Directory(
        '${(await getApplicationSupportDirectory()).path}/contexts',
      ),
    );
    controller.offline.whenCleared.add(contextStore.clear);
    final contexts = PairedQuoteContext(controller, store: contextStore);
    final l10n = L10n()..use(prefs.prefs.locale);
    Tr.current = l10n; // code with no screen (a service wording an error) speaks in the same language
    prefs.addListener(() => l10n.use(prefs.prefs.locale));
    final auto = push == null || pull == null
        ? null
        : AutoSync(
            push: push,
            pull: pull,
            controller: controller,
            log: appLog,
            after: [
              prefs.flush,
              anthologies.flush,
              writes.flush,
              keys.sync,
              sendPeople,
              () async => retryBookmarkMoves?.call(),
              () => flushPendingSeries(
                library!,
                PairedWorkEdit(controller, writes: writes),
              ),
              () => keepContexts(library!, contexts),
              () => keepWorkExtras(
                library!,
                covers,
                workDetails,
                missed: missedCovers,
                // the reader's setting: everything at once, or a few dozen a sync
                limit: settings.keepAllOffline ? 1 << 30 : 60,
                originals: settings.keepAllOffline,
              ),
            ],
          );
    // a change made with no server counts as something to send, so it goes up when the server next answers
    // and not only when the library changed
    void queued() {
      if (anthologies.pending.value > 0 ||
          writes.pending.value > 0 ||
          keys.pending.value > 0 ||
          keptPeople.unsent > 0 ||
          (phoneChoices?.untold ?? 0) > 0 ||
          prefs.hasPending) {
        auto?.queueChanged();
      }
    }

    anthologies.pending.addListener(queued);
    writes.pending.addListener(queued);
    keys.pending.addListener(queued);
    prefs.addListener(queued);
    keptPeople.addListener(queued);
    phoneChoices?.addListener(queued);
    phoneChoices?.send = sendPeople;
    // a queue left by the last run is sent at this one's start too
    queued();
    // AUDIOBOOKSHELF is reached through the Tippani server only (ADR-0046, ADR-0059); the phone holds no sign-in. The
    // answer follows the account in use.
    final player = ListenController(ChannelListenBackend());
    final abs = AbsAccount(
      account: () => controller.preferences.owner ?? 'phone',
      gateway: AbsGateway(
        run: <T>(Future<T> Function(ApiClient c) run) async {
          final r = await controller.withClient(run);
          if (r == null && !controller.paired) {
            throw const ApiException(ApiFailure.unauthorised, 'not paired');
          }
          return r as T;
        },
        capabilities: () => controller.check?.capabilities,
      ),
    );
    final listenPrefs = ListenPrefs(player: player, words: l10n);
    final mirror = library == null || editions == null
        ? null
        : MirrorController(
            abs: abs,
            mirror: AbsMirror(library: library, editions: editions),
            editions: editions,
            keepPicture: covers.keepLocal,
          );
    final importService = PairedImportService(controller);
    final bookFiles = BookFiles(
      ticket: (sid, format) async => GrimmoryFileTicket.fromJson(
        await controller.withClient<Object?>(
          (c) => c.getJsonLive(
            '/books/$sid/grimmory-file?format=${Uri.encodeQueryComponent(format)}',
          ),
        ),
      ),
      folder: () async => Directory(
        '${(await getApplicationSupportDirectory()).path}/book_files',
      ),
      workOf: library == null ? null : (id) => library.work(id),
      capabilities: () => controller.check?.capabilities,
    );
    final bookmarkPipeline = BookmarkPipeline(
      player: player,
      library: library,
      absClient: abs.client,
      moves: moveQueue,
      waiting: audioWaiting,
      workIdOf: editions == null
          ? null
          : (itemId) async => (await editions.byRemote('abs', itemId))?.workId,
    );
    retryBookmarkMoves = bookmarkPipeline.retryMoves;
    final speechModels = SpeechModelManager(
      storage: () async {
        final m = await player.speechModelStorage();
        final dir = m?['dir'];
        if (dir is! String) {
          throw const FileSystemException('no folder for the speech model');
        }
        final free = m?['freeBytes'];
        return SpeechModelStorage(
          directory: Directory(dir),
          freeBytes: free is num ? free.toInt() : null,
        );
      },
      api: () {
        final client = controller.authedClient();
        return client == null ? null : SpeechModelsApi(client);
      },
      capabilities: () => controller.check?.capabilities,
      runTest: player.ownSpeechTest,
      onChanged: () => listenPrefs.clearSpeechResult(SpeechRoute.own),
    );
    Future<void> follow() async {
      await abs.load();
      await player.setAccount(abs.account);
      await listenPrefs.load();
      if (mirror != null) {
        await mirror.load();
        // the app opening is one of the events a mirror run happens on
        await mirror.run();
      }
    }

    controller.preferences.addListener(follow);
    follow();
    player.refresh();
    // the dictionary and the words the reader kept from it (ADR-0094)
    DictionaryService.instance = DictionaryService(
      downloads: PackDownloads(
        folder: () async => Directory(
          '${(await getApplicationSupportDirectory()).path}/dictionaries',
        ),
      ),
    );
    SavedWords.instance = SavedWords(
      remote: () => ServerSavedWords(controller.authedClient),
      file: () async => File(
        '${(await getApplicationSupportDirectory()).path}/saved_words.json',
      ),
    );
    WikiLookup.instance = WikiLookup(
      controller.authedClient,
      offered: () => WikiLookup.serverOffers(
        paired: controller.paired,
        server: controller.check?.capabilities,
      ),
    );
    return Harness(
      abs: abs,
      listen: ListenKit(
        abs: abs,
        player: player,
        prefs: listenPrefs,
        mirror: mirror,
        bookmarks: bookmarkPipeline,
        speechModels: speechModels,
      ),
      editions: editions,
      files: files,
      log: appLog,
      updates: UpdateController(
        check: GitHubReleaseCheck(client: http.Client()),
        installer: OtaApkInstaller(),
        log: appLog,
      ),
      backup: BackupService(
        files,
        contributors: [
          SettingsBackup(
            settings,
            onRestored: controller.refresh,
            forget: controller.forget,
          ),
          if (library != null) LibraryBackup(library),
        ],
      ),
      picker: const SystemBackupPicker(),
      settings: settings,
      library: library,
      sync: push,
      pull: pull,
      auto: auto,
      runAutoSync: true,
      tour: TourStore(),
      freshInstall: (settings.lastSeenVersion ?? '').isEmpty,
      covers: covers,
      people: PairedSharePeople(controller, directory),
      directory: directory,
      imports: importService,
      checks: PairedChecksService(controller),
      prefs: prefs,
      l10n: l10n,
      localeFetch: () =>
          controller.withClient<Object?>((c) => c.getJson('/locales')),
      account: PairedAccount(controller),
      contextRules: PairedContextRules(controller, writes: writes),
      peopleService: library == null
          ? pairedPeople
          : FallbackPeopleService(
              pairedPeople,
              phone,
              keptPeople,
              library: library,
              covers: covers,
              send: sendPeople,
              choices: phoneChoices,
            ),
      choices: AppChoices(serverChoices, phoneChoices),
      coverSearch: FallbackCoverSearch(PairedCoverSearch(controller), phone),
      metadata: checks == null
          ? PairedMetadataService(controller)
          : FallbackMetadataService(
              PairedMetadataService(controller),
              checks,
              writes: writes,
            ),
      keys: keys,
      koreader: PairedKoreader(controller),
      koreaderOpener: ChannelKoreaderOpener(SharedPreferences.getInstance),
      koreaderSync: KoreaderFolderSync(
        folder: ChannelKoreaderFolder(SharedPreferences.getInstance),
        prefs: SharedPreferences.getInstance,
        files: bookFiles.listAll,
        library: library,
        imports: importService,
      ),
      sources: PairedSourcesService(controller),
      peopleConsole: PairedPeopleConsole(controller),
      admin: PairedAdminService(controller, keySaved: keys.savedOnServer),
      quiz: ServerQuiz(controller, settings),
      details: workDetails,
      workEdit: checks == null
          ? PairedWorkEdit(controller, writes: writes)
          : FallbackWorkEdit(
              PairedWorkEdit(controller, writes: writes),
              checks,
              writes: writes,
            ),
      bookFiles: bookFiles,
      contexts: contexts,
      anthologies: anthologies,
      tools: PairedServerTools(controller, writes: writes),
      tags: PairedTagService(controller, writes: writes),
      tellShared: tellSharedThrough(writes),
      writes: writes,
      attach: attach,
      lookup: FallbackWorkLookup(PairedWorkLookup(controller), phone),
      boards: library == null ? null : ServerBoards(controller, library),
    );
  }

  /// A harness with nothing real in it, for tests: bytes in memory, an update check that finds nothing, an
  /// installer that does nothing, and no "what is new" dialog.
  factory Harness.fake(
    SettingsStore settings, {
    AppController? controller,
    AppFiles? files,
    AppLog? log,
    ReleaseCheck? check,
    ApkInstaller? installer,
    BackupPicker? picker,
    LibraryStore? library,
    CoverSource? covers,
    SharePeopleSource? people,
    PeopleDirectory? directory,
    ImportService? imports,
    ChecksService? checks,
    ImportPicker? importPicker,
    PreferencesSource? prefs,
    L10n? l10n,
    AccountService? account,
    ContextRules? contextRules,
    PeopleService? peopleService,
    PeopleChoices? choices,
    CoverSearch? coverSearch,
    MetadataService? metadata,
    SupplierKeys? keys,
    KoreaderService? koreader,
    KoreaderOpener? koreaderOpener,
    KoreaderFolderSync? koreaderSync,
    SourcesService? sources,
    SourcePicker? sourcePicker,
    PeopleConsole? peopleConsole,
    AdminService? admin,
    ServerFiles? serverFiles,
    QuizService? quiz,
    WorkDetailsSource? details,
    WorkEditService? workEdit,
    BookFiles? bookFiles,
    QuoteContextSource? contexts,
    AnthologyService? anthologies,
    ServerTools? tools,
    TagService? tags,
    OfflineWrites? writes,
    WorkLookup? lookup,
    BoardService? boards,
    TourStore? tour,
    ListenKit? listen,
    List<ChangelogEntry>? changelog,
    bool showWhatsNew = false,
    bool freshInstall = false,
  }) {
    final f = files ?? MemoryAppFiles();
    final l = log ?? AppLog();
    final push = library == null || controller == null
        ? null
        : PushSync(library, controller, log: l);
    final pull = library == null || controller == null
        ? null
        : PullSync(library, controller, log: l);
    final attach = _attaching(
      library,
      controller,
      writes,
      settings,
      push,
      pull,
    );
    return Harness(
      files: f,
      log: l,
      updates: UpdateController(
        check: check ?? FixedReleaseCheck(const UpToDate()),
        installer: installer ?? const NullApkInstaller(),
        log: l,
      ),
      backup: BackupService(
        f,
        contributors: [
          SettingsBackup(
            settings,
            onRestored: controller?.refresh,
            forget: controller?.forget,
          ),
          if (library != null) LibraryBackup(library),
        ],
      ),
      picker: picker ?? const _NoPicker(),
      settings: settings,
      library: library,
      sync: push,
      pull: pull,
      auto: push == null || pull == null || controller == null
          ? null
          : AutoSync(push: push, pull: pull, controller: controller, log: l),
      covers: covers,
      people: people,
      directory: directory,
      imports: imports,
      checks: checks,
      importPicker: importPicker ?? const SystemImportPicker(),
      prefs: prefs,
      l10n: l10n,
      account: account,
      contextRules: contextRules,
      peopleService: peopleService,
      choices: choices,
      coverSearch: coverSearch,
      metadata: metadata,
      keys: keys,
      koreader: koreader,
      koreaderOpener: koreaderOpener,
      koreaderSync: koreaderSync,
      sources: sources,
      sourcePicker: sourcePicker ?? const SystemSourcePicker(),
      peopleConsole: peopleConsole,
      admin: admin,
      serverFiles: serverFiles ?? const SystemServerFiles(),
      quiz: quiz,
      details: details,
      workEdit: workEdit,
      bookFiles: bookFiles,
      contexts: contexts,
      anthologies: anthologies,
      tools: tools,
      tags: tags,
      writes: writes,
      attach: attach,
      lookup: lookup,
      boards: boards,
      tour: tour,
      listen: listen,
      changelogLoader: () async => changelog ?? const [],
      showWhatsNew: showWhatsNew,
      freshInstall: freshInstall,
    );
  }

  /// Opens the log's run and notes the version; called once from `main`.
  Future<void> start() => log.start(version: appVersion, files: files);

  /// Reads the account's preferences and the server's language files again (the app does this as it opens, and
  /// after pairing). A server that cannot be reached leaves what the phone holds.
  Future<void> refreshAccountSettings() async {
    await prefs?.refresh();
    final fetch = localeFetch;
    if (l10n != null && fetch != null) {
      try {
        l10n!.useServerFiles(await fetch());
      } on Object {
        // the languages the app ships are enough
      }
    }
  }
}

/// The one [QuoteAttach], with the sync told to leave alone what it is moving.
QuoteAttach? _attaching(
  LibraryStore? library,
  AppController? controller,
  OfflineWrites? writes,
  SettingsStore settings,
  PushSync? push,
  PullSync? pull,
) {
  if (library == null) return null;
  final attach = QuoteAttach(
    library,
    controller: controller,
    writes: writes,
    settings: settings,
  );
  push?.moving = attach.moving;
  pull
    ?..moving = attach.moving
    ..movingRow = attach.movingRow;
  return attach;
}

class _NoPicker implements BackupPicker {
  const _NoPicker();

  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;

  @override
  Future<PickedFile?> pick() async => null;
}

/// What the phone knows about the quote the server calls [serverId] in its [kind] table, drawn the way an
/// anthology's passage is, so one added with no server shows its words at once (ADR-0022).
Future<Map<String, Object?>?> passageOf(
  LibraryStore library,
  String kind,
  int serverId,
) async {
  // looked up by the server's id: an anthology can hold a quote from any year, not only the newest few
  for (final q in await library.quotesByServerId(serverId)) {
    final w = q.workId == null ? null : await library.work(q.workId!);
    if (entryKindOf(realmOfQuote(w)) != kind) continue;
    return {
      'quote': q.text,
      'color': q.color,
      'language': q.language,
      'favorite': q.favorite,
      'source': w?.title ?? '',
      'credit': w?.creator ?? '',
    };
  }
  return null;
}
