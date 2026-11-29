import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/background_queue.dart';

void main() {
  group('the queue', () {
    test('runs jobs one at a time, in order, then resyncs once', () async {
      final log = <String>[];
      final q = BackgroundQueue(resync: () async => log.add('resync'));
      final gate = Completer<void>();
      q.add(() async {
        log.add('a start');
        await gate.future;
        log.add('a end');
      });
      q.add(() async => log.add('b'));
      q.add(() async => log.add('c'));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(log, ['a start']);
      expect(q.pending, 3);
      expect(q.working, isTrue);
      gate.complete();
      await q.idle();
      expect(log, ['a start', 'a end', 'b', 'c', 'resync']);
      expect(q.pending, 0);
      expect(q.finished, 3);
      expect(q.working, isFalse);
      q.dispose();
    });

    test('a job that throws does not stop the others', () async {
      final log = <String>[];
      final q = BackgroundQueue(resync: () async => log.add('resync'));
      q.add(() async => throw StateError('no'));
      q.add(() async => log.add('after'));
      await q.idle();
      expect(log, ['after', 'resync']);
      q.dispose();
    });

    test(
      'work that arrives while it resyncs is run, then resynced again',
      () async {
        final log = <String>[];
        final slow = Completer<void>();
        var syncs = 0;
        late BackgroundQueue q;
        q = BackgroundQueue(
          resync: () async {
            syncs++;
            log.add('resync $syncs');
            if (syncs == 1) await slow.future;
          },
        );
        q.add(() async => log.add('one'));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        q.add(() async => log.add('two'));
        slow.complete();
        await q.idle();
        expect(log, ['one', 'resync 1', 'two', 'resync 2']);
        q.dispose();
      },
    );
  });

  group('quiet actions on a screen', () {
    testWidgets('a row goes at once, comes back with the reason on a failure', (
      t,
    ) async {
      final host = _HostState();
      await t.pumpWidget(MaterialApp(home: _Host(state: host)));
      expect(find.text('row-1'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('ok-1')));
      await t.pump();
      // gone before the server has answered
      expect(find.text('row-1'), findsNothing);
      await t.runAsync(() => host.queueIdle());
      await t.pump();
      expect(host.said, isEmpty);
      // still gone after the read-back
      expect(find.text('row-1'), findsNothing);
      expect(host.reads, 1);

      host.failGate = Completer<void>();
      await t.tap(find.byKey(const ValueKey('bad-2')));
      await t.pump();
      expect(find.text('row-2'), findsNothing);
      host.failGate!.complete();
      await t.runAsync(() => host.queueIdle());
      await t.pump();
      expect(find.text('row-2'), findsOneWidget);
      expect(host.said, ['no thanks']);
    });

    testWidgets('every other row stays usable while one is being sent', (
      t,
    ) async {
      final host = _HostState(hold: true);
      await t.pumpWidget(MaterialApp(home: _Host(state: host)));
      await t.tap(find.byKey(const ValueKey('ok-1')));
      await t.pump();
      // the first call is still out: the other buttons are not disabled
      final other = t.widget<TextButton>(find.byKey(const ValueKey('ok-3')));
      expect(other.onPressed, isNotNull);
      await t.tap(find.byKey(const ValueKey('ok-3')));
      await t.pump();
      expect(find.text('row-3'), findsNothing);
      host.release();
      await t.runAsync(() => host.queueIdle());
      await t.pump();
      // both calls went, in order, and one read followed
      expect(host.sent, ['1', '3']);
      expect(host.reads, 1);
    });
  });
}

class _HostState {
  _HostState({this.hold = false});

  final bool hold;
  final said = <String>[];
  final sent = <String>[];

  /// What the server took: a read-back no longer lists these.
  final accepted = <String>{};
  int reads = 0;
  final _gate = Completer<void>();

  /// Held shut to keep a failing call out until the test has looked at the screen.
  Completer<void>? failGate;
  _HostWidgetState? widget;

  void release() => _gate.complete();
  Future<void> queueIdle() => widget!.queue.idle();
}

class _Host extends StatefulWidget {
  const _Host({required this.state});

  final _HostState state;

  @override
  State<_Host> createState() => _HostWidgetState();
}

class _HostWidgetState extends State<_Host> with QuietActions<_Host> {
  final rows = ['1', '2', '3'];

  @override
  void initState() {
    super.initState();
    widget.state.widget = this;
    reloadQuietly = () async {
      widget.state.reads++;
      if (mounted) {
        setState(() => rows.removeWhere(widget.state.accepted.contains));
      }
    };
  }

  void _send(String id, {required bool fail}) => act(
    ['row-$id'],
    'sent',
    () async {
      if (widget.state.hold && id == '1') await widget.state._gate.future;
      if (fail) await widget.state.failGate?.future;
      widget.state.sent.add(id);
      if (fail) throw const FormatException('no thanks');
      widget.state.accepted.add(id);
    },
    errorWords: (e) => e is FormatException ? e.message : null,
    onError: widget.state.said.add,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      children: [
        for (final id in rows)
          if (!isHidden('row-$id'))
            Row(
              children: [
                Text('row-$id'),
                TextButton(
                  key: ValueKey('ok-$id'),
                  onPressed: () => _send(id, fail: false),
                  child: const Text('ok'),
                ),
                TextButton(
                  key: ValueKey('bad-$id'),
                  onPressed: () => _send(id, fail: true),
                  child: const Text('bad'),
                ),
              ],
            ),
      ],
    ),
  );
}
