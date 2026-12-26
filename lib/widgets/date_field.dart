/// The one place a date or a year is taken from the reader (ADR-0158): [DateBox] in a form, [InlineDate] on a page,
/// and the calendar both open. What one field allows and another does not is a [DateSpec], never a second widget;
/// `test/widgets/one_date_field_test.dart` fails when a date is asked for anywhere else.
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../detail/inline_edit.dart';
import '../detail/limit_dot.dart';
import '../l10n/l10n.dart';
import '../text/human_date.dart';
import '../text/partial_date.dart';
import '../theme/danger.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import 'dialogs.dart';
import 'edge_fade_row.dart';
import 'fitting_segments.dart';

/// What a date field takes.
class DateSpec {
  const DateSpec({
    this.least = DatePrecision.year,
    this.most = DatePrecision.day,
    this.era = true,
    this.circa = true,
    this.prefixCirca = false,
    this.firstYear = 1,
    this.lastYear = 9999,
    this.lastBce = 9999,
    this.past = false,
  });

  /// The coarsest and the finest a value may be.
  final DatePrecision least, most;

  /// Whether it may be before the common era, and whether "about" can be kept at all.
  final bool era, circa;

  /// "About" is kept as "c. " at the front of the value, for want of a column of its own.
  final bool prefixCirca;
  final int firstYear, lastYear, lastBce;

  /// Nothing after tomorrow (a phone's clock may be a time zone behind).
  final bool past;

  /// A person's or a character's born and died.
  static const lived = DateSpec(prefixCirca: true);

  /// When a quote was said.
  static const said = DateSpec(lastYear: 3000, lastBce: 3000);

  /// A work's year.
  static const workYear = DateSpec(
    most: DatePrecision.year,
    lastYear: 3000,
    lastBce: 4000,
  );

  /// When a work was started or finished: the server keeps neither an era nor "about", and no year under 1000.
  static const read = DateSpec(
    era: false,
    circa: false,
    firstYear: 1000,
    lastYear: 3000,
    past: true,
  );

  /// The day a quote was saved, as a search asks for it: a whole date.
  static const saved = DateSpec(
    least: DatePrecision.day,
    era: false,
    circa: false,
    firstYear: 1000,
    lastYear: 3000,
    past: true,
  );

  /// The year a catalogue is searched with.
  static const searchYear = DateSpec(
    most: DatePrecision.year,
    era: false,
    circa: false,
    lastYear: 3000,
  );

  /// The shape asked for, under an empty box.
  String get hint => tx(
    most == DatePrecision.year
        ? 'app.date.hint.year'
        : least == DatePrecision.day
        ? 'app.date.hint.day'
        : 'app.date.hint.any',
  );

  String get _rangeWhy => era
      ? tx('app.date.why.range_era', {'ce': lastYear, 'bce': lastBce})
      : tx('app.date.why.range', {'from': firstYear, 'to': lastYear});

  /// Whether [d] is a date this field may hold: null, or the sentence saying why not.
  String? refusal(PartialDate d, {DateTime? now}) {
    if (d.bce && !era) return _rangeWhy;
    if (d.year < (d.bce ? 1 : firstYear) ||
        d.year > (d.bce ? lastBce : lastYear)) {
      return _rangeWhy;
    }
    if (d.precision.index > most.index) return tx('app.date.why.year_only');
    if (d.precision.index < least.index) return tx('app.date.why.whole');
    if (past && !d.bce) {
      final today = now ?? DateTime.now();
      final limit = DateTime(today.year, today.month, today.day + 1);
      if (DateTime(d.year, d.month ?? 1, d.day ?? 1).isAfter(limit)) {
        return tx('app.date.why.future');
      }
    }
    return null;
  }

