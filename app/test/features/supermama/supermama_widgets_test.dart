// Ported from: src/components/supermama/SupermamaGating.test.tsx (home card gating), src/components/ToolsHub.gating.test.tsx
//              (Supermama tile), plus Dart-side widget cases: the partner page when the integration is off, booking and
//              request consent, ask-an-expert safety lines and the course page Epoint purchase (hidden until Epoint
//              is ready, checkout in the browser, payment check on resume, promo codes and the QR prefill).
import 'dart:convert';

import 'package:anacan/core/auth/auth.dart';
import 'package:anacan/core/cache/cache.dart';
import 'package:anacan/core/i18n/i18n.dart' show ensureDateLocales;
import 'package:anacan/design/design.dart';
import 'package:anacan/features/home/dashboard.dart';
import 'package:anacan/features/home/home_slots.dart';
import 'package:anacan/features/supermama/data/api.dart';
import 'package:anacan/features/supermama/data/flags.dart';
import 'package:anacan/features/supermama/register.dart';
import 'package:anacan/features/supermama/supermama_providers.dart';
import 'package:anacan/features/supermama/ui/supermama_tool.dart';
import 'package:anacan/features/tools/hub/hub_model.dart';
import 'package:anacan/shell/shell.dart';
import 'package:anacan/state/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../../support/i18n_fakes.dart';
import '../home/home_fixtures.dart';
import '../home/home_test_support.dart' show HomeTestEnv, phoneSurface, settle;
import '../tools/support/tools_harness.dart' show HubHarness, cfg, configs, tearDownTree;
import 'supermama_logic_test.dart' show FakeBackend;

SupermamaFlags flags(Map<String, bool> raw) => parseSupermamaFlags(raw);

