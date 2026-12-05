// Ported from: src/components/tools/BabyTracker.tsx
// v4 layout: artboard Gundelik.dc.html ("<Ad>ın günü"); the detailed entry form is QeydElave (baby_log_form.dart).
//
// Feeding / sleep / diaper tracker over the last 90 days of baby_logs (useBabyLogsRange(90)).
// Day view: the current week strip (pick a day), the day's summary (sleep / feeds / diapers), type filter chips,
// the day's timeline with a two-tap delete, the per-section AI insight (today), live breast and sleep timers
// (shared with the home widgets through the timer store) and quick diaper buttons (offline outbox through
// useBabyLogs.addLog). Week view: this week's daily averages against last week, a 7-day chart per metric, and
// the 7/14/30/90-day period totals, trend and daily history. A home-screen widget deeplink
// (`?widget_action=feed|sleep|diaper`) picks the filter (`consumeWidgetAction`).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType;

import '../../../core/auth/auth_providers.dart';
import '../../../core/cache/cache.dart';
import '../../../core/i18n/generated/date_fns_names.g.dart' show kDateFnsNames;
import '../../../core/i18n/language_controller.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/baby/baby_logs_range.dart';
import '../../../domain/js_compat.dart';
import '../../../shell/nav/ids.dart' show ScreenId;
import '../../../shell/nav/shell_controller.dart' show widgetActionStoreProvider, scrollMemoryProvider, shellProvider;
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../../state/timer_store.dart';
import '../../baby/data/baby_repository.dart';
import '../../baby/hooks/baby_services.dart';
import '../../baby/hooks/use_baby_care_actions.dart';
import '../../baby/hooks/use_baby_insight.dart';
import '../../baby/hooks/use_baby_logs.dart';
import '../../baby/hooks/use_children.dart';
import '../../baby/models/baby_rules.dart';
import '../../home_mommy/copy/mommy_copy.dart' show followupText;
import '../../home_mommy/mommy_dashboard.dart' show babyInsightBackendProvider;
import '../../home_mommy/mommy_home_slots.dart' show mommyHomeSlotsProvider;
import '../kit/kit.dart' show SafetyStrip;
import 'achievements.dart';
import 'baby_dates.g.dart';
import 'baby_log_form.dart';
import 'bt_v4.dart';

const String _f = 'baby_tracker.dart';
const List<int> _periods = [7, 14, 30, 90];
const int _diaperHeroAfter = 9;
const List<String> _diaperKinds = ['wet', 'dirty', 'mixed'];

/// The design's Azerbaijani weekday labels, Monday first.
const List<String> _azWeekdays = ['B.e', 'Ç.a', 'Çər', 'C.a', 'Cüm', 'Şən', 'Baz'];

String _dur(num m) => formatMinutes(m, hour: bc('babytracker_hour_short'), minute: bc('babytracker_minute_short'));
String _diaperLabel(String k) => k == 'wet'
    ? bc('babytracker_diaper_wet')
    : k == 'dirty'
    ? bc('babytracker_diaper_dirty')
    : bc('babytracker_diaper_mixed');

/// The v4 wording of a diaper state (Nəm / Çirkli / Qarışıq).
String _diaperWord(String k) => k == 'wet'
    ? trInline(_f, 'Nəm')
    : k == 'dirty'
    ? trInline(_f, 'Çirkli')
    : trInline(_f, 'Qarışıq');
String _ago(DateTime d, DateTime now) {
  final m = minutesBetween(d, now);
  return m < 1 ? bc('babytracker_just_now') : '${_dur(m)} ${bc('babytracker_ago')}';
}

/// "11s 50d" (summary value).
String _hm(num minutes) {
  final t = jsRoundInt(minutes);
  return formatTrInline(_f, '{inline_0}s {inline_1}d', [t ~/ 60, t % 60]);
}

String _oneDecimal(num n) => jsIsInteger(n) ? jsNumberToString(n) : n.toStringAsFixed(1);
double _perDay(num total, int days) => jsRound(total / days * 10) / 10;
String _periodText(String key, int days) => bc(key).replaceFirst('{days}', '$days');
String _n(num v) => jsNumberToString(v);

/// `dayLabel(days)`: 'd.MM' beyond 30 days, the day number beyond 14, else date-fns 'EEEEEE'.
String Function(DateTime d) _dayLabel(int days, String lang) => (d) {
  if (days > 30) return '${d.day}.${d.month.toString().padLeft(2, '0')}';
  if (days > 14) return '${d.day}';
  return (kBabyWeekdayShort[lang] ?? kBabyWeekdayShort['az']!)[d.weekday % 7];
};

/// date-fns `format(d, 'd MMM', { locale: getCurrentDateLocale() })`.
String _dayMonth(DateTime d, String lang) => '${d.day} ${(kBabyMonthShort[lang] ?? kBabyMonthShort['az']!)[d.month - 1]}';

/// Week-strip / header weekday: the design's labels in Azerbaijani, date-fns `EEE` elsewhere.
String _weekday(DateTime d, String lang) {
  if (lang == 'az') return _azWeekdays[d.weekday - 1];
  return (kDateFnsNames[lang] ?? kDateFnsNames['az']!).$5[d.weekday % 7];
}

String _monthLong(DateTime d, String lang) => (kDateFnsNames[lang] ?? kDateFnsNames['az']!).$1[d.month - 1];

/// Azerbaijani dative ending of a clock time as read aloud (12:30 → "a", 12:00 → "yə").
String azClockDative(DateTime t) {
  final n = t.minute != 0 ? t.minute : t.hour;
  if (n == 0) return 'a'; // sıfır
  const units = ['', 'ə', 'yə', 'ə', 'ə', 'ə', 'ya', 'yə', 'ə', 'a']; // bir iki üç dörd beş altı yeddi səkkiz doqquz
  const tens = ['', 'a', 'yə', 'a', 'a', 'yə']; // on iyirmi otuz qırx əlli
  return n % 10 != 0 ? units[n % 10] : tens[n ~/ 10];
}

