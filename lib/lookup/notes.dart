/// What a screen says about a lookup: that this phone made it, what a source could not answer, and the way to the
/// keys where a key would help (ADR-0156).
library;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../widgets/problem_note.dart';
import 'lookups.dart';

/// How a screen opens the keys and credentials, to type the key a source needs.
class KeysDoor extends InheritedWidget {
  const KeysDoor({super.key, required this.open, required super.child});

  final Future<void> Function(BuildContext context)? open;

  static Future<void> Function(BuildContext context)? of(
    BuildContext context,
  ) => context.dependOnInheritedWidgetOfExactType<KeysDoor>()?.open;

  @override
  bool updateShouldNotify(KeysDoor old) => old.open != open;
}

/// The way to the keys, on a message about a lookup that lacked one; null where there is none.
SnackBarAction? keysAction(BuildContext context) {
  final keys = KeysDoor.of(context);
  if (keys == null) return null;
  // a snack bar's button cannot wrap, so large text takes the short name
  final large = MediaQuery.textScalerOf(context).scale(10) > 15;
  return SnackBarAction(
    label: context.tr(
      large ? 'app.lookup.keys' : 'app.admin_sources.keys_and_credentials',
    ),
    onPressed: () {
      if (context.mounted) keys(context);
    },
  );
}

/// Whether [door]'s last answer was this phone's.
bool byPhone(Object? door) => door is PhoneLooks && door.foundByPhone;

/// For [PhoneNote] over what was kept from an earlier lookup of this phone's.
class KeptByPhone implements PhoneLooks {
  const KeptByPhone();

  @override
  bool get foundByPhone => true;
  @override
  String get warning => '';
}

/// "Looked up by this phone.", and what one source could not be asked, over an answer this phone found; nothing over
/// the server's.
class PhoneNote extends StatelessWidget {
  const PhoneNote(this.door, {super.key, this.padding = EdgeInsets.zero});

  final Object? door;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final d = door;
    if (d is! PhoneLooks || !d.foundByPhone) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Icon(
              Ti.deviceMobile,
              size: IconSizes.inline,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: Text(
              [
                context.tr('app.lookup.by_phone'),
                if (d.warning.isNotEmpty) d.warning,
              ].join('\n'),
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

/// A failed lookup: the sentence, and the keys where one would help. [again] runs after the keys are closed.
class LookupProblemNote extends StatelessWidget {
  const LookupProblemNote({
    super.key,
    required this.message,
    this.needsKey = false,
    this.again,
  });

  final String message;
  final bool needsKey;
  final VoidCallback? again;

  @override
  Widget build(BuildContext context) {
    final keys = needsKey ? KeysDoor.of(context) : null;
    return ProblemNote(
      message: message,
      retryLabel: context.tr('app.admin_sources.keys_and_credentials'),
      onRetry: keys == null
          ? null
          : () async {
              await keys(context);
              if (context.mounted) again?.call();
            },
    );
  }
}
