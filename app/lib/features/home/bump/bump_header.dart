// v4 HamileMain headline: "Həftə N · Gün D" / trimester with the mode switcher pill ("Hamiləlik ⌄"). The pill's
// menu shows the current mode (pregnancy, checked) and keeps the old top bar's messages entry (mother chat with
// the unread count), which the v4 home has no other place for.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../../search/fit_headline.dart';
import '../../search/global_search_sheet.dart' show GlobalSearchButton;
import '../../stories/stories.dart' show azOrdinal;
import '../data/pregnancy_content.dart';
import '../home_inputs.dart';
import 'bump_v4.dart';

const String _file = 'bump_header.dart';

class BumpHeader extends ConsumerWidget {
  const BumpHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lmp = ref.watch(userStoreProvider.select((s) => s.getPregnancyData()?.lastPeriodDate));
    final nav = PregnancyDayNavigation.of(lmp);
    final week = nav.selectedWeek;
    return Padding(
      key: const ValueKey('bump-header'),
      // Design top padding 60 = status bar (shell) + 13.
      padding: const EdgeInsets.only(top: 13),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Semantics(
            header: true,
            child: FitHeadline(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: formatTrInline(_file, 'Həftə {inline_0} · Gün {inline_1}', [week, nav.selectedDayInWeek])),
                  const TextSpan(text: '\n'),
                  TextSpan(text: bumpTrimester(nav.selectedTrimester), style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
                key: const ValueKey('bump-header-title'),
                style: V4.t(24, ls: -0.02, height: 1.2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Padding(padding: EdgeInsets.only(top: 2), child: GlobalSearchButton(source: 'bump')),
        const SizedBox(width: 8),
        Padding(padding: const EdgeInsets.only(top: 2), child: _ModePill(week: week)),
      ]),
    );
  }
}

class _ModePill extends ConsumerWidget {
  const _ModePill({required this.week});
  final int week;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(homeTotalUnreadProvider);
    final label = trInline(_file, 'Hamiləlik');
    return Semantics(
      button: true,
      label: formatTrInline(_file, 'Rejimi dəyiş, seçilib: {inline_0}', [label]),
      child: GestureDetector(
        key: const ValueKey('bump-mode'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _openMenu(context, ref, label),
        child: Container(
          height: 44,
          padding: const EdgeInsetsDirectional.only(start: 6, end: 12),
          decoration: BoxDecoration(color: const V4Auto(0xD9FFFFFF), borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
                child: const V4Svg(bumpHeartPath, size: 18, color: V4.primaryText, strokeWidth: 1.8),
              ),
              if (unread > 0)
                Positioned(
                  top: -1,
                  right: -1,
                  child: Container(
                    key: const ValueKey('bump-mode-unread'),
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: V4.primary, shape: BoxShape.circle, border: Border.all(color: V4.white, width: 1.5)),
                  ),
                ),
            ]),
            const SizedBox(width: 6),
            Text(label, style: V4.t(13, weight: FontWeight.w600, height: 1)),
            const SizedBox(width: 6),
            const V4Svg(bumpChevronDown, size: 16, strokeWidth: 1.8),
          ]),
        ),
      ),
    );
  }

  Future<void> _openMenu(BuildContext context, WidgetRef ref, String label) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final origin = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.sizeOf(context);
    final nav = ref.read(homeNavigationProvider);
    final unread = ref.read(homeTotalUnreadProvider);
    final right = screen.width - (origin.dx + box.size.width);
    final top = origin.dy + box.size.height + 6;
    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x00000000),
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (ctx, _, _) => Stack(children: [
        Positioned(
          right: right,
          top: top,
          width: 240,
          child: _ModeMenu(label: label, sub: '$week${azOrdinal(week)} ${trInline(_file, 'həftə')}', unread: unread),
        ),
      ]),
      transitionBuilder: (ctx, a, _, child) => FadeTransition(opacity: a, child: child),
    );
    if (picked == 'chat') nav.openChat();
  }
}

class _ModeMenu extends StatelessWidget {
  const _ModeMenu({required this.label, required this.sub, required this.unread});
  final String label, sub;
  final int unread;

  @override
  Widget build(BuildContext context) {
    Widget item({Key? key, required Widget avatar, required String title, String? subtitle, bool checked = false, VoidCallback? onTap, Widget? trailing}) {
      return Semantics(
        button: true,
        checked: checked,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: checked ? V4.coralTint : null, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              avatar,
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                  if (subtitle != null) Text(subtitle, style: V4.t(12, color: V4.soft2, height: 1.3)),
                ]),
              ),
              ?trailing,
            ]),
          ),
        ),
      );
    }

    Widget circle(Color bg, String svg) => Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: V4Svg(svg, size: 16, color: V4.primaryText, strokeWidth: 1.8),
    );

    return Material(
      type: MaterialType.transparency,
      child: Container(
        key: const ValueKey('bump-mode-menu'),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: V4.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [v4Shadow(16, 40, const V4Auto(0x2E782837))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          item(
            avatar: circle(V4.white, bumpHeartPath),
            title: label,
            subtitle: sub,
            checked: true,
            onTap: () => Navigator.of(context).pop(),
            trailing: const V4Svg(bumpCheck, size: 16, color: V4.primaryText, strokeWidth: 1.8),
          ),
          const SizedBox(height: 4),
          item(
            key: const ValueKey('bump-mode-chat'),
            avatar: circle(V4.coralTint, '<path d="M7.9 20A9 9 0 1 0 4 16.1L2 22z"/>'),
            title: tr('bottomnav_mesajlar', 'Mesajlar'),
            trailing: unread > 0
                ? Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(11)),
                    child: Text(unread > 99 ? '99+' : '$unread', style: V4.t(11, weight: FontWeight.w700, color: V4.onPrimary, height: 1)),
                  )
                : null,
            onTap: () => Navigator.of(context).pop('chat'),
          ),
        ]),
      ),
    );
  }
}
