import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/api/capabilities.dart';

Capabilities caps({
  int revision = 8,
  int minClient = 1,
  Set<String> features = const {},
}) => Capabilities(
  version: '3.6.2',
  apiRevision: revision,
  minClientRevision: minClient,
  features: features,
);

void main() {
  group('Capabilities.fromJson', () {
    test('reads the server answer', () {
      final c = Capabilities.fromJson({
        'version': '3.6.2',
        'api_revision': 8,
        'min_client_revision': 1,
        'features': ['device-tokens', 'trash-bin'],
      })!;
      expect(c.version, '3.6.2');
      expect(c.apiRevision, 8);
      expect(c.has('trash-bin'), isTrue);
      expect(c.has('nope'), isFalse);
    });

    test('anything that is not a capabilities answer is null, not a crash', () {
      expect(Capabilities.fromJson(null), isNull);
      expect(Capabilities.fromJson('<html></html>'), isNull);
      expect(Capabilities.fromJson([1, 2]), isNull);
      expect(Capabilities.fromJson({'version': '1'}), isNull);
      expect(Capabilities.fromJson({'api_revision': '8'}), isNull);
    });

    test('a missing min_client_revision means any client, and bad features are ignored', () {
      final c = Capabilities.fromJson({
        'api_revision': 3,
        'features': ['a', 1, null, 'b'],
      })!;
      expect(c.minClientRevision, 1);
      expect(c.features, {'a', 'b'});
    });
  });

  group('compatibilityOf', () {
    test('a server inside the range is ok', () {
      expect(compatibilityOf(caps(revision: 8)), Compatibility.ok);
      expect(
        compatibilityOf(caps(revision: 12)),
        Compatibility.ok,
        reason: 'a newer server is fine until it says otherwise',
      );
    });

    test('a server older than the app needs is called too old', () {
      expect(
        compatibilityOf(caps(revision: 2), minServer: 5),
        Compatibility.serverTooOld,
      );
    });

    test('a server that has moved past this build says the app is too old', () {
      expect(
        compatibilityOf(caps(revision: 20, minClient: 10), builtFor: 8),
        Compatibility.appTooOld,
      );
    });

    test('the boundaries are inclusive', () {
      expect(
        compatibilityOf(caps(revision: 5), minServer: 5),
        Compatibility.ok,
      );
      expect(
        compatibilityOf(caps(revision: 20, minClient: 8), builtFor: 8),
        Compatibility.ok,
      );
    });
  });

  group('what a server can do for the sync and the covers', () {
    Capabilities? read(Map<String, Object?> extra) => Capabilities.fromJson({
      'version': '3.16.0',
      'api_revision': 20,
      'features': ['device-tokens'],
      ...extra,
    });

    test('the change feed is used only when it is named and is the version this app reads', () {
      expect(
        serverHasIncrementalSync(
          read({
            'features': ['incremental-sync'],
            'incremental_sync': 1,
          }),
        ),
        isTrue,
      );
      // named, with a feed of another shape
      expect(
        serverHasIncrementalSync(
          read({
            'features': ['incremental-sync'],
            'incremental_sync': 2,
          }),
        ),
        isFalse,
      );
      // an older server, and one that only says the number
      expect(serverHasIncrementalSync(read({})), isFalse);
      expect(serverHasIncrementalSync(read({'incremental_sync': 1})), isFalse);
      expect(serverHasIncrementalSync(null), isFalse);
    });

    test('small covers are asked for only of a server that names them', () {
      expect(
        serverHasCoverThumbnails(
          read({
            'features': ['cover-thumbnails'],
          }),
        ),
        isTrue,
      );
      expect(serverHasCoverThumbnails(read({})), isFalse);
      expect(serverHasCoverThumbnails(null), isFalse);
    });
  });

  group('min_app_version (Tippani ADR-0979)', () {
    Capabilities read(Object? min) =>
        Capabilities.fromJson({'api_revision': 33, 'min_app_version': ?min})!;

    test('a version is kept, without a leading v', () {
      expect(read('0.30.1').minAppVersion, '0.30.1');
      expect(read(' v0.30.1 ').minAppVersion, '0.30.1');
    });

    test('absent, or anything that is not a version, is no minimum', () {
      for (final bad in <Object?>[
        null,
        '',
        'soon',
        '1.2.3.4',
        42,
        ['0.3'],
      ]) {
        expect(read(bad).minAppVersion, isNull, reason: '$bad');
        expect(compatibilityOf(read(bad)), Compatibility.ok, reason: '$bad');
      }
    });

    test(
      'a minimum above this build is the app too old; at or below it, ok',
      () {
        expect(
          compatibilityOf(read('0.27.0'), app: '0.26.3'),
          Compatibility.appTooOld,
        );
        expect(
          compatibilityOf(read('0.26.3'), app: '0.26.3'),
          Compatibility.ok,
        );
        expect(compatibilityOf(read('0.9'), app: '0.26.3'), Compatibility.ok);
        // numbers, not text: 0.100 is newer than 0.26
        expect(
          compatibilityOf(read('0.100.0'), app: '0.26.3'),
          Compatibility.appTooOld,
        );
      },
    );
  });
}
