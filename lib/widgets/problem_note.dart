import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../screens/library_widgets.dart' show EmptyState;
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// The server's own words about a failure, where it gave any: an [ApiException]'s detail or a [ServerException]'s.
/// Empty for anything else (a timeout, no network), whose plain sentence already says everything there is.
String serverWordsOf(Object e) => switch (e) {
  ApiException(:final detail) => detail.trim(),
  ServerException(:final detail) => detail.trim(),
  _ => '',
};

/// One line that says something failed or is wrong, in the danger colour: under a form, a button or a row. It takes
/// the type of the place it stands in; [style] names another. [failed] is for a line that says either a failure or how
/// things stand, and is plain while nothing is wrong. Where the failure needs its mark, the server's own words or a
/// way to try again, that is [ProblemNote].
class ErrorLine extends StatelessWidget {
  const ErrorLine(
    this.message, {
    super.key,
    this.failed = true,
    this.style,
    this.textAlign,
  });

  final String message;
  final bool failed;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    message,
    textAlign: textAlign,
    style: failed
        ? (style ?? const TextStyle()).copyWith(
            color: Theme.of(context).colorScheme.error,
          )
        : style,
  );
}

/// How a screen says something could not be done or read: a plain sentence in the danger colour with its mark, the
/// server's own words behind "Details" (a server's raw string, "no such route" or "permission denied", is a lead for
/// whoever runs it, not an answer for the reader), and Try again where trying again can help.
class ProblemNote extends StatefulWidget {
  const ProblemNote({
    super.key,
    required this.message,
    this.detail = '',
    this.onRetry,
    this.retryLabel,
  });

  /// The plain sentence: what could not be done.
  final String message;

  /// The server's own words, shown only on asking; empty draws no Details button.
  final String detail;

  final VoidCallback? onRetry;

  /// The retry button's words, where the screen has its own; else Try again.
  final String? retryLabel;

  @override
  State<ProblemNote> createState() => _ProblemNoteState();
}

class _ProblemNoteState extends State<ProblemNote> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final red = theme.colorScheme.error;
    final detail = widget.detail.trim();
    // the server's words are worth a door only when they say something the sentence does not
    final hasDetail = detail.isNotEmpty && detail != widget.message.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 2, end: 10),
              child: Icon(Ti.alertCircle, size: IconSizes.dense, color: red),
            ),
            Expanded(
              child: Text(
                widget.message,
                style: theme.textTheme.bodyMedium?.copyWith(color: red),
              ),
            ),
          ],
        ),
        if (hasDetail && _open)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 30, top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('app.problem.what_the_server_said'),
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 2),
                SelectableText(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        if (hasDetail || widget.onRetry != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 18, top: 4),
            child: Wrap(
              spacing: 4,
              children: [
                if (widget.onRetry != null)
                  TextButton(
                    onPressed: widget.onRetry,
                    child: Text(
                      widget.retryLabel ?? context.tr('app.listen.try_again'),
                    ),
                  ),
                if (hasDetail)
                  TextButton(
                    onPressed: () => setState(() => _open = !_open),
                    child: Text(
                      context.tr(
                        _open
                            ? 'app.problem.hide_details'
                            : 'app.problem.details',
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Why something failed, in plain words: the kind of failure, never the server's raw string (that waits behind Details).
String causeWords(BuildContext context, Object error) {
  // the server's words said in the reader's language are still its words
  if (error is ServerException &&
      error.message.trim() != serverWords(error.detail.trim()).trim()) {
    return error.message;
  }
  return context.tr(switch (error is ApiException ? error.failure : null) {
    ApiFailure.network => 'app.admin_service.the_server_could_not_be_reached',
    ApiFailure.timeout => 'app.admin_service.the_server_took_too_long_to',
    ApiFailure.unauthorised =>
      'app.board_service.the_server_no_longer_accepts_this',
    ApiFailure.forbidden =>
      'app.account_service.the_server_does_not_allow_that',
    ApiFailure.rateLimited => 'app.board_service.the_server_asks_you_to_wait',
    ApiFailure.badResponse => 'app.server_call.unexpected',
    ApiFailure.server ||
    null => 'app.admin_service.the_server_could_not_do_that',
  });
}

/// A whole page (or a page's only content) that could not be read, in the app's one state layout ([EmptyState]): what
/// could not be read, the plain cause, Try again, and the server's own words behind "Details".
class ProblemState extends StatefulWidget {
  const ProblemState({
    super.key,
    this.title,
    required this.cause,
    this.onRetry,
    this.detail = '',
    this.retryLabel,
  });

  /// What could not be read, where the page has words for it beside the [cause].
  final String? title;
  final String cause;

  /// The server's own words, shown only on asking; empty draws no Details button.
  final String detail;

  /// Null where the page has no way to try again.
  final VoidCallback? onRetry;

  /// The retry button's words, where the screen has its own; else Try again.
  final String? retryLabel;

  @override
  State<ProblemState> createState() => _ProblemStateState();
}

class _ProblemStateState extends State<ProblemState> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = widget.detail.trim();
    final hasDetail =
        detail.isNotEmpty &&
        detail != widget.title?.trim() &&
        detail != widget.cause.trim();
    return EmptyState(
      icon: Ti.alertCircle,
      problem: true,
      title: widget.title,
      hint: widget.cause,
      actions: [
        if (widget.onRetry != null)
          FilledButton.tonal(
            onPressed: widget.onRetry,
            child: Text(
              widget.retryLabel ?? context.tr('app.listen.try_again'),
            ),
          ),
        if (hasDetail)
          TextButton(
            onPressed: () => setState(() => _open = !_open),
            child: Text(
              context.tr(
                _open ? 'app.problem.hide_details' : 'app.problem.details',
              ),
            ),
          ),
      ],
      below: !hasDetail || !_open
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr('app.problem.what_the_server_said'),
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 2),
                SelectableText(
                  detail,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }
}
