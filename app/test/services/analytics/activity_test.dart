// Ported from: src/lib/analytics/activity.test.ts, the app_opened gap of src/components/ActivitySession.tsx
import 'dart:async';

import 'package:anacan/services/analytics/activity.dart';
import 'package:anacan/services/analytics/activity_session.dart';
import 'package:flutter_test/flutter_test.dart';

class Harness {
  final Map<String, String> markers = {};
  final List<String> writes = [];
  final List<Object?> failures = [];
  Completer<void>? gate;

  ActivityDayRecorder recorder() => ActivityDayRecorder(
        write: (userId) async {
          writes.add(userId);
          await gate?.future;
          if (failures.isNotEmpty) {
            final failure = failures.removeAt(0);
            if (failure != null) throw failure;
          }
        },
        readMarker: (key) => markers[key],
        writeMarker: (key, value) => markers[key] = value,
      );
}

void main() {
  test('uses the Asia/Baku calendar day (UTC+4)', () {
    expect(activityDay(DateTime.utc(2026, 12, 12, 19, 59, 59)), '2026-12-12');
    expect(activityDay(DateTime.utc(2026, 12, 12, 20)), '2026-12-13');
    expect(activityDay(DateTime.utc(2026, 1, 1, 0)), '2026-01-01');
  });

  test('writes only the user id and remembers the day in the localStorage key', () async {
    final h = Harness();
    expect(await h.recorder().record('user-1', DateTime.utc(2026, 12, 12, 10)), isTrue);
    expect(h.writes, ['user-1']);
    expect(h.markers, {'anacan_activity_day_v1:user-1': '2026-12-12'});
  });

  test('writes once per user per day, and again on the next day', () async {
    final h = Harness();
    final day = DateTime.utc(2026, 12, 12, 10);
    var recorder = h.recorder();
    await recorder.record('user-1', day);
    await recorder.record('user-1', DateTime.utc(2026, 12, 12, 18));
    expect(h.writes, hasLength(1));
    recorder = h.recorder(); // a new launch: remembered through the stored marker
    expect(await recorder.record('user-1', day), isFalse);
    expect(h.writes, hasLength(1));
    await recorder.record('user-1', DateTime.utc(2026, 12, 13, 10));
    await recorder.record('user-2', day);
    expect(h.writes, ['user-1', 'user-1', 'user-2']);
  });

  test('shares one request between concurrent calls', () async {
    final h = Harness()..gate = Completer<void>();
    final recorder = h.recorder();
    final now = DateTime.utc(2026, 12, 12, 10);
    final a = recorder.record('user-1', now), b = recorder.record('user-1', now);
    h.gate!.complete();
    expect(await Future.wait([a, b]), [true, true]);
    expect(h.writes, hasLength(1));
  });

  test('fails silently and retries later when the write fails', () async {
    final h = Harness()..failures.addAll([StateError('offline'), Exception('network')]);
    final recorder = h.recorder();
    final now = DateTime.utc(2026, 12, 12, 10);
    expect(await recorder.record('user-1', now), isFalse);
    expect(await recorder.record('user-1', now), isFalse);
    expect(h.markers, isEmpty);
    expect(await recorder.record('user-1', now), isTrue);
    expect(h.writes, hasLength(3));
  });

  test('does nothing without a signed-in user', () async {
    final h = Harness();
    expect(await h.recorder().record(null), isFalse);
    expect(await h.recorder().record(''), isFalse);
    expect(h.writes, isEmpty);
  });

  test('a broken marker store never blocks the write', () async {
    final writes = <String>[];
    final recorder = ActivityDayRecorder(
      write: (id) async => writes.add(id),
      readMarker: (_) => throw StateError('storage'),
      writeMarker: (_, _) => throw StateError('storage'),
    );
    expect(await recorder.record('user-1', DateTime.utc(2026, 12, 12)), isTrue);
    expect(await recorder.record('user-1', DateTime.utc(2026, 12, 12, 1)), isFalse);
    expect(writes, ['user-1']);
  });

  test('app_opened: every launch, a resume only after 30 minutes', () {
    var now = DateTime.utc(2026, 12, 12, 10);
    final gate = AppOpenGate(now: () => now);
    expect(gate.shouldLog('launch'), isTrue);
    now = now.add(const Duration(minutes: 29));
    expect(gate.shouldLog('resume'), isFalse);
    now = now.add(const Duration(minutes: 1));
    expect(gate.shouldLog('resume'), isTrue);
    expect(gate.shouldLog('launch'), isTrue);
  });
}
