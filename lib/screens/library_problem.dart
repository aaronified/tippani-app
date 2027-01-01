import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../library/library_store.dart';

/// What a form says when the library refuses a save, in the reader's language. The library's own message is a fragment
/// of English; one with no token here is shown as a sentence of it.
String libraryProblem(BuildContext context, LibraryException e) {
  final token = switch (e.message) {
    'a work needs a title' => 'app.library_problem.work_needs_title',
    'that title is too long' => 'app.library_problem.title_too_long',
    'no such work' => 'app.library_problem.work_gone',
    'a quote needs its words' => 'app.library_problem.quote_needs_words',
    'that is too long to be a quote' => 'app.library_problem.quote_too_long',
    'no such quote' => 'app.library_problem.quote_gone',
    'a board needs a name' => 'app.library_problem.board_needs_name',
    'that name is too long' => 'app.library_problem.name_too_long',
    'a board with that name already exists' =>
      'app.library_problem.board_exists',
    'no such board' => 'app.board.this_board_is_gone',
    _ => null,
  };
  if (token != null) return context.tr(token);
  final m = e.message;
  return m.isEmpty ? m : '${m[0].toUpperCase()}${m.substring(1)}.';
}
