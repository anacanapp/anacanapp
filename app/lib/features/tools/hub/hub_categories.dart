// v4 "Yeni Dizayn" (2026-12) Tools hub grouping: the category chips (Hamısı · Körpə · Hamiləlik · Ana · Əyləncə),
// the category rows and the featured ("Həftənin seçimi") card. Pure logic over the real [HubTool] list; the tool
// configs carry no category, so the group is derived from the canonical tool id (and the stage list as a fallback).
import 'package:flutter/foundation.dart';

import '../../../shell/nav/ids.dart' show canonicalToolId;
import '../data/tool_config.dart';
import 'hub_model.dart';

/// Category of the v4 hub. [all] is the overview (featured card + one row per category).
enum HubCategory { all, baby, pregnancy, mom, fun }

const Set<String> _fun = {'mini-games', 'cakes', 'fairy-tale', 'horoscope', 'photoshoot'};

const Set<String> _baby = {
  'vaccine-calendar', 'baby-tracker', 'cry-translator', 'solid-food-guide', 'whitenoise', 'noise-meter', 'danger-signs',
  'baby-album', 'weaning', 'nutrition', 'weather-clothing', 'safety', 'preemie-hub', 'baby-growth', 'teething',
  'parenting', 'sleep-training', 'poop-scanner', 'kid-exercises', 'play-together', 'smart-play-box', 'first-aid',
};

const Set<String> _pregnancy = {
  'kick', 'kick-counter', 'contraction', 'fetal-growth', 'names', 'blood-pressure', 'blood-sugar', 'maternity-calculator',
  'pregnancy-album', 'hospital', 'hospital-bag',
};

const Set<String> _mom = {
  'mental-health', 'mood', 'exercise', 'vitamin-tracker', 'doctors', 'recipes', 'blog', 'shopping', 'weight',
  'secondhand-market', 'mom-friendly-map', 'affiliate', 'family-finance',
};

/// The category row a tool belongs to in [c]'s stage. A pregnancy tool that is also open outside pregnancy (blood
/// pressure in the baby and cycle stages) and a baby tool open in the cycle stage (nutrition) show under "Ana üçün"
/// there, so those stages get no "Hamiləlik" / "Körpə üçün" row holding a single general tool. Tools of another stage
/// (shown to admins) keep their own row.
HubCategory hubCategoryOf(HubTool tool, [HubContext? c]) {
  final base = _baseCategory(tool);
  final stage = c?.lifeStage;
  final openHere = tool.stages == null || tool.stages!.contains(stage);
  if (c == null || stage == null || !openHere) return base;
  if (base == HubCategory.pregnancy && stage != 'bump') return HubCategory.mom;
  if (base == HubCategory.baby && stage == 'flow') return HubCategory.mom;
  return base;
}

HubCategory _baseCategory(HubTool tool) {
  final id = canonicalToolId(tool.id);
  if (_fun.contains(id)) return HubCategory.fun;
  if (_baby.contains(id)) return HubCategory.baby;
  if (_pregnancy.contains(id)) return HubCategory.pregnancy;
  if (_mom.contains(id)) return HubCategory.mom;
  final stages = tool.stages;
  if (stages != null && stages.length == 1) {
    if (stages.first == 'bump') return HubCategory.pregnancy;
    if (stages.first == 'mommy') return HubCategory.baby;
  }
  return HubCategory.mom;
}

/// The overview rows, in design order, each with its tools (empty categories are dropped).
@immutable
class HubCategoryRow {
  const HubCategoryRow(this.category, this.tools);
  final HubCategory category;
  final List<HubTool> tools;
}

/// Tools of [list] grouped into the overview rows (hero tools first inside a row, like the old sections; otherwise the
/// configured order). Tools the user cannot use in this stage move to the end of their row.
List<HubCategoryRow> hubCategoryRows(List<HubTool> list, List<ToolConfig> configs, HubContext c) => [
      for (final cat in const [HubCategory.baby, HubCategory.pregnancy, HubCategory.mom, HubCategory.fun])
        if (hubCategoryTools(list, configs, c, cat) case final tools when tools.isNotEmpty) HubCategoryRow(cat, tools),
    ];

/// Tools of one category (or every tool for [HubCategory.all]) in display order.
List<HubTool> hubCategoryTools(List<HubTool> list, List<ToolConfig> configs, HubContext c, HubCategory cat) {
  final heroOrder = {for (final t in configs.where((t) => t.isHero)) t.toolId: t.heroOrder};
  final indexed = [
    for (final (i, t) in list.indexed)
      if (cat == HubCategory.all || hubCategoryOf(t, c) == cat) (i, t),
  ];
  int rank(HubTool t) => isHubToolAvailable(t, c) ? 0 : 1;
  indexed.sort((a, b) {
    final r = rank(a.$2) - rank(b.$2);
    if (r != 0) return r;
    final ha = heroOrder.containsKey(a.$2.id) ? 0 : 1, hb = heroOrder.containsKey(b.$2.id) ? 0 : 1;
    if (ha != hb) return ha - hb;
    final h = (heroOrder[a.$2.id] ?? 0).compareTo(heroOrder[b.$2.id] ?? 0);
    return h != 0 ? h : a.$1 - b.$1;
  });
  return [for (final e in indexed) e.$2];
}

/// The featured card: the first admin hero tool (`is_hero`, lowest `hero_order`) the user can use, else the mini
/// games when they are in the list. Null = no featured card.
({HubTool tool, ToolConfig? config})? hubFeatured(List<HubTool> list, List<ToolConfig> configs, HubContext c) {
  final heroes = configs.where((t) => t.isHero).toList()..sort((a, b) => a.heroOrder.compareTo(b.heroOrder));
  for (final h in heroes) {
    for (final t in list) {
      if (t.id == h.toolId && isHubToolAvailable(t, c)) return (tool: t, config: h);
    }
  }
  for (final t in list) {
    if (t.id == 'mini-games' && isHubToolAvailable(t, c)) return (tool: t, config: configFor(configs, t.id));
  }
  return null;
}
