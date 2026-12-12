import 'package:flutter/widgets.dart';

import '../api/capabilities.dart';
import '../api/koreader_gateway.dart';
import '../api/server_call.dart';
import '../app_controller.dart';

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
}

/// Gives the screens below it the [KoreaderService].
class KoreaderScope extends InheritedWidget {
  const KoreaderScope({super.key, required this.service, required super.child});

  final KoreaderService? service;

  static KoreaderService? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KoreaderScope>()?.service;

  @override
  bool updateShouldNotify(KoreaderScope old) => old.service != service;
}
