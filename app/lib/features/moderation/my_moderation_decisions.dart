// Ported from: src/components/moderation/MyModerationDecisions.tsx
//
// The user's own moderation decisions (`my_moderator_decisions_v1`, 30 latest) with one appeal each
// (`submit_moderator_appeal_v1`, idempotent per backend + text through a stable `p_id`).
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth.dart';
import '../../core/i18n/i18n.dart';
import '../../core/offline/offline_outbox.dart' show newClientId;
import '../../design/design.dart';
import '../../state/shell_bindings.dart' show backendUrlProvider;
import '../../state/user_store.dart';
import '../settings/ui/settings_ui.dart' show ALoader, ShadButton, toasts;
import 'moderation_queries.dart';
import 'moderator.dart';

class MyModerationDecisions extends ConsumerStatefulWidget {
  const MyModerationDecisions({super.key, this.onBack});
  final VoidCallback? onBack;

  @override
  ConsumerState<MyModerationDecisions> createState() => _MyModerationDecisionsState();
}

class _MyModerationDecisionsState extends ConsumerState<MyModerationDecisions> {
  String? _selected;
  final TextEditingController _text = TextEditingController();
  ({String key, String id})? _request;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _backend() {
    try {
      return ref.read(backendUrlProvider);
    } catch (_) {
      return '';
    }
  }

  void _reset() {
    _selected = null;
    _text.clear();
    _request = null;
  }

  Future<void> _appeal(String id, String language) async {
    final args = <String, dynamic>{'p_actor': ref.read(authUserProvider)?.id, 'p_action': id, 'p_body': _text.text.trim()};
    final key = jsonEncode([_backend(), args]);
    if (_request?.key != key) _request = (key: key, id: newClientId());
    setState(() => _pending = true);
    final toast = toasts(context);
    final result = await ref.read(moderatorMutationProvider)('submit_moderator_appeal_v1', {...args, 'p_id': _request!.id});
    if (!mounted) return;
    setState(() => _pending = false);
    if (result.error != null) {
      toast.show(title: moderatorError(result.error, language), destructive: true);
      return;
    }
    toast.show(title: moderatorText('saved', language));
    setState(() {
      _selected = null;
      _text.clear();
    });
    unawaited(ref.read(myModerationDecisionsQuery.notifier).refetch());
  }

  @override
  Widget build(BuildContext context) {
    // A different account or backend starts clean (React: effect on [user?.id, backend]).
    ref.listen(authUserProvider.select((u) => u?.id), (_, _) => setState(_reset));
    final a = context.a;
    final language = ref.watch(userStoreProvider.select((st) => st.language));
    final query = ref.watch(myModerationDecisionsQuery);
    final items = query.data;

    return AScope(
      child: ColoredBox(
        color: AV4.dark(context) ? a.bg : const Color(0x00000000),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          // The shared v4 top bar inside the list's 16px gutter.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: V4TopBar(
              backKey: const ValueKey<String>('moderation-back'),
              title: moderatorText('user_history', language),
              titleMaxLines: 1,
              onBack: widget.onBack,
              backLabel: tr('common_geri', 'Geri'),
            ),
          ),
          Expanded(
            child: ListView(
              key: const ValueKey<String>('moderation-list'),
              padding: EdgeInsets.fromLTRB(20, 4, 20, 96 + MediaQuery.paddingOf(context).bottom),
              children: <Widget>[
                if (query.isPending)
                  Padding(
                    key: const ValueKey<String>('moderation-loading'),
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Semantics(
                      liveRegion: true,
                      child: Row(children: <Widget>[
                        const ALoader(size: 24),
                        const SizedBox(width: 8),
                        Flexible(child: Text(moderatorText('loading', language), style: V4.t(15, color: a.onBg, height: 1.5))),
                      ]),
                    ),
                  ),
                if (query.isError)
                  Semantics(liveRegion: true, child: Text(moderatorError(query.error, language), style: V4.t(15, color: a.onBg, height: 1.5))),
                if (items != null)
                  for (var i = 0; i < items.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 12),
                    _decision(context, items[i], language),
                  ],
                if (items != null && items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(moderatorText('empty', language),
                        textAlign: TextAlign.center, style: V4.t(15, height: 1.5, color: a.onBgSoft)),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _decision(BuildContext context, Map<String, dynamic> item, String language) {
    final id = '${item['id']}';
    final appeal = item['appeal'] is Map ? Map<String, dynamic>.from(item['appeal'] as Map) : null;
    final detail = item['public_detail'];
    final body = detail is String && detail.isNotEmpty ? detail : moderatorReason(item['reason'] as String?, language, true);

    Widget tail;
    if (appeal?['state'] == 'open') {
      tail = Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: AlignmentDirectional.centerStart,
        decoration: BoxDecoration(color: context.a.yellow1, borderRadius: BorderRadius.circular(999)),
        child: Text(moderatorText('appeal_pending', language), style: V4.t(12, weight: FontWeight.w600, color: context.a.yellowInk, height: 1.2)),
      );
      tail = Align(alignment: AlignmentDirectional.centerStart, child: tail);
    } else if (appeal?['response'] is String && (appeal!['response'] as String).isNotEmpty) {
      tail = Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(22)),
        child: Text(appeal['response'] as String, style: V4.t(13.5, color: context.a.ink, height: 1.5)),
      );
    } else if (_selected == id) {
      final canSend = !_pending && _text.text.trim().length >= 10;
      tail = Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Semantics(
          label: moderatorText('appeal_text', language),
          textField: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 86),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(22), border: Border.all(color: context.a.line)),
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                key: ValueKey<String>('moderation-appeal-$id'),
                controller: _text,
                maxLength: 2000,
                minLines: 4,
                maxLines: 4,
                style: V4.t(14, color: context.a.ink, height: 1.45),
                cursorColor: context.a.coral,
                decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none, counterText: ''),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ShadButton(
          key: ValueKey<String>('moderation-send-$id'),
          pill: true,
          onPressed: canSend ? () => unawaited(_appeal(id, language)) : null,
          child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            AIcon(AIcons.send, size: 16, color: context.a.onCoral),
            const SizedBox(width: 8),
            Flexible(child: Text(moderatorText('appeal_send', language))),
          ]),
        ),
      ]);
    } else {
      tail = Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: _OutlineWrapButton(
            key: ValueKey<String>('moderation-appeal-open-$id'),
            label: moderatorText('appeal', language),
            onTap: () => setState(() {
              _selected = id;
              _text.clear();
            }),
          ),
        ),
      );
    }

    return ACard(
      key: ValueKey<String>('moderation-item-$id'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Text(moderatorReason(item['reason'] as String?, language), style: V4.t(17, weight: FontWeight.w600, color: context.a.ink, ls: -0.01, height: 1.3)),
        const SizedBox(height: 8),
        Text(body, style: V4.t(14, color: AV4.soft2(context), height: 1.55)),
        const SizedBox(height: 12),
        tail,
      ]),
    );
  }
}

/// `<Button variant="outline" className="min-h-11 h-auto whitespace-normal">` (wraps its label).
class _OutlineWrapButton extends StatelessWidget {
  const _OutlineWrapButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          // v4 soft pill: coral tint, coral text.
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: context.a.coralSoft, borderRadius: BorderRadius.circular(22)),
          child: Text(label, textAlign: TextAlign.center, style: V4.t(14, weight: FontWeight.w600, color: context.a.coralText, height: 1.3)),
        ),
      ),
    );
  }
}