/// Azerbaijani genitive of a name (Atlas → Atlasın, Aylin → Aylinin, Murad → Muradın, Elnarə → Elnarənin).
String azGenitive(String name) {
  final lower = name.toLowerCase();
  const vowels = 'aıoueəiöü';
  String? last;
  for (var i = lower.length - 1; i >= 0; i--) {
    if (vowels.contains(lower[i])) {
      last = lower[i];
      break;
    }
  }
  final endsVowel = lower.isNotEmpty && vowels.contains(lower[lower.length - 1]);
  final v = switch (last) {
    'a' || 'ı' => 'ı',
    'o' || 'u' => 'u',
    'ö' || 'ü' => 'ü',
    _ => 'i',
  };
  return '$name${endsVowel ? 'n' : ''}${v}n';
}

/// Part of the day under the entry time.
String _partOfDay(DateTime t) {
  final h = t.hour;
  if (h >= 5 && h < 11) return trInline(_f, 'səhər');
  if (h >= 11 && h < 17) return trInline(_f, 'günorta');
  if (h >= 17 && h < 22) return trInline(_f, 'axşam');
  return trInline(_f, 'gecə');
}

String _typeTag(String type) => type == 'sleep'
    ? trInline(_f, 'Yuxu')
    : type == 'feeding'
    ? trInline(_f, 'Qida')
    : trInline(_f, 'Bez');

