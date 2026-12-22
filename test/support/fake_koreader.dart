import 'package:flutter/foundation.dart';
import 'package:tippani/koreader/koreader_folder.dart';
import 'package:tippani/koreader/koreader_opener.dart';

/// A KOReader that is, or is not, on the phone: what it was asked to open, and whether its page was shown.
class FakeKoreaderOpener implements KoreaderOpener {
  FakeKoreaderOpener({
    this.supported = true,
    this.answer = KoreaderOpen.opened,
  });

  @override
  bool supported;
  KoreaderOpen answer;
  final opened = <String>[];
  int pageShown = 0;
  final _reader = ValueNotifier(EbookReader.koreader);

  @override
  ValueListenable<EbookReader> get reader => _reader;

  @override
  Future<void> choose(EbookReader which) async => _reader.value = which;

  @override
  Future<KoreaderOpen> open(String path) async {
    opened.add(path);
    return answer;
  }

  @override
  Future<void> showPage() async => pageShown++;
}

/// A folder whose files are held in memory; what the plugin would have written there.
class MemoryKoreaderFolder implements KoreaderFolder {
  MemoryKoreaderFolder({this.supported = true, this._chosen});

  @override
  bool supported;
  KoFolderChoice? _chosen;
  final files = <String, List<int>>{};
  bool gone = false;
  int reads = 0;

  /// What the picker answers when the reader chooses.
  KoFolderChoice picked = const KoFolderChoice(
    uri: 'content://tree/koreader',
    name: 'koreader-sync',
  );

  @override
  Future<KoFolderChoice?> chosen() async => _chosen;

  @override
  Future<KoFolderChoice?> choose() async => _chosen = picked;

  @override
  Future<void> forget() async => _chosen = null;

  @override
  Future<List<KoFolderFile>> read() async {
    reads++;
    if (gone || _chosen == null) throw const KoFolderUnreadable();
    return [
      for (final e in files.entries)
        KoFolderFile(e.key, Uint8List.fromList(e.value)),
    ];
  }
}