  /// What the digits and dividers in [typed] say: a date, or why they are not one. [sure] is whether that is already
  /// plain while the reader is still typing (the year is whole).
  ({PartialDate? date, String? why, bool sure}) reading(
    String typed, {
    bool bce = false,
  }) {
    final t = typed.trim();
    if (t.isEmpty) return (date: null, why: null, sure: false);
    final n = PartialDate.split(t);
    if (n == null) {
      return (
        date: null,
        why: tx(
          most == DatePrecision.year
              ? 'app.date.why.year_only'
              : 'app.date.why.shape',
        ),
        sure: false,
      );
    }
    final sure = n.year >= 1000;
    if (n.year == 0) return (date: null, why: _rangeWhy, sure: true);
    final month = n.month, day = n.day;
    if (month != null && (month < 1 || month > 12)) {
      return (
        date: null,
        why: tx('app.date.why.month', {'month': month}),
        sure: sure,
      );
    }
    if (day != null && (day < 1 || day > PartialDate.daysIn(n.year, month!))) {
      return (
        date: null,
        why: tx('app.date.why.day', {
          'month': dateWords(PartialDate(n.year, month: month, bce: bce)),
          'day': day,
        }),
        sure: sure,
      );
    }
    final date = PartialDate(n.year, month: month, day: day, bce: bce);
    final why = refusal(date);
    return (date: why == null ? date : null, why: why, sure: sure);
  }
}

/// What one date box holds. It opens on a stored value and gives that value back untouched, however it was written,
/// until the reader changes it.
class DateController extends ChangeNotifier {
  DateController(this.spec, {String date = '', bool circa = false}) {
    load(date, circa: circa);
    text.addListener(_typed);
  }

  final DateSpec spec;

  /// The digits and dividers in the box.
  final text = TextEditingController();

  String _seed = '', _seedText = '';
  PartialDate? _seedDate;
  bool _seedBce = false, _seedCirca = false;
  bool _bce = false, _circa = false, _removed = false, _asked = false;
  String _last = '';

  /// Takes [date] (as stored) as what is held, with [circa] where that is kept beside it.
  void load(String date, {bool circa = false}) {
    _seed = date;
    _seedDate = PartialDate.read(date);
    _seedBce = _bce = _seedDate?.bce ?? false;
    _seedCirca = _circa = spec.prefixCirca
        ? _seedDate?.circa ?? false
        : circa || (_seedDate?.circa ?? false);
    _removed = false;
    _asked = false;
    _seedText = _last = text.text = _seedDate?.typed ?? '';
    notifyListeners();
  }

  void _typed() {
    if (text.text == _last) return;
    _last = text.text;
    _asked = false;
    notifyListeners();
  }

  bool get bce => _bce;
  set bce(bool v) {
    _bce = v;
    notifyListeners();
  }

  bool get circa => _circa;
  set circa(bool v) {
    _circa = v;
    notifyListeners();
  }

  /// A stored value the box cannot read, while it is still being kept.
  String get kept =>
      _seed.trim().isNotEmpty &&
          _seedDate == null &&
          !_removed &&
          text.text.isEmpty
      ? _seed.trim()
      : '';

  /// Throws a [kept] value away.
  void remove() {
    _removed = true;
    notifyListeners();
  }

  /// Puts a date picked from the calendar in the box.
  void put(PartialDate d) {
    _bce = d.bce;
    _circa = d.circa;
    text.text = d.typed;
    text.selection = TextSelection.collapsed(offset: text.text.length);
    notifyListeners();
  }

  bool get _untouched =>
      text.text == _seedText &&
      _bce == _seedBce &&
      _circa == _seedCirca &&
      !_removed;

  /// What the box says now; null when it is empty or says nothing that can be kept.
  PartialDate? get value =>
      spec.reading(text.text, bce: _bce).date?.copyWith(circa: _circa);

  /// Why what is typed cannot be kept; null when it can, or the reader has changed nothing.
  String? get fault =>
      _untouched ? null : spec.reading(text.text, bce: _bce).why;

  /// Whether a save would change what is stored. The same date written another way is not a change.
  bool get changed {
    if (_untouched) return false;
    if (text.text.trim().isEmpty) {
      if (_seed.trim().isNotEmpty && _seedDate == null) {
        return _removed || (!spec.prefixCirca && _circa != _seedCirca);
      }
      return _seedDate != null;
    }
    final now = value, was = _seedDate;
    if (now == null) return true;
    return was == null ||
        now.stored != was.stored ||
        (spec.circa && now.circa != _seedCirca);
  }

  /// What to store: the value as it was while unchanged, else `YYYY[-MM[-DD]]`, '' for none.
  String get date {
    if (!changed) return _seed;
    if (text.text.trim().isEmpty) return kept.isEmpty ? '' : _seed;
    final v = value;
    if (v == null) return _seed;
    return spec.prefixCirca ? v.lived : v.stored;
  }

  /// "About", for a value that keeps it beside the date.
  bool get isCirca => !changed ? _seedCirca : date.isNotEmpty && _circa;