class BabyTracker extends ConsumerStatefulWidget {
  const BabyTracker({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<BabyTracker> createState() => _BabyTrackerState();
}

class _Entry {
  const _Entry({required this.id, required this.type, required this.time, required this.title, required this.detail});
  final String id;

  /// 'sleep' | 'feeding' | 'diaper'
  final String type;
  final DateTime time;
  final String title;
  final String detail;
}

class _BabyTrackerState extends ConsumerState<BabyTracker> {
  /// 'all' | 'sleep' | 'feeding' | 'diaper'
  late String _filter;
  String _view = 'day';
  String _metric = 'sleep';
  DateTime? _picked;
  int _days = 7;
  String? _armed;
  DateTime _now = DomainClock.now();
  Timer? _minute;
  BabyCareActions? _actions;
  BabyInsightController? _insight;

  @override
  void initState() {
    super.initState();
    // Every tool page starts at the top (ToolPage's central guard).
    ref.read(scrollMemoryProvider).scrollToTop();
    final a = ref.read(widgetActionStoreProvider).consume();
    _filter = a == 'diaper'
        ? 'diaper'
        : a == 'sleep'
        ? 'sleep'
        : a == 'feed'
        ? 'feeding'
        : 'all';
    if (_filter != 'all') _metric = _filter;
    // Minute clock for "x min ago" and day boundaries; the running timers tick on their own.
    _minute = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DomainClock.now());
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    _insight?.dispose();
    super.dispose();
  }

  void _toast({String? title, String? description, bool destructive = false}) {
    if (!mounted) return;
    AToastHost.of(context).show(title: title, description: description, destructive: destructive);
  }

  void _refresh() => unawaited(refreshBabyLogsRange(ref.read(queryClientProvider)));

  BabyCareActions _care(int feedingsToday) {
    final a = _actions ??= ref.read(babyCareActionsFactoryProvider)(toast: _toast, onSaved: _refresh, feedingsToday: feedingsToday);
    if (a.feedingsToday == feedingsToday) return a;
    final next = ref.read(babyCareActionsFactoryProvider)(toast: _toast, onSaved: _refresh, feedingsToday: feedingsToday)..busy = a.busy;
    return _actions = next;
  }

  Future<void> _guard(Future<void> Function() fn) async {
    setState(() {});
    final f = fn();
    setState(() {});
    await f;
    if (mounted) setState(() {});
  }

  Future<void> _addDiaper(String kind, DiaperStats today) => _guard(
    () => _actions!.run(() async {
      unawaited(ref.read(babyCareServicesProvider).hapticLight());
      final hero = today.total >= _diaperHeroAfter;
      final res = await ref.read(babyLogsActionsProvider).addLog(logType: 'diaper', diaperType: kind);
      if (res.error != null) return _actions!.saveError();
      _refresh();
      _toast(title: '${bc('babytracker_diaper_saved')}: ${_diaperLabel(kind)}');
      if (hero) unawaited(ref.read(babyCareServicesProvider).unlockAchievement('diaper_hero', 'mommy'));
    }),
  );

  Future<void> _remove(String id) async {
    final error = await ref.read(babyLogsActionsProvider).deleteLog(id);
    if (error != null) return _actions?.saveError();
    _refresh();
  }

  BabyInsightController _insightController() => _insight ??= BabyInsightController(
    store: ref.read(localStoreProvider),
    repository: ref.read(babyRepositoryProvider),
    peekRemainingDaily: (f) => ref.read(babyCareServicesProvider).peekRemainingDaily(f),
  );

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    final logsView = ref.watch(babyLogsProvider);
    final range = ref.watch(babyLogsRangeQuery(90));
    final logs = range.data ?? const <BabyLogRow>[];
    final children = ref.watch(childrenProvider);
    final selectedChild = children.selectedChild;
    ref.watch(timerStoreProvider);
    final now = _now;
    final todayStart = startOfDayOffset(now);
    var day = _picked ?? todayStart;
    if (day.isAfter(todayStart)) day = todayStart;
    final isToday = dayKey(day) == dayKey(todayStart);

    final today = logsOfDay(logs, now);
    final feedToday = feedingStats(today);
    final sleepToday = sleepStats(today);
    final diaperToday = diaperStats(today);

    final dayLogs = isToday ? today : logsOfDay(logs, day);
    final feedDay = isToday ? feedToday : feedingStats(dayLogs);
    final sleepDay = isToday ? sleepToday : sleepStats(dayLogs);
    final diaperDay = isToday ? diaperToday : diaperStats(dayLogs);

    final care = _care(feedToday.total);
    final busy = care.busy;
    final timers = care.timers;

    // AI analysis of today, one request per section when its button is pressed.
    final age = selectedChild == null ? null : getChildAge(selectedChild);
    final insight = _insightController();
    insight.update(
      selectedChild != null && age != null
          ? BabyInsightStats(
              sleepMinutes: jsRoundInt(sleepToday.totalMinutes),
              sleepCount: sleepToday.sessions.length,
              feedingCount: feedToday.total,
              breastCount: feedToday.left + feedToday.right,
              formulaCount: feedToday.formulaCount,
              formulaMl: feedToday.formulaMl,
              solidCount: feedToday.solidCount,
              diaperCount: diaperToday.total,
              wetCount: diaperToday.wet,
              dirtyCount: diaperToday.dirty,
              mixedCount: diaperToday.mixed,
            )
          : null,
      selectedChild != null && age != null
          ? BabyInsightChild(id: selectedChild.id, ageMonths: age.months, ageDays: age.days, gender: selectedChild.gender)
          : null,
      BabyInsightScope(backend: ref.watch(babyInsightBackendProvider), userId: ref.watch(authUserProvider)?.id, language: language),
    );
    // After the second birthday breastfeeding is no longer offered (a running timer still shows).
    final showBreast = offersBreastfeeding(age?.months) || timers.left != null || timers.right != null;

    // ── This week (Monday first) and the one before, from the daily history of the last 14 days ──
    final history14 = {for (final r in dailyHistory(logs, now, 14)) r.key: r};
    final monday = startOfDayOffset(todayStart, -(todayStart.weekday - 1));
    final week = [for (var i = 0; i < 7; i++) startOfDayOffset(monday, i)];
    HistoryRow? rowOf(DateTime d) => history14[dayKey(d)];
    num metricOf(HistoryRow? r, String m) => r == null
        ? 0
        : m == 'sleep'
        ? r.sleepMinutes
        : m == 'feeding'
        ? r.feedings
        : r.diapers;

    Future<void> openForm([String? category]) {
      final cat = category ?? (_filter == 'all' ? 'feeding' : _filter);
      return showBabyLogForm(
        context,
        category: cat,
        feedType: offersBreastfeeding(age?.months) ? 'breast' : 'bottle',
        showBreast: offersBreastfeeding(age?.months),
        feedingsToday: feedToday.total,
        diapersToday: diaperToday.total,
        onSaved: _refresh,
      );
    }

    // ── Header ──
    final name = (selectedChild?.name ?? '').trim();
    final titleTop = name.isEmpty ? trInline(_f, 'Körpənin') : (language == 'az' ? azGenitive(name) : name);
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 11, 20, 0),
      child: Row(
        children: [
          BtCircle(svg: BtV4.icBack, label: trInline(_f, 'Geri'), bg: BtV4.white80, onTap: widget.onBack),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${_weekday(day, language)}, ${day.day} ${_monthLong(day, language)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V4.t(16, weight: FontWeight.w500, height: 1.26),
            ),
          ),
          const SizedBox(width: 10),
          BtCircle(
            key: const ValueKey('bt-add'),
            svg: BtV4.icPlus,
            label: trInline(_f, 'Qeyd əlavə et'),
            bg: BtV4.dk,
            fg: V4.onPrimary,
            onTap: () => unawaited(openForm()),
          ),
          const SizedBox(width: 10),
          BtCircle(
            key: const ValueKey('bt-report'),
            svg: BtV4.icDoc,
            label: trInline(_f, 'PDF hesabat'),
            onTap: () => ref.read(shellProvider.notifier).openScreenId(ScreenId.doctorReport),
          ),
        ],
      ),
    );

    final title = Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '$titleTop\n'),
                    TextSpan(
                      text: trInline(_f, 'günü'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                style: V4.t(34, weight: FontWeight.w400, height: 1.1, ls: -0.02),
              ),
            ),
          ),
          const SizedBox(width: 8),
          BtViewToggle(
            items: [(id: 'day', label: trInline(_f, 'Gündəlik')), (id: 'week', label: trInline(_f, 'Həftəlik'))],
            selected: _view,
            onChanged: (v) => setState(() => _view = v),
          ),
        ],
      ),
    );

    final strip = Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: BtWeekDay(
                key: ValueKey('bt-day-${dayKey(week[i])}'),
                weekday: _weekday(week[i], language),
                day: week[i].day,
                selected: dayKey(week[i]) == dayKey(day),
                future: week[i].isAfter(todayStart),
                label: _dayMonth(week[i], language),
                onTap: () => setState(() {
                  _picked = week[i];
                  _armed = null;
                }),
              ),
            ),
          ],
        ],
      ),
    );

    Widget body;
    if (_view == 'day') {
      body = _dayView(
        language: language,
        day: day,
        isToday: isToday,
        now: now,
        dayLogs: dayLogs,
        feedDay: feedDay,
        sleepDay: sleepDay,
        diaperDay: diaperDay,
        diaperToday: diaperToday,
        week: week,
        rowOf: rowOf,
        metricOf: metricOf,
        insight: insight,
        timers: timers,
        care: care,
        busy: busy,
        showBreast: showBreast,
        openForm: openForm,
      );
    } else {
      body = _weekView(
        language: language,
        logs: logs,
        now: now,
        todayStart: todayStart,
        day: day,
        week: week,
        rowOf: rowOf,
        metricOf: metricOf,
        showBreast: showBreast,
      );
    }

    return AchievementToasts(
      child: Material(
        type: MaterialType.transparency,
        child: AScope(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                title,
                strip,
                if (logsView.loading && logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      bc('babytracker_loading'),
                      textAlign: TextAlign.center,
                      style: V4.t(12, color: BtV4.soft),
                    ),
                  ),
                body,
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: SafetyStrip(
                    signs: tr('safety_babytracker_signs', 'Zəng edin: yenidoğanda 6+ saat yaş bez yoxdur, yeməkdən imtina, 3 aya qədər 38°C+'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayView({
    required String language,
    required DateTime day,
    required bool isToday,
    required DateTime now,
    required List<BabyLogRow> dayLogs,
    required FeedingStats feedDay,
    required SleepStats sleepDay,
    required DiaperStats diaperDay,
    required DiaperStats diaperToday,
    required List<DateTime> week,
    required HistoryRow? Function(DateTime d) rowOf,
    required num Function(HistoryRow? r, String m) metricOf,
    required BabyInsightController insight,
    required BabyCareTimers timers,
    required BabyCareActions care,
    required bool busy,
    required bool showBreast,
    required Future<void> Function([String? category]) openForm,
  }) {
    // Summary bars: the day's value against the highest day of this week.
    double frac(num v, String m) {
      var max = v;
      for (final d in week) {
        final x = metricOf(rowOf(d), m);
        if (x > max) max = x;
      }
      return max <= 0 ? 0 : v / max;
    }

    final times = bc('babytracker_times');
    final lastFeed = feedDay.last;
    final feedCaption = feedDay.formulaMl != 0
        ? '${_n(feedDay.formulaMl)} ml'
        : lastFeed != null
        ? '${bc('babytracker_last')}: ${timeOfDay(lastFeed.at)}'
        : '—';
    final diaperCaption =
        formatTrInline(_f, '{inline_0} nəm · {inline_1} çirkli', [diaperDay.wet, diaperDay.dirty]) +
        (diaperDay.mixed > 0 ? ' · ${diaperDay.mixed} ${trInline(_f, 'qarışıq')}' : '');

    final summary = BtSummaryCard(
      title: isToday ? trInline(_f, 'Bugünkü xülasə') : formatTrInline(_f, '{inline_0} xülasəsi', [_dayMonth(day, language)]),
      trailing: isToday
          ? (language == 'az'
                ? formatTrInline(_f, '{inline_0}-{inline_1} qədər', [timeOfDay(now), azClockDative(now)])
                : formatTrInline(_f, '{inline_0}-a qədər', [timeOfDay(now)]))
          : trInline(_f, 'Bütün gün'),
      columns: [
        BtSummaryStat(
          label: trInline(_f, 'Yuxu'),
          value: _hm(sleepDay.totalMinutes),
          fraction: frac(sleepDay.totalMinutes, 'sleep'),
          color: const V4Auto(0xFFB9A6F2),
          caption: '${sleepDay.sessions.length} $times',
        ),
        BtSummaryStat(
          label: trInline(_f, 'Qida'),
          value: '${feedDay.total} $times',
          fraction: frac(feedDay.total, 'feeding'),
          color: const V4Auto(0xFFFF8D89),
          caption: feedCaption,
        ),
        BtSummaryStat(
          label: trInline(_f, 'Bez'),
          value: '${diaperDay.total} $times',
          fraction: frac(diaperDay.total, 'diaper'),
          color: const V4Auto(0xFFF7C98B),
          caption: diaperCaption,
        ),
      ],
    );

    // ── Timeline (oldest first) ──
    final entries = <_Entry>[
      for (final l in dayLogs)
        if (l.logType == 'feeding' && feedKind(l.feedType) != null)
          () {
            final kind = feedKind(l.feedType)!, at = jsParseDate(l.startTime)!;
            final notes = (l.notes ?? '').trim();
            if (kind == 'left' || kind == 'right') {
              final end = l.endTime == null || l.endTime!.isEmpty ? null : jsParseDate(l.endTime!);
              final parts = [
                kind == 'left' ? trInline(_f, 'Sol') : trInline(_f, 'Sağ'),
                if (end != null) _dur(minutesBetween(at, end)),
                if (notes.isNotEmpty) notes,
              ];
              return _Entry(id: l.id, type: 'feeding', time: at, title: trInline(_f, 'Ana südü'), detail: parts.join(' · '));
            }
            if (kind == 'formula') {
              final v = mlFromNotes(l.notes);
              return _Entry(
                id: l.id,
                type: 'feeding',
                time: at,
                title: trInline(_f, 'Butulka'),
                detail: notes.isNotEmpty ? notes : (v != null ? '${_n(v)} ml' : ''),
              );
            }
            return _Entry(id: l.id, type: 'feeding', time: at, title: trInline(_f, 'Əlavə qida'), detail: notes);
          }(),
      for (final s in sleepDay.sessions)
        () {
          final notes =
              dayLogs
                  .firstWhere(
                    (l) => l.id == s.id,
                    orElse: () => const BabyLogRow(id: '', logType: '', startTime: ''),
                  )
                  .notes
                  ?.trim() ??
              '';
          final range = '${timeOfDay(s.start)} – ${timeOfDay(s.end)} · ${_hm(s.minutes)}';
          return _Entry(id: s.id, type: 'sleep', time: s.start, title: notes.isNotEmpty ? notes : trInline(_f, 'Yuxu'), detail: range);
        }(),
      for (final l in dayLogs)
        if (l.logType == 'diaper')
          () {
            final k = diaperKind(l.diaperType);
            final notes = (l.notes ?? '').trim();
            final detail = [if (k != null) _diaperWord(k), if (notes.isNotEmpty) notes].join(' · ');
            return _Entry(id: l.id, type: 'diaper', time: jsParseDate(l.startTime)!, title: trInline(_f, 'Bez dəyişmə'), detail: detail);
          }(),
    ]..sort((a, b) => a.time.compareTo(b.time));
    final shown = entries.where((e) => _filter == 'all' || e.type == _filter).toList();

    final filters = Padding(
      padding: const EdgeInsets.only(top: 18),
      child: V4ChipRow(
        children: [
          for (final f in const ['all', 'sleep', 'feeding', 'diaper'])
            BtFilterChip(
              key: ValueKey('bt-filter-$f'),
              label: f == 'all' ? trInline(_f, 'Hamısı') : _typeTag(f),
              selected: _filter == f,
              onTap: () => setState(() {
                _filter = f;
                _armed = null;
                if (f != 'all') _metric = f;
              }),
            ),
        ],
      ),
    );

    Widget entryCard(_Entry e) {
      final (bg, fg) = BtV4.tag[e.type]!;
      final armed = _armed == e.id;
      return BtEntryCard(
        key: ValueKey('bt-entry-${e.id}'),
        time: timeOfDay(e.time),
        part: _partOfDay(e.time),
        title: e.title,
        detail: e.detail,
        onTap: () => setState(() => _armed = armed ? null : e.id),
        trailing: Semantics(
          button: true,
          label: armed ? bc('babytracker_delete_confirm') : bc('babytracker_delete'),
          child: GestureDetector(
            key: ValueKey('bt-del-${e.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (armed) {
                setState(() => _armed = null);
                unawaited(_remove(e.id));
              } else {
                setState(() => _armed = e.id);
              }
            },
            child: armed
                ? BtPill(
                    label: bc('babytracker_delete'),
                    bg: V4.coralTint,
                    fg: V4.primaryText,
                    leading: const AIcon(AIcons.trash2, size: 13, color: V4.primaryText),
                  )
                : BtPill(label: _typeTag(e.type), bg: bg, fg: fg),
          ),
        ),
      );
    }

    final timeline = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: shown.isEmpty
          ? V4Card(
              radius: 24,
              shadow: BtV4.entryShadow,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Text(
                bc('babytracker_empty'),
                textAlign: TextAlign.center,
                style: V4.t(13, color: BtV4.soft2, height: 1.4),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[if (i > 0) const SizedBox(height: 10), entryCard(shown[i])],
              ],
            ),
    );

    // ── Live timers and quick diaper buttons (today only) ──
    final running = timers.left != null || timers.right != null || timers.sleep != null;
    Widget? live;
    if (isToday) {
      final showFeed = (_filter == 'all' || _filter == 'feeding') && showBreast;
      final showSleep = _filter == 'all' || _filter == 'sleep';
      final showDiaper = _filter == 'all' || _filter == 'diaper';
      if (showFeed || showSleep || showDiaper) {
        Widget breast(String side, ActiveTimer? timer) => Expanded(
          child: _LiveTile(
            key: ValueKey('bt-breast-$side'),
            running: timer != null,
            idleBg: V4.coralTint,
            idleFg: V4.deep,
            title: side == 'left' ? bc('babytracker_breast_left') : bc('babytracker_breast_right'),
            sub: timer != null ? null : bc('babytracker_start'),
            since: timer?.startTime,
            prefix: '${bc('babytracker_running')} · ',
            onTap: busy ? null : () => unawaited(_guard(() => care.toggleBreast(side))),
          ),
        );
        live = Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: V4Card(
            radius: 24,
            shadow: BtV4.entryShadow,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(trInline(_f, 'Canlı izləmə'), style: V4.t(14, weight: FontWeight.w600, height: 1.26)),
                if (showFeed) ...[
                  const SizedBox(height: 12),
                  Row(children: [breast('left', timers.left), const SizedBox(width: 10), breast('right', timers.right)]),
                ],
                if (showSleep) ...[
                  const SizedBox(height: 10),
                  _LiveTile(
                    key: const ValueKey('bt-sleep-toggle'),
                    running: timers.sleep != null,
                    idleBg: V4.lavTint,
                    idleFg: V4.lavDeep,
                    title: timers.sleep != null ? bc('babytracker_sleep_stop') : bc('babytracker_sleep_start'),
                    sub: timers.sleep != null ? null : bc('babytracker_sleep_idle'),
                    since: timers.sleep?.startTime,
                    prefix: '${bc('babytracker_sleep_running')} · ',
                    onTap: busy ? null : () => unawaited(_guard(care.toggleSleep)),
                  ),
                ],
                if (showDiaper) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < _diaperKinds.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: BtTap(
                            key: ValueKey('bt-diaper-${_diaperKinds[i]}'),
                            enabled: !busy,
                            onTap: () => unawaited(_addDiaper(_diaperKinds[i], diaperToday)),
                            child: Opacity(
                              opacity: busy ? 0.6 : 1,
                              child: Container(
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: V4.amberTint, borderRadius: BorderRadius.circular(22)),
                                child: Text(
                                  '+ ${_diaperWord(_diaperKinds[i])}',
                                  style: V4.t(13, weight: FontWeight.w600, color: V4.amberDeep, height: 1.2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }
    }

    final aiSections = _filter == 'all' ? const ['sleep', 'feeding', 'diaper'] : [_filter];

    // ── The selected section's details of the day (kept from the previous layout) ──
    final ago = isToday;
    final List<(String, String)> detailRows = switch (_filter) {
      'feeding' => [
        if (showBreast) ...[
          (bc('babytracker_breast_left'), '${feedDay.left} $times'),
          (bc('babytracker_breast_right'), '${feedDay.right} $times'),
          (bc('babytracker_breast_minutes'), _dur(feedDay.breastMinutes)),
        ],
        (bc('babytracker_formula'), '${feedDay.formulaCount} $times${feedDay.formulaMl != 0 ? ' · ${_n(feedDay.formulaMl)} ml' : ''}'),
        (bc('babytracker_solid'), '${feedDay.solidCount} $times'),
        (bc('babytracker_avg_gap'), feedDay.averageGapMinutes != null && feedDay.averageGapMinutes != 0 ? _dur(feedDay.averageGapMinutes!) : '—'),
        (bc('babytracker_last'), lastFeed != null ? '${timeOfDay(lastFeed.at)}${ago ? ' · ${_ago(lastFeed.at, now)}' : ''}' : '—'),
      ],
      'sleep' => [
        (bc('babytracker_total'), _dur(sleepDay.totalMinutes)),
        (bc('babytracker_sessions'), '${sleepDay.sessions.length}'),
        (bc('babytracker_average'), sleepDay.averageMinutes != null && sleepDay.averageMinutes != 0 ? _dur(sleepDay.averageMinutes!) : '—'),
        (bc('babytracker_longest'), sleepDay.longestMinutes != null && sleepDay.longestMinutes != 0 ? _dur(sleepDay.longestMinutes!) : '—'),
        (bc('babytracker_last_wake'), sleepDay.lastEnd != null ? '${timeOfDay(sleepDay.lastEnd!)}${ago ? ' · ${_ago(sleepDay.lastEnd!, now)}' : ''}' : '—'),
      ],
      'diaper' => [
        (bc('babytracker_total'), '${diaperDay.total}'),
        (bc('babytracker_diaper_wet'), '${diaperDay.wet}'),
        (bc('babytracker_diaper_dirty'), '${diaperDay.dirty}'),
        (bc('babytracker_diaper_mixed'), '${diaperDay.mixed}'),
        (bc('babytracker_avg_gap'), diaperDay.averageGapMinutes != null && diaperDay.averageGapMinutes != 0 ? _dur(diaperDay.averageGapMinutes!) : '—'),
        (bc('babytracker_last'), diaperDay.last != null ? '${timeOfDay(diaperDay.last!)}${ago ? ' · ${_ago(diaperDay.last!, now)}' : ''}' : '—'),
      ],
      _ => const [],
    };
    final details = detailRows.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: V4Card(
              radius: 24,
              shadow: BtV4.entryShadow,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(isToday ? bc('babytracker_today') : _dayMonth(day, language), style: V4.t(14, weight: FontWeight.w600, height: 1.26)),
                  const SizedBox(height: 4),
                  BtV4Rows(rows: detailRows),
                ],
              ),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        summary,
        if (running && live != null) live,
        filters,
        BtHeaderRow(
          title: isToday ? trInline(_f, 'Bugünkü qeydlər') : formatTrInline(_f, '{inline_0} qeydləri', [_dayMonth(day, language)]),
          trailing: formatTrInline(_f, '{inline_0} qeyd', [shown.length]),
        ),
        timeline,
        if (isToday) _AiCard(controller: insight, sections: aiSections),
        if (!running && live != null) live,
        ?details,
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: BtPrimaryButton(
            key: const ValueKey('bt-add-detailed'),
            label: trInline(_f, 'Ətraflı qeyd əlavə et'),
            icon: BtV4.icPlus,
            onTap: () => unawaited(openForm()),
          ),
        ),
      ],
    );
  }

  Widget _weekView({
    required String language,
    required List<BabyLogRow> logs,
    required DateTime now,
    required DateTime todayStart,
    required DateTime day,
    required List<DateTime> week,
    required HistoryRow? Function(DateTime d) rowOf,
    required num Function(HistoryRow? r, String m) metricOf,
    required bool showBreast,
  }) {
    // Daily averages of the days of this week so far, against the 7 days of last week.
    final elapsed = week.where((d) => !d.isAfter(todayStart)).length;
    final prevWeek = [for (final d in week) startOfDayOffset(d, -7)];
    double avg(List<DateTime> days, int count, String m) {
      if (count == 0) return 0;
      num sum = 0;
      for (final d in days) {
        sum += metricOf(rowOf(d), m);
      }
      return sum / count;
    }

    final prevHasData = prevWeek.any((d) {
      final r = rowOf(d);
      return r != null && (r.feedings + r.diapers + r.sleepMinutes) > 0;
    });
    String fmt1(double v) => _oneDecimal(jsRound(v * 10) / 10);
    String hours(double minutes) => fmt1(minutes / 60);
    (String, Color) delta(double cur, double prev, {bool hrs = false}) {
      if (!prevHasData) return ('—', BtV4.soft);
      final d = jsRound(((cur - prev) / (hrs ? 60 : 1)) * 10) / 10;
      if (d == 0) return (trInline(_f, 'dəyişməyib'), BtV4.soft);
      final v = fmt1(d.abs().toDouble());
      return d > 0 ? (formatTrInline(_f, '+{inline_0} keçən həftə', [v]), V4.greenInk) : (formatTrInline(_f, '−{inline_0} keçən həftə', [v]), V4.primaryText);
    }

    final cur = {
      for (final m in const ['sleep', 'feeding', 'diaper']) m: avg(week, elapsed, m),
    };
    final prev = {
      for (final m in const ['sleep', 'feeding', 'diaper']) m: avg(prevWeek, 7, m),
    };
    final months = kBabyMonthShort[language] ?? kBabyMonthShort['az']!;
    final rangeText = '${week.first.day} ${months[week.first.month - 1]} – ${week.last.day} ${months[week.last.month - 1]}';
    final ds = delta(cur['sleep']!, prev['sleep']!, hrs: true), df = delta(cur['feeding']!, prev['feeding']!), dd = delta(cur['diaper']!, prev['diaper']!);

    final weekly = BtSummaryCard(
      title: trInline(_f, 'Həftəlik orta'),
      trailing: rangeText,
      columns: [
        BtWeekStat(label: trInline(_f, 'Yuxu'), value: '${hours(cur['sleep']!)} ${bc('babytracker_hour_short')}', delta: ds.$1, deltaColor: ds.$2),
        BtWeekStat(label: trInline(_f, 'Qida'), value: fmt1(cur['feeding']!), delta: df.$1, deltaColor: df.$2),
        BtWeekStat(label: trInline(_f, 'Bez'), value: fmt1(cur['diaper']!), delta: dd.$1, deltaColor: dd.$2),
      ],
    );

    final metrics = Padding(
      padding: const EdgeInsets.only(top: 18),
      child: V4ChipRow(
        children: [
          for (final m in const ['sleep', 'feeding', 'diaper'])
            BtFilterChip(key: ValueKey('bt-metric-$m'), label: _typeTag(m), selected: _metric == m, onTap: () => setState(() => _metric = m)),
        ],
      ),
    );

    final m = _metric;
    String barFmt(num v) => (m == 'sleep' ? fmt1(v / 60) : _n(v)).replaceAll('.', ',');
    final values = [for (final d in week) metricOf(rowOf(d), m)];
    final selIdx = week.indexWhere((d) => dayKey(d) == dayKey(day));
    final chartTitle = m == 'sleep'
        ? trInline(_f, 'Yuxu')
        : m == 'feeding'
        ? trInline(_f, 'Qidalanma')
        : trInline(_f, 'Bez dəyişmə');
    final chartUnit = m == 'sleep' ? trInline(_f, 'saat / gün') : trInline(_f, 'dəfə / gün');
    final chart = Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: V4Card(
        shadow: BtV4.entryShadow,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(chartTitle, style: V4.t(15, weight: FontWeight.w600, height: 1.26)),
                ),
                Text(chartUnit, style: V4.t(12, color: BtV4.soft2, height: 1.26)),
              ],
            ),
            const SizedBox(height: 14),
            BtV4Bars(
              values: values,
              labels: [for (final d in week) _weekday(d, language)],
              format: barFmt,
              colors: [for (var i = 0; i < 7; i++) i == selIdx ? BtV4.dk : (week[i].isAfter(todayStart) ? const V4Auto(0xFFF3E3E4) : const V4Auto(0xFFFF8D89))],
              labelColors: [for (var i = 0; i < 7; i++) i == selIdx ? BtV4.dk : BtV4.soft2],
              semanticLabel: '$chartTitle, $chartUnit',
            ),
          ],
        ),
      ),
    );

    // ── Period history (7 / 14 / 30 / 90 days) ──
    final windowLogs = logsInWindow(logs, now, _days);
    final totalTitle = _periodText('babytracker_period_total', _days);
    final avgLabel = _periodText('babytracker_period_avg', _days);
    final trendTitle = _periodText('babytracker_trend_period', _days);
    final List<(String, String)> rows;
    if (m == 'feeding') {
      final s = feedingStats(windowLogs);
      rows = [
        (bc('babytracker_total'), '${s.total}'),
        if (showBreast) (bc('babytracker_breast_minutes'), _dur(s.breastMinutes)),
        (bc('babytracker_formula'), '${s.formulaCount}${s.formulaMl != 0 ? ' · ${_n(s.formulaMl)} ml' : ''}'),
        (bc('babytracker_solid'), '${s.solidCount}'),
        (avgLabel, '${_oneDecimal(_perDay(s.total, _days))} ${bc('babytracker_per_day')}'),
      ];
    } else if (m == 'sleep') {
      final s = sleepStats(windowLogs);
      rows = [
        (bc('babytracker_total'), _dur(s.totalMinutes)),
        (bc('babytracker_sessions'), '${s.sessions.length}'),
        (bc('babytracker_average'), s.averageMinutes != null && s.averageMinutes != 0 ? _dur(s.averageMinutes!) : '—'),
        (bc('babytracker_longest'), s.longestMinutes != null && s.longestMinutes != 0 ? _dur(s.longestMinutes!) : '—'),
        (avgLabel, '${_dur(s.totalMinutes / _days)} ${bc('babytracker_per_day')}'),
      ];
    } else {
      final s = diaperStats(windowLogs);
      rows = [
        (bc('babytracker_total'), '${s.total}'),
        (bc('babytracker_diaper_wet'), '${s.wet}'),
        (bc('babytracker_diaper_dirty'), '${s.dirty}'),
        (bc('babytracker_diaper_mixed'), '${s.mixed}'),
        (avgLabel, '${_oneDecimal(_perDay(s.total, _days))} ${bc('babytracker_per_day')}'),
      ];
    }
    final trend = trendPoints(logs, m, now, _days);
    final labelOf = _dayLabel(_days, language);
    final history = dailyHistory(logs, now, _days).where((r) => r.feedings + r.diapers + r.sleepMinutes > 0).toList();

    Widget card(String title, Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: V4Card(
        radius: 24,
        shadow: BtV4.entryShadow,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: V4.t(14, weight: FontWeight.w600, height: 1.26)),
            const SizedBox(height: 6),
            child,
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        weekly,
        metrics,
        chart,
        BtHeaderRow(title: trInline(_f, 'Tarixçə'), margin: const EdgeInsets.fromLTRB(20, 22, 20, 0)),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: V4ChipRow(
            children: [
              for (final d in _periods)
                BtFilterChip(
                  key: ValueKey('bt-period-$d'),
                  label: _periodText('babytracker_period_days', d),
                  selected: _days == d,
                  onTap: () => setState(() => _days = d),
                ),
            ],
          ),
        ),
        card(totalTitle, BtV4Rows(rows: rows)),
        card(
          trendTitle,
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: BtV4Bars(
              values: [for (final p in trend) m == 'sleep' ? jsRoundInt(p.minutes) : p.count],
              labels: [for (final p in trend) labelOf(p.day)],
              format: m == 'sleep' ? (v) => fmt1(v / 60).replaceAll('.', ',') : (v) => _n(v),
              colors: [for (var i = 0; i < trend.length; i++) i == trend.length - 1 ? BtV4.dk : const V4Auto(0xFFFF8D89)],
              labelColors: [for (var i = 0; i < trend.length; i++) i == trend.length - 1 ? BtV4.dk : BtV4.soft2],
              semanticLabel: trendTitle,
              height: 130,
              maxHeight: 96,
              gap: trend.length > 10 ? 3 : 8,
              radius: trend.length > 10 ? 4 : 8,
            ),
          ),
        ),
        card(bc('babytracker_history'), _History(rows: history, language: language)),
      ],
    );
  }
}

