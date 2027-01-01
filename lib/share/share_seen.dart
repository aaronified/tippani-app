import 'package:flutter/widgets.dart';

import '../api/offline_writes.dart';

/// Tells the server that the quote it keeps under [id], in its [kind] table, was shared.
typedef TellShared = Future<void> Function(String kind, int id);

/// `POST /review/seen`, as the web's share dialog sends it, waiting in [writes] while there is no server. A refusal
/// (a server without the route, a quote gone from it) is let go: sharing has already worked, and all that is lost is
/// a nudge to the review schedule.
TellShared tellSharedThrough(OfflineWrites writes) => (kind, id) async {
  try {
    await writes.write('POST', '/review/seen', {
      'kind': kind,
      'id': id,
    }, local: () async {}); // nothing on the phone shows it
  } on Object {
    // as above
  }
};

/// Where the share screen finds its [TellShared]. With none above it, nothing is told.
class ShareSeenScope extends InheritedWidget {
  const ShareSeenScope({super.key, required this.tell, required super.child});

  final TellShared? tell;

  static TellShared? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShareSeenScope>()?.tell;

  @override
  bool updateShouldNotify(ShareSeenScope old) => old.tell != tell;
}
