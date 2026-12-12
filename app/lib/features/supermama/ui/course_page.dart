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
import '../data/lesson_session.dart' show smMmss;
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
    final meta = t('lessons', {'n': c.lessons}) + (c.durationSec > 0 ? ' · ${smMmss(c.durationSec)}' : '');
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
        SmPhoto(smImage(c.coverKey, c.coverUrl), aspectRatio: 16 / 9, radius: a.radiusLg),
      SmCard(
        child: SmCol(children: [
          Text(c.title, style: px(18, weight: FontWeight.w700, color: a.ink, height: 1.3)),
          if (c.body.isNotEmpty) SmP(c.body),
          if (detail.expertName != null) SmSmall('${detail.expertName}${detail.expertRole != null ? ' · ${detail.expertRole}' : ''}'),
          if (c.medicalReviewer != null)
            Row(children: [
              AIcon(AIcons.shieldCheck, size: 13, color: a.inkSoft),
              const SizedBox(width: 4),
              Expanded(child: SmSmall(t('reviewed_by', {'name': c.medicalReviewer}))),
            ]),
          SmSmall(meta),
          if (c.owned)
            Row(children: [
              AIcon(AIcons.circleCheck, size: 14, color: a.greenInk),
              const SizedBox(width: 4),
              Expanded(child: SmMessage(t('owned'), ok: true)),
            ])
          else if (detail.purchase)
            SupermamaPurchase(key: const ValueKey('sm-purchase'), course: c, promoCodes: detail.promoCodes),
        ]),
      ),
      SmCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < lessons.length; i++)
            _LessonRow(
              key: ValueKey('sm-lesson-${lessons[i].id}'),
              lesson: lessons[i],
              owned: c.owned,
              last: i == lessons.length - 1,
              onTap: lessons[i].playable ? () => setState(() => _playing = lessons[i]) : null,
            ),
        ]),
      ),
      SmNote(t('course_health_note')),
    ]);
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({super.key, required this.lesson, required this.owned, required this.last, this.onTap});
  final SmLesson lesson;
  final bool owned;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = SmScope.of(context).t;
    final a = context.a;
    final playable = lesson.playable;
    final parts = [
      if (lesson.durationSec != null && lesson.durationSec! > 0) smMmss(lesson.durationSec!),
      if (lesson.freePreview && !owned) t('free_preview'),
      if (lesson.progress?.completed ?? false) t('completed'),
      if (!playable) t('locked'),
    ];
    return Semantics(
      button: true,
      enabled: playable,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: a.line))),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: playable ? a.coral : a.surfaceSoft, shape: BoxShape.circle),
              child: Center(child: AIcon(playable ? AIcons.play : AIcons.lock, size: playable ? 15 : 14, color: playable ? a.onCoral : a.ink)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(lesson.title, style: px(14, weight: FontWeight.w700, color: a.ink, height: 1.35)),
                if (parts.isNotEmpty) SmSmall(parts.join(' · ')),
              ]),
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
    return SmCol(children: [
      SmPrice(price: formatAzn(price, t.language), compareAt: compare != null && compare > price ? formatAzn(compare, t.language) : null),
      SmButton(
        key: const ValueKey('sm-buy'),
        label: price == 0 ? t('buy_free') : t('buy', {'price': formatAzn(price, t.language)}),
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
            SmButton(
              key: const ValueKey('sm-promo-apply'),
              label: t('promo_apply'),
              soft: true,
              small: true,
              onTap: busy || _promo.text.trim().length < 3 ? null : () => unawaited(_applyPromo(t)),
            ),
          ])
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SmButton(key: const ValueKey('sm-promo-toggle'), label: t('promo_toggle'), soft: true, small: true, onTap: () => setState(() => _showPromo = true)),
          ),
      if (pending != null)
        SmButton(
          key: const ValueKey('sm-pay-check'),
          label: t('pay_check'),
          soft: true,
          block: true,
          onTap: busy ? null : () => unawaited(_checkPayment()),
        ),
      if (_message != null) SmMessage(_message!.text, ok: _message!.ok),
    ]);
  }
}
