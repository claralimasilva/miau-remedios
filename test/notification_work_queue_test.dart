import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/notifications/notification_work_queue.dart';

void main() {
  test('dose actions complete while first of two alarm routes is open',
      () async {
    final alarms = NotificationWorkQueue<String>();
    final actions = NotificationWorkQueue<String>();
    final closed = Completer<void>();
    final events = <String>[];
    expect(alarms.add('alarm-1', 'alarm-1'), isTrue);
    expect(alarms.add('alarm-1', 'duplicate'), isFalse);
    expect(alarms.add('alarm-2', 'alarm-2'), isTrue);
    final presentation = alarms.drain((item) async {
      events.add(item);
      if (item == 'alarm-1') await closed.future;
    });
    expect(alarms.add('alarm-1', 'duplicate active'), isFalse);
    expect(actions.add('taken-2', 'taken-2'), isTrue);
    await actions.drain((item) async {
      events.add(item);
    });
    expect(events, ['alarm-1', 'taken-2']);
    closed.complete();
    await presentation;
    expect(events, ['alarm-1', 'taken-2', 'alarm-2']);
  });

  test('a failed dose action does not prevent the next action', () async {
    final actions = SerialDoseActions();
    final started = <String>[];
    final gate = Completer<void>();
    final first = actions.run(() async {
      started.add('snooze');
      await gate.future;
      throw StateError('permission denied');
    });
    final failure = expectLater(first, throwsStateError);
    final second = actions.run(() async {
      started.add('taken');
    });
    await Future<void>.delayed(Duration.zero);
    expect(started, ['snooze']);
    gate.complete();
    await failure;
    await second;
    expect(started, ['snooze', 'taken']);
  });
}
