import 'package:shared_preferences/shared_preferences.dart';

/// The groups of works the reader said are not duplicates, kept on the phone by [DuplicateGroup.key]. Checks does
/// not offer them again until the group gains another work.
class DismissedDuplicates {
  static const _key = 'duplicates.dismissed';

  static Future<Set<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key)?.toSet() ??
      <String>{};

  static Future<void> add(String groupKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [...?prefs.getStringList(_key), groupKey]);
  }
}
