// Ported from: src/components/NotificationsScreen.tsx
//
// Inbox with filters (all / community / system). A row expands in place (and is marked read); community rows get
// a separate "open" action with the exact target from `action_data`; moderation rows open moderation history.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import 'copy/feature_copy.dart';
import 'data/notifications.dart';
import 'ui/settings_ui.dart';

/// `NotificationCommunityTarget`.
class NotificationCommunityTarget {
  const NotificationCommunityTarget({this.postId, this.commentId, this.storyId, this.userId, this.groupId});
  final String? postId;
  final String? commentId;
  final String? storyId;
  final String? userId;
  final String? groupId;

  @override
  bool operator ==(Object other) =>
      other is NotificationCommunityTarget && other.postId == postId && other.commentId == commentId && other.storyId == storyId && other.userId == userId && other.groupId == groupId;
  @override
  int get hashCode => Object.hash(postId, commentId, storyId, userId, groupId);
  @override
  String toString() => 'Target(post: $postId, comment: $commentId, story: $storyId, user: $userId, group: $groupId)';
}

const List<String> kCommunityTypes = <String>[
  'community_like', 'community_comment', 'community_reply', 'comment_like', 'story_like', 'story_reply',
  'community_follow', 'group_message', 'group_invite', 'group_join_request', 'community_moderation',
];

enum NotificationFilter { all, community, system }

/// The exact community target of a notification (`handleNotificationClick`).
NotificationCommunityTarget communityTargetOf(AppNotification n) {
  final d = n.actionData;
  String? s(String k) => d[k] is String ? d[k] as String : null;
  final type = n.actionType ?? n.type;
  if (const ['group_message', 'group_invite', 'group_join_request'].contains(type)) return NotificationCommunityTarget(groupId: s('groupId'));
  if (type == 'community_follow') return NotificationCommunityTarget(userId: s('userId'));
  if (type == 'story_like' || type == 'story_reply') return NotificationCommunityTarget(storyId: s('storyId'));
  return NotificationCommunityTarget(postId: s('postId'), commentId: s('commentId'));
}

