import 'abs/abs_account.dart';
import 'player/listen_controller.dart';
import 'player/listen_prefs.dart';

/// What the listening screens need, handed around as one thing: the Audiobookshelf sign-in, the native
/// player and the player's settings.
class ListenKit {
  const ListenKit({
    required this.abs,
    required this.player,
    required this.prefs,
  });

  final AbsAccount abs;
  final ListenController player;
  final ListenPrefs prefs;
}
