// Flutter-only (no React counterpart): seams of the global search sheet.
//
// Every provider has a working default over the ported features (Tools hub tiles, blog posts, AI chat prompt, shell
// navigation, analytics); tests override them.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../native/purchases/purchases_providers.dart' show analyticsSinkProvider;
import '../../shell/shell.dart' show shellProvider;
import '../ai_chat/register.dart' show aiChatFlowOpener;
import '../blog/data/use_blog.dart' show blogProvider;
import '../tools/hub/hub_inputs.dart';
import '../tools/hub/hub_model.dart';

/// The searchable tools: the Tools hub tiles of the current stage (the same stage query, eligibility and disabled
/// list as the hub), without tiles merged into another tool and without tools the user cannot open yet (other
/// stage, bump week gate). Admins get every stage; the ranking puts their stage first.
final globalSearchToolsProvider = Provider.autoDispose<({List<HubTool> tools, String? lifeStage})>((ref) {
  final c = ref.watch(toolsHubContextProvider);
  final stage = c.isAdmin || c.lifeStage == null || c.lifeStage!.isEmpty ? null : c.lifeStage;
  final configs = ref.watch(toolsHubConfigsProvider(stage)).data;
  final tiles = hubLists(buildHubTools(configs, c), configs, '').displayed;
  return (tools: [for (final t in tiles) if (isHubToolAvailable(t, c)) t], lifeStage: c.lifeStage);
}, name: 'globalSearchToolsProvider');

/// The published blog posts (country filtered, localized; `useBlog().posts`) and whether they are still loading.
final globalSearchArticlesProvider = Provider.autoDispose<({List<Map<String, dynamic>> posts, bool loading})>((ref) {
  final blog = ref.watch(blogProvider);
  return (posts: blog.posts, loading: blog.loading);
}, name: 'globalSearchArticlesProvider');

/// What a result row does.
@immutable
class GlobalSearchActions {
  const GlobalSearchActions({required this.openTool, required this.openArticle, required this.askAi, required this.log});

  /// Opens a tool like a Dashboard shortcut (the hub applies the Premium gate; back returns home).
  final void Function(String toolId) openTool;

  /// Opens `blog/<slug>`.
  final void Function(String slug) openArticle;

  /// Opens the Anacan.AI tab with [question] in the input (the user sends it; consent and Premium gates apply).
  final void Function(String question) askAi;

  /// Analytics event.
  final void Function(String name, Map<String, Object?> params) log;
}

final globalSearchActionsProvider = Provider<GlobalSearchActions>((ref) {
  return GlobalSearchActions(
    openTool: (id) => ref.read(shellProvider.notifier).openToolId(id),
    openArticle: (slug) => ref.read(shellProvider.notifier).openScreen('blog/$slug'),
    // The AI tab with the question in its input (same opener as the flow banners' `/ai-chat?prompt=`).
    askAi: aiChatFlowOpener(ref),
    log: (name, params) => ref.read(analyticsSinkProvider).logEvent(name, params),
  );
}, name: 'globalSearchActionsProvider');
