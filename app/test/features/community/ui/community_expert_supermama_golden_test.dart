// Golden: the community feed with a post from a gynecologist (badge_type 'gynecologist') who is also Supermama staff
// (supermama_staff_labels_v1, flag community_label). Name, tick, GİNEKOLOQ badge and the compact Supermama mark beside
// it; a staff author without a professional badge keeps the "Supermama" pill. 390×844 light az, like community_feed.
import 'package:anacan/core/auth/auth.dart' show Profile;
import 'package:anacan/core/cache/cache.dart';
import 'package:anacan/design/gallery.dart' show GalleryFrame;
import 'package:anacan/features/community/community_slots.dart';
import 'package:anacan/features/community/ui/community_post_feed.dart' show communityOnlineProvider;
import 'package:anacan/features/community/ui/community_screen.dart';
import 'package:anacan/features/supermama/data/api.dart';
import 'package:anacan/features/supermama/data/flags.dart';
import 'package:anacan/features/supermama/supermama_providers.dart';
import 'package:anacan/features/supermama/ui/sm_ui.dart' show kSmMark;
import 'package:anacan/features/supermama/ui/supermama_label.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../design/harness.dart';
import '../../supermama/supermama_logic_test.dart' show FakeBackend;
import '../support/community_fakes.dart';

void main() {
  setUpAll(() async {
    await loadAnacanFonts();
    await loadV4UiFont();
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('golden: community feed, gynecologist who is Supermama staff (390×844 light az)', (tester) async {
    final now = DateTime.now().toUtc();
    String ago(num hours) => now.subtract(Duration(minutes: (hours * 60).round())).toIso8601String();
    final members = <Map<String, dynamic>>[
      {'user_id': 'm1', 'name': 'Dr. Səbinə Məmmədova', 'life_stage': 'mommy', 'badge_type': 'gynecologist', 'is_premium': false, 'is_verified': true},
      {'user_id': 'm2', 'name': 'Günel Əliyeva', 'life_stage': 'bump', 'badge_type': null, 'is_premium': true, 'is_verified': false},
      {'user_id': 'm3', 'name': 'Nərmin Hüseynova', 'life_stage': 'mommy', 'badge_type': null, 'is_premium': false, 'is_verified': true},
      {'user_id': 'm4', 'name': 'Aysel Quliyeva', 'life_stage': 'mommy', 'badge_type': null, 'is_premium': true, 'is_verified': false},
    ];
    const texts = [
      'Salam, əziz analar! Bu həftə hamiləlikdə yuxu və istirahət haqqında suallarınızı cavablandıracağam. Suallarınızı şərhlərdə yazın 🌸',
      '24-cü həftədəyik! Kimdə bel ağrısı var, nə kömək edir? 🤰',
      'Supermama kursunda bugünkü dərs çox faydalı oldu, hamıya tövsiyə edirəm!',
      'Qızım bu gün ilk dəfə öz-özünə oturdu 😍 6 ay necə tez keçdi!',
    ];
    final posts = <Map<String, dynamic>>[
      for (var i = 0; i < 4; i++)
        {
          'id': 'post-$i', 'user_id': members[i]['user_id'], 'content': texts[i], 'language': 'az', 'media_urls': <String>[], //
          'is_anonymous': false, 'is_active': true, 'is_pinned': false, 'comments_locked': false, 'group_id': null,
          'tagged_group_ids': <String>[], 'likes_count': [42, 24, 11, 57][i], 'comments_count': [19, 8, 3, 15][i],
          'created_at': ago([1, 2.5, 6, 20][i]), 'updated_at': ago([1, 2.5, 6, 20][i]),
        },
    ];
    final cards = <String, Map<String, dynamic>>{for (final m in members) '${m['user_id']}': m};
    final backend = FakeCommunityBackend();
    backend.onGetUser = () async => 'viewer';
    backend.onProfileCards = (ids) async => cards;
    backend.onRpc = (fn, params) async => fn == 'get_community_feed_v2' ? posts : null;
    // m1 (gynecologist) and m3 (no professional badge) are Supermama staff.
    final sm = FakeBackend()..answers['supermama_staff_labels_v1'] = (params) => ['m1', 'm3'];

    await pumpCommunity(
      tester,
      const CommunityScreenPage(screen: CommunityScreen(onOpenNotifications: _noop)),
      overrides: [
        ...communityOverrides(
          backend: backend,
          userId: 'viewer',
          profile: Profile({'id': 'p-viewer', 'user_id': 'viewer', 'name': 'Leyla'}),
          client: QueryClient(defaults: const QueryDefaults(retry: noRetry)),
        ),
        communityOnlineProvider.overrideWithValue(true),
        communityNotificationsUnreadProvider.overrideWithValue(2),
        communityDmUnreadProvider.overrideWithValue(0),
        communityAuthorLabelProvider.overrideWithValue(supermamaCommunityLabelSlot),
        supermamaApiProvider.overrideWithValue(SupermamaApi(sm)),
        supermamaFlagsProvider.overrideWithValue(parseSupermamaFlags({'enabled': true, 'community_label': true})),
      ],
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(find.byKey(const ValueKey('supermama-mark')), findsOneWidget);
    expect(find.byKey(const ValueKey('supermama-label')), findsOneWidget);
    // Decode the Supermama mark so it is painted in the golden.
    final ctx = tester.element(find.byKey(const ValueKey('supermama-mark')));
    await tester.runAsync(() => precacheImage(const AssetImage(kSmMark), ctx));
    await settleSvgs(tester);
    await tester.pump();
    await expectLater(find.byType(GalleryFrame), matchesGoldenFile('goldens/community_expert_supermama.png'));
    await flushCommunity(tester);
  });
}

void _noop() {}
