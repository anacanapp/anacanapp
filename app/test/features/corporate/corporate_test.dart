// Ported from: src/lib/corporate.test.ts (codes, links, pending code, error texts) plus Dart-side cases for
//              src/components/corporate/CorporateJoinDialog.tsx, CorporateRedeemer.tsx and the profile row.
import 'package:anacan/app/deep_links.dart';
import 'package:anacan/core/auth/auth.dart';
import 'package:anacan/core/cache/cache.dart';
import 'package:anacan/core/data/db.dart';
import 'package:anacan/features/corporate/data/corporate.dart';
import 'package:anacan/features/corporate/register.dart' show corporateProfileRow;
import 'package:anacan/features/corporate/ui/corporate_join_dialog.dart';
import 'package:anacan/features/corporate/ui/corporate_redeemer.dart';
import 'package:anacan/state/local_store.dart';
import 'package:anacan/state/persisted_store.dart' show localStoreProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../community/support/community_fakes.dart' show communityUser, flushCommunity, pumpCommunity;

/// Answers corporate-join with [join] and corporate_my_membership_v1 with [membership].
class FakeCorporateBackend implements CorporateBackend {
  FakeCorporateBackend({this.join, this.membership});
  DbResult<Object?> Function(Map<String, Object?> body)? join;
  Object? membership;
  final List<Map<String, Object?>> joins = [];
  int membershipCalls = 0;

  @override
  Future<DbResult<Object?>> invoke(String name, Object? body) async {
    expect(name, 'corporate-join');
    final map = Map<String, Object?>.from(body! as Map);
    joins.add(map);
    return join?.call(map) ?? const DbResult(error: 'offline');
  }

  @override
  Future<DbResult<Object?>> rpc(String fn, [Map<String, dynamic>? params]) async {
    expect(fn, 'corporate_my_membership_v1');
    membershipCalls++;
    return DbResult(data: membership ?? {'account': null});
  }
}

DbResult<Object?> ok(Map<String, Object?> data) => DbResult(data: data);

