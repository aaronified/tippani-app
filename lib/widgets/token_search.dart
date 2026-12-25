import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'combo_field.dart';
import '../theme/icon_sizes.dart';
import '../theme/elevation.dart';
import 'large_text.dart';

/// What a search box holds, taken apart: the free words, and the tokens `tag:sea`, `by:"Herman Melville"` and
/// `in:Walden` (a token's value is one word, or several in quotes).
class SearchQuery {
  const SearchQuery({this.text = '', this.tag, this.by, this.inWork});

  /// The words that are not tokens, in order.
  final String text;
  final String? tag, by, inWork;

  bool get isEmpty =>
      text.isEmpty && tag == null && by == null && inWork == null;
}

/// The keys a token can start with, and what each narrows to.
const searchTokens = ['tag', 'by', 'in'];

final _token = RegExp(
  r'(?:^|\s)(tag|by|in):("([^"]*)"?|\S*)',
  caseSensitive: false,
);

/// Takes [raw] apart. A token with no value yet is ignored; the last of a repeated token wins.
SearchQuery parseSearch(String raw) {
  String? tag, by, inWork;
  final rest = StringBuffer();
  var at = 0;
  for (final m in _token.allMatches(raw)) {
    final value = (m.group(3) ?? m.group(2) ?? '').trim();
    final lead = raw.substring(at, m.start);
    rest.write(lead);
    at = m.end;
    if (value.isEmpty) continue;
    switch (m.group(1)!.toLowerCase()) {
      case 'tag':
        tag = value;
      case 'by':
        by = value;
      case 'in':
        inWork = value;
    }
  }
  rest.write(raw.substring(at));
  return SearchQuery(
    text: rest.toString().trim().replaceAll(RegExp(r'\s+'), ' '),
    tag: tag,
    by: by,
    inWork: inWork,
  );
}

/// What a token's value can be, for the suggestions.
class SearchSources {
  const SearchSources({
    this.tags = const [],
    this.people = const [],
    this.works = const [],
  });

  final List<String> tags, people, works;

  List<String> of(String key) => switch (key) {
    'tag' => tags,
    'by' => people,
    'in' => works,
    _ => const [],
  };
}

/// One thing the box can offer: a token's key (`tag:`), or a whole token (`tag:sea`).
class SearchSuggestion {
  const SearchSuggestion(this.key, this.value);

  final String key;

  /// Null when this is only the key.
  final String? value;

  String get token => value == null
      ? '$key:'
      : '$key:${value!.contains(' ') ? '"$value"' : value}';
}

final _tail = RegExp(r'(?:^|\s)(?:(\w+):("[^"]*|\S*)|(\S+))$');

/// The suggestions for the end of [raw]: the keys that start with the last word, or the values of the token being typed.
List<SearchSuggestion> suggestFor(
  String raw,
  SearchSources sources, {
  int limit = 6,
}) {
  final m = _tail.firstMatch(raw);
  if (m == null) return const [];
  final key = m.group(1)?.toLowerCase();
  if (key != null && searchTokens.contains(key)) {
    var typed = m.group(2) ?? '';
    if (typed.startsWith('"')) typed = typed.substring(1);
    final options = rankOptions(typed, sources.of(key));
    if (options.length == 1 &&
        options.first.toLowerCase() == typed.toLowerCase() &&
        !(m.group(2) ?? '').startsWith('"')) {
      return const [];
    }
    return [for (final o in options.take(limit)) SearchSuggestion(key, o)];
  }
  final word = (m.group(3) ?? '').toLowerCase();
  if (word.isEmpty || word.contains(':')) return const [];
  return [
    for (final k in searchTokens)
      if (k.startsWith(word) && k != word) SearchSuggestion(k, null),
  ];
}

/// The text with the last word (or the token being typed) replaced by [s].
String applySuggestion(String raw, SearchSuggestion s) {
  final m = _tail.firstMatch(raw);
  if (m == null) return raw;
  final start = raw.length - (m.group(0)!.trimLeft().length);
  final keep = raw.substring(0, start);
  return '$keep${s.token}${s.value == null ? '' : ' '}';
}

/// The search box of Home and of each board: a pill that suggests tokens as you type (`tag:`, `by:`, `in:`), then the
/// values a token can take, as a combobox does. [sources] are read when the box is used.
class TokenSearchField extends StatefulWidget {
  const TokenSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.sources,
    this.onChanged,
    this.onSubmitted,
    this.trailing,
    this.readOnly = false,
    this.onTap,
  });

  final TextEditingController controller;
  final String hintText;
  final SearchSources Function() sources;
  final VoidCallback? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Buttons at the end of the pill (opening the full search page, say).
  final Widget? trailing;
  final bool readOnly;
  final VoidCallback? onTap;

  @override
  State<TokenSearchField> createState() => _TokenSearchFieldState();
}

class _TokenSearchFieldState extends State<TokenSearchField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static OutlineInputBorder _pill([BorderSide side = BorderSide.none]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: side,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RawAutocomplete<SearchSuggestion>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (v) => suggestFor(v.text, widget.sources()),
      displayStringForOption: (s) => applySuggestion(widget.controller.text, s),
      onSelected: (_) {
        // the box now holds the token; carry on at the end of it
        final c = widget.controller;
        c.selection = TextSelection.collapsed(offset: c.text.length);
        widget.onChanged?.call();
      },
      // the page's search bar is a raised pill (ADR-0118); its shadow is cast in the shape of the pill
      // Built again at each change of the words: the autocomplete itself builds again only when its suggestions
      // change, and a box with none (the anthologies') never showed its clear button.
      fieldViewBuilder: (context, controller, focus, onSubmit) => Raised(
        shape: const StadiumBorder(),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => TextField(
            controller: controller,
            focusNode: focus,
            readOnly: widget.readOnly,
            onTap: widget.onTap,
            textCapitalization: TextCapitalization.none,
            textInputAction: TextInputAction.search,
            onChanged: (_) => widget.onChanged?.call(),
            onSubmitted: widget.onSubmitted,
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintMaxLines: hintLines(context),
              prefixIcon: const Icon(Ti.search),
              // with nothing to hold there is none: an empty one still kept 48 of the hint's width
              suffixIcon: value.text.isEmpty && widget.trailing == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (value.text.isNotEmpty)
                          IconButton(
                            tooltip: context.tr(
                              'common.selection.shelf.clear.label',
                            ),
                            icon: const Icon(Ti.x),
                            onPressed: () {
                              controller.clear();
                              widget.onChanged?.call();
                            },
                          ),
                        ?widget.trailing,
                      ],
                    ),
              // the hairline the bar's other search wears (A-094)
              border: _pill(BorderSide(color: scheme.outlineVariant)),
              enabledBorder: _pill(BorderSide(color: scheme.outlineVariant)),
              focusedBorder: _pill(BorderSide(color: scheme.primary, width: 2)),
            ),
          ),
        ),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Material(
            elevation: Elevation.of(context, Lift.overlay),
            shadowColor: Elevation.shadowOf(context),
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: 48.0 * 6,
                maxWidth: MediaQuery.sizeOf(context).width - 24,
              ),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    ListTile(
                      dense: true,
                      leading: Icon(switch (o.key) {
                        'tag' => Ti.tag,
                        'by' => Ti.user,
                        _ => Ti.book2,
                      }, size: IconSizes.dense),
                      title: Text(
                        o.value ?? '${o.key}:',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: o.value == null
                          ? null
                          : Text(
                              '${o.key}:',
                              style: const TextStyle(fontSize: 12),
                            ),
                      onTap: () => onSelected(o),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
