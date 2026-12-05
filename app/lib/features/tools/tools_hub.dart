// Ported from: src/components/ToolsHub.tsx, src/styles/anacan-design.css (.a-scope, .a-shell, .a-search,
//              .a-section, .a-section-head, .a-section-title, .a-section-link, .a-tool-grid(.compact), .a-tool-tile
//              (.is-locked), .a-tool-icon, .a-tool-title, .a-crown-chip, .dark .a-tool-icon, .a-card, .a-list-title,
//              .a-list-sub, .a-btn-soft), src/lib/analytics.ts (logToolOpened, logToolSession, logToolUsed)
//
// The Tools tab (v4 "Alətlər" artboard, 2026-12): header with the Premium pill, search, category chips, the featured
// card and one horizontal row per category (filtered 2-column grid for a chip or a search); paywall routing, stage /
// week gates, merged host sections and the open tool (looked up in the shell registry). Index renders it keyed by `toolsResetKey` with
// `initialTool = activeTool` and `onBack = handleToolBack`.
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cache/cache.dart' show FetchStatus;
import '../../core/i18n/tr.dart';
import '../../design/design.dart';
import '../../domain/billing/freemium.dart' show ToolAccess;
import '../../native/purchases/purchases_providers.dart' show analyticsSinkProvider;
import '../../native/purchases/purchase_analytics.dart' show AnalyticsSink;
import '../../shell/shell.dart';
import '../onboarding/glass_tour.dart' show TourTargets;
import '../premium/premium_gates.dart' show PremiumToolBoundary;
import 'data/tool_config.dart';
import 'hub/fold_text.dart';
import 'hub/hub_categories.dart';
import 'hub/hub_inputs.dart';
import 'hub/hub_model.dart';
import 'kit/tool_kit.dart';

/// Clock of the session timer (tests override it).
final toolsHubClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// `analytics.logToolOpened(toolId)`.
void logToolOpened(AnalyticsSink sink, String toolId) => sink.logEvent('tool_opened', {'tool_id': toolId});

/// `analytics.logToolSession(toolId, seconds)`: duration rounded and capped at one hour.
void logToolSession(AnalyticsSink sink, String toolId, double seconds) =>
    sink.logEvent('tool_used', {'tool_id': toolId, 'action': 'session', 'duration_s': math.min(3600, math.max(0, seconds.round()))});

/// `analytics.logToolUsed(toolId, action, itemId)`.
void logToolUsed(AnalyticsSink sink, String toolId, String action, [String? itemId]) =>
    sink.logEvent('tool_used', {'tool_id': toolId, 'action': action, 'item_id': ?itemId});

/// Scroll memory key of the tool list.
const String kToolsHubScrollKey = 'toolshub';

class ToolsHub extends ConsumerStatefulWidget {
  const ToolsHub({super.key, this.initialTool, this.onBack});

  /// Index `activeTool` (Dashboard shortcuts, deep links, pushes). Read on mount; later values only steer back.
  final String? initialTool;

  /// Index `handleToolBack`.
  final VoidCallback? onBack;

  @override
  ConsumerState<ToolsHub> createState() => _ToolsHubState();
}

