import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../data/repo.dart';
import 'brief.dart';
import 'dates.dart';

/// Rova's reminders as on-device scheduled notifications: they fire without
/// a server and without internet. Rebuilt from the data after every change.
class Notifier {
  Notifier._();
  static final instance = Notifier._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'rova_reminders',
      'Rova xatırlatmaları',
      channelDescription: 'Görüşlər, ödənişlər, səhər brifi və günün yekunu',
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(''),
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBanner: true, presentList: true),
  );

  Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Baku'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// Asks the OS for permission; returns whether notifications are allowed.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission() ??
        false;
  }

  Future<void> showNow(String title, String body) async {
    if (!supported) return;
    await init();
    await _plugin.show(id: 9, title: title, body: body, notificationDetails: _details);
  }

  /// Plans the next reminders (iOS keeps at most 64 pending; we use up to 60).
  List<PlannedNotification> plan(AppState s, DateTime now) {
    final p = s.profile;
    final out = <PlannedNotification>[];
    final horizon = now.add(const Duration(days: 10));
    DateTime at(DateTime day, String hhmm) => DateTime(day.year, day.month, day.day, minutesOf(hhmm) ~/ 60, minutesOf(hhmm) % 60);

    for (var i = 0; i < 3; i++) {
      final day = dayOnly(now).add(Duration(days: i));
      final brief = at(day, p.briefTime);
      if (brief.isAfter(now)) {
        final count = eventsOn(s, day).length;
        out.add(PlannedNotification(100 + i, brief, 'Rova · səhər brifi',
            '${greeting(brief)}, ${p.address}. ${count == 0 ? 'Bu gün təqvim boşdur.' : 'Bu gün $count hadisə var. Brifə baxın.'}'));
      }
      final recap = at(day, p.recapTime);
      if (recap.isAfter(now)) {
        out.add(PlannedNotification(110 + i, recap, 'Rova · günün yekunu', '${p.address}, günün yekunu hazırdır. Sabaha baxaq?'));
      }
    }

    var n = 0;
    final events = s.list('events').where((e) => e['status'] != 'cancelled').toList()
      ..sort((a, b) => str(a['start']).compareTo(str(b['start'])));
    for (final e in events) {
      final start = parseLocal(str(e['start']));
      if (start == null || !start.isAfter(now) || start.isAfter(horizon)) continue;
      final lead = e['kind'] == 'work' ? 30 : 15;
      final when = start.subtract(Duration(minutes: lead));
      if (!when.isAfter(now)) continue;
      final where = str(e['location']).isEmpty ? '' : ' · ${str(e['location'])}';
      out.add(PlannedNotification(1000 + n++, when, str(e['title']),
          '${p.address}, $lead dəqiqə sonra ${str(e['title'])} başlayır (${hm(start)})$where.'));
      if (n >= 30) break;
    }

    final currency = p.currency;
    var b = 0;
    for (final kind in ['bills', 'subs']) {
      for (final x in s.list(kind).where((x) => x['active'] != false)) {
        final d = numOf(x['day']).round();
        if (d < 1) continue;
        for (final month in [now.month, now.month + 1]) {
          final due = DateTime(now.year, month, d.clamp(1, DateTime(now.year, month + 1, 0).day));
          final remind = at(due.subtract(const Duration(days: 1)), '10:00');
          if (remind.isAfter(now) && remind.isBefore(horizon)) {
            final label = kind == 'subs' ? 'abunəliyi yenilənir' : 'ödənişi var';
            out.add(PlannedNotification(5000 + b++, remind, 'Sabah ödəniş',
                'Sabah ${str(x['name'])} $label: ${money(numOf(x['amount']), currency)}.${x['used'] == false ? ' İstifadə etmirsiniz, ləğv edək?' : ''}'));
          }
        }
      }
    }

    var k = 0;
    for (final person in s.list('people')) {
      final bd = str(person['birthday']);
      if (bd.length != 5) continue;
      final m = int.tryParse(bd.substring(0, 2)) ?? 0, d = int.tryParse(bd.substring(3)) ?? 0;
      if (m < 1 || d < 1) continue;
      for (final year in [now.year, now.year + 1]) {
        final day = DateTime(year, m, d);
        final eve = at(day.subtract(const Duration(days: 1)), '19:00');
        if (eve.isAfter(now) && eve.isBefore(horizon)) {
          out.add(PlannedNotification(7000 + k++, eve, 'Sabah ad günü',
              'Sabah ${str(person['name'])} üçün ad günüdür. Təbrik qaralaması hazırlayım?'));
        }
      }
    }

    out.sort((a, b) => a.when.compareTo(b.when));
    return out.take(60).toList();
  }

  Future<void> reschedule(AppState s) async {
    if (!supported) return;
    await init();
    await _plugin.cancelAllPendingNotifications();
    if (s.mode != AppMode.local && s.mode != AppMode.cloud) return;
    if (!s.profile.onboarded) return;
    for (final x in plan(s, DateTime.now())) {
      try {
        await _plugin.zonedSchedule(
          id: x.id,
          scheduledDate: tz.TZDateTime.from(x.when, tz.local),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: x.title,
          body: x.body,
        );
      } catch (e) {
        debugPrint('schedule failed: $e');
      }
    }
  }
}

class PlannedNotification {
  PlannedNotification(this.id, this.when, this.title, this.body);
  final int id;
  final DateTime when;
  final String title;
  final String body;
}
