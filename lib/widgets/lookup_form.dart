import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'date_field.dart';

/// The words a catalogue is searched by, with Search as the button under them: for a work's cover, and for what a work
/// is. One field under the other, each as wide as the page and growing to a second line, so a long title or name is
/// read whole at any text size.
class LookupForm extends StatelessWidget {
  const LookupForm({
    super.key,
    required this.title,
    required this.onSearch,
    this.creator,
    this.isbn,
    this.year,
  });

  final TextEditingController title;

  /// A book's author and ISBN; left out for what is on screen.
  final TextEditingController? creator, isbn;

  /// The year, for what is on screen where the catalogue is asked by it.
  final DateController? year;

  /// Null while a search is running.
  final VoidCallback? onSearch;

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType keyboard = TextInputType.text,
    TextCapitalization capitals = TextCapitalization.words,
  }) => TextField(
    controller: controller,
    minLines: 1,
    maxLines: 3,
    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
    keyboardType: keyboard,
    textInputAction: TextInputAction.search,
    textCapitalization: capitals,
    decoration: InputDecoration(labelText: label),
    onSubmitted: (_) => onSearch?.call(),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      _field(title, context.tr('common.field.title.label')),
      if (creator != null)
        _field(creator!, context.tr('common.field.author.label')),
      if (isbn != null)
        _field(
          isbn!,
          context.tr('common.field.isbn.label'),
          keyboard: TextInputType.number,
          capitals: TextCapitalization.none,
        ),
      if (year != null)
        DateBox(
          controller: year!,
          label: context.tr('common.field.year.label'),
          action: TextInputAction.search,
          onSubmitted: onSearch,
        ),
      FilledButton.icon(
        onPressed: onSearch,
        icon: const Icon(Ti.search),
        label: Text(context.tr('common.help.topbar.search.term')),
      ),
    ],
  );
}