class _ToolsHubState extends ConsumerState<ToolsHub> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String? _activeTool;
  String? _toolSection;
  String? _prevTool;
  ({String id, DateTime start})? _session;
  VoidCallback? _releaseBack;
  String? _backFor;

  bool _showPaywall = false;
  bool _paywallPresented = false;
  String? _paywallTool;

  late final AnalyticsSink _analytics;
  late final ScrollMemory _memory;
  late final BackDispatcher _back;
  late final DateTime Function() _clock;

  HubContext get _c => ref.read(toolsHubContextProvider);
  String? _stageArg(HubContext c) => c.isAdmin ? null : (c.lifeStage == null || c.lifeStage!.isEmpty ? null : c.lifeStage);
  List<ToolConfig> get _configs => ref.read(toolsHubConfigsProvider(_stageArg(_c))).data;

  ToolAccess _accessFor(String toolId) => hubAccessFor(toolId, _configs, _c.lifeStage);
  bool _allowed(String toolId) => _c.isPremium || _accessFor(toolId) != 'premium';

  @override
  void initState() {
    super.initState();
    _analytics = ref.read(analyticsSinkProvider);
    _memory = ref.read(scrollMemoryProvider);
    _back = ref.read(backDispatcherProvider);
    _clock = ref.read(toolsHubClockProvider);
    ref.read(toolsHubSlotsProvider).prefetchFirstAid?.call(ref);
    _search.addListener(() {
      if (_search.text != _query) setState(() => _query = _search.text);
    });
    // useState(initialTool) + the [activeTool] effects of the first render.
    _activeTool = widget.initialTool;
    _afterToolChange(null);
    // Set initial tool from props on mount: a premium tool for a free user opens the paywall instead.
    final initial = widget.initialTool;
    if (initial != null && !_c.isPremium && _accessFor(initial) == 'premium') {
      _paywallTool = initial;
      _showPaywall = true;
    }
  }

  @override
  void dispose() {
    _releaseBack?.call();
    final s = _session;
    if (s != null) {
      final seconds = _clock().difference(s.start).inMilliseconds / 1000;
      if (seconds >= 5) logToolSession(_analytics, s.id, seconds);
    }
    _search.dispose();
    super.dispose();
  }

  // ── activeTool transitions (React effects on [activeTool]) ──

  void _setActiveTool(String? tool) {
    if (tool == _activeTool) return;
    final before = _activeTool;
    setState(() {
      _activeTool = tool;
      _toolSection = null;
    });
    _afterToolChange(before);
  }

  void _afterToolChange(String? before) {
    final tool = _activeTool;
    // useScrollToTop([activeTool]): the tool (or the list) starts at the top…
    _memory.scrollToTop();
    // …tool session: flush the previous visit (5 s or more), start a new one for a tool the user may open.
    final s = _session;
    _session = null;
    if (s != null) {
      final seconds = _clock().difference(s.start).inMilliseconds / 1000;
      if (seconds >= 5) logToolSession(_analytics, s.id, seconds);
    }
    if (tool != null && _allowed(tool)) _session = (id: tool, start: _clock());
    // …back on the list: the previous list position wins over the reset. One tool_opened per real open.
    if (_prevTool != null && tool == null) _memory.restore(kToolsHubScrollKey);
    if (tool != null && tool != _prevTool && _allowed(tool)) logToolOpened(_analytics, tool);
    _prevTool = tool;
    _syncBackHandler();
  }

  /// Android back: an open tool → the list (or back to the Dashboard when opened from there).
  void _syncBackHandler() {
    if (_backFor == _activeTool && (_releaseBack != null) == (_activeTool != null)) return;
    _releaseBack?.call();
    _releaseBack = null;
    _backFor = _activeTool;
    if (_activeTool == null) return;
    _releaseBack = _back.push(() {
      if (widget.onBack != null && widget.initialTool != null) {
        widget.onBack!();
      } else {
        _setActiveTool(null);
      }
      return true;
    }, BackLayer.screen);
  }

  void _openTool(String toolId) {
    _memory.save(kToolsHubScrollKey);
    _setActiveTool(toolId);
  }

  void _requestPaywall(String toolId) {
    setState(() {
      _paywallTool = toolId;
      _showPaywall = true;
    });
  }

  /// Freemium gate for direct opens (banners, mini games).
  void _gatedOpenTool(String toolId) {
    if (!_c.isPremium && _accessFor(toolId) == 'premium') {
      _requestPaywall(toolId);
      return;
    }
    _openTool(toolId);
  }

  void _handleBack() {
    if (_activeTool != null) {
      if (widget.onBack != null && widget.initialTool != null) {
        widget.onBack!();
      } else {
        _setActiveTool(null);
      }
    } else {
      widget.onBack?.call();
    }
  }

  void _handleToolClick(HubTool tool, HubContext c) {
    if (!isHubToolAvailable(tool, c)) {
      // Neutral info (not an error): the tile is already shown as disabled, this only says why.
      final toasts = AToastHost.of(context);
      if (tool.stages != null && !tool.stages!.contains(c.lifeStage ?? '')) {
        toasts.show(title: tool.name, description: tr('toolshub_not_for_stage', 'Bu alət hazırkı mərhələ üçün nəzərdə tutulmayıb'));
      } else if (tool.minWeek != null && c.lifeStage == 'bump') {
        toasts.show(title: tool.name, description: formatTr('toolshub_tool_opens_from_week', 'Bu alət {week}. həftədən açılacaq', {'week': tool.minWeek}));
      }
      return;
    }
    if (tool.preview && !tool.isLocked) return _openTool(tool.id);
    if (tool.isLocked && !c.isPremium) return _requestPaywall(tool.id);
    if (tool.isPremium && !c.isPremium) return _requestPaywall(tool.id);
    _openTool(tool.id);
  }

  /// The paywall is part of the list view (as the PremiumModal is in React): it shows while the list renders.
  void _presentPaywallIfNeeded() {
    if (!_showPaywall || _paywallPresented) return;
    _paywallPresented = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref.read(toolsHubPaywallProvider)(context, _paywallTool ?? 'tool');
      if (!mounted) return;
      setState(() {
        _showPaywall = false;
        _paywallPresented = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(toolsHubContextProvider);
    final view = ref.watch(toolsHubConfigsProvider(_stageArg(c)));
    final configs = view.data;
    final tools = buildHubTools(configs, c);

    final active = _activeTool;
    if (active != null) {
      final toolView = _buildTool(context, active, c, configs, tools);
      if (toolView != null) return toolView;
    }

    _presentPaywallIfNeeded();
    final configsMissing = configs.isEmpty;
    final loadFailed = configsMissing && (view.isError || (view.isPending && view.fetchStatus == FetchStatus.paused));
    final loading = configsMissing && !loadFailed && (view.isPending || view.fetchStatus == FetchStatus.fetching);
    return _buildList(context, c, configs, tools, loading: loading, loadFailed: loadFailed, refetch: view.refetch);
  }

  // ── open tool ──

  Widget? _buildTool(BuildContext context, String active, HubContext c, List<ToolConfig> configs, List<HubTool> tools) {
    bool toolAvailable(String id) => c.isAdmin || tools.any((t) => canonicalToolId(t.id) == id);
    HubTool? toolMeta(String id) {
      for (final t in tools) {
        if (canonicalToolId(t.id) == id) return t;
      }
      return null;
    }

    final target = resolveToolTarget(active, toolAvailable);
    final hostSections = (kHostSections[target.host] ?? [target.host]).where((id) => id == target.host || toolAvailable(id)).toList();
    final shownTool = _toolSection != null && hostSections.contains(_toolSection) ? _toolSection! : target.section;
    final toolId = ToolId.tryParse(shownTool);
    if (toolId == null) return null; // renderToolById → null: the list shows
    final builder = ref.watch(featureRegistryProvider).tool(toolId);

    final companion = kToolCompanion[shownTool];
    final companionOk = companion != null && toolAvailable(companion);
    ToolAccess access(String id) => hubAccessFor(id, configs, c.lifeStage);
    final introText = companionOk ? toolMeta(shownTool)?.description : null;
    final sections = ToolSectionsValue(
      sections: hostSections.length > 1
          ? [
              for (final id in hostSections)
                ToolSection(id: id, label: toolMeta(id)?.name ?? codeSectionLabel(id) ?? id, locked: !c.isPremium && access(id) == 'premium'),
            ]
          : null,
      active: shownTool,
      onSelect: (id) {
        setState(() => _toolSection = id);
        logToolUsed(_analytics, target.host, 'section', id);
      },
      intro: introText == null || introText.isEmpty ? null : introText,
      link: companionOk ? (label: toolMeta(companion)?.name ?? companion, onOpen: () => _openTool(companion)) : null,
    );

    Widget tool = KeyedSubtree(
      key: ValueKey('tool:$shownTool'),
      child: builder != null
          ? builder(context, ShellToolArgs(tool: toolId, rawId: shownTool, onBack: _handleBack))
          : ShellPlaceholder(kind: 'tool', id: shownTool, onBack: _handleBack, fill: false),
    );
    // Free and limited tools render directly (limited ones enforce their own free limit inside). A Premium section of
    // a free host shows the paywall and returns to the host when closed.
    if (access(shownTool) == 'premium') {
      final closeGate = shownTool != target.host ? () => setState(() => _toolSection = target.host) : _handleBack;
      tool = PremiumToolBoundary(onClose: closeGate, child: tool);
    }
    return ToolSections(value: sections, child: tool);
  }

  // ── list (v4 "Alətlər" artboard) ──

  static const String _f = 'tools_hub.dart';

  /// Design tile palette (`pal` of the artboard): c1, c2 (gradient), c3 (decor), fg (icon / dot).
  static const List<List<Color>> _pal = [
    [V4Auto(0xFFFFE4E6), V4Auto(0xFFFBC4C9), V4Auto(0xFFFF8D89), V4Auto(0xFFC4262E)],
    [V4Auto(0xFFEFE9FD), V4Auto(0xFFD9CCFA), V4Auto(0xFFB9A6F2), V4Auto(0xFF5B3FA8)],
    [V4Auto(0xFFFFF1DE), V4Auto(0xFFFBD9A8), V4Auto(0xFFF7C98B), V4Auto(0xFF9A5A00)],
    [V4Auto(0xFFE6F5EA), V4Auto(0xFFC5E8CF), V4Auto(0xFF9FD4AE), V4Auto(0xFF2F7A45)],
    [V4Auto(0xFFE3F2FC), V4Auto(0xFFC2E1F7), V4Auto(0xFF97CBEF), V4Auto(0xFF1F5E8C)],
  ];

  HubCategory _category = HubCategory.all;

  static String _chipLabel(HubCategory c) => switch (c) {
        HubCategory.all => trInline(_f, 'Hamısı'),
        HubCategory.baby => trInline(_f, 'Körpə'),
        HubCategory.pregnancy => trInline(_f, 'Hamiləlik'),
        HubCategory.mom => trInline(_f, 'Ana'),
        HubCategory.fun => trInline(_f, 'Əyləncə'),
      };

  static String _rowTitle(HubCategory c) => switch (c) {
        HubCategory.baby => trInline(_f, 'Körpə üçün'),
        HubCategory.pregnancy => trInline(_f, 'Hamiləlik'),
        HubCategory.mom => trInline(_f, 'Ana üçün'),
        HubCategory.fun => trInline(_f, 'Əyləncə'),
        HubCategory.all => trInline(_f, 'Hamısı'),
      };

  static String _count(int n) => '$n ${tr('toolshub_alet_9a099a', 'alət')}';

  Widget _buildList(BuildContext context, HubContext c, List<ToolConfig> configs, List<HubTool> tools,
      {required bool loading, required bool loadFailed, VoidCallback? refetch}) {
    final slots = ref.watch(toolsHubSlotsProvider);
    final all = hubLists(tools, configs, '');
    final lists = hubLists(tools, configs, _query);
    final searching = _query.trim().isNotEmpty;
    final palette = {for (final (i, t) in all.displayed.indexed) t.id: _pal[i % _pal.length]};
    final rows = hubCategoryRows(all.displayed, configs, c);
    final cats = [HubCategory.all, for (final r in rows) r.category];
    final category = cats.contains(_category) ? _category : HubCategory.all;
    final overview = category == HubCategory.all && !searching;
    final filtered = overview ? const <HubTool>[] : hubCategoryTools(lists.displayed, configs, c, category);
    final featured = overview ? hubFeatured(all.displayed, configs, c) : null;
    List<Color> pal(HubTool t) => palette[t.id] ?? _pal[0];

    return AScope(
      child: Padding(
        padding: const EdgeInsets.only(top: 13, bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (slots.adSurface != null) slots.adSurface!(context, 'tools_banner'),
            _header(context, c),
            Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 0), child: _searchBox(context, all.displayed.length)),
            if (searching && slots.aptekSearchResults != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: slots.aptekSearchResults!(context, foldQuery(_query), () => _search.clear(), (screen) => _openAptek(screen)),
              ),
            if (!loading && !loadFailed && cats.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Semantics(
                  label: trInline(_f, 'Kateqoriyalar'),
                  container: true,
                  child: V4ChipRow(children: [
                    for (final cat in cats)
                      V4Chip(
                        key: ValueKey('toolshub-cat-${cat.name}'),
                        label: _chipLabel(cat),
                        selected: cat == category,
                        onTap: () => setState(() => _category = cat),
                      ),
                  ]),
                ),
              ),
            if (slots.bannerSlot != null)
              Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: slots.bannerSlot!(context, 'tools_top', _gatedOpenTool)),
            if (slots.adInlineAnchor != null)
              Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: slots.adInlineAnchor!(context, 'tools_banner')),
            if (loading) const _HubSkeleton(),
            if (loadFailed) _offlineCard(context, refetch),
            if (!loading && overview) ...[
              if (featured != null) _featuredCard(context, c, featured.tool, featured.config),
              if (rows.isNotEmpty)
                Column(
                  key: TourTargets.key(c.isPremium ? 'tools-premium' : 'tools-free'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [for (final r in rows) _categoryRow(context, c, r, pal)],
                ),
            ],
            if (!loading && !overview && !loadFailed) ...[
              if (filtered.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Text(
                    searching
                        ? formatTrInline(_f, '"{inline_0}" üzrə {inline_1} alət', [_query.trim(), filtered.length])
                        : _count(filtered.length),
                    style: V4.t(13, color: V4.soft),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: _grid([for (final t in filtered) _tile(context, c, t, pal(t), grid: true)]),
                ),
              ],
              if (filtered.isEmpty) _emptyState(context),
            ],
            if (slots.bannerSlot != null)
              Padding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 0), child: slots.bannerSlot!(context, 'tools_bottom', _gatedOpenTool)),
          ],
        ),
      ),
    );
  }

  /// `openAptek(screen)`: the push-nav event `{ screen }`.
  void _openAptek(String screen) => ref.read(shellProvider.notifier).dispatchPushEvent(PushNavIntent(screen: screen));

  /// Header: "Gündəlik **alətləriniz**" (24px, 400 / 600) + the white Premium pill.
  Widget _header(BuildContext context, HubContext c) {
    final pill = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(15)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const V4Svg(_crownSvg, size: 14, color: V4.deep),
        const SizedBox(width: 6),
        Text('Premium', style: V4.t(12, weight: FontWeight.w600, color: V4.deep, height: 1)),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${trInline(_f, 'Gündəlik')} '),
                TextSpan(text: trInline(_f, 'alətləriniz'), style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V4.t(24, height: 1.2, ls: -0.02),
            ),
          ),
        ),
        const SizedBox(width: 10),
        if (c.isPremium)
          pill
        else
          Semantics(
            button: true,
            child: GestureDetector(key: const ValueKey('toolshub-premium'), behavior: HitTestBehavior.opaque, onTap: _openPremium, child: pill),
          ),
      ]),
    );
  }

  /// The header pill for a free user: the paywall (attributed to the generic 'tool' source).
  void _openPremium() => setState(() {
        _paywallTool = null;
        _showPaywall = true;
      });

  Widget _searchBox(BuildContext context, int total) {
    final placeholder = tr('toolshub_alet_axtarin_fad58b', 'Alət axtarın...');
    final hint = total > 0 ? formatTrInline(_f, '{inline_0} alət arasında axtarın…', [total]) : placeholder;
    final style = V4.t(phoneInputFontSize(context, 15), color: V4.ink, height: 1.3);
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(27), boxShadow: V4.cardShadow),
      child: Row(children: [
        const V4Svg('<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>', size: 19, color: V4.soft),
        const SizedBox(width: 10),
        Expanded(
          child: Material(
            type: MaterialType.transparency,
            child: Semantics(
              label: placeholder,
              textField: true,
              child: TextField(
                key: const ValueKey('toolshub-search'),
                controller: _search,
                style: style,
                cursorColor: V4.ink,
                decoration: InputDecoration.collapsed(hintText: hint, hintStyle: style.copyWith(color: V4.faint)),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  void _onTileTap(HubTool tool, HubContext c) => tool.id == 'cakes'
      ? _openTool('cakes')
      : tool.id == 'mini-games'
          ? _gatedOpenTool('mini-games')
          : _handleToolClick(tool, c);

  /// "Həftənin seçimi": lavender → pink card (176px, radius 30) with the illustration on the right.
  Widget _featuredCard(BuildContext context, HubContext c, HubTool tool, ToolConfig? config) {
    final subtitle = (config?.heroSubtitle?.isNotEmpty ?? false) ? config!.heroSubtitle! : tool.description;
    final description = subtitle.isNotEmpty
        ? subtitle
        : tool.id == 'mini-games'
            ? tr('minigames_hub_subtitle', 'Stresi at, oyna, rahatla')
            : '';
    final cta = tool.id == 'mini-games' ? trInline(_f, 'Oyna') : trInline(_f, 'Aç');
    final needsPremium = (tool.isLocked || tool.isPremium) && !tool.preview && !c.isPremium;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Semantics(
        button: true,
        label: '${trInline(_f, 'Həftənin seçimi')}: ${tool.name}${needsPremium ? ' · Premium' : ''}',
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('toolshub-featured'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _onTileTap(tool, c),
          child: Container(
            height: 176,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: V4.linear(140, const [V4Auto(0xFFEFE9FD), V4Auto(0xFFFBD3DA)]),
              boxShadow: [v4Shadow(10, 28, const V4Auto(0x1F5B3FA8))],
            ),
            child: Stack(children: [
              Positioned(
                right: -6,
                top: 0,
                width: 190,
                height: 176,
                child: tool.id == 'mini-games'
                    ? SvgPicture.string(_gamesArt, width: 190, height: 176)
                    : Stack(children: [
                        SvgPicture.string(_featuredBaseArt, width: 190, height: 176),
                        Positioned(
                          left: 74,
                          top: 52,
                          child: Transform.rotate(
                            angle: -6 * math.pi / 180,
                            child: Container(
                              width: 72,
                              height: 72,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: [v4Shadow(10, 20, const V4Auto(0x1F782837))]),
                              child: AIcon(tool.icon, size: 34, color: V4.lavInk, strokeWidth: 1.7),
                            ),
                          ),
                        ),
                      ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 0, 18),
                child: SizedBox(
                  width: 170,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(trInline(_f, 'Həftənin seçimi'), style: V4.t(12, weight: FontWeight.w600, color: V4.lavDeep, height: 1.25)),
                    const SizedBox(height: 6),
                    Text(tool.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(22, weight: FontWeight.w600, height: 1.15, ls: -0.01)),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Flexible(child: Text(description, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(13, color: V4.soft3, height: 1.4))),
                    ],
                    const Spacer(),
                    const SizedBox(height: 6),
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(color: V4.lavInk, borderRadius: BorderRadius.circular(18)),
                      child: Center(
                        widthFactor: 1,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (needsPremium) ...[const V4Svg(_crownSvg, size: 13, color: V4.onPrimary), const SizedBox(width: 5)],
                          Text(cta, style: V4.t(13, weight: FontWeight.w600, color: V4.onPrimary, height: 1)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// One category row: title + "N alət", "Hamısı ›" (selects the chip) and a horizontal row of 120×144 tiles.
  Widget _categoryRow(BuildContext context, HubContext c, HubCategoryRow row, List<Color> Function(HubTool) pal) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Semantics(header: true, child: Text(_rowTitle(row.category), style: V4.t(18, weight: FontWeight.w600, height: 1.25))),
              const SizedBox(height: 2),
              Text(_count(row.tools.length), style: V4.t(12, color: V4.soft, height: 1.25)),
            ]),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: ValueKey('toolshub-all-${row.category.name}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _category = row.category),
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(trInline(_f, 'Hamısı'), style: V4.t(14, weight: FontWeight.w600, color: V4.primaryText, height: 1)),
                    const SizedBox(width: 2),
                    const V4Svg('<path d="M9 6l6 6-6 6"/>', size: 16, color: V4.primaryText),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, t) in row.tools.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              SizedBox(width: 120, height: 144, child: _tile(context, c, t, pal(t), grid: false)),
            ],
          ]),
        ),
      ),
    ]);
  }

  Widget _tile(BuildContext context, HubContext c, HubTool tool, List<Color> pal, {required bool grid}) {
    final available = isHubToolAvailable(tool, c);
    final needsPremium = (tool.isLocked || tool.isPremium) && !c.isPremium;
    final limitedHint = tool.limited && !needsPremium && !c.isPremium;
    final label = !available
        ? '${tool.name} · ${unavailableHint(tool, c.lifeStage)}'
        : needsPremium
            ? '${tool.name} · Premium'
            : limitedHint
                ? '${tool.name} · ${tr('hub_tools_free_limited', 'Pulsuz · limitli')}'
                : tool.name;
    return _HubTile(
      key: TourTargets.key('tool-${tool.id}'),
      tool: tool,
      palette: pal,
      grid: grid,
      available: available,
      locked: needsPremium && available,
      hint: !available ? unavailableHint(tool, c.lifeStage) : null,
      limitedHint: limitedHint && available,
      semanticLabel: label,
      onTap: () => _onTileTap(tool, c),
    );
  }

  /// Filtered view: 2 equal columns, 10px gaps.
  static Widget _grid(List<Widget> tiles, {double height = 136}) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(SizedBox(
        height: height,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: tiles[i]),
          const SizedBox(width: 10),
          Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _offlineCard(BuildContext context, VoidCallback? refetch) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Semantics(
        liveRegion: true,
        child: V4Card(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(padding: EdgeInsets.only(bottom: 10), child: AIcon(AIcons.wifiOff, size: 32, color: V4.faint)),
            Text(tr('hub_tools_offline_title', 'Alətlər yüklənmədi'), textAlign: TextAlign.center, style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
            const SizedBox(height: 4),
            Text(tr('hub_tools_offline_sub', 'İnternet bağlantısını yoxlayın və yenidən cəhd edin.'), textAlign: TextAlign.center, style: V4.t(13, color: V4.soft, height: 1.4)),
            const SizedBox(height: 14),
            V4Button(
              label: tr('hub_tools_retry', 'Yenidən cəhd edin'),
              expand: false,
              height: 40,
              fontSize: 13,
              onTap: () => refetch?.call(),
              leading: const AIcon(AIcons.refreshCw, size: 14, color: V4.onPrimary),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: _FadeIn(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('toolshub_alet_tapilmadi_f358cb', 'Alət tapılmadı'), textAlign: TextAlign.center, style: V4.t(14, weight: FontWeight.w600, color: V4.ink, height: 1.4)),
          const SizedBox(height: 2),
          Text(
            _query.isNotEmpty
                ? '"$_query" ${tr('toolshub_no_matching_tools', 'ilə uyğun alət yoxdur')}'
                : tr('toolshub_bu_kateqoriyada_alet_yoxdur_6c04fc', 'Bu kateqoriyada alət yoxdur'),
            textAlign: TextAlign.center,
            style: V4.t(14, color: V4.soft, height: 1.4),
          ),
          const SizedBox(height: 14),
          V4Chip(
            label: tr('toolshub_hamisini_goster_b13d82', 'Hamısını göstər'),
            onTap: () {
              _search.clear();
              setState(() => _category = HubCategory.all);
            },
          ),
        ]),
      ),
    );
  }
}

// ── art ──

const String _crownSvg = '<path d="M2 18h20M4 18l-1-11 5 4 4-7 4 7 5-4-1 11"/>';
const String _starPath = 'M7 0l1.6 5.4L14 7l-5.4 1.6L7 14l-1.6-5.4L0 7l5.4-1.6z';

/// Featured background (halo circle and sparkles of the artboard illustration).
const String _featuredBaseArt = '<svg xmlns="http://www.w3.org/2000/svg" width="190" height="176" viewBox="0 0 190 176">'
    '<circle cx="110" cy="88" r="78" fill="#FFFFFF" opacity="0.5"/>'
    '<path d="M40 30l3 7 7 3-7 3-3 7-3-7-7-3 7-3z" fill="#B9A6F2"/>'
    '<path d="M168 120l2 5 5 2-5 2-2 5-2-5-5-2 5-2z" fill="#FF8D89"/>'
    '</svg>';

/// The mini games illustration of the artboard (controller, letter tiles, sparkles).
const String _gamesArt = '<svg xmlns="http://www.w3.org/2000/svg" width="190" height="176" viewBox="0 0 190 176">'
    '<circle cx="110" cy="88" r="78" fill="#FFFFFF" opacity="0.5"/>'
    '<path d="M40 30l3 7 7 3-7 3-3 7-3-7-7-3 7-3z" fill="#B9A6F2"/>'
    '<path d="M168 120l2 5 5 2-5 2-2 5-2-5-5-2 5-2z" fill="#FF8D89"/>'
    '<rect x="44" y="70" width="128" height="68" rx="34" fill="#FFFFFF"/>'
    '<rect x="44" y="70" width="128" height="68" rx="34" fill="none" stroke="#E7DDF9" stroke-width="3"/>'
    '<rect x="68" y="98" width="28" height="10" rx="4" fill="#D93A40"/>'
    '<rect x="77" y="89" width="10" height="28" rx="4" fill="#D93A40"/>'
    '<circle cx="132" cy="96" r="7" fill="#F7C98B"/>'
    '<circle cx="148" cy="108" r="7" fill="#9FD4AE"/>'
    '<circle cx="132" cy="118" r="7" fill="#97CBEF"/>'
    '<g transform="rotate(-12 86 40)"><rect x="70" y="24" width="34" height="34" rx="9" fill="#F7C98B"/>'
    '<text x="87" y="48" text-anchor="middle" font-family="${AFonts.ui}" font-weight="700" font-size="18" fill="#7A4700">Ə</text></g>'
    '<g transform="rotate(10 140 44)"><rect x="124" y="28" width="32" height="32" rx="9" fill="#B9A6F2"/>'
    '<text x="140" y="51" text-anchor="middle" font-family="${AFonts.ui}" font-weight="700" font-size="17" fill="#3D2780">A</text></g>'
    '<g transform="rotate(-6 100 156)"><rect x="86" y="144" width="26" height="26" rx="7" fill="#FF8D89"/></g>'
    '</svg>';

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

// ── tiles ──

/// CSS `filter: grayscale(1)` colour matrix (Filter Effects spec).
const ColorFilter _grayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// v4 tool card: 160° gradient (c1 → c2), white halo, tinted circle, two sparkles, the tilted white icon box with a
/// coloured dot, optional PRO chip and the name at the bottom. [grid] = the 2-column filtered grid (136px, 14px
/// padding, 14px name); otherwise the 120×144 row card. Unavailable tools fade to 0.45 in grayscale.
class _HubTile extends StatefulWidget {
  const _HubTile({
    super.key,
    required this.tool,
    required this.palette,
    required this.grid,
    required this.available,
    required this.locked,
    required this.hint,
    required this.limitedHint,
    required this.semanticLabel,
    required this.onTap,
  });

  final HubTool tool;
  final List<Color> palette;
  final bool grid;
  final bool available;
  final bool locked;
  final String? hint;
  final bool limitedHint;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  State<_HubTile> createState() => _HubTileState();
}

class _HubTileState extends State<_HubTile> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  late double _from = widget.available ? 1 : 0.45;
  late double _to = _from;

  @override
  void didUpdateWidget(_HubTile old) {
    super.didUpdateWidget(old);
    final target = widget.available ? 1.0 : 0.45;
    if (target != _to) {
      _from = _opacity;
      _to = target;
      if (animationsDisabled(context)) {
        _from = target;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  double get _opacity => _from + (_to - _from) * ACurves.framerDefault.transform(_c.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tile = _body(context);
    return AnimatedBuilder(
      animation: _c,
      child: tile,
      builder: (context, child) => Opacity(opacity: _opacity.clamp(0.0, 1.0), child: child),
    );
  }

  Widget _body(BuildContext context) {
    final tool = widget.tool;
    final grid = widget.grid;
    final c1 = widget.palette[0], c2 = widget.palette[1], c3 = widget.palette[2], fg = widget.palette[3];
    final box = grid ? 52.0 : 54.0;
    final iconTop = 14.0;
    final hintStyle = V4.t(10, weight: FontWeight.w600, height: 1.25);
    Widget body = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: V4.linear(160, [c1, c2])),
      child: Stack(children: [
        Positioned(
          right: -30,
          top: -30,
          child: Container(width: 120, height: 120, decoration: const BoxDecoration(color: V4Auto(0x80FFFFFF), shape: BoxShape.circle)),
        ),
        Positioned(
          left: -18,
          top: grid ? 56 : 58,
          child: Container(width: 46, height: 46, decoration: BoxDecoration(color: c3.withValues(alpha: 0.45), shape: BoxShape.circle)),
        ),
        Positioned(
          left: grid ? 96 : 82,
          top: 16,
          child: SvgPicture.string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 14 14"><path d="$_starPath" fill="${_hex(c3)}"/></svg>', width: 14, height: 14),
        ),
        if (!grid)
          Positioned(
            left: 96,
            top: 58,
            child: SvgPicture.string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 14 14"><path d="$_starPath" fill="#FFFFFF"/></svg>', width: 9, height: 9),
          ),
        Positioned(
          left: 12,
          top: iconTop,
          child: Transform.rotate(
            angle: -6 * math.pi / 180,
            child: Container(
              width: box,
              height: box,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(18), boxShadow: [v4Shadow(10, 20, const V4Auto(0x1F782837))]),
              child: AIcon(tool.icon, size: grid ? 25 : 26, color: fg, strokeWidth: 1.7),
            ),
          ),
        ),
        Positioned(
          left: grid ? 50 : 52,
          top: grid ? 48 : 50,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle, border: Border.all(color: V4.white, width: 3)),
          ),
        ),
        if (widget.locked)
          Positioned(
            right: grid ? 12 : 8,
            top: grid ? 12 : 8,
            child: Container(
              height: grid ? 24 : 20,
              padding: EdgeInsets.symmetric(horizontal: grid ? 8 : 6),
              decoration: BoxDecoration(color: const V4Auto(0xE6FFFFFF), borderRadius: BorderRadius.circular(grid ? 12 : 10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!grid) ...[const V4Svg(_crownSvg, size: 11, color: V4.deep), const SizedBox(width: 2)],
                Text('PRO', style: V4.t(grid ? 10 : 9, weight: FontWeight.w700, color: V4.deep, height: 1)),
              ]),
            ),
          ),
        Positioned(
          left: grid ? 14 : 12,
          right: grid ? 14 : 12,
          bottom: grid ? 14 : 12,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(
              tool.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: V4.t(grid ? 14 : 12.5, weight: FontWeight.w600, height: 1.25),
            ),
            if (widget.hint != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(widget.hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: hintStyle.copyWith(color: V4.soft))),
            if (widget.limitedHint)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(tr('hub_tools_free_limited', 'Pulsuz · limitli'), maxLines: 1, overflow: TextOverflow.ellipsis, style: hintStyle.copyWith(color: V4.greenInk)),
              ),
          ]),
        ),
      ]),
    );
    if (!widget.available) body = ColorFiltered(colorFilter: _grayscale, child: body);
    return Semantics(
      button: true,
      enabled: widget.available,
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: PressScale(scale: 0.97, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: body)),
    );
  }
}

