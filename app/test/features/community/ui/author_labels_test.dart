// Ported from: src/lib/supermama/labels.ts (createLabelBatcher), src/components/supermama/SupermamaLabel.tsx (flag
//              community_label), src/components/community/PostCard.tsx (`{!isAnonymous && <SupermamaLabel />}`), plus the
//              Flutter-only professional badges of UserBadge (badge_type expert / gynecologist / pediatrician).
import 'package:anacan/core/auth/auth.dart';
import 'package:anacan/core/cache/cache.dart';
import 'package:anacan/design/design.dart';
import 'package:anacan/features/community/community_slots.dart';
import 'package:anacan/features/community/data/community_backend.dart';
import 'package:anacan/features/community/ui/post_card.dart';
import 'package:anacan/features/community/ui/user_badge.dart';
import 'package:anacan/features/settings/ui/settings_ui.dart' show cssUpper;
import 'package:anacan/features/supermama/data/api.dart';
import 'package:anacan/features/supermama/data/flags.dart';
import 'package:anacan/features/supermama/data/labels.dart';
import 'package:anacan/features/supermama/supermama_providers.dart';
import 'package:anacan/features/supermama/ui/supermama_label.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../supermama/supermama_logic_test.dart' show FakeBackend;
import '../support/community_fakes.dart';

final CRow _post = {
  'id': 'post', 'user_id': 'author', 'group_id': null, 'content': 'Discussion', 'media_urls': <String>[], //
  'likes_count': 0, 'comments_count': 1, 'is_pinned': false, 'is_anonymous': false,
  'created_at': '2026-09-14T00:00:00Z', 'language': 'az', 'author': {'name': 'Author', 'avatar_url': null, 'badge_type': 'gynecologist'},
};
final CRow _comment = {
  'id': 'comment-0', 'post_id': 'post', 'user_id': 'commenter', 'parent_comment_id': null, //
  'content': 'Reply', 'likes_count': 0, 'created_at': '2026-09-14T00:01:00Z',
  'author': {'name': 'Commenter', 'avatar_url': null, 'badge_type': 'pediatrician'},
};

