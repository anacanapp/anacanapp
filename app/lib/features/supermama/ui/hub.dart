// Ported from: src/components/supermama/Hub.tsx
//
// The partner page: intro and contacts, banner, courses, services, schedule with booking and waitlist, my bookings,
// the team and ask-an-expert. Each section follows its own flag.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart' as launcher;

import '../../../core/auth/auth_providers.dart' show authUserProvider;
import '../../../core/i18n/date_utils.dart' show formatDatePattern;
import '../../../design/design.dart';
import '../../../domain/js_compat.dart' show DomainClock;
import '../../../state/user_store.dart';
import '../../settings/ui/settings_ui.dart' show px;
import '../data/api.dart';
import '../data/purchase.dart' show formatAzn;
import '../data/stage.dart' show stageNote;
import '../supermama_providers.dart';
import 'sm_ui.dart';
import 'supermama_tool.dart';

/// Opens `tel:` / WhatsApp links (overridable in tests).
final supermamaUrlLauncherProvider = Provider<Future<void> Function(Uri uri)>(
  (ref) => (uri) async {
    try {
      await launcher.launchUrl(uri, mode: launcher.LaunchMode.externalApplication);
    } catch (_) {}
  },
);

/// `toLocaleDateString` / `toLocaleTimeString` stand-in: the app's date-fns-compatible formatter, digits on failure.
String smDate(DateTime date, String pattern, String language) {
  try {
    return formatDatePattern(date, pattern, language: language);
  } catch (_) {
    String two(int v) => v.toString().padLeft(2, '0');
    return pattern == 'HH:mm' ? '${two(date.hour)}:${two(date.minute)}' : '${date.day}.${two(date.month)}';
  }
}

/// The profile phone as React shows it (`+<digits>`), or empty.
String smProfilePhone(String? phone) => phone == null || phone.isEmpty ? '' : '+${phone.replaceFirst(RegExp(r'^\+'), '')}';

class SupermamaHub extends StatelessWidget {
  const SupermamaHub({super.key});

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final flags = sm.flags;
    final banner = sm.catalog.banner;
    final courses = flags.courses ? sm.catalog.courses : const <SmCourse>[];
    return SmWrap(children: [
      if (courses.isNotEmpty) _CourseHero(course: courses.first),
      if (banner != null)
        SmBox(
          small: true,
          onTap: banner.target == 'course' && banner.courseId != null ? () => sm.go(SmCourseView(banner.courseId!)) : null,
          child: Row(children: [
            if (banner.imageUrl != null) ...[SmPhoto(smImage(null, banner.imageUrl), width: 64, height: 64, radius: 14), const SizedBox(width: 12)],
            Expanded(
              child: SmCol(gap: 2, children: [
                Text(banner.title, style: px(15, weight: FontWeight.w700, color: context.a.ink, height: 1.3)),
                if (banner.subtitle.isNotEmpty) SmSmall(banner.subtitle),
              ]),
            ),
          ]),
        ),
      if (courses.length > 1) ...[
        SmSec(t('courses')),
        for (final c in courses.skip(1)) SmCourseRow(course: c, onOpen: () => sm.go(SmCourseView(c.id))),
      ],
      if ((flags.services || flags.requests) && sm.catalog.services.isNotEmpty) const _Services(),
      if (flags.booking) const _Schedule(),
      if (flags.booking) const _MyActivity(),
      if (sm.catalog.experts.isNotEmpty) const _Experts(),
      if (flags.askExpert)
        SmBtn(key: const ValueKey('sm-ask-cta'), label: t('ask'), icon: AIcons.circleHelp, kind: SmBtnKind.ghost, block: true, onTap: () => sm.go(const SmAskView())),
      const _Studio(),
    ]);
  }
}

