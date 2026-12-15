import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/reminder_preferences.dart';

void main() {
  test('snooze errors distinguish stale doses, permissions and scheduling', () {
    const stale = SnoozeFailure(SnoozeFailureKind.notPending);
    const permission = SnoozeFailure(SnoozeFailureKind.permission);
    const scheduling = SnoozeFailure(SnoozeFailureKind.scheduling);
    expect(stale.message, contains('não está mais pendente'));
    expect(stale.message, isNot(contains('Tente novamente')));
    expect(permission.message, contains('alarmes exatos'));
    expect(scheduling.message, contains('não foi reagendado'));
    for (final failure in [stale, permission, scheduling]) {
      expect(failure.message.toLowerCase(), contains('desligue o alarme'));
    }
  });

  test('test payload is isolated and preserves each of the four modes', () {
    for (final mode in ReminderMode.values) {
      final request = ReminderTestRequest(mode);
      expect(request.toJson(), {'kind': 'test', 'reminderMode': mode.name});
      expect(ReminderTestRequest.tryParse(0, request.toJson())?.mode, mode);
      expect(ReminderTestRequest.tryParse(1, request.toJson()), isNull);
    }
    expect(
        ReminderTestRequest.tryParse(
            0, {'kind': 'test', 'reminderMode': 'invalid'}),
        isNull);
    expect(
        ReminderTestRequest.tryParse(
            0, {'kind': 'test', 'reminderMode': 'alarm', 'medicationId': 1}),
        isNull);
    expect(
        ReminderTestRequest.tryParse(
            0, {'kind': 'occurrence', 'reminderMode': 'alarm'}),
        isNull);
  });

  test('legacy and unknown modes retain Miau', () {
    expect(ReminderMode.fromStorage(null), ReminderMode.miau);
    expect(ReminderMode.fromStorage('unknown'), ReminderMode.miau);
    for (final mode in ReminderMode.values) {
      expect(ReminderMode.fromStorage(mode.name), mode);
    }
  });

  test('8h preserves the interval and avoids sleep when possible', () {
    final result = suggestDailyInterval(
        intervalMinutes: 480, wakeMinute: 360, sleepMinute: 1380)!;
    expect(result.minutes, [360, 840, 1320]);
    expect(result.duringSleep, 0);
    expect((result.minutes.first + 1440) - result.minutes.last, 480);
  });

  test('6h never compresses the interval to avoid sleep', () {
    final result = suggestDailyInterval(
        intervalMinutes: 360, wakeMinute: 420, sleepMinute: 1320)!;
    expect(result.duringSleep, 1);
    for (var i = 0; i < result.minutes.length; i++) {
      final next = result.minutes[(i + 1) % result.minutes.length];
      expect((next - result.minutes[i]) % 1440, 360);
    }
  });

  test('rejects intervals that cannot repeat exactly every day', () {
    expect(
        suggestDailyInterval(
            intervalMinutes: 300, wakeMinute: 360, sleepMinute: 1380),
        isNull);
  });

  test('supports awake intervals spanning midnight', () {
    final result = suggestDailyInterval(
        intervalMinutes: 720, wakeMinute: 1080, sleepMinute: 480)!;
    expect(result.duringSleep, 0);
  });
}
