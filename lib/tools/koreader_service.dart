import 'package:flutter/widgets.dart';

import '../api/capabilities.dart';
import '../api/koreader_gateway.dart';
import '../api/server_call.dart';
import '../app_controller.dart';
import '../koreader/koreader_opener.dart';

/// What the app does about the reader's KOReader devices: set the plugin up, and choose each device's shelf (ADR-0098).
/// An interface so a test can stand in for the server, and so a screen that has none (a test about something else) offers
/// nothing, as a phone with no server does.
abstract class KoreaderService {
  /// Whether the phone is paired and the server keeps KOReader shelves. Nothing else is offered without it.
  bool get shelfAvailable;

  /// Whether the phone is paired and the server can walk through the plugin's setup.
  bool get setupAvailable;

  /// Whether the phone is paired at all: what decides between "greyed, the server keeps this" and not shown.
  bool get paired;

  /// Whether the book page shows the KOReader button at all: while unpaired it is shown greyed (the server keeps this),
  /// and a paired phone whose server has no shelves shows nothing.
  bool get offered;

  Future<List<KoreaderDevice>> devices();
  Future<List<ShelfBook>> shelf(int device);
  Future<ShelfOutcome> put(int device, int book);
  Future<ShelfOutcome> remove(int device, int book);
  Future<KoreaderSetup> setup();
  Future<KoreaderSetup> mintCode();

  /// Whether the server speaks kosync, which is what Readest syncs a place through.
  bool get kosyncAvailable;

  Future<ReadestAccess> readestAccess();
}

class PairedKoreader implements KoreaderService {
  PairedKoreader(this._controller);

  final AppController _controller;

  Capabilities? get _caps => _controller.check?.capabilities;

  @override
  bool get paired => _controller.paired;

  @override
  bool get offered => !paired || shelfAvailable;

  @override
  bool get shelfAvailable => paired && serverHasKoreaderShelf(_caps);

  @override
  bool get setupAvailable => paired && serverHasKoreaderSetup(_caps);

  Future<T> _run<T>(Future<T> Function(KoreaderApi api) run) =>
      serverCall<T>(_controller, (c) => run(KoreaderApi(c)));

  @override
  Future<List<KoreaderDevice>> devices() => _run((a) => a.devices());

  @override
  Future<List<ShelfBook>> shelf(int device) => _run((a) => a.shelf(device));

  @override
  Future<ShelfOutcome> put(int device, int book) =>
      _run((a) => a.put(device, book));

  @override
  Future<ShelfOutcome> remove(int device, int book) =>
      _run((a) => a.remove(device, book));

  @override
  Future<KoreaderSetup> setup() => _run((a) => a.setup());

  @override
  Future<KoreaderSetup> mintCode() => _run((a) => a.mintCode());

  @override
  bool get kosyncAvailable => paired && serverHasKosync(_caps);

  @override
  Future<ReadestAccess> readestAccess() => _run((a) => a.readestAccess());
}

/// Gives the screens below it the [KoreaderService] and the phone's own half of KOReader: opening a book in it (ADR-0099).
class KoreaderScope extends InheritedWidget {
  const KoreaderScope({
    super.key,
    required this.service,
    this.opener,
    required super.child,
  });

  final KoreaderService? service;

  /// Hands a downloaded book to KOReader; null where the app has none, and every button for it is then not drawn.
  final KoreaderOpener? opener;

  static KoreaderService? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KoreaderScope>()?.service;

  static KoreaderOpener? openerOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KoreaderScope>()?.opener;

  @override
  bool updateShouldNotify(KoreaderScope old) =>
      old.service != service || old.opener != opener;
}
