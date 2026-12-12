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
import '../../../state/user_store.dart';
import '../../settings/ui/settings_ui.dart' show cssUpper, px;
import '../data/api.dart';
import '../data/purchase.dart' show formatAzn;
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
    return SmWrap(children: [
      SmCard(
        child: SmCol(children: [
          Row(children: [
            Container(
              width: 64,
              height: 54,
              padding: const EdgeInsets.all(4),
              // `.sm-logo { background: #fff }`: the logo artwork needs a white plate in both themes.
              decoration: BoxDecoration(color: const Color(0xFFFFFFFF), borderRadius: BorderRadius.circular(16)),
              child: Image.asset(kSmLogo, fit: BoxFit.contain, semanticLabel: t('tool_name')),
            ),
            const SizedBox(width: 12),
            Expanded(child: SmCol(gap: 4, children: [SmBadge(t('partner'), language: sm.language), SmSmall(t('intro'))])),
          ]),
          if (flags.requests)
            SmButton(key: const ValueKey('sm-request-cta'), label: t('request_cta'), icon: AIcons.send, block: true, onTap: () => sm.go(const SmRequestView())),
          const _Contacts(),
        ]),
      ),
      if (banner != null)
        SmCard(
          onTap: banner.target == 'course' && banner.courseId != null ? () => sm.go(SmCourseView(banner.courseId!)) : null,
          child: Row(children: [
            if (banner.imageUrl != null) ...[SmPhoto(smImage(null, banner.imageUrl), width: 72, height: 72, radius: 18), const SizedBox(width: 12)],
            Expanded(
              child: SmCol(gap: 2, children: [
                Text(banner.title, style: px(15, weight: FontWeight.w700, color: context.a.ink, height: 1.3)),
                if (banner.subtitle.isNotEmpty) SmSmall(banner.subtitle),
              ]),
            ),
          ]),
        ),
      if (flags.courses) const _Courses(),
      if ((flags.services || flags.requests) && sm.catalog.services.isNotEmpty) const _Services(),
      if (flags.booking) const _Schedule(),
      if (flags.booking) const _MyActivity(),
      if (sm.catalog.experts.isNotEmpty) const _Experts(),
      if (flags.askExpert)
        SmButton(key: const ValueKey('sm-ask-cta'), label: t('ask'), icon: AIcons.circleHelp, soft: true, block: true, onTap: () => sm.go(const SmAskView())),
    ]);
  }
}

class _Contacts extends ConsumerWidget {
  const _Contacts();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final p = sm.catalog.partner;
    if (p == null || (p.phone == null && p.whatsapp == null)) return const SizedBox.shrink();
    String digits(String v) => v.replaceAll(RegExp(r'[^\d+]'), '');
    final open = ref.read(supermamaUrlLauncherProvider);
    return Wrap(spacing: 10, runSpacing: 8, children: [
      if (p.phone != null) SmButton(label: p.phone!, icon: AIcons.phone, soft: true, small: true, onTap: () => unawaited(open(Uri.parse('tel:${digits(p.phone!)}')))),
      if (p.whatsapp != null)
        SmButton(
          label: sm.t('pref_whatsapp'),
          soft: true,
          small: true,
          onTap: () => unawaited(open(Uri.parse('https://wa.me/${digits(p.whatsapp!).replaceFirst('+', '')}'))),
        ),
    ]);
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
            child: Opacity(
              opacity: canRequest ? 1 : 0.9,
              child: SmCard(
                key: ValueKey('sm-service-${s.id}'),
                padding: EdgeInsets.zero,
                onTap: canRequest ? () => sm.go(SmRequestView(s.id)) : null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(a.radiusLg),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                    SmPhoto(smImage(s.imageKey, s.imageUrl), aspectRatio: 4 / 3),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      child: Text(s.title, style: px(13, weight: FontWeight.w700, color: a.ink, height: 1.25)),
                    ),
                  ]),
                ),
              ),
            ),
          );
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        cell(services[i]),
        const SizedBox(width: 10),
        if (i + 1 < services.length) cell(services[i + 1]) else const Expanded(child: SizedBox.shrink()),
      ]));
    }
    return SmCol(children: [SmH2(sm.t('services')), SmCol(gap: 10, children: rows)]);
  }
}

