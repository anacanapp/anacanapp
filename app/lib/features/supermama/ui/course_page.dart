// Ported from: src/components/supermama/CoursePage.tsx
//
// Course page: lessons, free preview, purchase and playback. Access is always decided by the server
// (supermama_course_v1 `playable`, supermama-video for the signed URL, supermama-pay for the store confirmation).
// Prices come from the server answer; nothing is priced here.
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
            SupermamaPurchase(key: const ValueKey('sm-purchase'), course: c),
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

/// `Purchase`: native store purchase when the course's store product is configured, else "not available on this
/// device yet" (the React native rule). The amount shown is the server's course price.
class SupermamaPurchase extends ConsumerStatefulWidget {
  const SupermamaPurchase({super.key, required this.course});
  final SmCourse course;
  @override
  ConsumerState<SupermamaPurchase> createState() => _SupermamaPurchaseState();
}

class _SupermamaPurchaseState extends ConsumerState<SupermamaPurchase> {
  bool _busy = false;
  ({bool ok, String text})? _message;

  Future<void> _buy(SmText t, SupermamaStore store) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final outcome = await buyWithStore(
      api: ref.read(supermamaApiProvider),
      courseId: widget.course.id,
      platform: store.platform,
      nativeStore: store.nativeStore,
      buy: store.buy,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (outcome) {
        'granted' => (ok: true, text: t('purchase_done')),
        'pending' => (ok: true, text: t('purchase_pending')),
        'failed' => (ok: false, text: t('purchase_failed')),
        _ => null,
      };
    });
    if (outcome == 'granted') invalidateSupermama(ref);
  }

  @override
  Widget build(BuildContext context) {
    final t = SmScope.of(context).t;
    final store = ref.watch(supermamaStoreProvider);
    final course = widget.course;
    final channel = purchaseChannel(course.id, store.platform, store.nativeStore);
    if (channel == 'none') return SmSmall(t('purchase_unavailable'));
    final price = course.price;
    final compare = course.compareAt;
    return SmCol(children: [
      SmPrice(price: formatAzn(price, t.language), compareAt: compare != null && compare > price ? formatAzn(compare, t.language) : null),
      SmButton(
        key: const ValueKey('sm-buy'),
        label: price == 0 ? t('buy_free') : t('buy', {'price': formatAzn(price, t.language)}),
        block: true,
        onTap: _busy ? null : () => unawaited(_buy(t, store)),
      ),
      if (_message != null) SmMessage(_message!.text, ok: _message!.ok),
    ]);
  }
}
