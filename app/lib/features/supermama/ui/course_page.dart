// Ported from: src/components/supermama/CoursePage.tsx, src/components/supermama/SupermamaPaymentReturn.tsx (the
//              order status check after the checkout)
//
// Course page: lessons, free preview, purchase and playback. Access is always decided by the server
// (supermama_course_v1 `playable`, supermama-video for the signed URL, supermama-pay for the Epoint order and its
// status). Prices come from the server answer; nothing is priced here. Courses are paid only by Epoint card checkout,
// opened in the system browser; when the app comes back to the foreground (or on "check payment") the page asks the
// server whether the order is paid.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show px;
import '../data/api.dart';
import '../data/purchase.dart';
import '../supermama_providers.dart';
import 'lesson_player.dart';
import 'sm_ui.dart';
import 'supermama_tool.dart';

class SupermamaCoursePage extends ConsumerStatefulWidget {
  const SupermamaCoursePage({super.key, required this.courseId});
  final String courseId;
  @override
  ConsumerState<SupermamaCoursePage> createState() => _SupermamaCoursePageState();
}

class _SupermamaCoursePageState extends ConsumerState<SupermamaCoursePage> {
  SmLesson? _playing;

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final args = (id: widget.courseId, language: sm.language);
    final query = ref.watch(supermamaCourseQuery(args));
    if (query.isPending) {
      return const SmCard(child: SizedBox(height: 160));
    }
    final detail = query.data;
    if (query.isError || detail == null) return SmCard(child: SmMessage(t.error(query.error), ok: false));
    final c = detail.course;
    final lessons = detail.lessons;
    SmLesson? nextOf(SmLesson lesson) {
      final i = lessons.indexWhere((l) => l.id == lesson.id);
      return lessons.skip(i + 1).where((l) => l.playable).firstOrNull;
    }

    final playing = _playing;
    final firstPlayable = lessons.where((l) => l.playable).firstOrNull;
    final hasFree = lessons.any((l) => l.freePreview) || c.freeLessons > 0;
    final cover = smImage(c.coverKey, c.coverUrl);
    final done = lessons.where((l) => l.progress?.completed ?? false).length;
    final lessonCount = c.lessons > 0 ? c.lessons : lessons.length;
    final totalSec = c.durationSec > 0 ? c.durationSec : lessons.fold<int>(0, (sum, l) => sum + (l.durationSec ?? 0));
    final minutes = (totalSec / 60).round();
    return SmWrap(children: [
      if (playing != null)
        SupermamaLessonPlayer(
          key: ValueKey('sm-player-${playing.id}'),
          lesson: playing,
          next: nextOf(playing),
          onNext: (l) => setState(() => _playing = l),
          onProgress: () => ref.read(supermamaCourseQuery(args).notifier).refetch(),
        )
      else
        _Player(
          cover: cover,
          caption: !c.owned && hasFree ? t('preview_free') : null,
          onTap: firstPlayable == null ? null : () => setState(() => _playing = firstPlayable),
        ),
      SmCol(gap: 6, children: [
        Text(c.title, style: px(20, weight: FontWeight.w800, color: a.ink, ls: -0.01, height: 1.25)),
        if (detail.expertName != null)
          Text('${detail.expertName}${detail.expertRole != null ? ' · ${detail.expertRole}' : ''}', style: px(13, color: a.inkSoft, height: 1.4)),
        if (c.medicalReviewer != null)
          Row(children: [
            AIcon(AIcons.shieldCheck, size: 13, color: a.inkSoft),
            const SizedBox(width: 4),
            Expanded(child: Text(t('reviewed_by', {'name': c.medicalReviewer}), style: px(13, color: a.inkSoft, height: 1.4))),
          ]),
      ]),
      Row(children: [
        Expanded(child: _Stat(value: '$lessonCount', label: t('stat_lessons'), bg: a.blue1, fg: a.blueInk)),
        const SizedBox(width: 10),
        Expanded(child: _Stat(value: '$minutes', label: t('stat_minutes'), bg: a.pink1, fg: a.coralText)),
        const SizedBox(width: 10),
        Expanded(
          child: c.owned
              ? _Stat(value: '$done/${lessons.length}', label: t('stat_watched'), bg: a.yellow1, fg: a.yellowInk)
              : _Stat(value: '∞', label: t('stat_access'), bg: a.yellow1, fg: a.yellowInk),
        ),
      ]),
      if (c.body.isNotEmpty) SmBox(small: true, child: SmP(c.body)),
      if (c.owned)
        SmBox(
          small: true,
          child: Row(children: [
            AIcon(AIcons.circleCheck, size: 18, color: a.greenInk),
            const SizedBox(width: 8),
            Expanded(child: Text(t('owned'), style: px(14, weight: FontWeight.w700, color: a.greenInk, height: 1.35))),
          ]),
        )
      else if (detail.purchase)
        SupermamaPurchase(key: const ValueKey('sm-purchase'), course: c, promoCodes: detail.promoCodes),
      SmBox(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < lessons.length; i++)
            _LessonRow(
              key: ValueKey('sm-lesson-${lessons[i].id}'),
              index: i + 1,
              cover: cover,
              lesson: lessons[i],
              owned: c.owned,
              last: i == lessons.length - 1,
              onTap: lessons[i].playable ? () => setState(() => _playing = lessons[i]) : null,
            ),
        ]),
      ),
      SmWarn(t('course_health_note')),
    ]);
  }
}