void main() {
  group('professional badges (badge_type set by admins)', () {
    test('expert, gynecologist and pediatrician are badges of their own; unknown types stay hidden', () {
      expect(UserBadge.kinds('expert', null), ['expert']);
      expect(UserBadge.kinds('gynecologist', true), ['gynecologist', 'premium']);
      expect(UserBadge.kinds('pediatrician', false), ['pediatrician']);
      expect(UserBadge.kinds('doctor', null), isEmpty);
      expect(UserBadge.kinds('user', null), isEmpty);
    });

    test('labels follow the language (English, then Azerbaijani for languages without their own text)', () {
      expect(professionalBadgeLabel('expert', 'az'), 'Ekspert');
      expect(professionalBadgeLabel('gynecologist', 'az'), 'Ginekoloq');
      expect(professionalBadgeLabel('pediatrician', 'az'), 'Pediatr');
      expect(professionalBadgeLabel('gynecologist', 'en'), 'Gynecologist');
      expect(professionalBadgeLabel('pediatrician', 'ru'), 'Педиатр');
      expect(professionalBadgeLabel('expert', 'tr'), 'Uzman');
      expect(professionalBadgeLabel('pediatrician', 'de'), 'Pediatrician');
    });

    testWidgets('render with their own label and icon next to Premium', (tester) async {
      await pumpCommunity(tester, const Column(children: [
        UserBadge(type: 'expert', premium: true),
        UserBadge(type: 'gynecologist'),
        UserBadge(type: 'pediatrician'),
      ]), overrides: communityOverrides(backend: FakeCommunityBackend()));
      expect(find.text(cssUpper('Ekspert')), findsOneWidget);
      expect(find.text(cssUpper('Ginekoloq')), findsOneWidget);
      expect(find.text(cssUpper('Pediatr')), findsOneWidget);
      expect(find.text(cssUpper('Premium')), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AIcon && w.icon == AIcons.award), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AIcon && w.icon == AIcons.stethoscope), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AIcon && w.icon == AIcons.baby), findsOneWidget);
      await flushCommunity(tester);
    });
  });

  group('SmLabelBatcher', () {
    test('batches lookups into one call, caches the answer and treats failures as "not staff"', () async {
      final calls = <List<String>>[];
      final batcher = SmLabelBatcher((ids) async {
        calls.add(ids);
        return ['b'];
      }, delay: Duration.zero);
      final answers = await Future.wait([batcher.isStaff('a'), batcher.isStaff('b'), batcher.isStaff('a')]);
      expect(answers, [false, true, false]);
      expect(calls, [
        ['a', 'b'],
      ]);
      expect(await batcher.isStaff('b'), isTrue);
      expect(calls, hasLength(1), reason: 'cached for the session');

      final failing = SmLabelBatcher((ids) async => throw StateError('offline'), delay: Duration.zero);
      expect(await failing.isStaff('x'), isFalse);
    });

    test('sends at most 200 ids per call; the rest follow in the next call', () async {
      final calls = <List<String>>[];
      final batcher = SmLabelBatcher((ids) async {
        calls.add(ids);
        return [ids.last];
      }, delay: Duration.zero);
      final answers = await Future.wait([for (var i = 0; i < 250; i++) batcher.isStaff('u$i')]);
      expect(calls.map((c) => c.length), [200, 50]);
      expect(answers[199], isTrue);
      expect(answers[249], isTrue);
      expect(answers.where((v) => v), hasLength(2));
    });
  });

  group('author labels in post and comment rows', () {
    late FakeCommunityBackend backend;
    late QueryClient client;

    setUp(() {
      client = QueryClient(defaults: const QueryDefaults(retry: noRetry, staleTime: Duration(days: 365000)));
      backend = FakeCommunityBackend();
      backend.onGetUser = () async => 'viewer';
      backend.onRpc = (fn, params) async => fn == 'community_comments_v2'
          ? [
              {for (final e in _comment.entries) if (e.key != 'author') e.key: e.value},
            ]
          : null;
      backend.onProfileCards = (ids) async => {
            'commenter': {'user_id': 'commenter', 'name': 'Commenter', 'badge_type': 'pediatrician'},
          };
    });

    Future<void> mount(WidgetTester tester, CRow post, List<Override> extra) async {
      client.setQueryDataValue(['post-comments', 'post'], [_comment]);
      await pumpCommunity(
        tester,
        Center(child: SingleChildScrollView(child: PostCard(post: post, forceShowComments: true))),
        overrides: [
          ...communityOverrides(
            backend: backend,
            client: client,
            userId: 'viewer',
            profile: Profile({'id': 'p-viewer', 'user_id': 'viewer', 'name': 'Reader'}),
          ),
          ...extra,
        ],
      );
      await tester.pump();
    }

    testWidgets('the community slot gets the post and comment author ids (never for an anonymous post)', (tester) async {
      final seen = <String?>[];
      final slot = communityAuthorLabelProvider.overrideWithValue((context, userId) {
        seen.add(userId);
        return Text('label:$userId');
      });
      await mount(tester, _post, [slot]);
      expect(find.text('label:author'), findsWidgets);
      expect(find.text('label:commenter'), findsWidgets);
      expect(find.text(cssUpper('Ginekoloq')), findsWidgets);
      await flushCommunity(tester);

      seen.clear();
      await mount(tester, {..._post, 'is_anonymous': true}, [slot]);
      expect(seen, isNot(contains('author')));
      await flushCommunity(tester);
    });

    testWidgets('without wiring nothing is shown (isolated community trees)', (tester) async {
      await mount(tester, _post, const []);
      expect(find.byType(SupermamaLabel), findsNothing);
      await flushCommunity(tester);
    });

    Future<FakeBackend> mountSupermama(WidgetTester tester, {required bool flagOn}) async {
      final sm = FakeBackend()..answers['supermama_staff_labels_v1'] = (params) => ['author'];
      await mount(tester, _post, [
        communityAuthorLabelProvider.overrideWithValue(supermamaCommunityLabelSlot),
        supermamaApiProvider.overrideWithValue(SupermamaApi(sm)),
        supermamaFlagsProvider.overrideWithValue(parseSupermamaFlags({'enabled': true, 'community_label': flagOn})),
      ]);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      return sm;
    }

    testWidgets('shows "Supermama" next to staff authors with one batched lookup while the flag is on', (tester) async {
      final sm = await mountSupermama(tester, flagOn: true);
      expect(find.byKey(const ValueKey('supermama-label')), findsWidgets);
      final labelCalls = sm.calls.where((c) => c.$1 == 'supermama_staff_labels_v1').toList();
      expect(labelCalls, hasLength(1));
      expect((labelCalls.single.$2!['p_users'] as List).toSet(), {'author', 'commenter'});
      // The comment author is not staff: exactly the post author's rows carry the label.
      for (final label in find.byKey(const ValueKey('supermama-label')).evaluate()) {
        final state = label.findAncestorStateOfType<State<SupermamaLabel>>();
        expect(state!.widget.userId, 'author');
      }
      await flushCommunity(tester);
    });

    testWidgets('asks nothing and shows nothing while the community_label flag is off', (tester) async {
      final sm = await mountSupermama(tester, flagOn: false);
      expect(find.byKey(const ValueKey('supermama-label')), findsNothing);
      expect(sm.calls.where((c) => c.$1 == 'supermama_staff_labels_v1'), isEmpty);
      await flushCommunity(tester);
    });
  });

  test('SupermamaFlags exposes community_label', () {
    expect(parseSupermamaFlags({'enabled': true, 'community_label': true}).communityLabel, isTrue);
    expect(parseSupermamaFlags({'enabled': false, 'community_label': true}).communityLabel, isFalse);
    expect(SupermamaFlags.off.communityLabel, isFalse);
  });
}