/// A live timer tile: idle tint, or coral with the running clock.
class _LiveTile extends StatelessWidget {
  const _LiveTile({
    super.key,
    required this.running,
    required this.idleBg,
    required this.idleFg,
    required this.title,
    required this.sub,
    required this.since,
    required this.prefix,
    required this.onTap,
  });
  final bool running;
  final Color idleBg;
  final Color idleFg;
  final String title;
  final String? sub;
  final int? since;
  final String prefix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = running ? V4.onPrimary : idleFg;
    return Semantics(
      toggled: running,
      child: BtTap(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.6 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: running ? BtV4.dk : idleBg, borderRadius: BorderRadius.circular(20), boxShadow: running ? V4.heroShadow : null),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: V4.t(14, weight: FontWeight.w600, color: fg, height: 1.3),
                ),
                const SizedBox(height: 2),
                if (since != null)
                  _Elapsed(
                    since: since!,
                    prefix: prefix,
                    style: V4.t(12, color: fg, height: 1.3),
                  )
                else if (sub != null)
                  Text(
                    sub!,
                    textAlign: TextAlign.center,
                    style: V4.t(12, color: fg, height: 1.3),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The v4 "AI analiz" card over the per-section insights (request, Premium CTA after the daily limit, loading,
/// result with status, refresh when stale / failed).
class _AiCard extends ConsumerWidget {
  const _AiCard({required this.controller, required this.sections});
  final BabyInsightController controller;
  final List<String> sections;

  static const Map<String, (Color, Color, String, String)> _status = {
    'normal': (V4Auto(0xFFE7F4EA), V4Auto(0xFF1F5C32), 'babyai_status_normal', 'Normal'),
    'low': (V4Auto(0xFFFFF0DC), V4Auto(0xFF7A4700), 'babyai_status_low', 'Az'),
    'high': (V4Auto(0xFFFFF0DC), V4Auto(0xFF7A4700), 'babyai_status_high', 'Çox'),
    'watch': (V4Auto(0xFFFFE4E6), V4Auto(0xFFB3261E), 'babyai_status_watch', 'Diqqət'),
  };
  static const List<String> _rank = ['normal', 'low', 'high', 'watch'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final states = {for (final s in sections) s: controller.section(s)};
        String? worst;
        for (final st in states.values) {
          final status = st.insight?.status;
          if (status != null && (worst == null || _rank.indexOf(status) > _rank.indexOf(worst))) worst = status;
        }
        void tap(String section, SectionInsightState api) {
          if (api.limitReached) {
            ref.read(mommyHomeSlotsProvider).showPremiumModal?.call(context, 'baby_insight');
          } else {
            controller.request(section);
          }
        }

        final multi = sections.length > 1;
        final rows = <Widget>[];
        for (final s in sections) {
          final api = states[s]!;
          final data = api.insight;
          final label = multi ? '${_typeTag(s)}: ' : '';
          Widget row;
          if (data != null) {
            row = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (multi)
                          TextSpan(
                            text: label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        TextSpan(text: data.note),
                      ],
                    ),
                    style: V4.t(13, color: BtV4.body, height: 1.5),
                  ),
                ),
                if (api.stale || api.loading || api.error)
                  Semantics(
                    button: true,
                    label: tr('babyai_refresh', 'Yenilə'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: api.loading ? null : () => tap(s, api),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Opacity(
                          opacity: api.loading ? 0.5 : 1,
                          child: const V4Svg(BtV4.icRefresh, size: 16, color: BtV4.soft, strokeWidth: 1.8),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          } else if (api.loading) {
            row = Semantics(
              liveRegion: true,
              child: Text('$label${tr('babyai_loading', 'AI analiz edir...')}', style: V4.t(13, color: BtV4.soft, height: 1.5)),
            );
          } else {
            row = BtTap(
              key: ValueKey('ai-insight-request-$s'),
              onTap: () => tap(s, api),
              child: Row(
                children: [
                  if (api.limitReached) ...[const AIcon(AIcons.crown, size: 14, color: V4Auto(0xFFB8860B)), const SizedBox(width: 6)],
                  Expanded(
                    child: Text(
                      api.limitReached
                          ? tr('babyai_limit_cta', 'Gündəlik pulsuz analiz bitdi — Premium ilə limitsiz')
                          : api.error
                          ? tr('babyai_error_retry', 'AI analiz alınmadı — yenidən cəhd et')
                          : '$label${followupText('ai_$s')}',
                      style: V4.t(13, weight: FontWeight.w600, color: V4.primaryText, height: 1.5),
                    ),
                  ),
                ],
              ),
            );
          }
          rows.add(row);
        }

        final badge = worst == null ? null : _status[worst]!;
        return Container(
          margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: V4.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const V4Auto(0xFFF7C9CB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: V4.linear(135, const [V4Auto(0xFFFF8D89), V4Auto(0xFFFF5A5F)])),
                    child: const V4Svg(BtV4.icSpark, size: 15, color: V4.onPrimary, strokeWidth: 1.8),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(trInline(_f, 'AI analiz'), style: V4.t(14, weight: FontWeight.w600, height: 1.26)),
                  ),
                  if (badge != null) BtPill(label: tr(badge.$3, badge.$4), bg: badge.$1, fg: badge.$2, height: 24),
                ],
              ),
              for (final r in rows) ...[const SizedBox(height: 10), r],
            ],
          ),
        );
      },
    );
  }
}