  /// The reader tried to save: say what is wrong, if anything is. True when the box can be saved.
  bool check() {
    if (fault == null) return true;
    _asked = true;
    notifyListeners();
    return false;
  }

  /// The sentence to show under the box, once it is time to.
  String? get why {
    final w = fault;
    if (w == null) return null;
    return _asked || spec.reading(text.text, bce: _bce).sure ? w : null;
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }
}

/// Digits and the dividers of a date, nothing else; a Bengali keyboard's digits are taken as figures.
final _dateInput = [
  TextInputFormatter.withFunction((old, next) {
    final out = StringBuffer();
    var before = 0;
    for (var i = 0; i < next.text.length; i++) {
      var c = next.text.codeUnitAt(i);
      if (c >= 0x09e6 && c <= 0x09ef) c = 0x30 + c - 0x09e6;
      final digit = c >= 0x30 && c <= 0x39;
      final divider = c == 0x2f || c == 0x2d || c == 0x2e;
      if (!digit && !(divider && out.isNotEmpty)) continue;
      out.writeCharCode(c);
      if (i < next.selection.end) before++;
    }
    final s = out.toString();
    return TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: min(before, s.length)),
    );
  }),
  LengthLimitingTextInputFormatter(10),
];

/// The date box: digits and dividers, the calendar, and the CE/BCE and Circa switches the field allows. Forms use it
/// as it is; [InlineDate] puts it in a page's row with the tick and cross.
class DateBox extends StatelessWidget {
  const DateBox({
    super.key,
    required this.controller,
    required this.label,
    this.inline = false,
    this.focusNode,
    this.autofocus = false,
    this.onSubmitted,
    this.action = TextInputAction.done,
    this.style,
  });

  final DateController controller;
  final String label;

  /// Stands where the value stood, with a line under it and no box; the label is the row's.
  final bool inline;
  final FocusNode? focusNode;
  final bool autofocus;
  final VoidCallback? onSubmitted;
  final TextInputAction action;
  final TextStyle? style;

  Future<void> _pick(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final read = controller.spec.reading(
      controller.text.text,
      bce: controller.bce,
    );
    final picked = await showDialog<PartialDate>(
      context: context,
      builder: (_) => _Calendar(
        spec: controller.spec,
        label: label,
        initial: read.date,
        bce: controller.bce,
        circa: controller.circa,
      ),
    );
    if (picked != null) controller.put(picked);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final spec = controller.spec;
      final value = controller.value;
      final line = UnderlineInputBorder(
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 2),
      );
      final words = value == null ? null : dateWords(value);
      final help = controller.kept.isNotEmpty
          ? context.tr('app.date.kept', {'value': controller.kept})
          : words == null
          ? spec.hint
          // a year reads as it is typed: said once
          : words == controller.text.text.trim()
          ? null
          : words;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller.text,
            focusNode: focusNode,
            autofocus: autofocus,
            keyboardType: TextInputType.datetime,
            textInputAction: action,
            textCapitalization: TextCapitalization.none,
            inputFormatters: _dateInput,
            style: style,
            // room under the box for the switches when the keyboard is up
            scrollPadding: const EdgeInsets.fromLTRB(20, 80, 20, 160),
            onSubmitted: (_) => onSubmitted?.call(),
            decoration: InputDecoration(
              labelText: inline ? null : label,
              filled: inline ? false : null,
              isDense: inline ? true : null,
              border: inline ? line : null,
              enabledBorder: inline ? line : null,
              focusedBorder: inline ? line : null,
              helperText: help,
              helperMaxLines: 6,
              errorText: controller.why,
              errorMaxLines: 6,
              suffixIcon: IconButton(
                tooltip: context.tr('common.date.pick.aria', {'field': label}),
                icon: const Icon(Ti.calendar, size: IconSizes.inline),
                onPressed: () => _pick(context),
              ),
            ),
          ),
          if (spec.era || spec.circa)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _Switches(
                spec: spec,
                bce: controller.bce,
                circa: controller.circa,
                onBce: (v) => controller.bce = v,
                onCirca: (v) => controller.circa = v,
              ),
            ),
          if (controller.kept.isNotEmpty)
            TextButton(
              style: dangerTextStyle(context),
              onPressed: controller.remove,
              child: Text(
                context.tr('common.action.remove.aria', {
                  'name': controller.kept,
                }),
              ),
            ),
        ],
      );
    },
  );
}

