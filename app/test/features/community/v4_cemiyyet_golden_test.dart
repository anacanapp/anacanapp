// v4 "Yeni Dizayn" golden of the Community tab (artboard Cemiyyet, 390x844): the tab content framed like the
// shell (status bar 47, viewport-fixed V4PageBackground, floating bottom nav) with the real stories bar.
import 'package:anacan/core/auth/auth.dart' show Profile;
import 'package:anacan/core/cache/cache.dart';
import 'package:anacan/design/design.dart';
import 'package:anacan/design/gallery.dart' show GalleryFrame;
import 'package:anacan/features/community/community_slots.dart';
import 'package:anacan/features/community/data/community_toasts.dart';
import 'package:anacan/features/community/ui/community_post_feed.dart' show communityOnlineProvider;
import 'package:anacan/features/community/ui/community_screen.dart';
import 'package:anacan/features/community/ui/community_widgets.dart' show CommunityScope;
import 'package:anacan/features/community_stories/data/stories_backend.dart';
import 'package:anacan/features/community_stories/register.dart' show buildCommunityStoriesBar;
import 'package:anacan/shell/nav/ids.dart';
import 'package:anacan/shell/shell_inputs.dart' show BottomNavStyle;
import 'package:anacan/shell/widgets/bottom_nav_capsule.dart' show BottomNavBar;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/harness.dart';
import '../community_stories/support/stories_fakes.dart';

/// The shell frame around a sliver tab (status bar spacer, gradient, nav clearance, floating nav).
class V4CommunityFrame extends StatelessWidget {
  const V4CommunityFrame({super.key, required this.sliver});
  final Widget sliver;

  @override
  Widget build(BuildContext context) => V4PageBackground(
        child: Stack(children: [
          Positioned.fill(
            child: Column(children: [
              const SizedBox(height: 47),
              Expanded(
                child: CommunityToastListener(
                  child: CommunityScope(background: false, child: CustomScrollView(slivers: [sliver, const SliverToBoxAdapter(child: SizedBox(height: 110))])),
                ),
              ),
            ]),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: BottomNavBar(activeTab: ShellTab.community, onTabChange: (_) {}, style: BottomNavStyle.v4),
          ),
        ]),
      );
}

void main() {
  setUpAll(() async {
    await loadAnacanFonts();
    await loadV4UiFont();
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('golden: v4 Cemiyyet (390x844)', (tester) async {
    final now = DateTime.now().toUtc();
    String ago(int minutes) => now.subtract(Duration(minutes: minutes)).toIso8601String();
    final members = <String, Map<String, dynamic>>{
      'u1': {'user_id': 'u1', 'name': 'Lalə Z.', 'life_stage': 'bump', 'is_premium': false, 'is_verified': false},
      'u2': {'user_id': 'u2', 'name': 'Nigar G.', 'life_stage': 'bump', 'is_premium': false, 'is_verified': false},
      'u3': {'user_id': 'u3', 'name': 'Aynur M.', 'life_stage': 'mommy', 'is_premium': false, 'is_verified': false},
      's1': {'user_id': 's1', 'name': 'Səfurə', 'avatar_url': null},
      's2': {'user_id': 's2', 'name': 'Ayşən', 'avatar_url': null},
      's3': {'user_id': 's3', 'name': 'Firuzə', 'avatar_url': null},
      's4': {'user_id': 's4', 'name': 'Nərmin', 'avatar_url': null},
    };
    const texts = [
      '27 həftəlik hamiləyəm. D vitaminini neçənci həftəyə qədər içmək lazımdır?',
      'USM şəklimizi paylaşıram, cinsiyyət təxminlərinizi gözləyirəm',
      'Körpəniz fincandan içməyə neçə aylıqda başladı? Bizimki hələ butulkanı istəyir.',
    ];
    final posts = <Map<String, dynamic>>[
      for (var i = 0; i < 3; i++)
        {
          'id': 'post-$i', 'user_id': 'u${i + 1}', 'content': texts[i], 'language': 'az', 'media_urls': <String>[], //
          'is_anonymous': false, 'is_active': true, 'is_pinned': false, 'comments_locked': false, 'group_id': null,
          'tagged_group_ids': <String>[], 'likes_count': [4, 12, 9][i], 'comments_count': [1, 7, 15][i],
          'created_at': ago([5, 10, 60][i]), 'updated_at': ago([5, 10, 60][i]),
        },
    ];
    final stories = <Map<String, dynamic>>[
      for (var i = 1; i <= 4; i++)
        {'id': 'st$i', 'user_id': 's$i', 'media_type': 'image', 'media_url': '/s$i.png', 'created_at': ago(30 + i), 'likes_count': 0, 'view_count': 0},
    ];
    final backend = FakeCommunityBackend();
    backend.onGetUser = () async => 'viewer';
    backend.onProfileCards = (ids) async => members;
    backend.onRpc = (fn, params) async => fn == 'get_community_feed_v2' ? posts : null;
    backend.onSelect = (q) async => q.table == 'community_stories' ? stories : const <Map<String, dynamic>>[];
    await pumpCommunity(
      tester,
      const V4CommunityFrame(sliver: CommunityScreen(onOpenNotifications: _noop)),
      overrides: [
        ...communityOverrides(
          backend: backend,
          userId: 'viewer',
          profile: Profile({'id': 'p-viewer', 'user_id': 'viewer', 'name': 'Leyla'}),
          client: QueryClient(defaults: const QueryDefaults(retry: noRetry)),
        ),
        storyStorageProvider.overrideWithValue(FakeStoryStorage()),
        communityStoriesBarProvider.overrideWithValue(buildCommunityStoriesBar),
        communityOnlineProvider.overrideWithValue(true),
        communityNotificationsUnreadProvider.overrideWithValue(50),
        communityDmUnreadProvider.overrideWithValue(0),
      ],
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await settleSvgs(tester);
    await expectLater(find.byType(GalleryFrame), matchesGoldenFile('goldens/v4_cemiyyet.png'));
    await flushCommunity(tester);
  });
}

void _noop() {}
