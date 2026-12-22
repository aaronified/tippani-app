/// The calls the app makes to the Tippani server about the reader's KOReader devices (the server's KOReader routes, aaronified/tippani pull request 140; the app's
/// ADR-0098).
///
/// KOReader runs on an e-reader and talks to the Tippani server through its own plugin. The phone does two things for
/// it: it sets the plugin up (the server mints a pairing code the plugin claims) and it chooses which books each device
/// is offered, its shelf. Nothing here is cached: a shelf read back from the phone's copy would show a book on a device
/// that has since lost it.
library;

import 'api_client.dart';
import 'capabilities.dart';

/// The server feature that says it keeps a shelf for each KOReader device.
const String koreaderShelfFeature = 'koreader-shelf';

/// The server feature that says it can walk a reader through setting a KOReader plugin up.
const String koreaderSetupFeature = 'koreader-setup';

bool serverHasKoreaderShelf(Capabilities? capabilities) =>
    capabilities?.has(koreaderShelfFeature) ?? false;

bool serverHasKoreaderSetup(Capabilities? capabilities) =>
    capabilities?.has(koreaderSetupFeature) ?? false;

/// The server feature that says it speaks the kosync protocol, for Readest (ADR-0103).
const String kosyncFeature = 'kosync';

bool serverHasKosync(Capabilities? capabilities) =>
    capabilities?.has(kosyncFeature) ?? false;

/// What the reader types into Readest's KOReader sync settings. The password is a KOReader credential that exists in the
/// app only until this is dismissed: the server keeps it as a hash and cannot show it again.
class ReadestAccess {
  const ReadestAccess({
    required this.address,
    required this.username,
    required this.password,
  });

  final String address, username, password;
}

/// The menu path in KOReader that pairs the plugin. Shown to the reader as words, never a screenshot.
const List<String> koreaderPairPath = ['Tools', 'Tippani', 'Pair with Tippani'];

String _s(Object? v) => v is String ? v : '';
int _i(Object? v) => v is int ? v : 0;

/// One KOReader device the server knows (`GET /koreader/devices`).
class KoreaderDevice {
  const KoreaderDevice({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.lastSeenAt,
    required this.progressAt,
    required this.notesAt,
    required this.shelfCount,
  });

  final int id;
  final String name;
  final String createdAt;

  /// Empty until the device has been heard from.
  final String lastSeenAt;

  /// When it last sent reading progress and notes; empty when it never has.
  final String progressAt;
  final String notesAt;

  /// How many books are on its shelf.
  final int shelfCount;

  static KoreaderDevice? fromJson(Object? json) {
    if (json is! Map || json['id'] is! int) return null;
    return KoreaderDevice(
      id: json['id'] as int,
      name: _s(json['name']),
      createdAt: _s(json['created_at']),
      lastSeenAt: _s(json['last_seen_at']),
      progressAt: _s(json['progress_at']),
      notesAt: _s(json['notes_at']),
      shelfCount: _i(json['shelf_count']),
    );
  }

  static List<KoreaderDevice> listFrom(Object? rows) => rows is List
      ? [for (final r in rows) ?KoreaderDevice.fromJson(r)]
      : const [];
}

/// One book on a device's shelf (`GET /koreader/devices/{id}/shelf`).
class ShelfBook {
  const ShelfBook({
    required this.bookId,
    required this.title,
    required this.authors,
    required this.format,
    required this.available,
  });

  /// The book's id on the server: the same number a synced work carries as its server id.
  final int bookId;
  final String title;
  final String authors;
  final String format;

  /// False when the file is no longer in a library folder, so the device cannot download it.
  final bool available;

  static ShelfBook? fromJson(Object? json) {
    if (json is! Map || json['book_id'] is! int) return null;
    return ShelfBook(
      bookId: json['book_id'] as int,
      title: _s(json['title']),
      authors: _s(json['authors']),
      format: _s(json['format']),
      available: json['available'] != false,
    );
  }
}

/// What the server has heard from the plugin, one flag for each step of the setup.
class SetupSteps {
  const SetupSteps({
    this.paired = false,
    this.connected = false,
    this.progressSent = false,
    this.notesSent = false,
  });

