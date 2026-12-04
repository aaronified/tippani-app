import 'abs/abs_account.dart';
import 'mirror/mirror_controller.dart';
import 'player/bookmark_pipeline.dart';
import 'player/listen_controller.dart';
import 'player/listen_prefs.dart';
import 'speech/speech_model_engine.dart';

/// What the listening screens need, handed around as one thing: the Audiobookshelf sign-in, the native
/// player and the player's settings.
class ListenKit {
  const ListenKit({
    required this.abs,
    required this.player,
    required this.prefs,
    this.mirror,
    this.bookmarks,
    this.speechModels,
  });

  final AbsAccount abs;
  final ListenController player;
  final ListenPrefs prefs;

  /// Mirrors the chosen libraries into the library; null where there is no library to mirror into (a test).
  final MirrorController? mirror;

  /// Queues finished bookmark clips in Pending imports; null where the app has no import service (a test).
  final BookmarkPipeline? bookmarks;

  /// Tippani's own speech model: its download and its test. Null where there is none (a test).
  final SpeechModelController? speechModels;
}
