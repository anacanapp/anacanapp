// Ported from: src/lib/analytics/activity.ts (activityDay, recordActivityDay), the server side in
//              supabase/migrations/20261212120000_user_activity_days.sql
//
// Daily activity marker for retention. On app open / resume the signed-in user inserts one row (user_id, day) into
// public.user_activity_days. The day is set by the database (Asia/Baku calendar day, the admin reports' day
// boundary), the insert ignores an existing row, and RLS only allows the caller's own id for today. No other data
// is sent: no device, version, location or event properties. This is first-party product operation data and does
// not depend on the optional analytics / attribution consent, which only governs the event-level analytics.
//
// Never throws and never blocks: retention data must not break the app.
import 'dart:async';

/// LocalStore key prefix (the WebView localStorage key of activity.ts, so a 52 → 60 upgrade keeps the marker).
const String kActivityDayStoragePrefix = 'anacan_activity_day_v1:';

/// Asia/Baku is UTC+4 all year (no DST since 2016).
const Duration _bakuOffset = Duration(hours: 4);

/// The Asia/Baku calendar day (YYYY-MM-DD) the server will record for [now].
String activityDay([DateTime? now]) {
  final baku = (now ?? DateTime.now()).toUtc().add(_bakuOffset);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${baku.year.toString().padLeft(4, '0')}-${two(baku.month)}-${two(baku.day)}';
}

/// `supabase.from('user_activity_days').upsert({user_id}, {onConflict: 'user_id,day', ignoreDuplicates: true})`.
/// Completes when the row exists; throws on failure.
typedef ActivityDayWriter = Future<void> Function(String userId);

/// Once-per-day bookkeeping (module state of activity.ts plus its localStorage marker).
class ActivityDayRecorder {
  ActivityDayRecorder({required this.write, required this.readMarker, required this.writeMarker, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final ActivityDayWriter write;
  final String? Function(String key) readMarker;
  final void Function(String key, String value) writeMarker;
  final DateTime Function() _now;
  final Map<String, String> _recorded = {};
  final Map<String, Future<bool>> _inFlight = {};

  String? _stored(String userId) {
    try {
      return readMarker(kActivityDayStoragePrefix + userId);
    } catch (_) {
      return null;
    }
  }

  void _remember(String userId, String day) {
    _recorded[userId] = day;
    try {
      writeMarker(kActivityDayStoragePrefix + userId, day);
    } catch (_) {}
  }

  /// Records today's activity row once per user per day. True when a row was written (or already existed
  /// server-side), false when skipped or failed. Safe to call on every open / resume.
  Future<bool> record(String? userId, [DateTime? now]) {
    if (userId == null || userId.isEmpty) return Future.value(false);
    final day = activityDay(now ?? _now());
    if (_recorded[userId] == day || _stored(userId) == day) {
      _recorded[userId] = day;
      return Future.value(false);
    }
    final key = '$userId|$day';
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final run = () async {
      try {
        await write(userId);
        _remember(userId, day);
        return true;
      } catch (_) {
        return false;
      } finally {
        _inFlight.remove(key);
      }
    }();
    _inFlight[key] = run;
    return run;
  }
}
