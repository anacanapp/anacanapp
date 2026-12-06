// Ported from: src/components/baby-chat/BabyChatCard.tsx
//
// Pregnancy dashboard: today's message from the baby (or that it is still on its way).
// Visual: v4 HamileMain "Körpəm · N. həftə" row (lavender card, 40 px chat icon circle, title + one line).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../shell/nav/ids.dart' show ScreenId;
import '../../shell/nav/shell_controller.dart' show shellProvider;
import 'baby_chat_notifications.dart';
import 'use_baby_chat.dart';

class BabyChatCard extends ConsumerStatefulWidget {
  const BabyChatCard({super.key, this.onOpen});

  /// Default: Dashboard `onNavigate('baby-chat')` (Index navigateScreen).
  final VoidCallback? onOpen;

  @override
  ConsumerState<BabyChatCard> createState() => _BabyChatCardState();
}

class _BabyChatCardState extends ConsumerState<BabyChatCard> {
  String? _scheduledFor;

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(babyChatProvider);
    // Keeps the next week of on-device notifications scheduled (never prompts here).
    final key = '${chat.text.language}:${chat.userId}';
    if (_scheduledFor != key) {
      _scheduledFor = key;
      unawaited(scheduleBabyChatNotifications(ref.read(babyChatNotificationPlannerProvider), chat.text, chat.userId).catchError((Object _) {}));
    }
    final u = chat.text.u;
    final unread = chat.unread;
    String? lastBaby;
    for (final m in chat.thread.reversed) {
      if (m.from == 'baby') {
        lastBaby = m.text;
        break;
      }
    }
    // v4 HamileMain "Körpəm · N. həftə" row: the new-message line while unread (blurred text stays private),
    // else the last message from the baby, else the waiting line.
    final line = unread ? u('card_new') : (lastBaby ?? (chat.arrived ? chat.dailyMessage : null) ?? u('card_wait'));
    const titleInk = V4Auto(0xFF3D2780);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        button: true,
        label: unread ? u('card_new') : u('title'),
        child: PressScale(
          scale: 0.99,
          onTap: widget.onOpen ?? () => ref.read(shellProvider.notifier).navigateScreen(ScreenId.babyChat.id),
          child: FadeRiseIn(
            child: Container(
              key: const ValueKey('baby-chat-card'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: const V4Auto(0xFFEFE9FD), borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                SizedBox.square(
                  dimension: 40,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Container(
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: V4.surface, shape: BoxShape.circle),
                      child: const V4Svg(
                        '<path d="M7.9 20A9 9 0 1 0 4 16.1L2 22z"/><path d="M12 15s-3-1.8-3-3.8a1.7 1.7 0 0 1 3-1 1.7 1.7 0 0 1 3 1c0 2-3 3.8-3 3.8z"/>',
                        size: 20,
                        color: V4.lavInk,
                        strokeWidth: 1.8,
                      ),
                    ),
                    if (unread)
                      PositionedDirectional(
                        top: -1,
                        end: -1,
                        child: Container(
                          key: const ValueKey('bc-unread-dot'),
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(color: V4.primary, shape: BoxShape.circle, border: Border.all(color: V4.surface, width: 2)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Text('${u('title')} · ', style: V4.t(14, weight: FontWeight.w600, color: titleInk, height: 1.3)),
                      Flexible(
                        child: Text(
                          u('week').replaceAll('{n}', '${chat.facts.week}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V4.t(14, weight: FontWeight.w600, color: titleInk, height: 1.3),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V4.t(12, weight: unread ? FontWeight.w600 : FontWeight.w400, color: unread ? V4.primaryText : V4.lavDeep, height: 1.35),
                    ),
                  ]),
                ),
                if (unread) ...[
                  const SizedBox(width: 10),
                  Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(16)),
                    child: Text(u('card_cta'), style: V4.t(12, weight: FontWeight.w600, color: V4.onPrimary, height: 1.2)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// framer `initial={{ y: 16, opacity: 0 }} animate={{ y: 0, opacity: 1 }}` (default spring / tween).
class FadeRiseIn extends StatefulWidget {
  const FadeRiseIn({super.key, required this.child, this.dy = 16});
  final Widget child;
  final double dy;

  @override
  State<FadeRiseIn> createState() => _FadeRiseInState();
}

class _FadeRiseInState extends State<FadeRiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (animationsDisabled(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = Curves.easeOut.transform(_c.value);
          return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, widget.dy * (1 - t)), child: child));
        },
        child: widget.child,
      );
}
