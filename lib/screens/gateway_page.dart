import 'dart:async';

import 'package:flutter/material.dart';

import '../api/abs_gateway.dart' show AbsLibraryChoice;
import '../api/api_client.dart';
import '../api/gateway_connection.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../widgets/address_fields.dart';
import '../widgets/outcome.dart';
import '../widgets/problem_note.dart';
import 'background_queue.dart';

/// What a page that connects the server to another server does, whichever server it is: read the connection, sign in,
/// choose libraries, start a sync and say how it went. The Audiobookshelf page and the Grimmory page are this with their
/// own calls and words; what only one of them has (Grimmory's ratings and database) stays on that page.
///
/// The rules are the pages' own: the password goes to the server once and is not kept; every message stays on the
/// screen until the next action; nothing is greyed out while a request runs (ADR-0041).
mixin GatewayPage<W extends StatefulWidget, S extends GatewayConnection>
    on State<W> {
  // Host, Port (optional), Use HTTPS and the URL base, as the arr apps ask (ADR-0078). What is sent is the same address as before.
  final addressBox = AddressFieldsController();
  final userBox = TextEditingController();
  final passwordBox = TextEditingController();
  late final BackgroundQueue queue;

  S? connection;
  List<AbsLibraryChoice> libraries = const [];
  Set<String> chosen = {};
  bool loading = true;
  bool connecting = false;

  /// A press of Sync now that the server has not answered yet.
  bool starting = false;

  /// The server's words when the connection could not be read.
  String? loadProblem;

  /// The server's own words behind [loadProblem], shown only on asking.
  String loadDetail = '';

  /// Under the password: why the server turned the sign-in down.
  String? formProblem;

  /// One line under the buttons that stays until the next action: how a sync went, or why an action failed.
  String? message;
  bool messageIsProblem = false;

  /// The press of Sync now being followed, so only the latest says how it went.
  int _press = 0;

  /// How a followed run failed, as said under the buttons: the card's line about the last run says nothing twice.
  String? runSaid;

  /// Whether the server has this page's feature at all.
  bool get supported;

  /// The time, where a test gives one.
  DateTime Function()? get clock;

  /// What is said when the server refused and sent no words of its own.
  String get refusedWords;

  /// What is said once the server has taken a press of Sync now.
  String get syncStartedWords;

  Future<S> readStatus();
  Future<List<AbsLibraryChoice>> readLibraryChoices();
  Future<S> sendConnect({
    required String address,
    required String username,
    required String password,
  });
  Future<void> sendLibraries(List<String> ids);
  Future<void> sendSyncNow();

  /// The connection was read as the page opened (or on Try again), before it is shown.
  void statusRead(S s) {}

  /// The server took the sign-in, before the new connection is shown.
  void connected(S s) {}

  @override
  void initState() {
    super.initState();
    queue = BackgroundQueue(resync: refresh);
    if (supported) {
      load();
    } else {
      loading = false;
    }
  }

  @override
  void dispose() {
    queue.dispose();
    addressBox.dispose();
    userBox.dispose();
    passwordBox.dispose();
    super.dispose();
  }

  String wordsOf(Object e) {
    if (e is ApiException && e.detail.trim().isNotEmpty) {
      return serverWords(e.detail.trim());
    }
    return refusedWords;
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      loadProblem = null;
    });
    try {
      final s = await readStatus();
      if (!mounted) return;
      _fillForm(s);
      statusRead(s);
      setState(() => connection = s);
      await _readLibraries(s);
      if (!mounted) return;
      setState(() => loading = false);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        // a plain sentence; the server's raw words wait behind Details
        loadProblem = causeWords(context, e);
        loadDetail = serverWordsOf(e);
      });
    }
  }

  /// Fills the address and username from the server's note of the connection.
  void _fillForm(S s) {
    if (s.connected && !s.needsLogin) return;
    if (addressBox.isEmpty && s.address.isNotEmpty) {
      addressBox.fill(s.address);
    }
    if (userBox.text.isEmpty && s.username.isNotEmpty) {
      userBox.text = s.username;
    }
  }

  Future<void> _readLibraries(S s) async {
    if (!s.connected || s.needsLogin || s.offline) return;
    try {
      final libs = await readLibraryChoices();
      if (!mounted) return;
      setState(() {
        libraries = libs;
        chosen = {
          for (final l in libs)
            if (l.chosen) l.id,
        };
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => flag(wordsOf(e)));
    }
  }

  void flag(String words) {
    message = words;
    messageIsProblem = true;
  }

  /// The quiet read after a change: the screen stays as it is until the answer lands.
  Future<void> refresh() async {
    try {
      final s = await readStatus();
      if (!mounted) return;
      setState(() => connection = s);
      await _readLibraries(s);
    } on Object {
      // keep what is shown; the next action or a reopen reads it again
    }
  }

  Future<void> connect() async {
    if (connecting) return;
    final address = addressBox.address;
    if (address == null) {
      // said on the form and kept there; nothing is sent
      setState(
        () => formProblem = context.tr(
          addressBox.parts.portIsValid
              ? 'app.address.bad_host'
              : 'app.address.bad_port',
        ),
      );
      return;
    }
    setState(() => connecting = true);
    final user = userBox.text.trim();
    final password = passwordBox.text;
    setState(() {
      formProblem = null;
      message = null;
    });
    try {
      final s = await sendConnect(
        address: address,
        username: user,
        password: password,
      );
      if (!mounted) return;
      passwordBox.clear();
      connected(s);
      setState(() => connection = s);
      await _readLibraries(s);
    } on Object catch (e) {
      if (!mounted) return;
      passwordBox.clear();
      setState(() => formProblem = wordsOf(e));
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  void toggle(AbsLibraryChoice l, bool on) {
    setState(() {
      on ? chosen.add(l.id) : chosen.remove(l.id);
      message = null;
    });
    queue.add(() async {
      final ids = [
        for (final x in libraries)
          if (chosen.contains(x.id)) x.id,
      ];
      try {
        await sendLibraries(ids);
      } on Object catch (e) {
        if (mounted) setState(() => flag(wordsOf(e)));
      }
    });
  }

  void syncNow() {
    setState(() {
      message = null;
      starting = true;
    });
    final press = ++_press;
    queue.add(() async {
      var before = connection?.lastRunAt ?? '';
      try {
        // a run since this one is what the press asked for
        before = (await readStatus()).lastRunAt;
      } on Object {
        // the one on the screen will do
      }
      try {
        await sendSyncNow();
        if (!mounted) return;
        setState(() {
          message = syncStartedWords;
          messageIsProblem = false;
        });
        unawaited(_follow(press, before));
      } on Object catch (e) {
        if (mounted) setState(() => flag(syncedWords(why: wordsOf(e))));
      } finally {
        if (mounted && press == _press) setState(() => starting = false);
      }
    });
  }

  /// Says how the sync just asked for went, once the server has run it.
  Future<void> _follow(int press, String before) async {
    bool wanted() => mounted && press == _press;
    final end = await syncOutcome(
      before: before,
      alive: wanted,
      read: () async {
        final s = await readStatus();
        // a change still going out is drawn from the screen's own state until it lands
        if (!s.syncing && wanted() && !queue.working) {
          setState(() => connection = s);
        }
        return (
          running: s.syncing,
          ranAt: s.lastRunAt,
          failed: s.lastOutcome.isNotEmpty && s.lastOutcome != 'ok',
          why: s.lastMessage,
        );
      },
    );
    // nothing else has been done on the screen in the meantime
    if (end == null || !wanted()) return;
    setState(() {
      message = end.words;
      messageIsProblem = end.failed;
      runSaid = end.failed ? end.words : null;
    });
  }

  /// How long ago [iso] was, in words; what cannot be read as a time is shown as it came.
  String when(String iso) {
    final at = DateTime.tryParse(iso);
    if (at == null) return iso;
    return agoWords(context, (clock ?? DateTime.now)().difference(at));
  }
}
