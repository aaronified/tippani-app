/// KOReader sync (KOSync): the reading place shared through a sync server the reader runs or is given, so a book carries on
/// where another KOReader, Readest or Tippani left it. The protocol is KOReader's own (its `kosync.koplugin`): a document is
/// named by the partial MD5 of its file, a place is a percentage plus a progress string, and the account is a user name and
/// the MD5 of its password, sent as two headers.
///
/// What crosses is the percentage. KOReader writes an XPointer into `progress` and reads one back, and an EPUB CFI is not one,
/// so Tippani sends its CFI there (a Tippani on another phone can use it) and goes to the percentage when the place came from
/// anywhere else.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'reading_progress.dart';

/// The server, the account and the id this phone goes by in it.
class KoSyncAccount {
  const KoSyncAccount({
    required this.url,
    required this.username,
    required this.password,
    required this.deviceId,
  });

  final String url, username, password, deviceId;

  /// The server's address with no trailing slash.
  String get base => url.trim().replaceAll(RegExp(r'/+$'), '');

  /// The key KOReader sends: the MD5 of the password, in hex.
  String get key => md5.convert(utf8.encode(password)).toString();

  KoSyncAccount copyWith({String? url, String? username, String? password}) =>
      KoSyncAccount(
        url: url ?? this.url,
        username: username ?? this.username,
        password: password ?? this.password,
        deviceId: deviceId,
      );
}

/// Where the account is kept: the password is a credential, so it goes in the platform's secure storage.
abstract class KoSyncSettings {
  /// The app's one store, set by the harness; null where nothing is set up.
  static KoSyncSettings? instance;

  Future<KoSyncAccount?> load();
  Future<void> save(KoSyncAccount a);
  Future<void> clear();

  /// A fresh id for this phone: 32 hex digits, as KOReader's own.
  static String newDeviceId() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join().toUpperCase();
  }
}

