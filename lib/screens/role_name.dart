import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';

/// What one person is to a work ("Author", "Translator"), from the server's key for it, in the app's language. A person's
/// page and the people console both print it. A role the app has no word for is the server's own, with a capital.
String roleName(BuildContext context, String role) => switch (role) {
  'author' => context.tr('common.field.author.label'),
  'actor' => context.tr('common.field.actor.label'),
  'director' => context.tr('common.field.director.label'),
  'speaker' => context.tr('common.field.speaker.label'),
  'creator' => context.tr('common.field.creator.label'),
  'translator' => context.tr('common.field.translator.label'),
  'editor' => context.tr('common.field.editor.label'),
  'studio' => context.tr('common.field.studio.label'),
  'publisher' => context.tr('common.field.publisher.label'),
  _ => role.isEmpty ? role : '${role[0].toUpperCase()}${role.substring(1)}',
};