/// Concept `.hero`: course cover, "for your stage" line, title, price with the discount tag and "View course".
class _CourseHero extends ConsumerWidget {
  const _CourseHero({required this.course});
  final SmCourse course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final store = ref.watch(userStoreProvider);
    final note = stageNote(
      lifeStage: store.lifeStage,
      dueDate: store.dueDate,
      babyBirthDate: store.babyBirthDate,
      now: DomainClock.now(),
      stageWeek: t('stage_week'),
      stageBaby: t('stage_baby'),
    );
    final compare = course.compareAt;
    final hasCompare = compare != null && compare > course.price;
    final percent = hasCompare ? ((1 - course.price / compare) * 100).round() : 0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: a.cardShadow,
        gradient: dark
            ? LinearGradient(colors: [a.surface, a.surfaceSoft])
            : const LinearGradient(
                begin: Alignment(-0.5, -1),
                end: Alignment(0.5, 1),
                colors: [Color(0xFFFFFFFF), Color(0xFFFFE6E6), Color(0xFFF9C4C7)],
                stops: [0, 0.55, 1],
              ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 170, child: SmPhoto(smImage(course.coverKey, course.coverUrl))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: Text(
                  note != null ? smCapitalize(t('hero_for', {'note': note})) : t('courses'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: px(12.5, weight: FontWeight.w700, color: a.coralText, height: 1.3),
                ),
              ),
              GestureDetector(
                key: const ValueKey('sm-my-courses'),
                behavior: HitTestBehavior.opaque,
                onTap: () => sm.go(const SmMyCoursesView()),
                child: Text(t('my_courses'), style: px(12.5, weight: FontWeight.w700, color: a.inkSoft, height: 1.3)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(course.title, style: px(21, weight: FontWeight.w800, color: a.ink, height: 1.2)),
            const SizedBox(height: 10),
            if (course.owned)
              SmMessage(t('owned'), ok: true)
            else
              SmBigPrice(
                price: formatAzn(course.price, sm.language),
                compareAt: hasCompare ? formatAzn(compare, sm.language) : null,
                tag: percent > 0 ? '−$percent%' : null,
              ),
            const SizedBox(height: 14),
            SmBtn(
              key: ValueKey('sm-course-row-${course.id}'),
              label: course.owned ? t('continue_course') : t('see_course'),
              size: 60,
              block: true,
              onTap: () => sm.go(SmCourseView(course.id)),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Upper-cases the first letter (`hamiləliyin 24-cü həftəsi üçün` → `Hamiləliyin …`), dotted İ for az/tr.
String smCapitalize(String s) {
  if (s.isEmpty) return s;
  final first = s.characters.first;
  final upper = first == 'i' ? 'İ' : first.toUpperCase();
  return upper + s.substring(first.length);
}

/// Concept studio card: group photo, address, the phone button and "Request".
class _Studio extends ConsumerWidget {
  const _Studio();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final p = sm.catalog.partner;
    final open = ref.read(supermamaUrlLauncherProvider);
    String digits(String v) => v.replaceAll(RegExp(r'[^\d+]'), '');
    final phone = p?.phone;
    final whatsapp = p?.whatsapp;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: a.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 150, child: SmPhoto(smImage(null))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: SmCol(gap: 4, children: [
            Text(t('studio_title'), style: px(15, weight: FontWeight.w700, color: a.ink, height: 1.3)),
            if (p?.address != null && p!.address!.isNotEmpty)
              Text(p.address!, style: px(13, color: a.inkSoft, height: 1.4)),
            SmSmall(t('intro')),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 8, children: [
              if (phone != null)
                SmBtn(label: phone, icon: AIcons.phone, size: 40, onTap: () => unawaited(open(Uri.parse('tel:${digits(phone)}')))),
              if (whatsapp != null)
                SmBtn(
                  label: t('pref_whatsapp'),
                  icon: AIcons.messageCircle,
                  size: 40,
                  kind: SmBtnKind.ghost,
                  onTap: () => unawaited(open(Uri.parse('https://wa.me/${digits(whatsapp).replaceFirst('+', '')}'))),
                ),
              if (sm.flags.requests)
                SmBtn(key: const ValueKey('sm-request-cta'), label: t('request_cta'), size: 40, kind: SmBtnKind.ghost, onTap: () => sm.go(const SmRequestView())),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Services extends StatelessWidget {
  const _Services();
  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final canRequest = sm.flags.requests;
    final a = context.a;
    final services = sm.catalog.services;
    final rows = <Widget>[];
    for (var i = 0; i < services.length; i += 2) {
      Widget cell(SmService s) => Expanded(
            child: GestureDetector(
              key: ValueKey('sm-service-${s.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: canRequest ? () => sm.go(SmRequestView(s.id)) : null,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(24), boxShadow: a.cardShadow),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(height: 96, child: SmPhoto(smImage(s.imageKey, s.imageUrl))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: px(13, weight: FontWeight.w700, color: a.ink, height: 1.25)),
                  ),
                ]),
              ),
            ),
          );
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          cell(services[i]),
          const SizedBox(width: 12),
          if (i + 1 < services.length) cell(services[i + 1]) else const Expanded(child: SizedBox.shrink()),
        ]),
      ));
    }
    return SmCol(gap: 12, children: [SmSec(sm.t('services')), ...rows]);
  }
}

/// `CourseRow`: cover, title, lesson counts and the price from the server (or "You own this course").
class SmCourseRow extends StatelessWidget {
  const SmCourseRow({super.key, required this.course, required this.onOpen});
  final SmCourse course;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final lessons = t('lessons', {'n': course.lessons}) + (course.freeLessons > 0 ? ' · ${t('free_lessons', {'n': course.freeLessons})}' : '');
    final compare = course.compareAt;
    return SmBox(
      key: ValueKey('sm-course-row-${course.id}'),
      small: true,
      onTap: onOpen,
      child: Row(children: [
        SmPhoto(smImage(course.coverKey, course.coverUrl), width: 76, height: 56, radius: 14),
        const SizedBox(width: 12),
        Expanded(
          child: SmCol(gap: 3, children: [
            Text(course.title, style: px(14, weight: FontWeight.w700, color: a.ink, height: 1.25)),
            SmSmall(lessons),
            if (course.owned)
              SmMessage(t('owned'), ok: true)
            else
              SmBigPrice(
                size: 16,
                price: formatAzn(course.price, sm.language),
                compareAt: compare != null && compare > course.price ? formatAzn(compare, sm.language) : null,
              ),
          ]),
        ),
        const SizedBox(width: 8),
        AIcon(AIcons.circlePlay, size: 22, color: a.coral),
      ]),
    );
  }
}

