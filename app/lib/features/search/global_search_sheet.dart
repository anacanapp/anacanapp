// Flutter-only (no React counterpart): the v4 global search (prototype action `gsearch` / `gask`, sheet `search`).
//
// A full-height sheet opened from the search button of every stage's home header: an autofocused field, the
// "Tez-tez axtarılır" pills while it is empty, then "Alətlər" (the stage's Tools hub tiles by localized name and
// description), "Məqalələr" (published blog posts by title / tags) and "Anacan.AI" («query» haqqında soruş → the AI
// tab with the question in its input). Tools and articles of the current stage come first.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/copy_tables.dart' show CopyTable;
import '../../core/i18n/tr.dart';
import '../../design/design.dart';
import '../home/widgets/home_widgets.dart' show cssUppercase;
import '../tools/hub/hub_model.dart' show HubTool;
import 'search_inputs.dart';
import 'search_logic.dart';

const CopyTable _redesign = CopyTable('redesign');

/// Redesign copy (`rd(key)`) with the Azerbaijani text as default.
String _rd(String key, String az) => _redesign.lookup(key, currentLanguage()) ?? az;

/// Opens the search sheet (`gsearch(v)`), optionally with [initialQuery]. Completes when it closes.
Future<void> showGlobalSearch(BuildContext context, {String initialQuery = ''}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    ASheetRoute<void>(
      builder: (ctx) => GlobalSearchSheet(initialQuery: initialQuery, onClose: () => Navigator.of(ctx).maybePop()),
    ),
  );
}

/// The round search button of the home headers (44px, like the mode pill next to it).
class GlobalSearchButton extends ConsumerWidget {
  const GlobalSearchButton({super.key, this.source = 'home'});

  /// Analytics `source` of `global_search_opened` (the stage of the header).
  final String source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      label: _rd('search', 'Axtarış'),
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('global-search-button'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ref.read(globalSearchActionsProvider).log('global_search_opened', {'source': source});
          showGlobalSearch(context);
        },
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: V4Auto(0xD9FFFFFF), shape: BoxShape.circle),
          child: const AIcon(AIcons.search, size: 19, color: V4.ink, strokeWidth: 1.8),
        ),
      ),
    );
  }
}

class GlobalSearchSheet extends ConsumerStatefulWidget {
  const GlobalSearchSheet({super.key, required this.onClose, this.initialQuery = ''});
  final VoidCallback onClose;
  final String initialQuery;

  @override
  ConsumerState<GlobalSearchSheet> createState() => _GlobalSearchSheetState();
}

class _GlobalSearchSheetState extends ConsumerState<GlobalSearchSheet> {
  late final TextEditingController _input = TextEditingController(text: widget.initialQuery);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A pill (`gsearch(v)`): the term goes into the field, the caret to its end, the keyboard stays.
  void _pick(String term) {
    _input.value = TextEditingValue(text: term, selection: TextSelection.collapsed(offset: term.length));
    _focus.requestFocus();
  }

  void _open(String kind, String id, int position, void Function(GlobalSearchActions a) run) {
    final actions = ref.read(globalSearchActionsProvider);
    // The query itself is not logged (health questions); only its length.
    actions.log('global_search_select', {'kind': kind, 'id': id, 'position': position, 'query_length': _input.text.trim().length});
    widget.onClose();
    run(actions);
  }

