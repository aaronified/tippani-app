import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/listen/deep_links.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.github.aaronified.tippani/links');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('the link the app was opened with comes back once', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'initialLink' ? 'tippani://oauth/abs?code=c' : null;
    });
    final links = DeepLinks(channel);
    final first = await links.start();
    expect(first?.queryParameters['code'], 'c');
    links.dispose();
  });

  test('no link at launch is null', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    final links = DeepLinks(channel);
    expect(await links.start(), isNull);
    links.dispose();
  });

  test('a link while the app is open reaches the stream', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    final links = DeepLinks(channel);
    await links.start();
    final got = links.links.first;
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('link', 'tippani://oauth/abs?state=s'),
      ),
      (_) {},
    );
    expect((await got).queryParameters['state'], 's');
    links.dispose();
  });

  test('a phone with no such channel is no link, not an error', () async {
    final links = DeepLinks(channel);
    expect(await links.start(), isNull);
    links.dispose();
  });
}