/// CE or BCE, and Circa: the same three in the field and in its calendar.
class _Switches extends StatelessWidget {
  const _Switches({
    required this.spec,
    required this.bce,
    required this.circa,
    required this.onBce,
    required this.onCirca,
  });

  final DateSpec spec;
  final bool bce, circa;
  final ValueChanged<bool> onBce, onCirca;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (spec.era)
        FittingSegments<bool>(
          values: const [false, true],
          label: (v) => context.tr(v ? 'app.year.bce_word' : 'app.year.ce'),
          selected: bce,
          onChanged: onBce,
        ),
      if (spec.circa)
        FilterChip(
          label: Text(context.tr('app.detail.circa')),
          selected: circa,
          onSelected: onCirca,
        ),
    ],
  );
}

enum _Level { centuries, years, months, days }

/// The calendar, down to as far as the reader knows: a year, then a month of it, then a day, any of which may be where
/// they stop. It goes before the common era, where no weekday is shown: none is known.
class _Calendar extends StatefulWidget {
  const _Calendar({
    required this.spec,
    required this.label,
    required this.initial,
    required this.bce,
    required this.circa,
  });

  final DateSpec spec;
  final String label;
  final PartialDate? initial;
  final bool bce, circa;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  static const _page = 20;

  late bool _bce = widget.bce;
  late bool _circa = widget.circa;
  late int _year = widget.initial?.year ?? _home;
  late int _month = widget.initial?.month ?? 1;
  late _Level _level = widget.initial == null
      ? _Level.years
      : widget.initial!.month != null
      ? _Level.days
      : _spec.most == DatePrecision.year
      ? _Level.years
      : _Level.months;

  DateSpec get _spec => widget.spec;

  /// Where an empty calendar opens.
  int get _home => _bce ? 1 : min(DateTime.now().year, _spec.lastYear);

  bool _allowed(int year, [int? month, int? day]) {
    if (year < 1) return false;
    final d = PartialDate(year, month: month, day: day, bce: _bce);
    // a year or a month on the way to a day is judged by the range alone
    return DateSpec(
          era: _spec.era,
          firstYear: _spec.firstYear,
          lastYear: _spec.lastYear,
          lastBce: _spec.lastBce,
          past: _spec.past,
        ).refusal(d) ==
        null;
  }

  void _done(PartialDate d) =>
      Navigator.of(context).pop(d.copyWith(bce: _bce, circa: _circa));

  void _era(bool bce) => setState(() {
    _bce = bce;
    if (widget.initial == null && _level == _Level.years) _year = _home;
  });

  /// One page [by] steps later in time (earlier when negative): before the common era later is a smaller number.
  void _turn(int by) {
    final astronomical = _bce ? 1 - _year : _year;
    var next = astronomical;
    var month = _month;
    switch (_level) {
      case _Level.days:
        final at = astronomical * 12 + _month - 1 + by;
        next = (at / 12).floor();
        month = at - next * 12 + 1;
      case _Level.months:
        next = astronomical + by;
      case _Level.years:
        next = astronomical + by * _page;
      case _Level.centuries:
        next = astronomical + by * _page * 100;
    }
    var bce = next <= 0;
    var year = bce ? 1 - next : next;
    if (bce && !_spec.era) {
      bce = false;
      year = 1;
    }
    // paging by twenties or more stays on its own side of the era
    if (_level == _Level.years || _level == _Level.centuries) {
      if (bce != _bce) {
        bce = _bce;
        year = 1;
      }
    }
    final last = bce ? _spec.lastBce : _spec.lastYear;
    final first = bce ? 1 : _spec.firstYear;
    setState(() {
      _bce = bce;
      _year = year.clamp(first, last);
      _month = month;
    });
  }

  String _words(Object year) =>
      _bce ? context.tr('app.year.bce', {'year': year}) : '$year';

  /// The numbers of the block of [size] that [_year] is in, in the order of time.
  List<int> _block(int size, int step) {
    final start = _year ~/ size * size;
    final list = [for (var i = 0; i < _page; i++) start + i * step];
    return _bce ? list.reversed.toList() : list;
  }

  String get _title => switch (_level) {
    _Level.days => dateWords(PartialDate(_year, month: _month, bce: _bce)),
    _Level.months => dateWords(PartialDate(_year, bce: _bce)),
    _Level.years => _range(_block(_page, 1), 0),
    _Level.centuries => _range(_block(_page * 100, 100), 99),
  };