  @override
  Widget build(BuildContext context) {
    final query = _input.text.trim();
    final language = currentLanguage();
    final toolIndex = ref.watch(globalSearchToolsProvider);
    final articleIndex = ref.watch(globalSearchArticlesProvider);
    final tools = query.isEmpty ? const <HubTool>[] : searchTools(toolIndex.tools, query, lifeStage: toolIndex.lifeStage);
    final articles = query.isEmpty
        ? const <Map<String, dynamic>>[]
        : searchArticles(articleIndex.posts, query, lifeStage: toolIndex.lifeStage);

    Widget eyebrow(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(cssUppercase(text, language), style: V4.t(11, weight: FontWeight.w600, ls: 0.06, color: V4.soft2, height: 1.4)),
        );

    return Material(
      type: MaterialType.transparency,
      child: ASheet(
        key: const ValueKey('global-search-sheet'),
        onClose: widget.onClose,
        title: Text(_rd('search', 'Axtarış')),
        children: [
          _field(context),
          if (query.isEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              eyebrow(searchText('popular', 'Tez-tez axtarılır')),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final term in searchSuggestions())
                  V4Chip(key: ValueKey('global-search-pill-$term'), label: term, height: 36, fontSize: 13, padding: 14, onTap: () => _pick(term)),
              ]),
            ]),
          if (tools.isNotEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              eyebrow(_rd('tools_title', 'Alətlər')),
              _ListCard(rows: [
                for (final (i, tool) in tools.indexed)
                  _ResultRow(
                    key: ValueKey('global-search-tool-${tool.id}'),
                    icon: tool.icon,
                    tint: V4.coralTint,
                    ink: V4.primaryText,
                    title: tool.name,
                    subtitle: tool.description,
                    onTap: () => _open('tool', tool.id, i, (a) => a.openTool(tool.id)),
                  ),
              ]),
            ]),
          if (articles.isNotEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              eyebrow(searchText('articles', 'Məqalələr')),
              _ListCard(rows: [
                for (final (i, post) in articles.indexed)
                  _ResultRow(
                    key: ValueKey('global-search-article-${post['slug']}'),
                    icon: AIcons.bookOpen,
                    tint: V4.lavTint,
                    ink: V4.lavInk,
                    title: '${post['title'] ?? ''}',
                    subtitle: post['reading_time'] is num ? '${post['reading_time']} ${tr('blogscreen_deq_780a5c', 'dəq')}' : '',
                    onTap: () => _open('article', '${post['slug']}', i, (a) => a.openArticle('${post['slug']}')),
                  ),
              ]),
            ]),
          if (query.isNotEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              eyebrow('Anacan.AI'),
              _ListCard(rows: [
                _ResultRow(
                  key: const ValueKey('global-search-ask'),
                  icon: AIcons.sparkles,
                  tint: V4.coralTint,
                  ink: V4.primaryText,
                  title: searchText('ask_about', '«{query}» haqqında soruş', vars: {'query': query}),
                  onTap: () => _open('ai', 'ask', 0, (a) => a.askAi(query)),
                ),
              ]),
            ]),
          if (query.isNotEmpty && tools.isEmpty && articles.isEmpty && !articleIndex.loading)
            Text(
              _rd('search_empty', 'Heç nə tapılmadı. Sualınızı Anacan.AI-a verin.'),
              key: const ValueKey('global-search-empty'),
              style: V4.t(14, color: V4.soft2, height: 1.45),
            ),
        ],
      ),
    );
  }

  Widget _field(BuildContext context) {
    final placeholder = _rd('search_placeholder', 'Alət, məqalə və ya sual axtarın');
    final style = V4.t(phoneInputFontSize(context, 16), color: V4.ink, height: 1.3);
    return Container(
      height: 52,
      padding: const EdgeInsetsDirectional.only(start: 16, end: 6),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(26), boxShadow: V4.cardShadow),
      child: Row(children: [
        const AIcon(AIcons.search, size: 18, color: V4.primaryText, strokeWidth: 1.8),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            label: placeholder,
            textField: true,
            child: TextField(
              key: const ValueKey('global-search-input'),
              controller: _input,
              focusNode: _focus,
              autofocus: true,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              style: style,
              cursorColor: V4.ink,
              decoration: InputDecoration.collapsed(hintText: placeholder, hintStyle: style.copyWith(color: V4.faint)),
            ),
          ),
        ),
        if (_input.text.isNotEmpty)
          Semantics(
            button: true,
            label: tr('par_search_clear', 'Axtarışı təmizlə'),
            excludeSemantics: true,
            child: GestureDetector(
              key: const ValueKey('global-search-clear'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _input.clear();
                _focus.requestFocus();
              },
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Center(child: AIcon(AIcons.x, size: 16, color: V4.soft, strokeWidth: 1.8)),
              ),
            ),
          )
        else
          const SizedBox(width: 10),
      ]),
    );
  }
}

/// `listCard(rows)`: white rounded card, rows separated by a hairline.
class _ListCard extends StatelessWidget {
  const _ListCard({required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return V4Card(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      radius: 22,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: V4.line),
          rows[i],
        ],
      ]),
    );
  }
}

/// `.li` button: icon square, title + meta, chevron.
class _ResultRow extends StatelessWidget {
  const _ResultRow({super.key, required this.icon, required this.tint, required this.ink, required this.title, this.subtitle = '', required this.onTap});
  final AIconData icon;
  final Color tint;
  final Color ink;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              V4IconTile(icon: icon, size: 36, radius: 12, tint: tint, ink: ink, iconSize: 17),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                  if (subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, color: V4.soft2, height: 1.3)),
                    ),
                ]),
              ),
              const SizedBox(width: 8),
              const AIcon(AIcons.chevronRight, size: 16, color: V4.soft, strokeWidth: 1.8, mirrorInRtl: true),
            ]),
          ),
        ),
      ),
    );
  }
}