/// The server sends the coming classes (supermama_schedule_v1, 14 days); the hub shows the nearest three.
List<SmClass> smNearest(List<SmClass> classes, [int n = 3]) =>
    ([...classes]..sort((x, y) => x.startsAt.compareTo(y.startsAt))).take(n).toList();

class _Schedule extends ConsumerWidget {
  const _Schedule();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final schedule = ref.watch(supermamaScheduleQuery);
    final classes = smNearest(schedule.data ?? const <SmClass>[]);
    return SmCol(gap: 12, children: [
      SmSec(sm.t('week_studio'), link: sm.t('calendar_link'), linkKey: const ValueKey('sm-calendar-link'), onLink: () => sm.go(const SmCalendarView())),
      if (schedule.isError) SmMessage(sm.t('loading_error'), ok: false),
      if (!schedule.isLoading && !schedule.isPending && !schedule.isError && classes.isEmpty) SmSmall(sm.t('no_classes')),
      for (final c in classes) SmClassCard(key: ValueKey('sm-class-${c.id}'), item: c),
    ]);
  }
}

/// Whether the booking form may be sent: explicit consent, a name and a phone.
bool smCanBook({required bool consent, required String name, required String phone, bool busy = false}) =>
    !busy && consent && name.trim().isNotEmpty && phone.trim().isNotEmpty;

/// `ClassCard`: a class with its places, the person's booking (cancel) or the booking / waitlist form.
class SmClassCard extends ConsumerStatefulWidget {
  const SmClassCard({super.key, required this.item, this.showDate = true});
  final SmClass item;

  /// The hub lists several days, so the date goes in the detail line; the calendar shows one day.
  final bool showDate;
  @override
  ConsumerState<SmClassCard> createState() => _SmClassCardState();
}

class _SmClassCardState extends ConsumerState<SmClassCard> {
  bool _open = false;
  late final TextEditingController _name = TextEditingController(text: ref.read(userStoreProvider).name ?? '');
  late final TextEditingController _phone = TextEditingController(text: smProfilePhone(ref.read(authUserProvider)?.phone));
  bool _consent = false;
  bool _busy = false;
  ({bool ok, String text})? _message;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _refresh() {
    invalidateSupermama(ref, const ['supermama', 'schedule']);
    invalidateSupermama(ref, const ['supermama', 'activity']);
  }

