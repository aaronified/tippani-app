import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/danger.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/listen_prefs.dart';
import '../../theme/tabler.dart';
import '../library_widgets.dart' show EmptyState;
import 'listen_format.dart';
import '../../widgets/chip_wrap.dart';
import '../../widgets/message_bar.dart';

Future<void> _sheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      // every sheet spans the screen: one sized to its content stood inset while the next spanned it
      builder: (context) =>
          SizedBox(width: double.infinity, child: builder(context)),
    );

/// A sheet's name, where the app's other sheets put theirs: at the start of the line.
class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
    child: SizedBox(
      width: double.infinity,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

/// Playback speed: presets and a stepper in tenths, from 0.5 to 2.
Future<void> showSpeedSheet(BuildContext context, ListenKit kit) =>
    _sheet(context, (_) => _SpeedSheet(kit: kit));

class _SpeedSheet extends StatelessWidget {
  const _SpeedSheet({required this.kit});
  final ListenKit kit;

  static const presets = [0.5, 1.0, 1.2, 1.5, 1.7, 2.0];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final speed = kit.player.state?.speed ?? 1;
        void set(double v) =>
            kit.player.setSpeed((v.clamp(0.5, 2.0) * 10).round() / 10);
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetTitle(context.tr('app.listen.speed_title')),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: '-0.1',
                    onPressed: () => set(speed - 0.1),
                    icon: const Icon(Ti.minus),
                  ),
                  SizedBox(
                    width: 120,
                    child: Text(
                      speedLabel(speed),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: '+0.1',
                    onPressed: () => set(speed + 0.1),
                    icon: const Icon(Ti.plus),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ChipWrap(
                  children: [
                    for (final p in presets)
                      ChoiceChip(
                        label: Text(speedLabel(p)),
                        selected: (speed - p).abs() < 0.05,
                        onSelected: (_) => set(p),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The sleep timer: the official app's lengths, End of Chapter, a custom length, and while it runs plus and
/// minus five minutes and Cancel.
Future<void> showSleepSheet(BuildContext context, ListenKit kit) =>
    _sheet(context, (_) => _SleepSheet(kit: kit));

class _SleepSheet extends StatelessWidget {
  const _SleepSheet({required this.kit});
  final ListenKit kit;

  static const minutes = [5, 10, 15, 30, 45, 60, 90];

  Future<void> _custom(BuildContext context) async {
    final field = TextEditingController();
    final n = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.sleep_custom')),
        content: TextField(
          controller: field,
          autofocus: true,
          keyboardType: TextInputType.number,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(
            suffixText: context.tr('app.listen.minutes_unit'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(field.text)),
            child: Text(context.tr('app.common.ok')),
          ),
        ],
      ),
    );
    // not disposed here: the dialog is still animating away and its text box still reads it
    if (n != null && n > 0) {
      await kit.player.setSleepTimer(minutes: n);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final s = kit.player.state;
        final running =
            s?.sleepRemaining != null || (s?.sleepEndOfChapter ?? false);
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetTitle(context.tr('app.listen.sleep_title')),
              const SizedBox(height: 4),
              if (running) ...[
                if (s?.sleepRemaining != null)
                  Text(
                    clock((s!.sleepRemaining!).toDouble()),
                    style: Theme.of(context).textTheme.headlineMedium,
                  )
                else
                  Text(context.tr('app.listen.sleep_chapter')),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.outlined(
                      tooltip: context.tr('app.listen.sleep_less'),
                      onPressed: () => kit.player.adjustSleepTimer(-5),
                      icon: const Icon(Ti.minus),
                    ),
                    const SizedBox(width: 16),
                    IconButton.outlined(
                      tooltip: context.tr('app.listen.sleep_more'),
                      onPressed: () => kit.player.adjustSleepTimer(5),
                      icon: const Icon(Ti.plus),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    await kit.player.cancelSleepTimer();
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(context.tr('app.listen.sleep_cancel')),
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ChipWrap(
                    children: [
                      for (final m in minutes)
                        ActionChip(
                          label: Text(
                            context.tr('app.listen.sleep_minutes', {'n': m}),
                          ),
                          onPressed: () async {
                            await kit.player.setSleepTimer(minutes: m);
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                      if (s?.hasChapters ?? false)
                        ActionChip(
                          label: Text(context.tr('app.listen.sleep_chapter')),
                          onPressed: () async {
                            await kit.player.setSleepTimer(endOfChapter: true);
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                      ActionChip(
                        label: Text(context.tr('app.listen.sleep_custom')),
                        onPressed: () => _custom(context),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// The chapters, the current one marked, a tap to go there and close.
Future<void> showChaptersSheet(BuildContext context, ListenKit kit) =>
    _sheet(context, (_) => _ChaptersSheet(kit: kit));

class _ChaptersSheet extends StatelessWidget {
  const _ChaptersSheet({required this.kit});
  final ListenKit kit;

  @override
  Widget build(BuildContext context) {
    final s = kit.player.state;
    if (s == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final scale = kit.prefs.scaleBySpeed;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          _SheetTitle(
            context.tr('app.listen.chapters_count', {'n': s.chapters.length}),
          ),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              itemCount: s.chapters.length,
              itemBuilder: (context, i) {
                final c = s.chapters[i];
                final current = i == s.chapterIndex;
                return Container(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        width: 4,
                        color: current ? scheme.primary : Colors.transparent,
                      ),
                    ),
                  ),
                  // the tile paints on this Material, so its ink shows over the highlight
                  child: Material(
                    color: current
                        ? scheme.primaryContainer.withAlpha(90)
                        : Colors.transparent,
                    child: ListTile(
                      title: Text(c.title),
                      subtitle: Text(
                        context.tr('app.listen.chapter_start_length', {
                          'start': clock(
                            atSpeed(c.start, s.speed, scale: scale),
                          ),
                          'length': clock(
                            atSpeed(c.length, s.speed, scale: scale),
                          ),
                        }),
                      ),
                      onTap: () {
                        kit.player.seek(c.start);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The bookmarks of this book, a tap to go there, delete, and Create Bookmark at the current time.
Future<void> showBookmarksSheet(BuildContext context, ListenKit kit) =>
    _sheet(context, (_) => _BookmarksSheet(kit: kit));

class _BookmarksSheet extends StatefulWidget {
  const _BookmarksSheet({required this.kit});
  final ListenKit kit;

  @override
  State<_BookmarksSheet> createState() => _BookmarksSheetState();
}

class _BookmarksSheetState extends State<_BookmarksSheet> {
  /// The sheet's own message bar: one raised on the screen under the sheet would be drawn behind it.
  final _messages = GlobalKey<ScaffoldMessengerState>();

  AbsClient? _client;
  List<AbsBookmark> _marks = const [];
  Object? _error;
  bool _loading = true;

  String? get _item => widget.kit.player.state?.itemId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final c = widget.kit.abs.client();
    final item = _item;
    if (c == null || item == null) {
      setState(() => _loading = false);
      return;
    }
    _client?.close();
    _client = c;
    try {
      final me = await c.me();
      if (!mounted) return;
      setState(() {
        _marks = [
          for (final b in me.bookmarks)
            if (b.itemId == item) b,
        ]..sort((a, b) => a.time.compareTo(b.time));
        _error = null;
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _create() async {
    final field = TextEditingController(
      text: bookmarkDefaultTitle(DateTime.now()),
    );
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.new_bookmark')),
        content: TextField(
          controller: field,
          autofocus: true,
          // the date the note starts as is wider than the box on a narrow phone: it wraps, so all of it is read
          maxLines: null,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: context.tr('app.listen.bookmark_note'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text.trim()),
            child: Text(context.tr('app.listen.create_bookmark')),
          ),
        ],
      ),
    );
    // not disposed here: the dialog is still animating away and its text box still reads it
    if (title == null) return;
    final made = await widget.kit.player.addBookmark(title);
    if (!mounted) return;
    if (made != null) {
      // shown at once; the server's list replaces it when it answers
      setState(() {
        _marks = [
          ..._marks.where((m) => m.time != made.time),
          AbsBookmark(
            itemId: _item ?? '',
            time: made.time,
            title: made.title,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        ]..sort((a, b) => a.time.compareTo(b.time));
      });
      _messages.currentState?.showSnackBar(
        SnackBar(content: Text(context.tr('app.listen.bookmark_added'))),
      );
    }
  }

  Future<void> _delete(AbsBookmark m) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.remove_bookmark')),
        content: Text(m.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.listen.remove')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await _client?.deleteBookmark(m.itemId, m.time);
      if (mounted) setState(() => _marks = [..._marks]..remove(m));
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kit = widget.kit;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final s = kit.player.state;
        final speed = s?.speed ?? 1;
        final now = kit.player.position.floor();
        final exists = _marks.any((m) => m.time == now);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.95,
          builder: (context, scroll) => AppMessenger(
            key: _messages,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: AboveTheMessage(
                child: Column(
                  children: [
                    _SheetTitle(context.tr('app.listen.your_bookmarks')),
                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : ListView(
                              controller: scroll,
                              children: [
                                if (_error != null)
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      context.tr(
                                        'app.listen.bookmarks_offline',
                                      ),
                                    ),
                                  ),
                                if (_marks.isEmpty && _error == null)
                                  EmptyState(
                                    icon: Ti.bookmark,
                                    title: context.tr(
                                      'app.listen.no_bookmarks',
                                    ),
                                  ),
                                for (final m in _marks)
                                  ListTile(
                                    leading: Icon(
                                      Ti.bookmark,
                                      color: m.time == now
                                          ? scheme.primary
                                          : null,
                                    ),
                                    title: Text(m.title),
                                    subtitle: Text(
                                      clock(
                                        atSpeed(
                                          m.time.toDouble(),
                                          speed,
                                          scale: kit.prefs.scaleBySpeed,
                                        ),
                                      ),
                                    ),
                                    trailing: IconButton(
                                      tooltip: context.tr(
                                        'app.listen.remove_bookmark',
                                      ),
                                      icon: Icon(
                                        Ti.trash,
                                        color: dangerColor(context),
                                      ),
                                      onPressed: () => _delete(m),
                                    ),
                                    onTap: () {
                                      kit.player.seek(m.time.toDouble());
                                      Navigator.pop(context);
                                    },
                                  ),
                              ],
                            ),
                    ),
                    if (!exists)
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: s == null ? null : _create,
                              icon: const Icon(Ti.bookmark),
                              label: Text(
                                context.tr('app.listen.create_bookmark_at', {
                                  'time': clock(kit.player.position),
                                }),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The player's own settings: which bars, how time is shown, the jump amounts, rewind and fade.
Future<void> showPlayerSettingsSheet(BuildContext context, ListenKit kit) =>
    _sheet(context, (_) => _SettingsSheet(kit: kit));

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.kit});
  final ListenKit kit;

  @override
  Widget build(BuildContext context) {
    final p = kit.prefs;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SheetTitle(context.tr('app.listen.player_settings')),
            SwitchListTile(
              title: Text(context.tr('app.listen.total_track')),
              value: p.totalTrack,
              onChanged: p.setTotalTrack,
            ),
            SwitchListTile(
              title: Text(context.tr('app.listen.chapter_track')),
              value: p.chapterTrack,
              onChanged: p.setChapterTrack,
            ),
            SwitchListTile(
              title: Text(context.tr('app.listen.scale_elapsed')),
              value: p.scaleBySpeed,
              onChanged: p.setScaleBySpeed,
            ),
            _JumpTile(
              title: context.tr('app.listen.jump_back_time'),
              value: p.jumpBack,
              onChanged: p.setJumpBack,
            ),
            _JumpTile(
              title: context.tr('app.listen.jump_forward_time'),
              value: p.jumpForward,
              onChanged: p.setJumpForward,
            ),
            SwitchListTile(
              title: Text(context.tr('app.listen.auto_rewind')),
              // kept as "turned off" so a stored choice reads the same; shown as what it does when on
              value: !p.disableAutoRewind,
              onChanged: (on) => p.setDisableAutoRewind(!on),
            ),
            SwitchListTile(
              title: Text(context.tr('app.listen.fade_before_sleep')),
              value: !p.disableFade,
              onChanged: (on) => p.setDisableFade(!on),
            ),
          ],
        ),
      ),
    );
  }
}

class _JumpTile extends StatelessWidget {
  const _JumpTile({
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: DropdownButton<int>(
      icon: const Icon(Ti.chevronDown),
      value: ListenPrefs.jumpChoices.contains(value) ? value : 10,
      underline: const SizedBox.shrink(),
      items: [
        for (final s in ListenPrefs.jumpChoices)
          DropdownMenuItem(value: s, child: Text(jumpLabel(context.tr, s))),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );
}
