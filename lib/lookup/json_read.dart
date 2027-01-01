/// How the lookups read a supplier's JSON: a field of the wrong kind, or none, reads as nothing rather than throwing,
/// since what a supplier sends is not the app's to trust. One copy, for every file of suppliers here.
library;

/// A whole number, from any number; 0 for anything else.
int jsonInt(Object? v) => v is num ? v.toInt() : 0;

/// An object; an empty one for anything else.
Map<Object?, Object?> jsonMap(Object? v) =>
    v is Map ? v.cast<Object?, Object?>() : const {};

/// The objects in a list, in order; what is not an object is left out.
List<Map<Object?, Object?>> jsonMaps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) x.cast<Object?, Object?>(),
];
