import 'dart:convert';

/// What kind of thing a standalone quote is, as the server names it (its `kind` column). '' is "nobody has said",
/// which is not the same as 'other': 'other' is a decision.
const quoteKinds = [
  '',
  'speech',
  'letter',
  'essay',
  'poem',
  'song',
  'proverb',
  'other',
];

/// The English-keyed label token of a kind (the server's own wording, shared with the website).
String quoteKindToken(String kind) => kind.isEmpty
    ? 'vocab.quote-kind.unset.label'
    : 'vocab.quote-kind.$kind.label';

/// Every field a standalone quote can carry besides its words, who said it, its translation, language, note, tags
/// and colour (those every quote has). Occasion and place live in the quote's chapter and location, which is what
/// the server's `occasion` and `place` were already mapped to; the rest live in [KindFields].
enum KindField {
  speaker,
  occasion,
  when,
  place,
  region,
  recipient,
  workTitle,
  locator,
  sourceAuthor,
}

/// Which fields a kind asks for, in draw order. The same table the website's edit form draws from: ALL quotes hold
/// ALL of the fields, and a kind only decides which are shown, so changing the kind by mistake loses nothing.
List<KindField> fieldsOfKind(String kind) => switch (kind) {
  'speech' => const [
    KindField.speaker,
    KindField.occasion,
    KindField.when,
    KindField.place,
    KindField.workTitle,
    KindField.sourceAuthor,
  ],
  'letter' => const [
    KindField.speaker,
    KindField.recipient,
    KindField.when,
    KindField.place,
    KindField.occasion,
    KindField.workTitle,
    KindField.sourceAuthor,
  ],
  'essay' => const [
    KindField.speaker,
    KindField.workTitle,
    KindField.locator,
    KindField.when,
    KindField.place,
  ],
  'poem' || 'song' => const [
    KindField.speaker,
    KindField.workTitle,
    KindField.locator,
    KindField.when,
    KindField.occasion,
    KindField.place,
  ],
  // nobody said it: no speaker, occasion, date or place
  'proverb' => const [KindField.region],
  // 'other' and 'not set' hard-drop nothing
  _ => const [
    KindField.speaker,
    KindField.occasion,
    KindField.when,
    KindField.place,
    KindField.region,
    KindField.recipient,
    KindField.workTitle,
    KindField.locator,
    KindField.sourceAuthor,
  ],
};

/// What a standalone quote holds beyond the columns every quote has. Kept as one JSON column on the phone, the way
/// audio time is, and sent to and read from the server under its own names.
class KindFields {
  const KindFields({
    this.kind = '',
    this.occasionDate = '',
    this.occasionCirca = false,
    this.region = '',
    this.recipient = '',
    this.workTitle = '',
    this.locator = '',
    this.sourceAuthor = '',
  });

  static const none = KindFields();

  final String kind;

  /// Partial: YYYY, YYYY-MM or YYYY-MM-DD.
  final String occasionDate;
  final bool occasionCirca;
  final String region;
  final String recipient;
  final String workTitle;
  final String locator;
  final String sourceAuthor;

  bool get isEmpty =>
      kind.isEmpty &&
      occasionDate.isEmpty &&
      !occasionCirca &&
      region.isEmpty &&
      recipient.isEmpty &&
      workTitle.isEmpty &&
      locator.isEmpty &&
      sourceAuthor.isEmpty;

  KindFields copyWith({
    String? kind,
    String? occasionDate,
    bool? occasionCirca,
    String? region,
    String? recipient,
    String? workTitle,
    String? locator,
    String? sourceAuthor,
  }) => KindFields(
    kind: kind ?? this.kind,
    occasionDate: occasionDate ?? this.occasionDate,
    occasionCirca: occasionCirca ?? this.occasionCirca,
    region: region ?? this.region,
    recipient: recipient ?? this.recipient,
    workTitle: workTitle ?? this.workTitle,
    locator: locator ?? this.locator,
    sourceAuthor: sourceAuthor ?? this.sourceAuthor,
  );

  /// In the server's names. Always every key: a server write replaces the whole row.
  Map<String, Object?> toServer() => {
    'kind': kind,
    'occasion_date': occasionDate,
    'occasion_circa': occasionCirca,
    'region': region,
    'recipient': recipient,
    'work_title': workTitle,
    'locator': locator,
    'source_author': sourceAuthor,
  };

  /// From a row of the server's `/quotes`, which is also what [toServer] writes.
  factory KindFields.fromServer(Map row) {
    String s(String k) => row[k] is String ? (row[k] as String).trim() : '';
    final kind = s('kind');
    return KindFields(
      kind: quoteKinds.contains(kind) ? kind : '',
      occasionDate: s('occasion_date'),
      occasionCirca: row['occasion_circa'] == true,
      region: s('region'),
      recipient: s('recipient'),
      workTitle: s('work_title'),
      locator: s('locator'),
      sourceAuthor: s('source_author'),
    );
  }

  /// The column's text: '' when there is nothing, so a library with no kind fields is as it always was.
  static String encode(KindFields? f) =>
      f == null || f.isEmpty ? '' : jsonEncode(f.toServer());

  static KindFields decode(Object? raw) {
    if (raw is! String || raw.isEmpty) return none;
    try {
      final j = jsonDecode(raw);
      return j is Map ? KindFields.fromServer(j) : none;
    } on FormatException {
      return none;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is KindFields &&
      other.kind == kind &&
      other.occasionDate == occasionDate &&
      other.occasionCirca == occasionCirca &&
      other.region == region &&
      other.recipient == recipient &&
      other.workTitle == workTitle &&
      other.locator == locator &&
      other.sourceAuthor == sourceAuthor;

  @override
  int get hashCode => Object.hash(
    kind,
    occasionDate,
    occasionCirca,
    region,
    recipient,
    workTitle,
    locator,
    sourceAuthor,
  );
}