class SecureKoSyncSettings implements KoSyncSettings {
  SecureKoSyncSettings([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;

  @override
  Future<KoSyncAccount?> load() async {
    final url = await _s.read(key: 'kosync.url');
    final user = await _s.read(key: 'kosync.user');
    final pass = await _s.read(key: 'kosync.pass');
    if (url == null || user == null || pass == null) return null;
    var id = await _s.read(key: 'kosync.device');
    if (id == null) {
      id = KoSyncSettings.newDeviceId();
      await _s.write(key: 'kosync.device', value: id);
    }
    return KoSyncAccount(
      url: url,
      username: user,
      password: pass,
      deviceId: id,
    );
  }

  @override
  Future<void> save(KoSyncAccount a) async {
    await _s.write(key: 'kosync.url', value: a.url);
    await _s.write(key: 'kosync.user', value: a.username);
    await _s.write(key: 'kosync.pass', value: a.password);
    await _s.write(key: 'kosync.device', value: a.deviceId);
  }

  @override
  Future<void> clear() async {
    for (final k in ['url', 'user', 'pass']) {
      await _s.delete(key: 'kosync.$k');
    }
  }
}

/// A store in memory, for tests.
class MemoryKoSyncSettings implements KoSyncSettings {
  KoSyncAccount? account;

  @override
  Future<KoSyncAccount?> load() async => account;
  @override
  Future<void> save(KoSyncAccount a) async => account = a;
  @override
  Future<void> clear() async => account = null;
}

/// KOReader's name for a file: the MD5 of up to eleven 1 KiB samples, taken at offsets 0, 1 KiB, 4 KiB, 16 KiB … 1 GiB, stopping at
/// the first that is past the end. (Its `util.partialMD5`; the first offset is 0 because its shift by -2 wraps to nothing.)
Future<String?> partialMd5(File file) async {
  if (!await file.exists()) return null;
  final raf = await file.open();
  try {
    final samples = BytesBuilder(copy: false);
    final length = await raf.length();
    for (var i = -1; i <= 10; i++) {
      final offset = i < 0 ? 0 : 1024 << (2 * i);
      if (offset >= length) break;
      await raf.setPosition(offset);
      final sample = await raf.read(1024);
      if (sample.isEmpty) break;
      samples.add(sample);
    }
    return md5.convert(samples.takeBytes()).toString();
  } finally {
    await raf.close();
  }
}

/// A place the sync server holds.
class KoPlace {
  const KoPlace({
    required this.percentage,
    required this.progress,
    required this.device,
    required this.deviceId,
    this.timestamp,
  });

  final double percentage;
  final String progress, device, deviceId;
  final DateTime? timestamp;
}

class KoSyncException implements Exception {
  const KoSyncException(this.status);
  final int status;
  @override
  String toString() => 'KOSync server answered $status';
}

class KoSyncClient {
  KoSyncClient(this.account, {http.Client? client})
    : _http = client ?? http.Client();

  final KoSyncAccount account;
  final http.Client _http;

  Map<String, String> get _headers => {
    'accept': 'application/vnd.koreader.v1+json',
    'content-type': 'application/json',
    'x-auth-user': account.username,
    'x-auth-key': account.key,
  };

  Uri _uri(String path) => Uri.parse('${account.base}$path');

  /// Whether the server knows this user and key.
  Future<bool> authorize() async {
    final r = await _http
        .get(_uri('/users/auth'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  /// The place held for [document], or null when there is none.
  Future<KoPlace?> get(String document) async {
    final r = await _http
        .get(_uri('/syncs/progress/$document'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 404) return null;
    if (r.statusCode != 200) throw KoSyncException(r.statusCode);
    final j = jsonDecode(r.body);
    if (j is! Map || j['percentage'] is! num) return null;
    final ts = j['timestamp'];
    return KoPlace(
      percentage: (j['percentage'] as num).toDouble().clamp(0, 1),
      progress: '${j['progress'] ?? ''}',
      device: '${j['device'] ?? ''}',
      deviceId: '${j['device_id'] ?? ''}',
      timestamp: ts is num
          ? DateTime.fromMillisecondsSinceEpoch(ts.toInt() * 1000, isUtc: true)
          : null,
    );
  }

  Future<void> put({
    required String document,
    required String progress,
    required double percentage,
    required String device,
  }) async {
    final r = await _http
        .put(
          _uri('/syncs/progress'),
          headers: _headers,
          body: jsonEncode({
            'document': document,
            'progress': progress,
            'percentage': percentage,
            'device': device,
            'device_id': account.deviceId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200 && r.statusCode != 202) {
      throw KoSyncException(r.statusCode);
    }
  }
}

/// The sync server's place for one book, in the terms the reader already uses for the Tippani server's.
abstract class KoSyncRemote {
  /// The place the server holds if another device left it; null for none, or for one this phone wrote.
  Future<RemotePlace?> get();

  Future<void> put(String cfi, double fraction, String device);
}

class KoSyncBook implements KoSyncRemote {
  KoSyncBook(this.client, this.document);

  final KoSyncClient client;
  final String document;

  /// Opens the book's sync, or null when sync is not set up or the file cannot be read.
  static Future<KoSyncBook?> forFile(
    File file, {
    KoSyncSettings? settings,
    http.Client? http,
  }) async {
    final account = await (settings ?? KoSyncSettings.instance)?.load();
    if (account == null) return null;
    final doc = await partialMd5(file);
    if (doc == null) return null;
    return KoSyncBook(KoSyncClient(account, client: http), doc);
  }

  @override
  Future<RemotePlace?> get() async {
    final p = await client.get(document);
    if (p == null || p.deviceId == client.account.deviceId) return null;
    return RemotePlace(
      cfi: p.progress.startsWith('epubcfi(') ? p.progress : '',
      fraction: p.percentage,
      device: p.device,
      at: p.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  @override
  Future<void> put(String cfi, double fraction, String device) => client.put(
    document: document,
    progress: cfi,
    percentage: fraction,
    device: device,
  );
}