/// `formatTime(created_at)`.
String formatNotificationTime(String iso, {DateTime? now}) {
  final date = DateTime.tryParse(iso);
  if (date == null) return '';
  final diff = (now ?? DateTime.now()).difference(date);
  final mins = diff.inMinutes;
  final hours = diff.inHours;
  final days = diff.inDays;
  if (mins < 1) return tr('notificationsscreen_i_ndice_3c9745', 'İndicə');
  if (mins < 60) return '$mins ${tr('notificationsscreen_mins', 'dəq')}';
  if (hours < 24) return '$hours ${tr('notificationsscreen_hours', 'saat')}';
  if (days == 1) return tr('notificationsscreen_dunen_52b701', 'Dünən');
  try {
    return DateFormat.MMMd(appLanguage(currentLanguage()).intlLocale).format(date.toLocal());
  } catch (_) {
    return DateFormat.MMMd('en_US').format(date.toLocal());
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key, required this.onBack, this.onNavigateToCommunity, this.onNavigateToModeration});
  final VoidCallback onBack;
  final void Function(NotificationCommunityTarget? target)? onNavigateToCommunity;
  final VoidCallback? onNavigateToModeration;
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  NotificationFilter _filter = NotificationFilter.all;
  final Set<String> _expanded = <String>{};

  NotificationsActions get _actions => ref.read(notificationsActionsProvider);

  void _expand(AppNotification n) {
    if (!n.isRead) unawaited(_actions.markAsRead(n.id));
    setState(() => _expanded.contains(n.id) ? _expanded.remove(n.id) : _expanded.add(n.id));
  }

  void _openCommunity(AppNotification n) {
    if (!n.isRead) unawaited(_actions.markAsRead(n.id));
    if (!kCommunityTypes.contains(n.type) || widget.onNavigateToCommunity == null) return;
    widget.onNavigateToCommunity!(communityTargetOf(n));
  }

  (AIconData, Color, Color) _icon(String type) {
    final a = context.a;
    return switch (type) {
      'community_like' || 'comment_like' => (AIcons.heart, a.pink1, a.pinkInk),
      'community_comment' => (AIcons.messageCircle, a.blue1, a.blueInk),
      'community_reply' => (AIcons.reply, a.lav1, a.lavInk),
      'story_like' => (AIcons.heart, a.pink1, a.pinkInk),
      'story_reply' => (AIcons.reply, a.lav1, a.lavInk),
      'community_follow' => (AIcons.userPlus, a.green1, a.greenInk),
      'reminder' => (AIcons.bell, a.blue1, a.blueInk),
      'appointment' => (AIcons.calendar, a.lav1, a.lavInk),
      'tip' => (AIcons.pill, a.green1, a.greenInk),
      'partner' => (AIcons.heart, a.pink1, a.pinkInk),
      'achievement' => (AIcons.gift, a.yellow1, a.yellowInk),
      'push' || 'scheduled' => (AIcons.megaphone, a.peach1, a.accentInk),
      _ => (AIcons.bell, a.surfaceSoft, a.inkSoft),
    };
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final q = ref.watch(notificationsQuery);
    final all = q.data ?? const <AppNotification>[];
    final unread = all.where((n) => !n.isRead).length;
    final list = all.where((n) => switch (_filter) {
          NotificationFilter.community => kCommunityTypes.contains(n.type),
          NotificationFilter.system => !kCommunityTypes.contains(n.type),
          NotificationFilter.all => true,
        }).toList();
    final filters = [
      (NotificationFilter.all, tr('notificationsscreen_hamisi_c73c4d', 'Hamısı')),
      (NotificationFilter.community, tr('notificationsscreen_cemiyyet_2dc44d', 'Cəmiyyət')),
      (NotificationFilter.system, tr('notificationsscreen_filter_system', 'Sistem')),
    ];
    Widget pill(String text, {required Color bg, Gradient? grad, required Color fg, AIconData? icon, VoidCallback? onTap, Key? key}) => GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: grad == null ? bg : null, gradient: grad, borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              if (icon != null) ...<Widget>[AIcon(icon, size: 14, color: fg), const SizedBox(width: 5)],
              Text(text, style: AV4.text(12.5, weight: FontWeight.w600, color: fg, height: 1)),
            ]),
          ),
        );

    Widget body;
    if (q.isLoading) {
      body = Padding(padding: const EdgeInsets.symmetric(vertical: 64), child: Center(child: ARingSpinner(size: 28, color: a.peach2)));
    } else if (list.isEmpty) {
      body = FadeRise(
        dy: 0,
        child: ACard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 34),
          child: Column(children: <Widget>[
            Container(
              width: 64,
              height: 64,
              margin: const EdgeInsets.only(bottom: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(22)),
              child: AIcon(AIcons.bell, size: 26, color: a.coralText),
            ),
            Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(tr('notificationsscreen_bildiris_yoxdur_6ccf4d', 'Bildiriş yoxdur'), style: AV4.text(17, weight: FontWeight.w600, color: a.ink, ls: -0.01))),
            Text(tr('notificationsscreen_yeni_bildirisler_burada_gorunecek_a0484a', 'Yeni bildirişlər burada görünəcək'), textAlign: TextAlign.center, style: AV4.text(13, color: AV4.soft2(context), height: 1.45)),
          ]),
        ),
      );
    } else {
      body = VGap(gap: 10, children: <Widget>[
        for (var i = 0; i < list.length; i++)
          () {
            final n = list[i];
            final (icon, bg, ink) = _icon(n.type);
            final community = kCommunityTypes.contains(n.type);
            final expanded = _expanded.contains(n.id);
            Widget row = AnimatedContainer(
              key: ValueKey<String>('notification-${n.id}'),
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(16),
              // v4 list card: white, radius 24, card shadow; unread rows carry a coral 1.5px outline.
              decoration: BoxDecoration(
                color: a.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: V4.cardShadow,
                border: Border.all(color: n.isRead ? const Color(0x00000000) : a.coral.withValues(alpha: 0.35), width: 1.5),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                Semantics(
                  button: true,
                  label: n.title,
                  expanded: expanded,
                  excludeSemantics: false,
                  child: GestureDetector(
                    key: ValueKey<String>('notification-toggle-${n.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _expand(n),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
                        child: AIcon(icon, size: 20, color: ink),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                          Wrap(alignment: WrapAlignment.spaceBetween, spacing: 6, runSpacing: 6, children: <Widget>[
                            Text(n.title, style: AV4.text(15, weight: FontWeight.w600, color: n.isRead ? a.ink : a.coralText, height: 1.35)),
                            Text(formatNotificationTime(n.createdAt), style: AV4.text(12, weight: FontWeight.w500, color: AV4.placeholder(context), height: 1.6)),
                          ]),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              n.message,
                              key: ValueKey<String>('notification-message-${n.id}'),
                              maxLines: expanded ? null : 2,
                              overflow: expanded ? null : TextOverflow.ellipsis,
                              style: AV4.text(13.5, color: a.bodyText, height: 1.55),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                              Text(expanded ? tr('notifications_collapse', 'Yığ') : tr('notifications_read_full', 'Tam mətni oxu'), style: AV4.text(12.5, weight: FontWeight.w600, color: a.coralText)),
                              const SizedBox(width: 4),
                              Transform.rotate(angle: expanded ? 3.14159265 : 0, child: AIcon(AIcons.chevronDown, size: 14, color: a.coralText)),
                            ]),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Row(children: <Widget>[
                  // The open/details action yields to the read/delete pills on narrow phones and long locales: it
                  // scales down instead of pushing the row past the card edge.
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                          if (n.type == 'moderation_action' && widget.onNavigateToModeration != null)
                            AButton(
                              key: ValueKey<String>('notification-moderation-${n.id}'),
                              variant: AButtonVariant.pillSoft,
                              onPressed: () {
                                unawaited(_actions.markAsRead(n.id));
                                widget.onNavigateToModeration!();
                              },
                              child: Text(moderatorText('details')),
                            ),
                          if (community && widget.onNavigateToCommunity != null)
                            AButton(
                              key: ValueKey<String>('notification-open-${n.id}'),
                              variant: AButtonVariant.pillSoft,
                              onPressed: () => _openCommunity(n),
                              child: Text(n.type == 'community_follow' ? tr('community_view_profile', 'Profilə bax') : tr('notifications_open_content', 'Paylaşıma keç')),
                            ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!n.isRead) ...<Widget>[
                    pill(tr('notificationsscreen_read', 'Oxundu'), key: ValueKey<String>('notification-read-${n.id}'), bg: a.coralSoft, fg: a.coralText, onTap: () => unawaited(_actions.markAsRead(n.id))),
                    const SizedBox(width: 8),
                  ],
                  pill(tr('notificationsscreen_delete', 'Sil'), key: ValueKey<String>('notification-delete-${n.id}'), bg: a.pink1, fg: a.bad, icon: AIcons.trash2, onTap: () => unawaited(_actions.deleteNotification(n.id))),
                ]),
              ]),
            );
            if (i < 12) row = FadeRise(dy: 8, delay: Duration(milliseconds: (i * 30).clamp(0, 200)), child: row);
            return row;
          }(),
      ]);
    }

    return AScope(
      child: ColoredBox(
        color: AV4.dark(context) ? a.bg : const Color(0x00000000),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
            ATopbar(
              onBack: widget.onBack,
              backScale: 0.9,
              eyebrow: unread > 0 ? '$unread ${tr('notificationsscreen_oxunmamis_8bfc41', 'oxunmamış')}' : null,
              title: tr('notificationsscreen_bildirisler_54eb88', 'Bildirişlər'),
              actions: <Widget>[
                if (unread > 0)
                  PressScale(
                    key: const ValueKey<String>('notifications-read-all'),
                    scale: 0.95,
                    onTap: () => unawaited(_actions.markAllAsRead()),
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
                      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                        AIcon(AIcons.check, size: 14, strokeWidth: 2.2, color: a.coralText),
                        const SizedBox(width: 6),
                        Text(tr('notificationsscreen_hamisini_oxu_29ceea', 'Hamısını oxu'), style: AV4.text(13, weight: FontWeight.w600, color: a.coralText, height: 1)),
                      ]),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              // v4 segmented tabs: 52px translucent track, active segment white with #C4262E text.
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: AV4.translucent(context), borderRadius: BorderRadius.circular(26)),
                child: Row(children: <Widget>[
                  for (var i = 0; i < filters.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: _filter == filters[i].$1,
                        child: GestureDetector(
                          key: ValueKey<String>('notifications-filter-${filters[i].$1.name}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _filter = filters[i].$1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            height: 44,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(color: _filter == filters[i].$1 ? a.surface : null, borderRadius: BorderRadius.circular(22)),
                            child: Text(filters[i].$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AV4.text(14, weight: FontWeight.w600, color: _filter == filters[i].$1 ? a.coralText : AV4.soft2(context))),
                          ),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
            body,
          ]),
        ),
      ),
    );
  }
}