/// `.player`: dark cover with a white play circle and the free-preview caption.
class _Player extends StatelessWidget {
  const _Player({required this.cover, this.caption, this.onTap});
  final ImageProvider? cover;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        key: const ValueKey('sm-course-player'),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            height: 220,
            color: const Color(0xFF000000),
            child: Stack(fit: StackFit.expand, children: [
              if (cover != null) Opacity(opacity: 0.9, child: Image(image: cover!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())),
              if (onTap != null)
                Center(
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: const BoxDecoration(color: Color(0xFFFFFFFF), shape: BoxShape.circle),
                    child: Center(child: Padding(padding: const EdgeInsets.only(left: 3), child: AIcon(AIcons.play, size: 28, color: a.coral))),
                  ),
                ),
              if (caption != null)
                Positioned(
                  left: 16,
                  bottom: 14,
                  right: 16,
                  child: Text(caption!, style: px(13, weight: FontWeight.w700, color: const Color(0xFFFFFFFF), height: 1.3)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// `.stats` tile: a big number over a short label, on a soft colour.
class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.bg, required this.fg});
  final String value;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(value, maxLines: 1, style: px(24, weight: FontWeight.w700, color: a.ink, height: 1.15)),
        const SizedBox(height: 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: px(12.5, weight: FontWeight.w600, color: fg, height: 1.3)),
      ]),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({super.key, required this.index, required this.cover, required this.lesson, required this.owned, required this.last, this.onTap});
  final int index;
  final ImageProvider? cover;
  final SmLesson lesson;
  final bool owned;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = SmScope.of(context).t;
    final a = context.a;
    final playable = lesson.playable;
    final completed = lesson.progress?.completed ?? false;
    final secs = lesson.durationSec ?? 0;
    final parts = [
      if (secs > 0) t('minutes', {'n': (secs / 60).ceil()}),
      if (lesson.freePreview && !owned) t('free_preview'),
      if (completed) t('completed'),
      if (!playable) t('locked'),
    ];
    final (Color circle, Color ink, AIconData icon) = completed
        ? (a.green1, a.greenInk, AIcons.check)
        : playable
            ? (a.coral, a.onCoral, AIcons.play)
            : (a.surfaceSoft, a.onBgFaint, AIcons.lock);
    return Semantics(
      button: true,
      enabled: playable,
      label: playable ? null : t('locked'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: a.line))),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 76,
                height: 56,
                child: cover == null
                    ? ColoredBox(color: a.pink1)
                    : Image(image: cover!, fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: a.pink1)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('$index. ${lesson.title}', maxLines: 2, overflow: TextOverflow.ellipsis, style: px(14, weight: FontWeight.w600, color: a.ink, height: 1.35)),
                if (parts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(parts.join(' · '), style: px(12, color: a.onBgFaint, height: 1.35)),
                ],
              ]),
            ),
            const SizedBox(width: 10),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: circle, shape: BoxShape.circle),
              child: Center(child: AIcon(icon, size: 14, color: ink)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// `Purchase`: Epoint card checkout when the server says it can start, else "not available on this device yet". The
/// amount shown is the server's course price, or the server quote once a promo code was applied (only when the
/// course's `promo_codes` flag is on).
class SupermamaPurchase extends ConsumerStatefulWidget {
  const SupermamaPurchase({super.key, required this.course, this.promoCodes = false});
  final SmCourse course;
  final bool promoCodes;
  @override
  ConsumerState<SupermamaPurchase> createState() => _SupermamaPurchaseState();
}

class _SupermamaPurchaseState extends ConsumerState<SupermamaPurchase> {
  final _promo = TextEditingController();
  late bool _showPromo;
  SmQuote? _quote;
  bool _busy = false;
  bool _checking = false;
  ({bool ok, String text})? _message;
  late final AppLifecycleListener _lifecycle;

  String get _courseId => widget.course.id;
  String? get _pendingOrder => ref.read(supermamaPendingOrdersProvider)[_courseId];

  @override
  void initState() {
    super.initState();
    // A QR code from the partner's promo screen opens /tool/supermama?promo=CODE: the field starts filled in.
    _promo.text = ref.read(supermamaPendingPromoProvider) ?? '';
    _showPromo = _promo.text.isNotEmpty;
    // Back from the browser checkout: ask the server about the pending order.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (_pendingOrder != null) unawaited(_checkPayment());
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _promo.dispose();
    super.dispose();
  }

  void _setMessage(bool ok, String text) => setState(() => _message = (ok: ok, text: text));

  Future<void> _applyPromo(SmText t) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final q = await ref.read(supermamaApiProvider).quote(_courseId, _promo.text.trim());
      if (!mounted) return;
      _quote = q;
      final error = q.promoError;
      if (error != null) {
        _setMessage(false, t.maybe('promo_err_$error') ?? t('err_generic'));
      } else {
        _setMessage(true, t('promo_ok', {'discount': formatAzn(q.discount, t.language)}));
      }
    } catch (e) {
      if (mounted) _setMessage(false, t.error(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _buy(SmText t) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final quote = _quote;
    final code = quote != null && quote.promoError == null ? quote.promoCode : null;
    final result = await startEpointCheckout(ref.read(supermamaApiProvider), _courseId, code, t.language);
    if (!mounted) return;
    switch (result.kind) {
      case 'free':
        ref.read(supermamaPendingPromoProvider.notifier).set(null);
        _setMessage(true, t('purchase_done'));
        invalidateSupermama(ref);
      case 'redirect':
        ref.read(supermamaPendingPromoProvider.notifier).set(null);
        ref.read(supermamaPendingOrdersProvider.notifier).put(_courseId, result.orderId!);
        _setMessage(true, t('paying'));
        final opened = await ref.read(supermamaCheckoutOpenerProvider)(result.url!);
        if (!mounted) return;
        if (!opened) {
          ref.read(supermamaPendingOrdersProvider.notifier).remove(_courseId);
          _setMessage(false, t('purchase_failed'));
        }
      default:
        _setMessage(false, t(smCheckoutErrorKey(result.code!, (key) => t.maybe(key) != null)));
    }
    setState(() => _busy = false);
  }

  /// The payment return page's check: `paid` → unlocked; failed → try again; otherwise "not confirmed yet".
  Future<void> _checkPayment() async {
    final orderId = _pendingOrder;
    if (orderId == null || _checking) return;
    final t = ref.read(smTextProvider);
    setState(() {
      _checking = true;
      _message = (ok: true, text: t('pay_title'));
    });
    final outcome = await pollOrderStatus(ref.read(supermamaApiProvider), orderId, waits: ref.read(supermamaPayPollWaitsProvider));
    if (!mounted) return;
    if (outcome != 'pending') ref.read(supermamaPendingOrdersProvider.notifier).remove(_courseId);
    setState(() {
      _checking = false;
      _message = switch (outcome) {
        'paid' => (ok: true, text: t('pay_ok')),
        'failed' => (ok: false, text: t('purchase_failed')),
        _ => (ok: true, text: t('pay_wait')),
      };
    });
    if (outcome == 'paid') invalidateSupermama(ref);
  }

  void _onPromoChanged(String value) {
    final upper = value.toUpperCase();
    if (upper != value) _promo.value = _promo.value.copyWith(text: upper);
    setState(() => _quote = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = SmScope.of(context).t;
    ref.listen(supermamaPendingPromoProvider, (_, code) {
      if (code == null || code.isEmpty) return;
      _promo.text = code;
      setState(() {
        _showPromo = true;
        _quote = null;
      });
    });
    final ready = ref.watch(supermamaEpointReadyQuery);
    if (ready.isPending) return const SizedBox.shrink();
    final channel = purchaseChannel(epointReady: ready.data == true);
    if (channel == 'none') return SmSmall(t('purchase_unavailable'));
    final pending = ref.watch(supermamaPendingOrdersProvider.select((m) => m[_courseId]));
    final course = widget.course;
    final quote = _quote;
    final price = quote != null && quote.promoError == null ? quote.amount : course.price;
    final compare = course.compareAt;
    final busy = _busy || _checking;
    final off = compare != null && compare > price ? compare : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(color: context.a.surface, borderRadius: BorderRadius.circular(28), boxShadow: context.a.cardShadow),
      child: SmCol(gap: 10, children: [
        SmBigPrice(
          price: formatAzn(price, t.language),
          compareAt: off == null ? null : formatAzn(off, t.language),
          tag: off == null ? null : t('sale'),
          size: 22,
          tagRight: true,
        ),
        SmBtn(
          key: const ValueKey('sm-buy'),
          label: price == 0 ? t('buy_free') : t('buy', {'price': formatAzn(price, t.language)}),
          size: 60,
          block: true,
          onTap: busy ? null : () => unawaited(_buy(t)),
        ),
        if (widget.promoCodes)
          if (_showPromo)
            Row(children: [
              Expanded(
                child: SmInput(
                  fieldKey: const ValueKey('sm-promo-input'),
                  controller: _promo,
                  maxLength: 32,
                  placeholder: t('promo_placeholder'),
                  onChanged: _onPromoChanged,
                ),
              ),
              const SizedBox(width: 8),
              SmBtn(
                key: const ValueKey('sm-promo-apply'),
                label: t('promo_apply'),
                kind: SmBtnKind.soft,
                size: 40,
                onTap: busy || _promo.text.trim().length < 3 ? null : () => unawaited(_applyPromo(t)),
              ),
            ])
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SmBtn(key: const ValueKey('sm-promo-toggle'), label: t('promo_toggle'), kind: SmBtnKind.soft, size: 40, onTap: () => setState(() => _showPromo = true)),
            ),
        if (pending != null)
          SmBtn(
            key: const ValueKey('sm-pay-check'),
            label: t('pay_check'),
            kind: SmBtnKind.ghost,
            block: true,
            onTap: busy ? null : () => unawaited(_checkPayment()),
          ),
        if (_message != null) SmMessage(_message!.text, ok: _message!.ok),
      ]),
    );
  }
}
