// Ported from: src/components/chat/ChatMemberPicker.tsx
//
// People search for group creation / invitations (used by the community groups port).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/cache/cache.dart';
import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show ALoader;
import '../copy/chat_copy.dart';
import '../data/chat_backend.dart';
import 'chat_widgets.dart';

final chatMemberSearchQuery = queryProviderFamily<List<ChatRow>, String>((ref, term) {
  final user = ref.watch(authUserProvider);
  final backend = ref.watch(chatBackendProvider);
  return QueryOptions<List<ChatRow>>(
    queryKey: ['chat-member-search', ref.watch(chatBackendUrlProvider), user?.id, term],
    enabled: user != null && term.length >= 2,
    staleTime: const Duration(seconds: 10),
    queryFn: (_) => searchPublicProfileCards(backend, term.replaceAll(RegExp(r'[%,_\\]'), ''), 20),
  );
}, name: 'chatMemberSearchQuery');

class ChatMemberPicker extends ConsumerStatefulWidget {
  const ChatMemberPicker({super.key, required this.selected, required this.onChange, this.excluded = const []});

  /// Public profile cards (`{user_id, name, avatar_url}`).
  final List<ChatRow> selected;
  final ValueChanged<List<ChatRow>> onChange;
  final List<String> excluded;

  @override
  ConsumerState<ChatMemberPicker> createState() => _ChatMemberPickerState();
}

class _ChatMemberPickerState extends ConsumerState<ChatMemberPicker> {
  final TextEditingController _search = TextEditingController();
  String _term = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 250), () {
        if (mounted) setState(() => _term = _search.text.trim());
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool _isSelected(String id) => widget.selected.any((item) => item['user_id'] == id);

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final userId = ref.watch(authUserProvider)?.id;
    final query = ref.watch(chatMemberSearchQuery(_term));
    final people = [
      for (final person in query.data ?? const <ChatRow>[])
        if (person['user_id'] != userId && !widget.excluded.contains(person['user_id'])) person,
    ];
    final hint = chatTr('chat_find_member', 'Ad ilə istifadəçi axtarın');
    // `.a-search input` (13px) loses to keyboard.css's phone rule.
    final style = phoneInputStyle(context, V4.t(14, color: a.ink));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      // .a-search
      Container(
        // v4 search field inside a card: soft fill, 1px line, height ~52, radius 26.
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: AV4.fieldFill(context, inCard: true),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: a.line),
        ),
        child: Row(children: [
          AIcon(AIcons.search, size: 18, color: a.inkSoft),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              label: hint,
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                controller: _search,
                maxLength: 80,
                style: style,
                cursorColor: a.coral,
                decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, counterText: '', hintText: hint, hintStyle: style.copyWith(color: AV4.placeholder(context))),
                ),
              ),
            ),
          ),
        ]),
      ),
      if (widget.selected.isNotEmpty) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final person in widget.selected)
            GestureDetector(
              onTap: () => widget.onChange([for (final item in widget.selected) if (item['user_id'] != person['user_id']) item]),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(16)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${person['name'] ?? ''}', style: V4.t(12.5, weight: FontWeight.w600, color: a.coralText, height: 1.2)),
                  const SizedBox(width: 6),
                  AIcon(AIcons.x, size: 12, color: a.coralText),
                ]),
              ),
            ),
        ]),
      ],
      if (query.isFetching) ...[const SizedBox(height: 12), const Center(child: ALoader(size: 18))],
      if (_term.length < 2) ...[
        const SizedBox(height: 12),
        Text(chatTr('chat_search_two_letters', 'Axtarış üçün ən azı 2 hərf yazın.'), style: V4.t(12.5, color: a.inkSoft, height: 1.4)),
      ],
      const SizedBox(height: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 288),
        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
          for (final person in people)
            () {
              final id = '${person['user_id']}';
              final checked = _isSelected(id);
              final name = person['name'] as String?;
              return Semantics(
                container: true,
                button: true,
                checked: checked,
                label: name ?? '',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (checked) {
                      widget.onChange([for (final item in widget.selected) if (item['user_id'] != id) item]);
                    } else {
                      widget.onChange([...widget.selected, person].take(50).toList());
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: Row(children: [
                      ChatAvatar(
                        size: 40,
                        url: person['avatar_url'] as String?,
                        fallbackColor: a.coralSoft,
                        fallback: Text(charAt0(name), style: V4.t(15, weight: FontWeight.w600, color: a.coralText)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(14.5, weight: FontWeight.w600, color: a.ink, height: 1.35))),
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: checked ? a.coral : null,
                          border: Border.all(color: checked ? a.coral : a.lineStrong, width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: checked ? const AIcon(AIcons.check, size: 13, color: Color(0xFFFFFFFF)) : null,
                      ),
                    ]),
                  ),
                ),
              );
            }(),
        ]),
      ),
      if (_term.length >= 2 && !query.isFetching && people.isEmpty)
        Text(chatTr('chat_no_members_found', 'İstifadəçi tapılmadı.'), style: V4.t(12.5, color: a.inkSoft, height: 1.4)),
    ]);
  }
}