void main() {
  setUpAll(ensureDateLocales);
  setUp(installTestI18n);

  group('Tools tile (feature flags)', () {
    final rows = [cfg('recipes', 'Reseptlər')];

    test('stays out of the tile list while the flags are off; appears for bump and mommy once on', () {
      const off = HubContext(lifeStage: 'mommy', language: 'az');
      expect(buildHubTools(configs(rows), off).map((t) => t.id), isNot(contains('supermama')));
      const on = HubContext(lifeStage: 'mommy', language: 'en', supermamaVisible: true);
      final tile = buildHubTools(configs(rows), on).firstWhere((t) => t.id == 'supermama');
      expect(tile.name, 'Supermama');
      expect(tile.description, 'A studio for mums: classes, video courses and experts');
      expect(tile.stages, ['bump', 'mommy']);
      expect(tile.isPremium, isFalse, reason: 'the partner page is never behind Premium');
      expect(isHubToolAvailable(tile, const HubContext(lifeStage: 'bump', supermamaVisible: true)), isTrue);
      expect(isHubToolAvailable(tile, const HubContext(lifeStage: 'flow', supermamaVisible: true)), isFalse);
      expect(ToolId.tryParse('supermama'), ToolId.supermama);
    });

    testWidgets('the hub shows the tile only when the page is visible', (tester) async {
      final hidden = HubHarness(context: const HubContext(lifeStage: 'mommy', language: 'az'), rows: rows);
      await hidden.pump(tester);
      expect(find.text('Supermama'), findsNothing);
      await tearDownTree(tester);

      final shown = HubHarness(context: const HubContext(lifeStage: 'mommy', language: 'az', supermamaVisible: true), rows: rows);
      await shown.pump(tester);
      expect(find.text('Supermama'), findsOneWidget);
      await tearDownTree(tester);
    });

    test('the /tool/supermama link (with a QR promo code) opens the tool', () {
      final parsed = parseDeeplink('https://app.anacan.az/tool/supermama?promo=MAMA10');
      expect(parsed?.action, 'tool');
      expect(parsed?.params['tool_id'], 'supermama');
    });
  });

  group('home card gating', () {
    Future<HomeTestEnv> pumpHome(WidgetTester tester, {required String stage, required SupermamaFlags value}) async {
      final env = HomeTestEnv(
        now: fixtureNow,
        stage: stage,
        lastPeriod: fixtureLmp,
        extra: [
          supermamaFlagsProvider.overrideWithValue(value),
          homeSlotsProvider.overrideWithValue(const HomeSlots(supermamaHomeCard: supermamaHomeCardSlot)),
        ],
      );
      addTearDown(env.dispose);
      phoneSurface(tester, height: 2400);
      await tester.pumpWidget(env.wrap(Dashboard(now: () => fixtureNow)));
      await settle(tester);
      return env;
    }

    final onFlags = flags({'enabled': true, 'home_card': true, 'requests': true});

    testWidgets('renders nothing while the flags are off', (tester) async {
      await pumpHome(tester, stage: 'bump', value: SupermamaFlags.off);
      expect(find.byKey(const ValueKey('supermama-home-card')), findsNothing);
    });

    testWidgets('renders nothing with home_card on but no section on', (tester) async {
      await pumpHome(tester, stage: 'bump', value: flags({'enabled': true, 'home_card': true}));
      expect(find.byKey(const ValueKey('supermama-home-card')), findsNothing);
    });

    testWidgets('renders nothing for the cycle stage', (tester) async {
      await pumpHome(tester, stage: 'flow', value: onFlags);
      expect(find.byKey(const ValueKey('supermama-home-card')), findsNothing);
    });

    testWidgets('shows the card for bump when the switch, the card and a section are on, and opens the tool', (tester) async {
      final env = await pumpHome(tester, stage: 'bump', value: onFlags);
      final card = find.byKey(const ValueKey('supermama-home-card'));
      expect(card, findsOneWidget);
      await tester.ensureVisible(card);
      await tester.tap(card);
      expect(env.nav.where((c) => c.kind == 'tool').map((c) => c.value), ['supermama']);
    });
  });

  group('partner page', () {
    late FakeBackend backend;
    final calls = <String>[];
    final opened = <String>[];

    Map<String, Object?> catalog(Map<String, bool> f, {bool enabled = true}) => {
          'enabled': enabled,
          if (enabled) 'flags': {'enabled': true, ...f},
          'partner': {'name': 'Supermama', 'phone': null, 'whatsapp': null},
          'services': [
            {'id': 's1', 'slug': 'masaj', 'title': 'Masaj', 'image_key': 'masaj'},
          ],
          'experts': [
            {'id': 'e1', 'name': 'Expert One', 'role': 'Psixoloq', 'answers_questions': true},
          ],
          'courses': [
            {'id': 'c1', 'title': 'Course One', 'price': 14.99, 'compare_at': 20, 'lessons': 2, 'free_lessons': 1, 'owned': false},
          ],
        };

    setUp(() {
      backend = FakeBackend();
      calls.clear();
      opened.clear();
      backend.answers['GET supermama-pay'] = (_) => {'epoint': false};
      backend.answers['supermama_schedule_v1'] = (_) => [
            {
              'id': 'k1',
              'title': 'Prenatal yoga',
              'starts_at': '2026-11-23T07:00:00Z',
              'duration_min': 60,
              'location': 'studio',
              'capacity': 8,
              'free': 0,
              'my_booking': null,
            },
          ];
      backend.answers['supermama_my_activity_v1'] = (_) => {'requests': [], 'bookings': []};
      backend.answers['supermama_my_questions_v1'] = (_) => [];
      backend.answers['supermama_book_v1'] = (p) {
        calls.add('book ${p!['p_consent']}');
        return {'id': 'b1', 'status': 'waitlist', 'already': false};
      };
      backend.answers['supermama_request_v1'] = (p) {
        calls.add('request ${(p!['p'] as Map)['consent']}');
        return {'id': 'r1'};
      };
      backend.answers['supermama_course_v1'] = (_) => {
            'id': 'c1',
            'title': 'Course One',
            'price': 14.99,
            'compare_at': 20,
            'owned': false,
            'purchase': true,
            'lesson_list': [
              {'id': 'l1', 'title': 'Free lesson', 'duration_sec': 300, 'free_preview': true, 'playable': true},
              {'id': 'l2', 'title': 'Paid lesson', 'duration_sec': 400, 'free_preview': false, 'playable': false},
            ],
          };
    });

    Future<void> pumpTool(WidgetTester tester, Object? catalogAnswer, {String language = 'en'}) async {
      backend.answers['supermama_catalog_v1'] = (_) => catalogAnswer;
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() => tearDownTree(tester));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(LocalStore.memory({
            'anacan-user-store': jsonEncode({
              'state': {'isAuthenticated': true, 'userId': 'user-1', 'name': 'Aynur', 'role': 'woman', 'language': language},
              'version': 0,
            }),
          })),
          authUserProvider.overrideWithValue(User(
            id: 'user-1',
            appMetadata: const {},
            userMetadata: const {},
            aud: 'authenticated',
            createdAt: '2026-01-01T00:00:00Z',
            phone: '994501234567',
          )),
          supermamaApiProvider.overrideWithValue(SupermamaApi(backend)),
          smTextProvider.overrideWithValue(SmText(language)),
          queryClientProvider.overrideWithValue(QueryClient(defaults: const QueryDefaults(retry: noRetry, gcTime: Duration(seconds: 1)))),
          backDispatcherProvider.overrideWithValue(BackDispatcher()),
          supermamaCheckoutOpenerProvider.overrideWithValue((url) async {
            opened.add(url);
            return true;
          }),
          supermamaPayPollWaitsProvider.overrideWithValue(const [0]),
        ],
        child: MaterialApp(
          theme: buildAnacanTheme(Brightness.light, locale: const Locale('en'), lite: false),
          home: Scaffold(body: SingleChildScrollView(child: SupermamaTool(onBack: () {}))),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      final f = find.byKey(ValueKey(key));
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('shows "closed" when the integration is off', (tester) async {
      await pumpTool(tester, {'enabled': false});
      expect(find.byKey(const ValueKey('sm-off')), findsOneWidget);
      expect(find.text('This section is closed for now.'), findsOneWidget);
      expect(find.text('Send a request'), findsNothing);
    });

    testWidgets('shows "closed" when no section is on', (tester) async {
      await pumpTool(tester, catalog({'home_card': true}));
      expect(find.byKey(const ValueKey('sm-off')), findsOneWidget);
    });

    testWidgets('each section follows its own flag', (tester) async {
      await pumpTool(tester, catalog({'requests': true}));
      expect(find.byKey(const ValueKey('sm-request-cta')), findsOneWidget);
      expect(find.text('Class schedule'), findsNothing);
      expect(find.text('Video courses'), findsNothing);
      expect(find.byKey(const ValueKey('sm-ask-cta')), findsNothing);
      expect(find.text('Services'), findsOneWidget);
    });

    testWidgets('booking a full class joins the waitlist only after the consent box is ticked', (tester) async {
      await pumpTool(tester, catalog({'booking': true}));
      expect(find.text('Fully booked'), findsOneWidget);
      await tapKey(tester, 'sm-book-open');
      expect(find.text('Aynur'), findsOneWidget, reason: 'name comes from the profile');
      await tapKey(tester, 'sm-book-confirm');
      expect(calls, isEmpty, reason: 'no consent, no booking');
      await tapKey(tester, 'sm-book-consent');
      await tapKey(tester, 'sm-book-confirm');
      expect(calls, ['book supermama-contact-v1']);
      expect(find.text('You will get a place as soon as one frees up.'), findsOneWidget);
    });

    testWidgets('the one-tap request needs the consent box and shows the medical disclaimer', (tester) async {
      await pumpTool(tester, catalog({'requests': true}));
      await tapKey(tester, 'sm-request-cta');
      expect(find.text('Answers are general information, not medical advice. Talk to your doctor about your situation.'), findsOneWidget);
      expect(find.text('Aynur'), findsOneWidget, reason: 'name comes from the profile');
      await tapKey(tester, 'sm-request-send');
      expect(calls, isEmpty);
      await tapKey(tester, 'sm-request-consent');
      await tapKey(tester, 'sm-request-send');
      expect(calls, ['request supermama-contact-v1']);
      expect(find.byKey(const ValueKey('sm-request-sent')), findsOneWidget);
    });

    testWidgets('ask-an-expert shows the 103 / 112 line and the disclaimer', (tester) async {
      await pumpTool(tester, catalog({'ask_expert': true}));
      await tapKey(tester, 'sm-ask-cta');
      expect(find.text('In an emergency, call 103 or 112.'), findsOneWidget);
      expect(find.byKey(const ValueKey('sm-disclaimer')), findsOneWidget);
    });

    testWidgets('course page: server price, locked lessons, and no buy button while Epoint is not ready', (tester) async {
      await pumpTool(tester, catalog({'courses': true}));
      expect(find.text('14.99 ₼'), findsOneWidget);
      expect(find.text('20.00 ₼'), findsOneWidget);
      await tapKey(tester, 'sm-course-row-c1');
      expect(find.textContaining('Paid lesson'), findsOneWidget);
      expect(find.textContaining('Opens after you buy the course'), findsOneWidget);
      expect(find.textContaining('Free preview'), findsOneWidget);
      expect(find.byKey(const ValueKey('sm-buy')), findsNothing);
      expect(find.text('Buying is not available on this device yet.'), findsOneWidget);
      expect(find.text('This course gives general information. Talk to your doctor before you start exercising in pregnancy or after birth.'), findsOneWidget);
    });

    testWidgets('Epoint checkout opens in the browser; the payment is checked on tap and when the app resumes', (tester) async {
      backend.answers['GET supermama-pay'] = (_) => {'epoint': true};
      var status = 'pending';
      backend.answers['supermama-pay'] = (p) => switch (p!['action']) {
            'epoint_start' => {'checkout_url': 'https://epoint.az/checkout/abc', 'order_id': 'o1', 'amount': 14.99},
            'order_status' => {'status': status, 'course_id': 'c1', 'amount': 14.99},
            _ => throw const SmError('unsupported_action'),
          };
      await pumpTool(tester, catalog({'courses': true}));
      await tapKey(tester, 'sm-course-row-c1');
      expect(find.text('Buy for 14.99 ₼'), findsOneWidget);
      expect(find.byKey(const ValueKey('sm-promo-toggle')), findsNothing, reason: 'promo codes are off for this course');
      expect(find.byKey(const ValueKey('sm-pay-check')), findsNothing);

      await tapKey(tester, 'sm-buy');
      expect(opened, ['https://epoint.az/checkout/abc']);
      expect(backend.calls.last.$2, {'action': 'epoint_start', 'course_id': 'c1', 'promo': null, 'language': 'en'});
      expect(find.text('Opening the payment page…'), findsOneWidget);

      await tapKey(tester, 'sm-pay-check');
      expect(backend.calls.last.$2, {'action': 'order_status', 'order_id': 'o1'});
      expect(find.text('The payment is not confirmed yet. Check your courses in a few minutes.'), findsOneWidget);
      expect(find.byKey(const ValueKey('sm-pay-check')), findsOneWidget, reason: 'the order is still pending');

      status = 'paid';
      final before = backend.calls.where((c) => c.$1 == 'supermama_course_v1').length;
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text('The course is unlocked'), findsOneWidget);
      expect(backend.calls.where((c) => c.$1 == 'supermama_course_v1').length, greaterThan(before), reason: 'the course reloads');
    });

    testWidgets('a failed order says so; a free promo unlocks at once', (tester) async {
      backend.answers['GET supermama-pay'] = (_) => {'epoint': true};
      var free = false;
      backend.answers['supermama-pay'] = (p) => switch (p!['action']) {
            'epoint_start' => free ? {'free': true, 'order_id': 'o2'} : {'checkout_url': 'https://epoint.az/checkout/abc', 'order_id': 'o1'},
            'order_status' => {'status': 'failed'},
            _ => throw const SmError('unsupported_action'),
          };
      await pumpTool(tester, catalog({'courses': true}));
      await tapKey(tester, 'sm-course-row-c1');
      await tapKey(tester, 'sm-buy');
      await tapKey(tester, 'sm-pay-check');
      expect(find.text('The purchase did not go through. Please try again.'), findsOneWidget);
      expect(find.byKey(const ValueKey('sm-pay-check')), findsNothing);

      free = true;
      opened.clear();
      await tapKey(tester, 'sm-buy');
      expect(opened, isEmpty);
      expect(find.text('The course is unlocked.'), findsOneWidget);
    });

    testWidgets('promo codes: QR prefill, refusal text, applied quote and the code sent with the order', (tester) async {
      backend.answers['GET supermama-pay'] = (_) => {'epoint': true};
      final course = backend.answers['supermama_course_v1']!;
      backend.answers['supermama_course_v1'] = (p) => {...(course(p)! as Map<String, Object?>), 'promo_codes': true};
      backend.answers['supermama_quote_v1'] = (p) => p!['p_promo'] == 'OLD10'
          ? {'course_id': 'c1', 'list': 14.99, 'discount': 0, 'amount': 14.99, 'promo_code': null, 'promo_error': 'PROMO_EXPIRED'}
          : {'course_id': 'c1', 'list': 14.99, 'discount': 4.99, 'amount': 10, 'promo_code': 'MAMA10', 'promo_error': null};
      backend.answers['supermama-pay'] = (p) => switch (p!['action']) {
            'epoint_start' => {'checkout_url': 'https://epoint.az/checkout/abc', 'order_id': 'o1'},
            _ => throw const SmError('unsupported_action'),
          };
      await pumpTool(tester, catalog({'courses': true}));
      // The QR link `/tool/supermama?promo=OLD10` left its code before the course was opened.
      ProviderScope.containerOf(tester.element(find.byType(SupermamaTool))).read(supermamaPendingPromoProvider.notifier).set('OLD10');
      await tapKey(tester, 'sm-course-row-c1');
      expect(find.byKey(const ValueKey('sm-promo-toggle')), findsNothing);
      final field = find.byKey(const ValueKey('sm-promo-input'));
      expect(tester.widget<TextField>(field).controller!.text, 'OLD10');

      await tapKey(tester, 'sm-promo-apply');
      expect(find.text('This promo code has expired.'), findsOneWidget);
      expect(find.text('Buy for 14.99 ₼'), findsOneWidget);

      await tester.enterText(field, 'mama10');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'MAMA10');
      await tapKey(tester, 'sm-promo-apply');
      expect(find.text('Promo code applied: −4.99 ₼'), findsOneWidget);
      expect(find.text('Buy for 10.00 ₼'), findsOneWidget);

      await tapKey(tester, 'sm-buy');
      expect(backend.calls.last.$2, {'action': 'epoint_start', 'course_id': 'c1', 'promo': 'MAMA10', 'language': 'en'});
      expect(opened, ['https://epoint.az/checkout/abc']);
    });

    testWidgets('a refused checkout shows the already-owned text and opens nothing', (tester) async {
      backend.answers['GET supermama-pay'] = (_) => {'epoint': true};
      backend.answers['supermama-pay'] = (_) => throw const SmError('SM_ALREADY_OWNED');
      await pumpTool(tester, catalog({'courses': true}));
      await tapKey(tester, 'sm-course-row-c1');
      await tapKey(tester, 'sm-buy');
      expect(find.text('You already own this course.'), findsOneWidget);
      expect(opened, isEmpty);
    });
  });
}
