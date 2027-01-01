import 'models.dart';
import 'quote_text.dart' show placeWords;
import '../text/human_date.dart';
import '../l10n/l10n.dart';
import '../text/text_direction.dart';

/// The ways something can be sent. The first five are the web app's share dialog; [epub] is an anthology's book.
/// Which of them a share offers depends on what is shared (a picture only for one quote, an EPUB only for an
/// anthology).
enum ShareFormat {
  picture('quotes.board.form.picture.label'),
  plain('app.share_format.plain_text'),
  markdown('share.format.markdown.name'),
  whatsapp('WhatsApp'),
  reddit('share.format.reddit.name'),
  epub('app.anthology_tools.epub_book');

  const ShareFormat(this.label);
  final String label;

  /// Words that can be read, edited, copied and sent as text (the others are a picture or a file).
  bool get isText => this != picture && this != epub;
}

/// One part of a quote that can be switched on or off for a share.
class ShareField {
  const ShareField(this.id, this.label, this.value);

  final String id;
  final String label;

  /// What it says (empty parts are never listed).
  final String value;
}

/// Parts that start switched off, as on the web: where in the work, the save date and the work's year are facts
/// the credit line already carries or a reader does not need.
const shareOffByDefault = {'location', 'locator', 'noted', 'year'};

/// The parts that credit a quote, in the order they read. A quote of a work has its author, work, year, chapter and
/// location; a quote of no work has its recipient, source title, occasion (the chapter column), date, place (the
/// location column) and page.
const _creditOrder = [
  'speaker',
  'recipient',
  'author',
  'work',
  'year',
  'chapter',
  'when',
  'place',
  'location',
  'locator',
];

String _date(DateTime d) {
  final u = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year}-${two(u.month)}-${two(u.day)}';
}

/// The parts this quote has, in the order they read. Only parts with something in them.
List<ShareField> shareFieldsOf(Quote q, Work? w) {
  final out = <ShareField>[];
  void add(String id, String label, String value) {
    if (value.trim().isNotEmpty) out.add(ShareField(id, label, value.trim()));
  }

  add('quote', tx('common.field.quote.label'), q.text);
  add('translation', tx('common.field.translation.label'), q.translation);
  add('speaker', tx('common.field.speaker.label'), q.speaker);
  final k = q.kindFields;
  if (w == null) {
    if (k.kind == 'letter' && k.recipient.trim().isNotEmpty) {
      add(
        'recipient',
        tx('common.field.recipient.label'),
        tx('quote.attribution.letter-to', {'name': k.recipient.trim()}),
      );
    }
    add('work', tx('common.field.work-title.label'), k.workTitle);
    add('chapter', tx('share.field.occasion.label'), q.chapter);
    add(
      'when',
      tx('share.field.when.label'),
      humanPartialDate(k.occasionDate, circa: k.occasionCirca),
    );
    add('place', tx('share.field.place.label'), q.location);
    add('locator', tx('common.field.locator.label'), k.locator);
  } else {
    add('author', tx('common.field.author.label'), w.creator);
    add('work', tx('anthologies.group.work'), w.title);
    add(
      'year',
      tx('common.field.year.label'),
      w.year == null || w.year == 0 ? '' : yearText(w.year!),
    );
    add('chapter', tx('board.sort.chapter.label'), q.chapter);
    add(
      'location',
      tx('common.field.location.label'),
      placeWords(q.location, book: w.kind == WorkKind.book),
    );
  }
  add('noted', tx('share.field.noted.label'), _date(q.notedAt));
  add(
    'tags',
    tx('common.field.tags.label'),
    q.tags.map((t) => '#$t').join(' '),
  );
  add('note', tx('app.share_format.my_note'), q.note);
  return out;
}

/// The switches a freshly opened share starts with.
Set<String> shareDefaults(List<ShareField> fields) => {
  for (final f in fields)
    if (!shareOffByDefault.contains(f.id)) f.id,
};