  String _range(List<int> block, int tail) {
    final low = max(block.reduce(min), 1);
    final high = block.reduce(max) + tail;
    return _words(_bce ? '$high–$low' : '$low–$high');
  }

  /// How wide the widest of [labels] is drawn in [style], at the reader's text size.
  double _widest(Iterable<String> labels, TextStyle style) {
    var drawn = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      drawn = drawn.copyWith(fontWeight: FontWeight.bold);
    }
    var widest = 0.0;
    for (final l in labels) {
      final p = TextPainter(
        text: TextSpan(text: l, style: drawn),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      widest = max(widest, p.width);
      p.dispose();
    }
    return widest.ceilToDouble() + 1;
  }

  /// [label] in a box as wide as the widest of its grid, so that where the grid is too narrow for that width every
  /// label of it shrinks by the same amount.
  Widget _sized(String label, double widest, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: SizedBox(
      width: widest,
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        style: style,
      ),
    ),
  );

  Widget _cell(
    String label, {
    required double widest,
    required VoidCallback? onTap,
    bool selected = false,
    String? spoken,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyLarge!;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: spoken,
      excludeSemantics: spoken != null,
      child: Material(
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: _sized(
                  label,
                  widest,
                  style.copyWith(
                    color: selected
                        ? scheme.onPrimary
                        : onTap == null
                        ? scheme.onSurface.withValues(alpha: 0.38)
                        : scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _grid(List<Widget> cells, int columns) => Column(
    children: [
      for (var i = 0; i < cells.length; i += columns)
        Row(
          children: [
            for (var j = i; j < i + columns; j++)
              Expanded(
                child: j < cells.length ? cells[j] : const SizedBox.shrink(),
              ),
          ],
        ),
    ],
  );

  /// As many columns, up to [most], as hold a label [widest] wide in [width].
  int _columns(double widest, double width, int most) =>
      (width ~/ (widest + 12)).clamp(1, most);

  Widget _body(double width) {
    final large = Theme.of(context).textTheme.bodyLarge!;
    final initial = widget.initial;
    final here = initial != null && initial.bce == _bce;
    switch (_level) {
      case _Level.centuries:
        final block = [
          for (final c in _block(_page * 100, 100))
            if (c <= (_bce ? _spec.lastBce : _spec.lastYear) &&
                c + 99 >= (_bce ? 1 : _spec.firstYear))
              c,
        ];
        final labels = [
          for (final c in block)
            c == 0 ? '1–99' : context.tr('app.date.hundred', {'year': c}),
        ];
        final widest = _widest(labels, large);
        return _grid([
          for (var i = 0; i < block.length; i++)
            _cell(
              labels[i],
              widest: widest,
              onTap: () => setState(() {
                _year = max(block[i], _bce ? 1 : _spec.firstYear);
                _level = _Level.years;
              }),
              selected: _year ~/ 100 * 100 == block[i],
            ),
        ], _columns(widest, width, 4));
      case _Level.years:
        final block = [
          for (final y in _block(_page, 1))
            if (y > 0) y,
        ];
        final widest = _widest([for (final y in block) '$y'], large);
        return _grid([
          for (final y in block)
            _cell(
              '$y',
              widest: widest,
              onTap: !_allowed(y)
                  ? null
                  : () {
                      if (_spec.most == DatePrecision.year) {
                        return _done(PartialDate(y));
                      }
                      setState(() {
                        _year = y;
                        _level = _Level.months;
                      });
                    },
              selected: here && initial.year == y,
            ),
        ], _columns(widest, width, 4));
      case _Level.months:
        final names = [
          for (var m = 1; m <= 12; m++) context.tr('vocab.month.$m.label'),
        ];
        final widest = _widest(names, large);
        return _grid([
          for (var m = 1; m <= 12; m++)
            _cell(
              names[m - 1],
              widest: widest,
              onTap: !_allowed(_year, m)
                  ? null
                  : () {
                      if (_spec.most == DatePrecision.month) {
                        return _done(PartialDate(_year, month: m));
                      }
                      setState(() {
                        _month = m;
                        _level = _Level.days;
                      });
                    },
              selected: here && initial.year == _year && initial.month == m,
            ),
        ], _columns(widest, width, 3));
      case _Level.days:
        final words = MaterialLocalizations.of(context);
        final first = words.firstDayOfWeekIndex;
        // Sunday is 0 in Flutter's list of weekdays and 7 in DateTime's
        final blanks = _bce
            ? 0
            : (DateTime.utc(_year, _month).weekday % 7 - first + 7) % 7;
        final small = Theme.of(context).textTheme.labelSmall!
            .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
        final weekday = _widest(words.narrowWeekdays, small);
        final widest = _widest([for (var d = 1; d <= 31; d++) '$d'], large);
        return Column(
          children: [
            if (!_bce)
              _grid([
                for (var i = 0; i < 7; i++)
                  Center(
                    child: _sized(
                      words.narrowWeekdays[(first + i) % 7],
                      weekday,
                      small,
                    ),
                  ),
              ], 7),
            _grid([
              for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
              for (var d = 1; d <= PartialDate.daysIn(_year, _month); d++)
                _cell(
                  '$d',
                  widest: widest,
                  spoken: dateWords(
                    PartialDate(_year, month: _month, day: d, bce: _bce),
                  ),
                  onTap: !_allowed(_year, _month, d)
                      ? null
                      : () => _done(PartialDate(_year, month: _month, day: d)),
                  selected:
                      here &&
                      initial.year == _year &&
                      initial.month == _month &&
                      initial.day == d,
                ),
            ], 7),
          ],
        );
    }
  }

  /// The dates that can be taken as the calendar stands: where the reader is looking, and the finer date the box
  /// already held if that is in view (so switching the era or "about" alone does not cost its day).
  List<PartialDate> get _offers {
    final initial = widget.initial;
    PartialDate? here;
    switch (_level) {
      case _Level.centuries:
        break;
      case _Level.years:
        if (initial != null &&
            _block(_page, 1).contains(initial.year) &&
            initial.precision == DatePrecision.year) {
          here = PartialDate(initial.year);
        }
      case _Level.months:
        here = PartialDate(_year);
      case _Level.days:
        here = PartialDate(_year, month: _month);
    }
    return [
      ?here,
      if (initial != null &&
          _level != _Level.centuries &&
          initial.year == _year &&
          (_level != _Level.days || initial.month == _month) &&
          initial.precision.index > (here?.precision.index ?? -1))
        initial,
    ].where((d) {
      return _spec.refusal(d.copyWith(bce: _bce)) == null;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    final width = min(screen - 32, 360.0);
    return Dialog(
      constraints: ownWidthDialog,
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: width,
        child: LayoutBuilder(
          builder: (context, box) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // what is above the answers scrolls, and fades where there is more
              Flexible(
                child: VerticalEdgeFade(
                  share: 0.12,
                  child: SingleChildScrollView(
                    // each level opens at its top
                    key: ValueKey(_level),
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                    child: _sheet(context, width - 16),
                  ),
                ),
              ),
              // Cancel and Use stay in sight; they scroll only on a screen too short to hold them at all
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: box.maxHeight * 0.65),
                child: VerticalEdgeFade(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: _answers(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The field's name, where the calendar is, its days and the switches.
  Widget _sheet(BuildContext context, double width) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        child: Text(
          widget.label,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
      Row(
        children: [
          IconButton(
            tooltip: context.tr('common.date.picker.prev.tip'),
            icon: const Icon(Ti.chevronLeft),
            onPressed: () => _turn(-1),
          ),
          Expanded(
            child: Tooltip(
              message: _level == _Level.centuries
                  ? ''
                  : context.tr('common.date.picker.up.tip'),
              child: TextButton(
                onPressed: _level == _Level.centuries
                    ? null
                    : () => setState(
                        () => _level = _Level.values[_level.index - 1],
                      ),
                child: Text(_title, textAlign: TextAlign.center),
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('common.date.picker.next.tip'),
            icon: const Icon(Ti.chevronRight),
            onPressed: () => _turn(1),
          ),
        ],
      ),
      _body(width),
      if (_spec.era || _spec.circa)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: _Switches(
            spec: _spec,
            bce: _bce,
            circa: _circa,
            onBce: _era,
            onCirca: (v) => setState(() => _circa = v),
          ),
        ),
    ],
  );

  Widget _answers(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.tr('common.action.cancel.label')),
      ),
      for (final d in _offers)
        FilledButton(
          // room above and below a date that takes two lines
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          ),
          onPressed: () => _done(d),
          child: Text(
            context.tr('app.date.use', {
              'date': dateWords(d.copyWith(bce: _bce, circa: _circa)),
            }),
            textAlign: TextAlign.center,
          ),
        ),
    ],
  );
}

/// A date on a page: its words at rest, and the pencil turns them into a [DateBox] where they stood, with the tick and
/// cross ([InlineText]'s way). The tick lights only once a save would change something; a value that cannot be read is
/// left as it is unless the reader changes it.
class InlineDate extends StatefulWidget {
  const InlineDate({
    super.key,
    required this.label,
    required this.value,
    required this.spec,
    required this.onSave,
    this.circa = false,
    this.locked = false,
    this.stacked = false,
    this.tapToEdit = false,
    this.limitedWhy,
  });

  final String label;

  /// As stored.
  final String value;

  /// "About", where the value keeps it beside the date.
  final bool circa;
  final DateSpec spec;

  /// Given what to store and its "about". Throwing [KeepOpen] keeps the field open.
  final Future<void> Function(String date, bool circa) onSave;

  /// As [InlineText.locked].
  final bool locked;

  /// The label sits above the value.
  final bool stacked;

  /// A tap on the value opens it too.
  final bool tapToEdit;

  /// As [InlineText.limitedWhy].
  final String? limitedWhy;

  @override
  State<InlineDate> createState() => _InlineDateState();
}

class _InlineDateState extends State<InlineDate> {
  late final _c = DateController(
    widget.spec,
    date: widget.value,
    circa: widget.circa,
  );
  final _focus = FocusNode();
  bool _editing = false;
  bool _busy = false;

  @override
  void didUpdateWidget(InlineDate old) {
    super.didUpdateWidget(old);
    if (!_editing && (old.value != widget.value || old.circa != widget.circa)) {
      _c.load(widget.value, circa: widget.circa);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _begin() {
    _c.load(widget.value, circa: widget.circa);
    _c.text.selection = TextSelection.collapsed(offset: _c.text.text.length);
    setState(() => _editing = true);
    _focus.requestFocus();
  }

  void _discard() => setState(() => _editing = false);

  Future<void> _save() async {
    if (_busy || !_c.check()) return;
    if (!_c.changed) return _discard();
    setState(() => _busy = true);
    var keep = false;
    try {
      await widget.onSave(_c.date, _c.isCirca);
    } on KeepOpen {
      keep = true;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (!keep) _editing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = LimitedLabel(
      label: widget.label,
      why: widget.limitedWhy,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    if (_editing) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Focus(
          onKeyEvent: (_, e) {
            if (e.logicalKey == LogicalKeyboardKey.escape &&
                e is KeyDownEvent) {
              _discard();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: label),
                  ListenableBuilder(
                    listenable: _c,
                    builder: (_, _) => EditKeys(
                      label: widget.label,
                      armed: _c.changed,
                      onSave: _save,
                      onDiscard: _discard,
                    ),
                  ),
                ],
              ),
              DateBox(
                controller: _c,
                label: widget.label,
                inline: true,
                focusNode: _focus,
                autofocus: true,
                onSubmitted: _save,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      );
    }
    final words = widget.value.trim().isEmpty
        ? ''
        : humanPartialDate(widget.value, circa: widget.circa);
    return LayoutBuilder(
      builder: (context, box) {
        final stacked =
            widget.stacked ||
            (words.isNotEmpty &&
                wrapsBesideLabel(
                  context,
                  words,
                  theme.textTheme.bodyLarge,
                  box.maxWidth,
                ));
        Widget value = Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: words.isEmpty
              ? NotSaid(
                  style: theme.textTheme.bodyLarge,
                  textAlign: stacked ? TextAlign.start : TextAlign.end,
                )
              : Text(
                  words,
                  textAlign: stacked ? TextAlign.start : TextAlign.end,
                  style: theme.textTheme.bodyLarge,
                ),
        );
        if (widget.tapToEdit && !widget.locked) {
          value = InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _begin,
            child: value,
          );
        }
        final key = widget.locked
            ? noKey
            : PencilKey(label: widget.label, onPressed: _begin);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: label),
                        key,
                      ],
                    ),
                    value,
                  ],
                )
              : Row(
                  children: [
                    SizedBox(width: 112, child: label),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: value,
                      ),
                    ),
                    key,
                  ],
                ),
        );
      },
    );
  }
}