void main() {
  group('codes and links', () {
    test('normalizes typed codes and rejects what cannot be one', () {
      expect(normalizeCorpCode(' ac-7kq2 m9xp '), 'AC-7KQ2M9XP');
      expect(normalizeCorpCode('ABC'), isNull, reason: 'at least 4 characters');
      expect(normalizeCorpCode('-ABCD'), isNull);
      expect(normalizeCorpCode('AB_CD'), isNull);
      expect(normalizeCorpCode(null), isNull);
      expect(normalizeCorpCode('A' * 33), isNull);
    });

    test('reads the company code of /sirket links (web, universal link, anacan scheme, ?kod=)', () {
      expect(corpCodeFromUrl('https://app.anacan.az/sirket/ac-7kq2m9xp'), 'AC-7KQ2M9XP');
      expect(corpCodeFromUrl('https://anacan.az/Sirket/AC-1234/'), 'AC-1234');
      expect(corpCodeFromUrl('anacan://sirket/AC-1234'), 'AC-1234');
      expect(corpCodeFromUrl('https://app.anacan.az/sirket?kod=ac-5555'), 'AC-5555');
      expect(corpCodeFromUrl('https://app.anacan.az/sirket'), isNull);
      expect(corpCodeFromUrl('https://app.anacan.az/sirketler/AC-1234'), isNull);
      expect(corpCodeFromUrl('https://app.anacan.az/h/GIFT2026'), isNull);
    });

    test('keeps a pending code for 30 days, then drops it', () {
      final store = LocalStore.memory();
      final now = DateTime(2026, 12, 1);
      expect(savePendingCorp(store, 'ac-1234', now: now), 'AC-1234');
      expect(readPendingCorp(store, now: now.add(const Duration(days: 29))), 'AC-1234');
      expect(readPendingCorp(store, now: now.add(const Duration(days: 31))), isNull);
      expect(store.readJson(kPendingCorpKey), isNull);
      expect(savePendingCorp(store, 'x'), isNull);
      savePendingCorp(store, 'AC-9999');
      clearPendingCorp(store);
      expect(readPendingCorp(store), isNull);
    });

    test('incoming links: promo first, then the company link, then the shell', () {
      final saved = <String>[];
      IncomingLinkKind route(String url) => routeIncomingLink(url,
          completeOAuth: (_) async => true, savePromo: (c) => saved.add('promo $c'), saveCorp: (c) => saved.add('corp $c'), openUrl: (_) => true);
      expect(route('anacan://h/GIFT2026'), IncomingLinkKind.promo);
      expect(route('anacan://sirket/AC-1234'), IncomingLinkKind.corporate);
      expect(route('https://app.anacan.az/sirket/ac-7kq2m9xp'), IncomingLinkKind.corporate);
      expect(route('anacan://tool/names'), IncomingLinkKind.appLink);
      expect(saved, ['promo GIFT2026', 'corp AC-1234', 'corp AC-7KQ2M9XP']);
    });
  });

  group('server answers', () {
    test('parses joined, sent and refused answers; anything else is "unavailable"', () async {
      final backend = FakeCorporateBackend();
      Future<CorpResult> answer(DbResult<Object?> r) {
        backend.join = (_) => r;
        return corporateJoin(backend, {'action': 'code', 'code': 'AC-1234'});
      }

      expect(await answer(ok({'ok': true, 'account': 'Acme', 'ends_at': '2027-06-30T00:00:00Z', 'already': false})),
          const CorpResult.joined(account: 'Acme', endsAt: '2027-06-30T00:00:00Z'));
      expect(await answer(ok({'ok': true, 'account': 'Acme', 'already': true})), const CorpResult.joined(account: 'Acme', already: true));
      expect(await answer(ok({'ok': true, 'sent': true, 'account': 'Acme'})), const CorpResult.sent(account: 'Acme'));
      expect(await answer(ok({'ok': false, 'error': 'rate_limited', 'retry_in': 42})), const CorpResult.failed('rate_limited', retryIn: 42));
      expect(await answer(ok({'error': 'invalid_payload'})), const CorpResult.failed('unavailable'));
      expect(await answer(const DbResult(error: 'HTTP 401')), const CorpResult.failed('unavailable'));
      expect(backend.joins.first, {'action': 'code', 'code': 'AC-1234'});
    });

    test('membership: an RPC answer, or "none" on errors', () async {
      final backend = FakeCorporateBackend(membership: {'account': 'Acme', 'ends_at': '2027-06-30T00:00:00Z', 'live': true});
      final member = await fetchCorporateMembership(backend);
      expect(member.isMember, isTrue);
      expect(member.premiumActive, isTrue);
      expect((await fetchCorporateMembership(FakeCorporateBackend(membership: {'account': null}))).isMember, isFalse);
      expect(CorpMembership.fromJson({'account': 'Acme', 'live': false}).premiumActive, isFalse);
    });

    test('error texts match the React copy (az and en)', () {
      String text(String error, [String lang = 'az', int? retry]) => corpErrorText(CorpResult.failed(error, retryIn: retry), lang);
      expect(text('corp_code_not_found'), 'Kod tapılmadı.');
      expect(text('corp_not_found'), 'Kod tapılmadı.');
      expect(text('corp_code_inactive'), 'Bu kod artıq aktiv deyil.');
      expect(text('corp_full'), 'Şirkətinizin bütün yerləri dolub. İnsan resursları şöbəsinə müraciət edin.');
      expect(text('corp_other_employer'), 'Siz artıq başqa şirkətin proqramındasınız.');
      expect(text('expired'), 'Kodun vaxtı bitib. Yenisini istəyin.');
      expect(text('rate_limited', 'az', 30), 'Bir azdan yenidən yoxlayın (30 san.).');
      expect(text('rate_limited', 'en'), 'Please try again shortly (60 s).');
      expect(text('unavailable', 'en'), 'Something went wrong. Please try again later.');
      expect(text('corp_code_full', 'ru'), 'Лимит этого кода исчерпан. Обратитесь в отдел кадров.');
      expect(text('wrong_code', 'tr'), 'Kod yanlış.');
      expect(text('corp_inactive', 'de'), 'The company programme is not active right now.', reason: 'other languages read English');
      expect(kCorpFinalErrors, containsAll(['corp_code_not_found', 'corp_other_employer']));
      expect(kCorpFinalErrors, isNot(contains('unavailable')));
    });

    test('profile row: Premium with the until date while the employer pays, the title otherwise', () {
      final live = corporateProfileRow(const CorpMembership(account: 'Acme', endsAt: '2027-06-30T12:00:00Z', live: true), 'az');
      expect(live.id, 'company-programme');
      expect(live.label, 'Şirkət proqramı');
      expect(live.sub, startsWith('Premium · '));
      expect(live.sub, contains('2027'));
      expect(corporateProfileRow(const CorpMembership(account: 'Acme', live: false), 'en').sub, isNull);
      expect(corporateProfileRow(null, 'en').label, 'Company programme');
    });
  });

  group('join dialog', () {
    late FakeCorporateBackend backend;
    late QueryClient client;
    late LocalStore store;

    setUp(() {
      backend = FakeCorporateBackend();
      client = QueryClient(defaults: const QueryDefaults(retry: noRetry));
      store = LocalStore.memory();
    });

    List<Override> overrides() => [
          localStoreProvider.overrideWithValue(store),
          queryClientProvider.overrideWithValue(client),
          authUserProvider.overrideWithValue(communityUser('employee')),
          corporateBackendProvider.overrideWithValue(backend),
        ];

    Future<void> open(WidgetTester tester) async {
      await pumpCommunity(
        tester,
        Builder(builder: (context) => GestureDetector(onTap: () => showCorporateJoinDialog(context), child: const Text('open'))),
        overrides: overrides(),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    }

    testWidgets('joins with a typed code, refreshes Premium and closes', (tester) async {
      backend.join = (_) => ok({'ok': true, 'account': 'Acme', 'ends_at': '2027-06-30T00:00:00Z', 'already': false});
      client.setQueryDataValue(['premium-access-v1', 'employee'], true);
      client.setQueryDataValue(['subscription', 'employee'], true);
      savePendingCorp(store, 'AC-0000');
      await open(tester);
      expect(find.text('Şirkət proqramı'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('corp-code-input')), 'ac-7kq2m9xp');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('corp-join')));
      await tester.pump();
      await tester.pump();
      expect(backend.joins.single, {'action': 'code', 'code': 'AC-7KQ2M9XP', 'language': 'az'});
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Hazırdır! Acme proqramı ilə Premium aktivdir.'), findsOneWidget);
      expect(find.byKey(const ValueKey('corp-code-input')), findsNothing, reason: 'the dialog closed');
      bool invalidated(List<Object?> k) => client.findAll(QueryFilters(queryKey: k, exact: true)).single.state.isInvalidated;
      expect(invalidated(['premium-access-v1', 'employee']), isTrue, reason: 'Premium state refreshes after joining');
      expect(invalidated(['subscription', 'employee']), isTrue);
      expect(readPendingCorp(store), isNull, reason: 'a joined programme drops the saved QR code');
      await flushCommunity(tester);
    });

    testWidgets('shows the server refusal in the dialog', (tester) async {
      backend.join = (_) => ok({'ok': false, 'error': 'corp_code_full'});
      await open(tester);
      await tester.enterText(find.byKey(const ValueKey('corp-code-input')), 'AC-1234');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('corp-join')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Bu kodun limiti dolub. Şirkətinizin insan resursları şöbəsinə müraciət edin.'), findsOneWidget);
      expect(find.byKey(const ValueKey('corp-code-input')), findsOneWidget);
      await flushCommunity(tester);
    });

    testWidgets('work e-mail: sends a code, then confirms the 6 digits', (tester) async {
      backend.join = (body) => body['action'] == 'email_start'
          ? ok({'ok': true, 'sent': true, 'account': 'Acme'})
          : ok({'ok': false, 'error': 'wrong_code'});
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('corp-tab-email')));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('corp-email-input')), ' ana@acme.az ');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('corp-send')));
      await tester.pump();
      await tester.pump();
      expect(find.text('ana@acme.az ünvanına 6 rəqəmli kod göndərdik.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('corp-otp-input')), '12a3456');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('corp-confirm')));
      await tester.pump();
      await tester.pump();
      expect(backend.joins.last, {'action': 'email_confirm', 'email': 'ana@acme.az', 'code': '123456', 'language': 'az'});
      expect(find.text('Kod səhvdir.'), findsOneWidget);
      await flushCommunity(tester);
    });

    testWidgets('a member sees the company and until when Premium is active instead of the form', (tester) async {
      backend.membership = {'account': 'Acme', 'ends_at': '2027-06-30T12:00:00Z', 'live': true, 'joined_at': '2026-12-01T00:00:00Z'};
      await open(tester);
      await tester.pump();
      expect(find.text('Acme proqramındasınız'), findsOneWidget);
      expect(find.textContaining('tarixinədək aktivdir.'), findsOneWidget);
      expect(find.byKey(const ValueKey('corp-code-input')), findsNothing);
      await flushCommunity(tester);
    });
  });

  group('redeemer (saved QR code)', () {
    Future<(FakeCorporateBackend, LocalStore)> run(WidgetTester tester, DbResult<Object?> answer) async {
      final backend = FakeCorporateBackend(join: (_) => answer);
      final store = LocalStore.memory();
      savePendingCorp(store, 'AC-1234');
      await pumpCommunity(tester, const CorporateRedeemer(), overrides: [
        localStoreProvider.overrideWithValue(store),
        queryClientProvider.overrideWithValue(QueryClient(defaults: const QueryDefaults(retry: noRetry))),
        authUserProvider.overrideWithValue(communityUser('employee')),
        corporateBackendProvider.overrideWithValue(backend),
      ]);
      await tester.pump();
      await tester.pump();
      return (backend, store);
    }

    testWidgets('joins once signed in and drops the code', (tester) async {
      final (backend, store) = await run(tester, ok({'ok': true, 'account': 'Acme', 'already': true}));
      expect(backend.joins.single, {'action': 'code', 'code': 'AC-1234', 'language': 'az'});
      expect(readPendingCorp(store), isNull);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Siz artıq Acme proqramındasınız.'), findsOneWidget);
      await flushCommunity(tester);
    });

    testWidgets('a final refusal drops the code with the error text', (tester) async {
      final (_, store) = await run(tester, ok({'ok': false, 'error': 'corp_other_employer'}));
      expect(readPendingCorp(store), isNull);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Siz artıq başqa şirkətin proqramındasınız.'), findsOneWidget);
      await flushCommunity(tester);
    });

    testWidgets('a network failure keeps the code for the next start', (tester) async {
      final (_, store) = await run(tester, const DbResult(error: 'offline'));
      expect(readPendingCorp(store), 'AC-1234');
      await flushCommunity(tester);
    });
  });
}