class _Courses extends StatelessWidget {
  const _Courses();
  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final courses = sm.catalog.courses;
    if (courses.isEmpty) return const SizedBox.shrink();
    return SmCol(children: [
      Row(children: [
        Expanded(child: SmH2(sm.t('courses'))),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SmButton(label: sm.t('my_courses'), icon: AIcons.bookOpen, soft: true, small: true, onTap: () => sm.go(const SmMyCoursesView())),
        ),
      ]),
      for (final c in courses) SmCourseRow(course: c, onOpen: () => sm.go(SmCourseView(c.id))),
    ]);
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
    return SmCard(
      key: ValueKey('sm-course-row-${course.id}'),
      onTap: onOpen,
      child: Row(children: [
        SmPhoto(smImage(course.coverKey, course.coverUrl), width: 72, height: 72, radius: 18),
        const SizedBox(width: 12),
        Expanded(
          child: SmCol(gap: 3, children: [
            Text(course.title, style: px(14.5, weight: FontWeight.w700, color: a.ink, height: 1.3)),
            SmSmall(lessons),
            if (course.owned)
              SmMessage(t('owned'), ok: true)
            else
              SmPrice(
                size: 16,
                price: formatAzn(course.price, sm.language),
                compareAt: compare != null && compare > course.price ? formatAzn(compare, sm.language) : null,
              ),
          ]),
        ),
        const SizedBox(width: 8),
        AIcon(AIcons.circlePlay, size: 22, color: a.ink),
      ]),
    );
  }
}

class _Schedule extends ConsumerWidget {
  const _Schedule();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final schedule = ref.watch(supermamaScheduleQuery);
    final classes = schedule.data ?? const <SmClass>[];
    return SmCol(children: [
      SmH2(sm.t('schedule'), icon: AIcons.calendarDays),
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
  const SmClassCard({super.key, required this.item});
  final SmClass item;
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
    final start = item.startsAt;
    final info = '${smDate(start, 'HH:mm', sm.language)} · ${t('minutes', {'n': item.durationMin})} · '
        '${item.location == 'online' ? t('online') : t('studio')}${item.expert != null ? ' · ${item.expert}' : ''}';
    final mine = item.myBooking;
    return SmCard(
      child: SmCol(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: a.surfaceSoft, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text(smDate(start, 'd', sm.language), style: px(18, weight: FontWeight.w800, color: a.ink, height: 1.1)),
              Text(cssUpper(smDate(start, 'MMM', sm.language), sm.language), style: px(11, weight: FontWeight.w700, color: a.inkSoft, height: 1.3)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SmCol(gap: 2, children: [
              Text(item.title, style: px(14.5, weight: FontWeight.w700, color: a.ink, height: 1.3)),
              SmSmall(info),
              SmSmall(item.free > 0 ? t('free_places', {'n': item.free}) : t('full')),
            ]),
          ),
        ]),
        if (mine != null)
          Row(children: [
            Expanded(child: SmMessage(mine.status == 'booked' ? t('booked') : t('waitlisted'), ok: true)),
            SmButton(key: const ValueKey('sm-cancel'), label: t('cancel'), soft: true, small: true, onTap: _busy ? null : () => unawaited(_cancel(t))),
          ])
        else if (!_open)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SmButton(
              key: const ValueKey('sm-book-open'),
              label: item.free > 0 ? t('book') : t('waitlist_join'),
              small: true,
              onTap: () => setState(() => _open = true),
            ),
          )
        else
          SmCol(children: [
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
            SmButton(
              key: const ValueKey('sm-book-confirm'),
              label: t('book_confirm'),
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
    final bookings = ref.watch(supermamaActivityQuery).data ?? const <SmBookingRow>[];
    if (bookings.isEmpty) return const SizedBox.shrink();
    return SmCol(children: [
      SmH2(sm.t('my_activity')),
      SmCard(
        child: SmCol(children: [
          for (final b in bookings)
            Row(children: [
              Expanded(child: SmP('${b.title} · ${smDate(b.startsAt, 'd MMM, HH:mm', sm.language)}')),
              const SizedBox(width: 10),
              SmSmall(b.status == 'booked' ? sm.t('booked') : sm.t('waitlisted')),
            ]),
        ]),
      ),
    ]);
  }
}

class _Experts extends StatelessWidget {
  const _Experts();
  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final a = context.a;
    return SmCol(children: [
      SmH2(sm.t('experts')),
      for (final e in sm.catalog.experts)
        SmCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (e.photoUrl != null && e.photoUrl!.startsWith('https://'))
              SmPhoto(NetworkImage(e.photoUrl!), width: 52, height: 52, radius: 26)
            else
              Container(width: 52, height: 52, decoration: BoxDecoration(color: a.surfaceSoft, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: SmCol(gap: 2, children: [
                Text(e.name, style: px(14.5, weight: FontWeight.w700, color: a.ink, height: 1.3)),
                if (e.role.isNotEmpty) SmSmall(e.role),
                if (e.bio.isNotEmpty) SmSmall(e.bio),
              ]),
            ),
          ]),
        ),
    ]);
  }
}