/// Who and where, on one line, from the switched-on parts: "Thoreau, Walden, Economy".
String shareCredit(Quote q, Work? w, Set<String> on) {
  final fields = {for (final f in shareFieldsOf(q, w)) f.id: f.value};
  return _creditOrder
      .where(on.contains)
      .map((id) => fields[id] ?? '')
      .where((s) => s.isNotEmpty)
      .join(', ');
}

String _bold(String s, ShareFormat f) => switch (f) {
  ShareFormat.markdown || ShareFormat.reddit => '**$s**',
  ShareFormat.whatsapp => '*$s*',
  _ => s,
};

String _italic(String s, ShareFormat f) => switch (f) {
  ShareFormat.markdown || ShareFormat.reddit => '*$s*',
  ShareFormat.whatsapp => '_${s}_',
  _ => s,
};

/// A quote as text in [format]: the words (a block quote in Markdown and Reddit), the translation, the credit
/// line, then tags and the reader's note, each only when switched on in [on]. People are bold and works italic
/// where the format has them.
String buildShareText(Quote q, Work? w, Set<String> on, ShareFormat format) {
  final fields = {for (final f in shareFieldsOf(q, w)) f.id: f.value};
  final block = format == ShareFormat.markdown || format == ShareFormat.reddit;
  String quoted(String s) =>
      block ? s.split('\n').map((l) => '> $l').join('\n') : s;

  final out = <String>[];
  if (on.contains('quote') && fields['quote'] != null) {
    final words = fields['quote']!;
    out.add(
      quoted(inQuoteMarks(words, textDirectionOf(words, language: q.language))),
    );
  }
  if (on.contains('translation') && fields['translation'] != null) {
    out.add(quoted(_italic(fields['translation']!, format)));
  }
  final credit = <String>[
    for (final id in _creditOrder)
      if (on.contains(id) && fields[id] != null)
        switch (id) {
          'speaker' || 'author' => _bold(fields[id]!, format),
          'work' => _italic(fields[id]!, format),
          _ => fields[id]!,
        },
  ];
  if (credit.isNotEmpty) {
    out.add('— ${credit.join(listComma(credit))}');
  }
  if (on.contains('noted') && fields['noted'] != null) {
    out.add(tx('app.quote.noted_x', {'x': fields['noted']}));
  }
  if (on.contains('tags') && fields['tags'] != null) out.add(fields['tags']!);
  if (on.contains('note') && fields['note'] != null) {
    out.add(tx('app.share_format.note_x', {'x': fields['note']}));
  }
  return out.join('\n\n');
}

/// The parts in the order they read.
const _partOrder = [
  'quote',
  'translation',
  ..._creditOrder,
  'noted',
  'tags',
  'note',
];

/// The parts that any of [quotes] has, in reading order, for one set of switches that covers all of them.
List<ShareField> shareFieldsOfMany(
  List<Quote> quotes,
  Work? Function(Quote) workOf,
) {
  final first = <String, ShareField>{};
  for (final q in quotes) {
    for (final f in shareFieldsOf(q, workOf(q))) {
      first.putIfAbsent(f.id, () => f);
    }
  }
  return [
    for (final id in _partOrder)
      if (first[id] != null) first[id]!,
  ];
}

/// Several quotes as text in [format]: each one as [buildShareText] writes it, with the same switches for all,
/// one after another (a rule between them on Reddit, where a run of block quotes would run together). An
/// optional [heading] goes first, in bold where the format has it.
String buildQuotesText(
  List<Quote> quotes,
  Work? Function(Quote) workOf,
  Set<String> on,
  ShareFormat format, {
  String heading = '',
}) {
  final blocks = [
    for (final q in quotes) buildShareText(q, workOf(q), on, format),
  ].where((b) => b.trim().isNotEmpty).toList();
  final body = blocks.join(
    format == ShareFormat.reddit ? '\n\n---\n\n' : '\n\n',
  );
  return heading.trim().isEmpty
      ? body
      : '${_bold(heading.trim(), format)}\n\n$body';
}