/// Loading skeleton: a 120×16 bar and a row of pulsing 120×144 cards (`animate-pulse`: opacity 1 → .5 → 1 every 2 s,
/// `cubic-bezier(.4, 0, .6, 1)`; held still under reduced motion).
class _HubSkeleton extends StatefulWidget {
  const _HubSkeleton();
  @override
  State<_HubSkeleton> createState() => _HubSkeletonState();
}

class _HubSkeletonState extends State<_HubSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 2));
  static const Cubic _curve = Cubic(0.4, 0, 0.6, 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsDisabled(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _opacity(double t) => t < 0.5 ? 1 - 0.5 * _curve.transform(t * 2) : 0.5 + 0.5 * _curve.transform((t - 0.5) * 2);

  @override
  Widget build(BuildContext context) {
    Widget pulse(Widget child) => AnimatedBuilder(animation: _c, child: child, builder: (_, c) => Opacity(opacity: _opacity(_c.value), child: c));
    final card = Container(width: 120, height: 144, decoration: BoxDecoration(color: const V4Auto(0x99FFFFFF), borderRadius: BorderRadius.circular(22)));
    Widget row() => ClipRect(
          child: OverflowBox(
            alignment: AlignmentDirectional.centerStart,
            maxWidth: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 4; i++) ...[if (i > 0) const SizedBox(width: 10), pulse(card)],
              ]),
            ),
          ),
        );
    Widget bar() => Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: pulse(Container(width: 120, height: 16, decoration: BoxDecoration(color: const V4Auto(0x99FFFFFF), borderRadius: BorderRadius.circular(8)))),
          ),
        );
    return Semantics(
      label: tr('hub_tools_loading', 'Alətlər yüklənir'),
      container: true,
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          bar(),
          SizedBox(height: 144, child: row()),
          bar(),
          SizedBox(height: 144, child: row()),
        ]),
      ),
    );
  }
}


/// framer `initial={{ opacity: 0 }} animate={{ opacity: 1 }}` (300 ms default tween).
class _FadeIn extends StatefulWidget {
  const _FadeIn({required this.child});
  final Widget child;
  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsDisabled(context)) {
      _c.value = 1;
    } else if (_c.value == 0 && !_c.isAnimating) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: CurvedAnimation(parent: _c, curve: ACurves.framerDefault), child: widget.child);
}
