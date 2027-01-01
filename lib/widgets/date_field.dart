/// The one place a date or a year is taken from the reader (ADR-0158): [DateBox] in a form, [InlineDate] on a page,
/// and the wheels both open. What one field allows and another does not is a [DateSpec], never a second widget;
/// `test/widgets/one_date_field_test.dart` fails when a date is asked for anywhere else.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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
import 'form_keys.dart';
import 'app_field.dart';
import 'app_chip.dart';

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
  static const lived = DateSpec(
    prefixCirca: true,
    lastYear: 3000,
    lastBce: 3000,
  );

  /// When a quote was said.
  static const said = DateSpec(lastYear: 3000, lastBce: 3000);

  /// A work's year with the month and day where they are known (ADR-0158).
  static const workDate = DateSpec(lastYear: 3000, lastBce: 4000);

  /// A work's year where only the year is taken: many works given one at once, which the server sets as a year.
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

  /// What a box is called where nothing of its own names it (a birth and a day something was said have their own):
  /// "Date" where a month or a day can be given, "Year" where only a year can.
  String get name => tx(
    most == DatePrecision.year ? 'common.field.year.label' : 'app.detail.date',
  );

  /// Said under the box when something typed or pasted into it was left out: only figures and dividers are taken.
  String get figuresOnly => tx(
    most == DatePrecision.year
        ? 'app.date.why.figures_year'
        : 'app.date.why.figures',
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
  bool _refused = false;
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
    _refused = false;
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

  /// Whether part of what was last typed or pasted was left out of the box: letters, or any sign that is neither a
  /// figure nor a divider. It is said under the box ([why]) until the reader next types something that is taken whole.
  bool get refused => _refused;

  /// The box's own typing rule tells the controller what it did with the last thing typed.
  void _heard({required bool refused}) {
    if (_refused == refused) return;
    _refused = refused;
    notifyListeners();
  }

  /// Puts a date picked on the wheels in the box.
  void put(PartialDate d) {
    _refused = false;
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
    if (_refused) return spec.figuresOnly;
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

/// Digits and the dividers of a date, nothing else; a Bengali keyboard's digits are taken as figures, and a space
/// after a figure as a divider. Anything else is left out, and [DateController.refused] says so, so that the box can:
/// "May 1897" pasted would otherwise become 1897 with nothing said.
///
/// A word can also make a date that is wrong rather than short: "10 November 1938" run together is 101938, and with
/// its spaces as dividers it was October 1938. So a text with a word in it and two groups of figures is not taken at
/// all, and typed key by key the word takes the divider before it and the spaces after it part nothing.
List<TextInputFormatter> _dateInput(DateController box) => [
  TextInputFormatter.withFunction((old, next) {
    // a date pasted with a space after it is that date: only a space typed by hand after a figure starts the next part
    final pasted = next.text.length - old.text.length > 1;
    final text = pasted ? next.text.trimRight() : next.text;
    final worded = !RegExp(r'^[0-9\u09e6-\u09ef/.\- ]*$').hasMatch(text);
    if (worded && _figureGroups.allMatches(text).length > 1) {
      box._heard(refused: true);
      return old;
    }
    // a word was the last thing typed: the line under the box still stands
    final afterWord = !pasted && box.refused;
    final out = StringBuffer();
    var before = 0;
    var refused = false;
    for (var i = 0; i < text.length; i++) {
      var c = text.codeUnitAt(i);
      if (c >= 0x09e6 && c <= 0x09ef) c = 0x30 + c - 0x09e6;
      final digit = c >= 0x30 && c <= 0x39;
      // a space between two figures is a divider too: "7 11 1897" is a date as typed, and with the space dropped
      // it ran together as 7111897 with nothing said
      if (c == 0x20) {
        if (afterWord) refused = true;
        if (afterWord || worded || !_endsInFigure.hasMatch('$out')) continue;
        c = 0x2f;
      }
      final divider = c == 0x2f || c == 0x2d || c == 0x2e;
      // a divider with no figure before it is dropped as a space is; a letter or another sign is refused aloud
      if (!digit && !divider) {
        refused = true;
        final s = '$out';
        if (s.isNotEmpty && !_endsInFigure.hasMatch(s)) {
          out
            ..clear()
            ..write(s.substring(0, s.length - 1));
          before = min(before, out.length);
        }
        continue;
      }
      if (!digit && out.isEmpty) continue;
      out.writeCharCode(c);
      if (i < next.selection.end) before++;
    }
    final s = '$out';
    box._heard(refused: refused);
    return TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: min(before, s.length)),
    );
  }),
  LengthLimitingTextInputFormatter(10),
];