  final bool paired;
  final bool connected;
  final bool progressSent;
  final bool notesSent;

  static SetupSteps fromJson(Object? json) => json is Map
      ? SetupSteps(
          paired: json['paired'] == true,
          connected: json['connected'] == true,
          progressSent: json['progress_sent'] == true,
          notesSent: json['notes_sent'] == true,
        )
      : const SetupSteps();
}

/// `GET /koreader/setup`, and `POST /koreader/setup` which adds a code.
class KoreaderSetup {
  const KoreaderSetup({
    required this.serverAddress,
    required this.apiBase,
    required this.devices,
    required this.steps,
    this.code = '',
    this.expiresAt = '',
  });

  /// The address to type into the plugin.
  final String serverAddress;
  final String apiBase;
  final List<KoreaderDevice> devices;
  final SetupSteps steps;

  /// A pairing code the plugin claims; empty on a read, which never mints one.
  final String code;
  final String expiresAt;

  static KoreaderSetup? fromJson(Object? json) {
    if (json is! Map) return null;
    return KoreaderSetup(
      serverAddress: _s(json['server_address']),
      apiBase: _s(json['api_base']),
      devices: KoreaderDevice.listFrom(json['devices']),
      steps: SetupSteps.fromJson(json['steps']),
      code: _s(json['code']),
      expiresAt: _s(json['expires_at']),
    );
  }
}

/// What putting a book on a shelf came to. A work with no ebook in a library folder has nothing to send, which is the
/// server's 409 and not a failure to retry.
enum ShelfOutcome { added, removed, noEbook }

class KoreaderApi {
  const KoreaderApi(this._client);

  final ApiClient _client;

  Future<List<KoreaderDevice>> devices() async {
    final body = await _client.getJsonLive('/koreader/devices');
    return KoreaderDevice.listFrom(body is Map ? body['devices'] : null);
  }

  Future<List<ShelfBook>> shelf(int device) async {
    final body = await _client.getJsonLive('/koreader/devices/$device/shelf');
    final rows = body is Map ? body['books'] : null;
    return rows is List ? [for (final r in rows) ?ShelfBook.fromJson(r)] : [];
  }

  Future<ShelfOutcome> put(int device, int book) async {
    try {
      await _client.putJson('/koreader/devices/$device/shelf/$book', {});
      return ShelfOutcome.added;
    } on ApiException catch (e) {
      if (e.status == 409) return ShelfOutcome.noEbook;
      rethrow;
    }
  }

  Future<ShelfOutcome> remove(int device, int book) async {
    await _client.delete('/koreader/devices/$device/shelf/$book');
    return ShelfOutcome.removed;
  }

  Future<KoreaderSetup> setup() async {
    final s = KoreaderSetup.fromJson(
      await _client.getJsonLive('/koreader/setup'),
    );
    if (s == null) throw const FormatException('no KOReader setup');
    return s;
  }

  /// Makes a credential for Readest: a pairing code, claimed at once under the name Readest. The claim route takes no
  /// credential, so it is the same one the plugin uses and Tippani keeps one kind of device.
  Future<ReadestAccess> readestAccess() async {
    final setup = await mintCode();
    final body = await _client.postJson('/auth/devices/claim', {
      'code': setup.code,
      'name': 'Readest',
    });
    final token = body is Map ? body['token'] : null;
    final user = body is Map ? body['username'] : null;
    if (token is! String || token.isEmpty || user is! String) {
      throw const FormatException('no Readest credential');
    }
    return ReadestAccess(
      address:
          '${setup.serverAddress.replaceFirst(RegExp(r'/+$'), '')}/api/kosync',
      username: user,
      password: token,
    );
  }

  /// Mints a pairing code the plugin can claim, and answers the setup with it.
  Future<KoreaderSetup> mintCode() async {
    final s = KoreaderSetup.fromJson(
      await _client.postJson('/koreader/setup', {}),
    );
    if (s == null) throw const FormatException('no KOReader code');
    return s;
  }
}
