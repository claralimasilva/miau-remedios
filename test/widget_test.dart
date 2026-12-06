import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';

void main() {
  group('medicationAlarmId', () {
    test('is stable for the same medication and time', () {
      expect(medicationAlarmId(12, '08:30'), medicationAlarmId(12, '08:30'));
    });

    test('differs for different medication/time combinations', () {
      expect(medicationAlarmId(12, '08:30'), isNot(medicationAlarmId(12, '20:30')));
      expect(medicationAlarmId(12, '08:30'), isNot(medicationAlarmId(13, '08:30')));
    });

    test('returns a positive Android notification id', () {
      final id = medicationAlarmId(12, '08:30');
      expect(id, greaterThan(0));
      expect(id, lessThanOrEqualTo(0x7fffffff));
    });
  });

  test('formatTimeOfDay zero-pads hour and minute', () {
    expect(formatTimeOfDay(const TimeOfDay(hour: 7, minute: 5)), '07:05');
  });
}