/// A run of figures with its dividers, before anything is taken out: one of them is one date.
final _figureGroups = RegExp(
  r'[0-9\u09e6-\u09ef]+([/.\-][0-9\u09e6-\u09ef]+)*',
);
final _endsInFigure = RegExp(r'[0-9]$');

/// The date box: digits and dividers, the picker, and the CE/BCE and Circa switches the field allows. Forms use it
/// as it is; [InlineDate] puts it in a page's row with the tick and cross.
class DateBox extends StatelessWidget {
  const DateBox({
    super.key,
    required this.controller,
    this.label,
    this.inline = false,
    this.focusNode,
    this.autofocus = false,
    this.onSubmitted,
    this.action = TextInputAction.done,
    this.style,
  });

  final DateController controller;

  /// The box's own name, where it has one ("Born", "From"); without one it is [DateSpec.name], "Date" or "Year".
  final String? label;

  /// Stands where the value stood, with a line under it and no box; the label is the row's.
  final bool inline;
  final FocusNode? focusNode;
  final bool autofocus;
  final VoidCallback? onSubmitted;
  final TextInputAction action;
  final TextStyle? style;

  Future<void> _pick(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDialog<PartialDate>(
      context: context,
      builder: (_) => _Picker(
        spec: controller.spec,
        label: label ?? controller.spec.name,
        typed: controller.text.text,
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
      final spec = controller.spec;
      final label = this.label ?? spec.name;
      final value = controller.value;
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
          AppTextField(
            controller: controller.text,
            focusNode: focusNode,
            autofocus: autofocus,
            keyboardType: TextInputType.datetime,
            textInputAction: action,
            textCapitalization: TextCapitalization.none,
            inputFormatters: _dateInput(controller),
            style: style,
            // room under the box for the switches when the keyboard is up
            scrollPadding: const EdgeInsets.fromLTRB(20, 80, 20, 160),
            onSubmitted: (_) => onSubmitted?.call(),
            look: inline ? AppFieldLook.underline : AppFieldLook.form,
            label: inline ? null : label,
            helper: help,
            helperMaxLines: 6,
            error: controller.why,
            errorMaxLines: 6,
            suffixIcon: IconButton(
              tooltip: context.tr('common.date.pick.aria', {'field': label}),
              icon: const Icon(Ti.calendar, size: IconSizes.inline),
              onPressed: () => _pick(context),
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

/// CE or BCE, and Circa: the same three in the field and in its picker.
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
        AppChip.filter(
          label: Text(context.tr('app.detail.circa')),
          selected: circa,
          onSelected: onCirca,
        ),
    ],
  );
}

/// The month tokens a wheel is short enough for.
const _shortMonths = [
  'common.month.jan.label',
  'common.month.feb.label',
  'common.month.mar.label',
  'common.month.apr.label',
  'common.month.may.label',
  'common.month.jun.label',
  'common.month.jul.label',
  'common.month.aug.label',
  'common.month.sep.label',
  'common.month.oct.label',
  'common.month.nov.label',
  'common.month.dec.label',
];

/// One wheel: what it offers now, which of those is chosen, how each is written and said, and what choosing does.
class _Column {
  const _Column({
    required this.name,
    required this.values,
    required this.value,
    required this.text,
    required this.spoken,
    required this.put,
    this.flex = 2,
  });

  /// `day`, `month`, `century`, `decade` or `year`.
  final String name;
  final List<int> values;
  final int value, flex;
  final String Function(int) text, spoken;
  final void Function(int) put;
}

/// The picker: wheels for as fine a date as the field takes. "—" on the day or the month keeps a coarser one, century,
/// decade and year turn each by itself, each offers only what the field can hold, and there is no year 0. Nothing is
/// written until "Use".
class _Picker extends StatefulWidget {
  const _Picker({
    required this.spec,
    required this.label,
    required this.typed,
    required this.bce,
    required this.circa,
  });

  final DateSpec spec;
  final String label;

  /// What the box held when the picker was opened.
  final String typed;
  final bool bce, circa;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late bool _bce = widget.bce && _spec.era;
  late bool _circa = widget.circa;

  /// The month and the day are 0 where the date stops short of them.
  late int _year, _month, _day;

  /// Where each wheel still turning is, for a "Use" pressed before it comes to rest.
  final _turning = <String, int>{};

  DateSpec get _spec => widget.spec;

  /// The date the box held when the picker opened; null when it held none it could keep.
  late final PartialDate? _held = _spec
      .reading(widget.typed, bce: widget.bce && _spec.era)
      .date
      ?.copyWith(circa: widget.circa);

  /// Whether the wheels say something the box does not hold: there is then a date to use.
  bool get _differs {
    final held = _held, chosen = _chosen;
    return held == null ||
        chosen.stored != held.stored ||
        (_spec.circa && chosen.circa != held.circa);
  }

  /// The last day a field that holds only the past may hold: tomorrow, for a phone's clock a time zone behind.
  late final DateTime? _limit = () {
    if (!_spec.past) return null;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 1);
  }();

  @override
  void initState() {
    super.initState();
    final n = PartialDate.split(widget.typed.trim());
    final today = DateTime.now();
    final whole = _spec.least == DatePrecision.day;
    _year = n?.year ?? today.year;
    _month = n == null ? (whole ? today.month : 0) : n.month ?? 0;
    _day = n == null ? (whole ? today.day : 0) : n.day ?? 0;
    if (_month < 0 || _month > 12) _month = 0;
    _fit();
  }

  ({int low, int high}) get _years {
    if (_bce) return (low: 1, high: _spec.lastBce);
    final limit = _limit;
    return (
      low: max(1, _spec.firstYear),
      high: limit == null ? _spec.lastYear : min(_spec.lastYear, limit.year),
    );
  }

  bool get _atLimit => !_bce && _year == _limit?.year;

  int get _lastMonth => _atLimit ? _limit!.month : 12;

  int get _lastDay {
    final days = _month == 0 ? 31 : PartialDate.daysIn(_year, _month);
    return _atLimit && _month == _limit!.month ? min(days, _limit.day) : days;
  }

  /// Brings what the wheels say inside what the field and the calendar allow. A year of 0 becomes 1.
  void _fit() {
    final years = _years;
    _year = _year.clamp(years.low, years.high);
    if (_spec.least != DatePrecision.year && _month == 0) _month = 1;
    if (_spec.least == DatePrecision.day && _day == 0) _day = 1;
    if (_spec.most == DatePrecision.year) _month = 0;
    _month = min(_month, _lastMonth);
    if (_spec.most != DatePrecision.day || _month == 0) _day = 0;
    if (_day > 0) _day = max(1, min(_day, _lastDay));
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _fit();
  });

  List<_Column> get _columns {
    final years = _years;
    final century = _year ~/ 100;
    List<int> span(int from, int to) => [for (var i = from; i <= to; i++) i];
    bool within(int from, int to) => to >= years.low && from <= years.high;
    final pad = max(2, '${years.high ~/ 100}'.length);
    String month(int m, String token) => m == 0 ? '\u2014' : context.tr(token);
    return [
      if (_spec.most == DatePrecision.day)
        _Column(
          name: 'day',
          values: [
            if (_spec.least != DatePrecision.day) 0,
            ...span(1, _lastDay),
          ],
          value: _day,
          text: (v) => v == 0 ? '\u2014' : '$v',
          spoken: (v) => v == 0 ? context.tr('app.date.no_day') : '$v',
          // a day of no month means nothing, so choosing one starts at January
          put: (v) {
            _day = v;
            if (v != 0 && _month == 0) _month = 1;
          },
        ),
      if (_spec.most != DatePrecision.year)
        _Column(
          name: 'month',
          flex: 3,
          values: [
            if (_spec.least == DatePrecision.year) 0,
            ...span(1, _lastMonth),
          ],
          value: _month,
          text: (v) => month(v, v == 0 ? '' : _shortMonths[v - 1]),
          spoken: (v) => v == 0
              ? context.tr('app.date.no_month')
              : context.tr('vocab.month.$v.label'),
          put: (v) => _month = v,
        ),
      _Column(
        name: 'century',
        values: span(years.low ~/ 100, years.high ~/ 100),
        value: century,
        text: (v) => '$v'.padLeft(pad, '0'),
        spoken: (v) => '$v',
        put: (v) => _year = v * 100 + _year % 100,
      ),
      _Column(
        name: 'decade',
        values: [
          for (var d = 0; d < 10; d++)
            if (within(century * 100 + d * 10, century * 100 + d * 10 + 9)) d,
        ],
        value: _year ~/ 10 % 10,
        text: (v) => '$v',
        spoken: (v) => '$v',
        put: (v) => _year = _year ~/ 100 * 100 + v * 10 + _year % 10,
      ),
      _Column(
        name: 'year',
        values: [
          for (var u = 0; u < 10; u++)
            if (within(_year - _year % 10 + u, _year - _year % 10 + u)) u,
        ],
        value: _year % 10,
        text: (v) => '$v',
        spoken: (v) => '$v',
        put: (v) => _year = _year - _year % 10 + v,
      ),
    ];
  }

  PartialDate get _chosen => PartialDate(
    _year,
    month: _month == 0 ? null : _month,
    day: _day == 0 ? null : _day,
    bce: _bce,
    circa: _circa,
  );

  void _use() {
    // a wheel still turning counts where it is
    for (final c in _columns.reversed) {
      final at = _turning[c.name];
      if (at != null) c.put(at);
    }
    _fit();
    Navigator.of(context).pop(_chosen);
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

  /// The wheels side by side, their names over them. Every number and name is one size, and every heading is, however
  /// narrow the narrowest wheel.
  Widget _wheels(double width, double height, double extent) {
    final columns = _columns;
    final theme = Theme.of(context);
    final flexes = columns.fold(0, (sum, c) => sum + c.flex);
    final number = theme.textTheme.bodyLarge!.copyWith(fontSize: 18);
    final heading = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final headings = [
      for (final c in columns) context.tr('app.date.wheel.${c.name}'),
    ];
    var numbers = 1.0, names = 1.0;
    for (var i = 0; i < columns.length; i++) {
      final room = width * columns[i].flex / flexes - 6;
      final c = columns[i];
      numbers = min(
        numbers,
        room /
            _widest(
              c.values.map(c.text),
              number.copyWith(fontWeight: FontWeight.w600),
            ),
      );
      names = min(names, room / _widest([headings[i]], heading));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < columns.length; i++)
          Expanded(
            key: ValueKey(columns[i].name),
            flex: columns[i].flex,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      headings[i],
                      maxLines: 1,
                      softWrap: false,
                      style: heading.copyWith(
                        fontSize: heading.fontSize! * names,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _Wheel(
                    column: columns[i],
                    label: headings[i],
                    height: height,
                    extent: extent,
                    style: number.copyWith(fontSize: 18 * numbers),
                    onTurn: (v) => _turning[columns[i].name] = v,
                    onPick: (v) {
                      _turning.remove(columns[i].name);
                      if (v != columns[i].value) {
                        _change(() => columns[i].put(v));
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = min(MediaQuery.sizeOf(context).width - 32, 360.0);
    final extent = max(44.0, MediaQuery.textScalerOf(context).scale(18) * 1.5);
    return Dialog(
      constraints: ownWidthDialog,
      insetPadding: const EdgeInsets.all(16),
      semanticsRole: SemanticsRole.dialog,
      child: SizedBox(
        width: width,
        child: LayoutBuilder(
          builder: (context, box) {
            // five rows where they leave room for the rest, three on a short screen or at large text
            final rows = box.maxHeight >= extent * 11 ? 5 : 3;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // the date in words and the switches give way first, and fade where there is more
                Flexible(
                  child: VerticalEdgeFade(
                    share: 0.15,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // one line, so that the switches under it keep their room: the tick's name says it again
                          Semantics(
                            liveRegion: true,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                dateWords(_chosen),
                                maxLines: 1,
                                softWrap: false,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          if (_spec.era || _spec.circa)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _Switches(
                                spec: _spec,
                                bce: _bce,
                                circa: _circa,
                                onBce: (v) => _change(() => _bce = v),
                                onCirca: (v) => _change(() => _circa = v),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _wheels(
                    width - 16,
                    min(rows * extent, box.maxHeight * 0.4),
                    extent,
                  ),
                ),
                // the tick and the cross stay in sight; they scroll only on a screen too short to hold them at all
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
                  child: VerticalEdgeFade(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      child: _answers(context),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _answers(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      // the pair every box that asks for a value ends in (ADR-0170): the tick is named "Use" and the date, and is
      // lit while the wheels say something the box does not hold
      DialogKeys(
        label: widget.label,
        action: context.tr('app.date.use', {'date': dateWords(_chosen)}),
        armed: _differs,
        onSave: _use,
      ),
    ],
  );
}

/// One column of the picker: it scrolls under a thumb and stops on a row, a row can be tapped, and to a screen reader
/// it is one thing that steps up and down and says where it is.
class _Wheel extends StatefulWidget {
  const _Wheel({
    required this.column,
    required this.label,
    required this.height,
    required this.extent,
    required this.style,
    required this.onTurn,
    required this.onPick,
  });

  final _Column column;
  final String label;
  final double height, extent;
  final TextStyle style;

  /// The row under the middle as the wheel turns, and the one it stops on or is told.
  final ValueChanged<int> onTurn, onPick;

  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late FixedExtentScrollController _scroll = _at(_index);

  /// The list the controller was made for: another list gets another controller.
  int _list = 0;

  /// The app is turning the wheel, so the rows it passes are not picks.
  bool _driven = false;

  int get _index => max(0, widget.column.values.indexOf(widget.column.value));

  FixedExtentScrollController _at(int item) =>
      FixedExtentScrollController(initialItem: item);

  int _value(int item) {
    final values = widget.column.values;
    return values[item.clamp(0, values.length - 1)];
  }

  @override
  void didUpdateWidget(_Wheel old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.column.values, widget.column.values)) {
      final gone = _scroll;
      _scroll = _at(_index);
      _list++;
      _driven = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
    } else if (old.column.value != widget.column.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    }
  }

  /// Turns to the chosen row, at once where the reader has asked for no motion.
  void _follow() {
    if (!mounted || !_scroll.hasClients || _scroll.selectedItem == _index) {
      return;
    }
    _driven = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpToItem(_index);
      _driven = false;
      return;
    }
    _scroll
        .animateToItem(
          _index,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        )
        .whenComplete(() => _driven = false);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.column;
    final i = _index;
    final more = i < c.values.length - 1, less = i > 0;
    return Semantics(
      container: true,
      label: widget.label,
      value: c.spoken(c.value),
      increasedValue: more ? c.spoken(c.values[i + 1]) : null,
      decreasedValue: less ? c.spoken(c.values[i - 1]) : null,
      onIncrease: more ? () => widget.onPick(c.values[i + 1]) : null,
      onDecrease: less ? () => widget.onPick(c.values[i - 1]) : null,
      excludeSemantics: true,
      child: SizedBox(
        height: widget.height,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: widget.extent,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            VerticalEdgeFade(
              share: 0.3,
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollStartNotification && n.dragDetails != null) {
                    _driven = false;
                  }
                  if (n is ScrollEndNotification && !_driven) {
                    widget.onPick(_value(_scroll.selectedItem));
                  }
                  return false;
                },
                child: ListWheelScrollView(
                  key: ValueKey(_list),
                  controller: _scroll,
                  itemExtent: widget.extent,
                  // all but flat
                  diameterRatio: 100,
                  perspective: 0.0001,
                  overAndUnderCenterOpacity: 0.6,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (item) {
                    if (!_driven) widget.onTurn(_value(item));
                  },
                  children: [
                    for (final v in c.values)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onPick(v),
                        child: Center(
                          child: Text(
                            c.text(v),
                            maxLines: 1,
                            softWrap: false,
                            style: v == c.value
                                ? widget.style.copyWith(
                                    fontWeight: FontWeight.w600,
                                  )
                                : widget.style,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
