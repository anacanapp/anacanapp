// Ported from: src/lib/supermama/flags.ts
//
// Supermama feature flags (app_settings key 'supermama', written in Admin › Supermama, read with supermama_flags_v1).
// The server already AND-s every key with `enabled`; [parseSupermamaFlags] repeats it so a malformed answer is always
// "off". Flags only hide UI: every RPC and function checks the same flag on the server.
import 'dart:convert';

import 'package:flutter/foundation.dart';

const List<String> kSupermamaFlagKeys = [
  'enabled', 'home_card', 'services', 'booking', 'requests', 'courses', 'purchase', 'free_preview', 'ask_expert',
  'promo_codes', 'push_campaigns', 'community_label', 'banner', 'website_widget',
];

@immutable
class SupermamaFlags {
  const SupermamaFlags(this._values);
  final Map<String, bool> _values;

  /// `SUPERMAMA_FLAGS_OFF`.
  static const SupermamaFlags off = SupermamaFlags({});

  bool operator [](String key) => _values[key] == true;

  bool get enabled => this['enabled'];
  bool get homeCard => this['home_card'];
  bool get services => this['services'];
  bool get booking => this['booking'];
  bool get requests => this['requests'];
  bool get courses => this['courses'];
  bool get purchase => this['purchase'];
  bool get freePreview => this['free_preview'];
  bool get askExpert => this['ask_expert'];
  bool get promoCodes => this['promo_codes'];
  bool get banner => this['banner'];
  bool get communityLabel => this['community_label'];

  Map<String, bool> toMap() => {for (final k in kSupermamaFlagKeys) k: this[k]};

  @override
  bool operator ==(Object other) => other is SupermamaFlags && mapEquals(other.toMap(), toMap());
  @override
  int get hashCode => Object.hashAll(kSupermamaFlagKeys.map((k) => this[k]));
  @override
  String toString() => 'SupermamaFlags(${toMap()})';
}

/// Strict: only a real `true` turns a feature on, and nothing is on without `enabled`. Accepts a JSON-string record too.
SupermamaFlags parseSupermamaFlags(Object? raw) {
  var value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } catch (_) {
      return SupermamaFlags.off;
    }
  }
  if (value is! Map) return SupermamaFlags.off;
  final enabled = value['enabled'] == true;
  return SupermamaFlags({for (final k in kSupermamaFlagKeys) k: enabled && value[k] == true});
}

/// `hubVisible`: the partner page is reachable when the integration is on and at least one of its sections is.
bool supermamaHubVisible(SupermamaFlags flags) =>
    flags.enabled && (flags.services || flags.booking || flags.requests || flags.courses || flags.askExpert);

/// The Tools tile (`showSupermama` of ToolsHub.tsx): not disabled for the language and the page is reachable.
bool supermamaTileVisible(SupermamaFlags flags, List<String> disabledTools) =>
    !disabledTools.contains('supermama') && supermamaHubVisible(flags);

/// The home card (`SupermamaHomeCard` + its Dashboard condition): bump and mommy only, `home_card` and a section on.
bool supermamaHomeCardVisible(SupermamaFlags flags, String? lifeStage) =>
    (lifeStage == 'bump' || lifeStage == 'mommy') && flags.homeCard && supermamaHubVisible(flags);