  Future<void> _book(SmText t) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await ref.read(supermamaApiProvider).book(widget.item.id, _name.text.trim(), _phone.text.trim());
      if (!mounted) return;
      setState(() {
        _message = (ok: true, text: result.status == 'waitlist' ? t('waitlist_done') : t('book_done'));
        _open = false;
      });
      _refresh();
    } catch (error) {
      if (mounted) setState(() => _message = (ok: false, text: t.error(error)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cancel(SmText t) async {
    final booking = widget.item.myBooking;
    if (booking == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(supermamaApiProvider).cancelBooking(booking.id);
      _refresh();
    } catch (error) {
      if (mounted) setState(() => _message = (ok: false, text: t.error(error)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final item = widget.item;
    final start = item.startsAt.toLocal();
    final where = item.location == 'online' ? t('online') : t('studio');
    final detail = [
      if (widget.showDate) smDate(start, 'd MMM', sm.language),
      if (item.expert != null && item.expert!.isNotEmpty) item.expert!,
      where,
    ].join(' · ');
    final mine = item.myBooking;
    final full = item.free <= 0;
    final group = item.capacity > 1;
    final taken = item.capacity > 0 ? ((item.capacity - item.free) / item.capacity).clamp(0.0, 1.0) : 1.0;
    final status = group ? (full ? t('full') : t('seats_left', {'n': item.free})) : (full ? t('busy') : t('private_session'));
    final Widget action;
    if (mine != null) {
      action = SmBtn(
        key: const ValueKey('sm-booked'),
        label: mine.status == 'booked' ? t('booked') : t('waitlisted'),
        kind: SmBtnKind.soft,
        size: 40,
        onTap: () => setState(() => _open = !_open),
      );
    } else {
      action = SmBtn(
        key: const ValueKey('sm-book-open'),
        label: full ? t('waitlist_btn') : t('book'),
        kind: full ? SmBtnKind.ghost : SmBtnKind.solid,
        size: 40,
        onTap: () => setState(() => _open = !_open),
      );
    }
    return SmBox(
      small: true,
      child: SmCol(gap: 12, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(width: 54, child: Text(smDate(start, 'HH:mm', sm.language), style: px(16, weight: FontWeight.w800, color: a.ink, height: 1.2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(item.title, style: px(14, weight: FontWeight.w700, color: a.ink, height: 1.25)),
              Text(detail, style: px(12, color: a.onBgFaint, height: 1.4)),
              if (group) ...[
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 5,
                    child: Stack(children: [
                      Positioned.fill(child: ColoredBox(color: a.surfaceSoft)),
                      FractionallySizedBox(widthFactor: taken, child: ColoredBox(color: a.coral)),
                    ]),
                  ),
                ),
                const SizedBox(height: 3),
              ],
              Text(status, style: px(12, color: a.onBgFaint, height: 1.4)),
            ]),
          ),
          const SizedBox(width: 12),
          action,
        ]),
        if (_open && mine != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SmBtn(key: const ValueKey('sm-cancel'), label: t('cancel'), kind: SmBtnKind.ghost, size: 40, onTap: _busy ? null : () => unawaited(_cancel(t))),
          )
        else if (_open)
          SmCol(gap: 10, children: [
            SmField(label: t('name'), child: SmInput(fieldKey: const ValueKey('sm-book-name'), controller: _name, maxLength: 80, onChanged: (_) => setState(() {}))),
            SmField(
              label: t('phone'),
              child: SmInput(
                fieldKey: const ValueKey('sm-book-phone'),
                controller: _phone,
                maxLength: 24,
                keyboardType: TextInputType.phone,
                placeholder: t('phone_hint'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SmCheck(boxKey: const ValueKey('sm-book-consent'), value: _consent, onChanged: (v) => setState(() => _consent = v), label: t('consent_contact')),
            SmBtn(
              key: const ValueKey('sm-book-confirm'),
              label: t('book_confirm'),
              block: true,
              onTap: smCanBook(consent: _consent, name: _name.text, phone: _phone.text, busy: _busy) ? () => unawaited(_book(t)) : null,
            ),
          ]),
        if (_message != null) SmMessage(_message!.text, ok: _message!.ok),
      ]),
    );
  }
}

class _MyActivity extends ConsumerWidget {
  const _MyActivity();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final a = context.a;
    final bookings = ref.watch(supermamaActivityQuery).data ?? const <SmBookingRow>[];
    if (bookings.isEmpty) return const SizedBox.shrink();
    return SmCol(gap: 12, children: [
      SmSec(sm.t('my_activity')),
      SmBox(
        small: true,
        child: SmCol(gap: 10, children: [
          for (final b in bookings)
            Row(children: [
              Expanded(child: Text('${b.title} · ${smDate(b.startsAt.toLocal(), 'd MMM, HH:mm', sm.language)}', style: px(14, color: a.ink, height: 1.4))),
              const SizedBox(width: 10),
              SmPill(b.status == 'booked' ? sm.t('booked') : sm.t('waitlisted'), bg: a.green1, fg: a.greenInk),
            ]),
        ]),
      ),
    ]);
  }
}

/// Concept `.rail` of `.ex`: round photos with names; a tap opens "ask an expert" when that section is on.
class _Experts extends StatelessWidget {
  const _Experts();
  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final a = context.a;
    final canAsk = sm.flags.askExpert;
    return SmCol(gap: 12, children: [
      SmSec(sm.t('experts')),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in sm.catalog.experts)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: GestureDetector(
                key: ValueKey('sm-expert-${e.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: canAsk && e.answersQuestions ? () => sm.go(const SmAskView()) : null,
                child: SizedBox(
                  width: 86,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SmAvatar(name: e.name, photoUrl: e.photoUrl),
                    const SizedBox(height: 6),
                    Text(e.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: px(12, weight: FontWeight.w600, color: a.ink, height: 1.25)),
                    if (e.role.isNotEmpty)
                      Text(e.role, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: px(11, color: a.onBgFaint, height: 1.3)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }
}
