import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// The server's own words about a failure, where it gave any: an [ApiException]'s detail or a [ServerException]'s.
/// Empty for anything else (a timeout, no network), whose plain sentence already says everything there is.
String serverWordsOf(Object e) => switch (e) {
  ApiException(:final detail) => detail.trim(),
  ServerException(:final detail) => detail.trim(),
  _ => '',
};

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
