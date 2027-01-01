import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

/// Flutter's own words (the text selection menu, the Back tooltip, the date picker, what a screen reader is told about
/// the tabs) in the app's language (ADR-0154). The app's own words do not come from here: they are [L10n]'s.

/// The languages the app does not mirror for. The interface is written left to right, so Flutter is not told of a
/// right-to-left language, which would turn the whole app round with only its own words translated.
const _rightToLeft = {'ar', 'fa', 'he', 'ps', 'ug', 'ur'};

/// The locale Flutter is given for the app's language [code]: its own where Flutter has words for it, else English.
Locale flutterLocale(String? code) =>
    code != null &&
        code != 'en' &&
        kMaterialSupportedLanguages.contains(code) &&
        !_rightToLeft.contains(code)
    ? Locale(code)
    : const Locale('en', 'US');

/// The delegates `MaterialApp` is given with [flutterLocale]. The first one for a type wins.
const flutterWords = <LocalizationsDelegate<Object?>>[
  _WesternFigures(),
  ...GlobalMaterialLocalizations.delegates,
];

/// Flutter's Material words with Western digits. The app writes every figure that way, in Bengali too, and Flutter would
/// otherwise number the date picker's days in the language's own digits and refuse a date typed in Western ones.
class _WesternFigures extends LocalizationsDelegate<MaterialLocalizations> {
  const _WesternFigures();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode != 'en' &&
      GlobalMaterialLocalizations.delegate.isSupported(locale);

  // Flutter's own load first: it reads the month and day names the formats below are built on.
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      GlobalMaterialLocalizations.delegate.load(locale).then((theirs) {
        final name = DateFormat.localeExists(locale.languageCode)
            ? locale.languageCode
            : null;
        DateFormat western(DateFormat d) => d..useNativeDigits = false;
        return getMaterialTranslation(
              locale,
              western(DateFormat.y(name)),
              western(DateFormat.yMd(name)),
              western(DateFormat.yMMMd(name)),
              western(DateFormat.MMMEd(name)),
              western(DateFormat.yMMMMEEEEd(name)),
              western(DateFormat.yMMMM(name)),
              western(DateFormat.MMMd(name)),
              NumberFormat.decimalPattern('en'),
              NumberFormat('00', 'en'),
            ) ??
            theirs;
      });

  @override
  bool shouldReload(_WesternFigures old) => false;
}