/// Seconds since a timer started; only this text re-renders every second.
class _Elapsed extends ConsumerStatefulWidget {
  const _Elapsed({required this.since, this.prefix = '', this.style});
  final int since;
  final String prefix;
  final TextStyle? style;
  @override
  ConsumerState<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends ConsumerState<_Elapsed> {
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = ref.read(timerClockProvider)();
    return Text(
      '${widget.prefix}${formatClockSeconds((nowMs - widget.since) / 1000)}',
      style: (widget.style ?? const TextStyle()).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      textAlign: TextAlign.center,
    );
  }
}

/// Daily history table (day, feeds, sleep, diapers), newest first.
class _History extends StatelessWidget {
  const _History({required this.rows, required this.language});
  final List<HistoryRow> rows;
  final String language;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(bc('babytracker_history_empty'), style: V4.t(13, color: BtV4.soft2, height: 1.4)),
      );
    }
    final base = V4.t(12.5, color: BtV4.soft2, height: 1.5).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    Widget row(List<Widget> cells, {bool head = false, bool last = false}) => Container(
      padding: EdgeInsets.only(top: head ? 0 : 9, bottom: 9),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: BtV4.divider)),
      ),
      child: DefaultTextStyle.merge(
        style: head ? base.copyWith(fontWeight: FontWeight.w600) : base,
        child: Row(
          children: [
            Expanded(flex: 13, child: cells[0]),
            const SizedBox(width: 8),
            Expanded(flex: 10, child: cells[1]),
            const SizedBox(width: 8),
            Expanded(flex: 10, child: cells[2]),
            const SizedBox(width: 8),
            Expanded(flex: 7, child: cells[3]),
          ],
        ),
      ),
    );
    return DefaultTextStyle.merge(
      style: base,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row([
            Text(bc('babytracker_day')),
            Text(bc('babytracker_tab_feeding')),
            Text(bc('babytracker_tab_sleep')),
            Text(bc('babytracker_tab_diaper')),
          ], head: true),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    row([
                      Text(
                        _dayMonth(rows[i].day, language),
                        style: const TextStyle(color: V4.ink, fontWeight: FontWeight.w600),
                      ),
                      Text('${rows[i].feedings}${rows[i].formulaMl != 0 ? ' · ${_n(rows[i].formulaMl)} ml' : ''}'),
                      Text(rows[i].sleepMinutes != 0 ? _dur(rows[i].sleepMinutes) : '0'),
                      Text('${rows[i].diapers}'),
                    ], last: i == rows.length - 1),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
