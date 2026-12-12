// Ported from: src/lib/supermama/supermama.test.ts (flags, signed video URL refresh, store purchase configuration,
//              api errors, stage note), plus Dart-side cases for the API mapping, the request / booking / question
//              rules and the lesson session refresh scheduling.
import 'dart:async';

import 'package:anacan/features/supermama/data/api.dart';
import 'package:anacan/features/supermama/data/flags.dart';
import 'package:anacan/features/supermama/data/lesson_session.dart';
import 'package:anacan/features/supermama/data/purchase.dart';
import 'package:anacan/features/supermama/data/stage.dart';
import 'package:anacan/features/supermama/data/video_url.dart';
import 'package:anacan/features/supermama/supermama_providers.dart' show smText, supermamaTileText, SmText;
import 'package:anacan/features/supermama/ui/ask_expert.dart' show smCanAsk;
import 'package:anacan/features/supermama/ui/hub.dart' show smCanBook, smProfilePhone;
import 'package:anacan/features/supermama/ui/request_form.dart' show smRequestFrom;
import 'package:anacan/native/purchases/purchase_errors.dart' show PurchasesSdkException;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

/// Records every call; answers by name (a value, or a function of the params).
class FakeBackend implements SupermamaBackend {
  final Map<String, Object? Function(Map<String, dynamic>? params)> answers = {};
  final List<(String, Map<String, dynamic>?)> calls = [];

  @override
  Future<Object?> rpc(String name, [Map<String, dynamic>? params]) async {
    calls.add((name, params));
    final answer = answers[name];
    if (answer == null) throw const SmError('SM_UNAVAILABLE');
    return answer(params);
  }

  @override
  Future<Object?> invoke(String name, Map<String, dynamic> body) => rpc(name, body);
}

void main() {
  final allOn = {for (final k in kSupermamaFlagKeys) k: true};

  group('supermama flags', () {
    test('has 14 flags, all off by default', () {
      expect(kSupermamaFlagKeys, hasLength(14));
      expect(SupermamaFlags.off.toMap().values.every((v) => v == false), isTrue);
    });
    test('turns nothing on without the master switch', () {
      final flags = parseSupermamaFlags({...allOn, 'enabled': false});
      expect(flags.toMap().values.any((v) => v), isFalse);
      expect(supermamaHubVisible(flags), isFalse);
    });
    test('only accepts real true values', () {
      final flags = parseSupermamaFlags({'enabled': true, 'courses': 'true', 'booking': 1, 'services': true});
      expect(flags.courses, isFalse);
      expect(flags.booking, isFalse);
      expect(flags.services, isTrue);
    });
    test('falls back to off for malformed answers and reads JSON strings', () {
      for (final raw in [null, 'nope', <Object>[], 42]) {
        expect(parseSupermamaFlags(raw), SupermamaFlags.off);
      }
      expect(parseSupermamaFlags('{"enabled":true,"courses":true}').courses, isTrue);
    });
    test('shows the partner page only when a section is on', () {
      expect(supermamaHubVisible(parseSupermamaFlags({'enabled': true, 'home_card': true})), isFalse);
      expect(supermamaHubVisible(parseSupermamaFlags({'enabled': true, 'requests': true})), isTrue);
    });
    test('tile: hidden when disabled for the language; home card: bump and mommy with home_card on', () {
      final on = parseSupermamaFlags({'enabled': true, 'requests': true, 'home_card': true});
      expect(supermamaTileVisible(on, const []), isTrue);
      expect(supermamaTileVisible(on, const ['supermama']), isFalse);
      expect(supermamaTileVisible(SupermamaFlags.off, const []), isFalse);
      expect(supermamaHomeCardVisible(on, 'bump'), isTrue);
      expect(supermamaHomeCardVisible(on, 'mommy'), isTrue);
      expect(supermamaHomeCardVisible(on, 'flow'), isFalse);
      expect(supermamaHomeCardVisible(parseSupermamaFlags({'enabled': true, 'requests': true}), 'bump'), isFalse);
      expect(supermamaHomeCardVisible(parseSupermamaFlags({'enabled': true, 'home_card': true}), 'bump'), isFalse);
    });
  });

  group('signed video URL refresh', () {
    test('refreshes a minute before expiry', () {
      const video = SmSignedVideo(url: 'https://x/v', expiresAt: 1000000);
      expect(needsRefresh(video, 1000000 - 120000), isFalse);
      expect(needsRefresh(video, 1000000 - 60000), isTrue);
      expect(needsRefresh(null, 0), isTrue);
      expect(needsRefresh(const SmSignedVideo(url: 'https://x/v', expiresAt: -1), 0), isTrue);
      expect(refreshDelay(video, 1000000 - 600000), const Duration(milliseconds: 540000));
      expect(refreshDelay(video, 1000000), Duration.zero);
    });
    test('shares one request between concurrent callers and refetches when stale', () async {
      var now = 0;
      var n = 0;
      var fetches = 0;
      final keeper = VideoUrlKeeper(() async {
        fetches++;
        return SmSignedVideo(url: 'https://x/${++n}', expiresAt: now + 600000);
      }, clock: () => now);
      final both = await Future.wait([keeper.get(), keeper.get()]);
      expect(fetches, 1);
      expect(both[0].url, both[1].url);
      expect((await keeper.get()).url, 'https://x/1');
      now = 550000;
      expect((await keeper.get()).url, 'https://x/2');
      expect((await keeper.get(force: true)).url, 'https://x/3');
      keeper.invalidate();
      expect(keeper.value, isNull);
    });
    test('resumes at the saved second unless finished', () {
      expect(resumePosition(const SmLessonProgress(positionSec: 125), 600), 125);
      expect(resumePosition(const SmLessonProgress(positionSec: 125, completed: true), 600), 0);
      expect(resumePosition(const SmLessonProgress(positionSec: 597), 600), 0);
      expect(resumePosition(null, 600), 0);
    });
  });

  group('lesson session', () {
    late int now;
    late List<(Duration, void Function())> timers;
    late List<(String, int, bool)> opened;
    late int failures;
    late ({double positionSec, bool playing}) player;
    late int fetches;
    late bool fetchFails;

    SmLessonSession session({SmLessonProgress? progress}) => SmLessonSession(
          lesson: SmLesson(id: 'l1', title: 'L', durationSec: 600, progress: progress),
          keeper: VideoUrlKeeper(() async {
            fetches++;
            if (fetchFails) throw const SmError('not_owned');
            return SmSignedVideo(url: 'https://v/$fetches', expiresAt: now + 600000);
          }, clock: () => now),
          onUrl: (url, at, play) => opened.add((url, at, play)),
          onFailed: () => failures++,
          playerState: () => player,
          clock: () => now,
          timer: (d, cb) {
            timers.add((d, cb));
            return Timer(const Duration(days: 1), () {});
          },
        );

    setUp(() {
      now = 1000;
      timers = [];
      opened = [];
      failures = 0;
      player = (positionSec: 0, playing: false);
      fetches = 0;
      fetchFails = false;
    });

    test('opens at the saved second and schedules the refresh a minute before the 10-minute link expires', () async {
      final s = session(progress: const SmLessonProgress(positionSec: 125));
      await s.load();
      expect(opened, [('https://v/1', 125, false)]);
      expect(timers.single.$1, const Duration(minutes: 9));
      s.dispose();
    });

    test('the refresh swaps the URL at the current second and keeps playing', () async {
      final s = session();
      await s.load();
      now += 540000;
      player = (positionSec: 312.7, playing: true);
      timers.last.$2();
      await pumpEventQueue();
      expect(fetches, 2);
      expect(opened.last, ('https://v/2', 312, true));
      expect(timers, hasLength(2));
      s.dispose();
    });

    test('a playback error asks for a new link once; a second error within 10 s shows retry', () async {
      final s = session();
      await s.load();
      s.playbackError();
      await pumpEventQueue();
      expect(fetches, 2);
      expect(failures, 0);
      now += 5000;
      s.playbackError();
      expect(failures, 1);
      await s.retry();
      expect(fetches, 3);
      s.dispose();
    });

    test('a refused link reports failure; saves are due every 15 s', () async {
      fetchFails = true;
      final s = session();
      await s.load();
      expect(failures, 1);
      expect(s.saveDue(14), isFalse);
      expect(s.saveDue(15), isTrue);
      s.saved(15);
      expect(s.saveDue(29), isFalse);
      expect(s.saveDue(30), isTrue);
      s.dispose();
      expect(smMmss(125), '2:05');
    });
  });

  group('store purchase configuration', () {
    test('ships with placeholders, so native purchase stays hidden', () {
      expect(isConfiguredId(kSupermamaStoreEntitlement), isFalse);
      expect(kSupermamaStoreProducts, isEmpty);
      expect(storeProductFor('c1', 'ios'), isNull);
      expect(purchaseChannel('c1', 'ios', true), 'none');
      expect(purchaseChannel('c1', 'android', true), 'none');
    });
    test('uses configured products on native only', () {
      const products = {'c1': (ios: 'az.anacan.supermama.c1', android: 'supermama_c1')};
      expect(storeProductFor('c1', 'ios', products: products, entitlement: 'supermama'), 'az.anacan.supermama.c1');
      expect(storeProductFor('c1', 'android', products: products, entitlement: 'supermama'), 'supermama_c1');
      expect(storeProductFor('c1', 'web', products: products, entitlement: 'supermama'), isNull);
      expect(storeProductFor('c1', 'ios', products: products, entitlement: '{{NEEDED}}'), isNull);
      expect(purchaseChannel('c1', 'ios', true, products: products, entitlement: 'supermama'), 'store');
      expect(purchaseChannel('c1', 'ios', false, products: products, entitlement: 'supermama'), 'none');
      expect(purchaseChannel('c1', 'web', true, products: products, entitlement: 'supermama'), 'none');
    });

    SupermamaApi confirming(List<Object> answers) {
      final backend = FakeBackend();
      var i = 0;
      backend.answers['supermama-pay'] = (_) {
        final a = answers[i < answers.length ? i : answers.length - 1];
        i++;
        if (a is SmError) throw a;
        return a;
      };
      return SupermamaApi(backend);
    }

    test('retries the server confirmation until the receipt arrives', () async {
      final api = confirming([const SmError('purchase_not_found'), {'ok': true}]);
      final waits = <Duration>[];
      expect(await confirmStorePurchase(api, 'c1', 'ios', waits: [0, 10, 20], sleep: (d) async => waits.add(d)), 'granted');
      expect(waits, [const Duration(milliseconds: 10)]);
    });
    test('stops on a real refusal and reports pending when the receipt never shows', () async {
      expect(await confirmStorePurchase(confirming([const SmError('sandbox_purchase')]), 'c1', 'ios', waits: [0, 1], sleep: (_) async {}), 'failed');
      expect(await confirmStorePurchase(confirming([const SmError('purchase_not_found')]), 'c1', 'ios', waits: [0, 1], sleep: (_) async {}), 'pending');
    });
    test('buyWithStore: cancelled, pending and failed store answers; the server grants access', () async {
      const products = {'c1': (ios: 'az.anacan.supermama.c1', android: 'supermama_c1')};
      Future<String> buy(Object? error, {String platform = 'ios', bool nativeStore = true}) => buyWithStore(
            api: confirming([{'ok': true}]),
            courseId: 'c1',
            platform: platform,
            nativeStore: nativeStore,
            products: products,
            entitlement: 'supermama',
            buy: (id) async {
              expect(id, platform == 'ios' ? 'az.anacan.supermama.c1' : 'supermama_c1');
              if (error != null) throw error;
            },
            waits: const [0],
          );
      expect(await buy(null), 'granted');
      expect(await buy(null, platform: 'android'), 'granted');
      expect(await buy(const PurchasesSdkException(code: '1', userCancelled: true)), 'cancelled');
      expect(await buy(const PurchasesSdkException(code: '20')), 'pending');
      expect(await buy(const PurchasesSdkException(code: '2')), 'failed');
      expect(await buy(const PurchasesSdkException(code: '6')), 'granted'); // already owned: confirm on the server
      expect(await buy(null, platform: 'web'), 'failed');
      expect(await buy(null, nativeStore: false), 'failed');
    });
    test('prices are formatted from the server value', () {
      expect(formatAzn(14.99, 'en'), '14.99 ₼');
      expect(formatAzn(14.99, 'az'), '14,99 ₼');
      expect(formatAzn(20, 'ru'), '20,00 ₼');
    });
  });

  group('supermama api', () {
    test('maps RPC refusals and function error bodies to their codes', () {
      expect(smCode('SM_FEATURE_OFF: courses'), 'SM_FEATURE_OFF');
      expect(smCode('something else'), 'SM_UNAVAILABLE');
      expect(functionErrorCode(FunctionException(status: 403, details: {'error': 'not_owned'})), 'not_owned');
      expect(functionErrorCode(FunctionException(status: 500, details: 'boom')), 'SM_UNAVAILABLE');
      expect(smLanguage('ru'), 'ru');
      expect(smLanguage('tr'), 'en');
    });

    test('sends the RPC names and arguments of the React client', () async {
      final b = FakeBackend();
        b.answers['supermama_flags_v1'] = (_) => {'enabled': true, 'booking': true};
        b.answers['supermama_book_v1'] = (_) => {'id': 'b1', 'status': 'waitlist', 'already': false};
        b.answers['supermama_request_v1'] = (_) => {'id': 'r1'};
        b.answers['supermama_ask_v1'] = (_) => {'id': 'q1'};
        b.answers['supermama_progress_save_v1'] = (_) => null;
        b.answers['supermama-video'] = (_) => {'url': 'https://v/1', 'expires_at': '2026-12-12T10:10:00Z'};
        b.answers['supermama-pay'] = (_) => {'ok': true, 'result': 'granted'};
        b.answers['supermama_course_v1'] = (_) => <String, Object?>{};
      final api = SupermamaApi(b);
      expect((await api.flags()).booking, isTrue);
      final booked = await api.book('c1', 'Aynur', '+994501234567');
      expect(booked.status, 'waitlist');
      await api.request(const SmRequestInput(name: 'Aynur', phone: '+994501234567', preferredTime: 'any'));
      await api.ask(null, 'Question text here');
      await api.saveProgress('l1', 12.9, completed: true);
      final video = await api.videoUrl('l1');
      expect(video.expiresAt, DateTime.utc(2026, 12, 12, 10, 10).millisecondsSinceEpoch);
      expect(await api.storeConfirm('c1', 'android'), isTrue);
      await api.course('c1', 'kk');
      expect([for (final c in b.calls) [c.$1, c.$2]], [
        ['supermama_flags_v1', null],
        ['supermama_book_v1', {'p_class': 'c1', 'p_name': 'Aynur', 'p_phone': '+994501234567', 'p_consent': 'supermama-contact-v1'}],
        ['supermama_request_v1', {
          'p': {
            'name': 'Aynur',
            'phone': '+994501234567',
            'service_id': null,
            'contact_pref': 'call',
            'preferred_time': 'any',
            'share_stage': false,
            'consent': 'supermama-contact-v1',
          },
        }],
        ['supermama_ask_v1', {'p_expert': null, 'p_question': 'Question text here', 'p_consent': 'supermama-question-v1'}],
        ['supermama_progress_save_v1', {'p_lesson': 'l1', 'p_position': 12, 'p_completed': true}],
        ['supermama-video', {'lesson_id': 'l1'}],
        ['supermama-pay', {'action': 'store_confirm', 'course_id': 'c1', 'platform': 'android'}],
        ['supermama_course_v1', {'p_course': 'c1', 'p_language': 'en'}],
      ]);
    });

    test('maps the catalogue, schedule, course and questions answers', () async {
      final b = FakeBackend();
        b.answers['supermama_catalog_v1'] = (_) => {
              'enabled': true,
              'flags': {'enabled': true, 'courses': true, 'requests': true},
              'partner': {'name': 'Supermama', 'phone': '+994 12 345 67 89', 'whatsapp': null},
              'services': [
                {'id': 's1', 'slug': 'masaj', 'title': 'Masaj', 'body': '', 'image_key': 'masaj', 'image_url': null, 'price': null, 'duration_min': 60, 'bookable': true},
              ],
              'experts': [
                {'id': 'e1', 'name': 'Expert', 'role': 'Mama', 'bio': '', 'photo_url': null, 'answers_questions': true},
              ],
              'courses': [
                {'id': 'c1', 'title': 'Course', 'price': 14.99, 'compare_at': 20, 'currency': 'AZN', 'lessons': 6, 'free_lessons': 1, 'duration_sec': 3600, 'owned': false},
              ],
              'banner': null,
            };
        b.answers['supermama_schedule_v1'] = (_) => [
              {
                'id': 'k1',
                'title': 'Yoga',
                'starts_at': '2026-12-14T07:00:00+00:00',
                'duration_min': 60,
                'location': 'online',
                'price': null,
                'capacity': 8,
                'free': 0,
                'my_booking': {'id': 'b1', 'status': 'waitlist'},
              },
            ];
        b.answers['supermama_course_v1'] = (_) => {
              'id': 'c1',
              'title': 'Course',
              'price': 14.99,
              'purchase': true,
              'promo_codes': false,
              'expert': {'id': 'e1', 'name': 'Expert', 'role': 'Mama'},
              'lesson_list': [
                {'id': 'l1', 'title': 'Intro', 'position': 1, 'duration_sec': 300, 'has_video': true, 'free_preview': true, 'playable': true, 'progress': {'position_sec': 40, 'completed': false}},
                {'id': 'l2', 'title': 'Two', 'position': 2, 'duration_sec': null, 'has_video': true, 'free_preview': false, 'playable': false, 'progress': null},
              ],
            };
        b.answers['supermama_my_questions_v1'] = (_) => [
              {'id': 'q1', 'question': 'Q?', 'answer': 'A.', 'status': 'answered', 'expert': 'Expert', 'created_at': '2026-12-10T10:00:00Z'},
            ];
      final api = SupermamaApi(b);
      final catalog = await api.catalog('az');
      expect(catalog.enabled, isTrue);
      expect(catalog.flags!.courses, isTrue);
      expect(catalog.flags!.booking, isFalse);
      expect(catalog.partner!.phone, '+994 12 345 67 89');
      expect(catalog.services.single.imageKey, 'masaj');
      expect(catalog.experts.single.answersQuestions, isTrue);
      final course = catalog.courses.single;
      expect([course.price, course.compareAt, course.lessons, course.freeLessons, course.owned], [14.99, 20.0, 6, 1, false]);
      final klass = (await api.schedule()).single;
      expect(klass.location, 'online');
      expect(klass.free, 0);
      expect(klass.myBooking!.status, 'waitlist');
      expect(klass.startsAt.toUtc(), DateTime.utc(2026, 12, 14, 7));
      final detail = await api.course('c1', 'az');
      expect(detail.purchase, isTrue);
      expect(detail.expertName, 'Expert');
      expect(detail.lessons.map((l) => l.playable), [true, false]);
      expect(detail.lessons.first.progress!.positionSec, 40);
      expect((await api.myQuestions()).single.status, 'answered');
      expect([b.calls.first.$1, b.calls.first.$2], ['supermama_catalog_v1', {'p_language': 'az'}]);
    });

    test('a disabled integration answers {enabled: false}', () {
      final catalog = SmCatalog.fromJson({'enabled': false});
      expect(catalog.enabled, isFalse);
      expect(catalog.flags, isNull);
      expect(catalog.services, isEmpty);
    });
  });

  group('booking, request and question rules', () {
    test('booking needs consent, a name and a phone', () {
      expect(smCanBook(consent: false, name: 'A', phone: '+1'), isFalse);
      expect(smCanBook(consent: true, name: ' ', phone: '+1'), isFalse);
      expect(smCanBook(consent: true, name: 'A', phone: ''), isFalse);
      expect(smCanBook(consent: true, name: 'A', phone: '+1', busy: true), isFalse);
      expect(smCanBook(consent: true, name: 'A', phone: '+1'), isTrue);
      expect(smProfilePhone('994501234567'), '+994501234567');
      expect(smProfilePhone('+994501234567'), '+994501234567');
      expect(smProfilePhone(null), '');
    });

    test('a request is sent only with consent; the stage note only when its own box is ticked', () {
      SmRequestInput? build({bool consent = true, bool share = false, String? note = 'pregnancy week 26', String message = ''}) => smRequestFrom(
            consent: consent,
            name: ' Aynur ',
            phone: '+994501234567',
            service: '',
            contactPref: 'whatsapp',
            preferredTime: 'evening',
            message: message,
            shareStage: share,
            note: note,
          );
      expect(build(consent: false), isNull);
      final plain = build()!;
      expect(plain.toParams().containsKey('stage_note'), isFalse);
      expect(plain.toParams()['share_stage'], isFalse);
      expect(plain.toParams().containsKey('message'), isFalse);
      expect(plain.name, 'Aynur');
      expect(plain.serviceId, isNull);
      final shared = build(share: true, message: ' hi ')!.toParams();
      expect(shared['stage_note'], 'pregnancy week 26');
      expect(shared['share_stage'], isTrue);
      expect(shared['message'], 'hi');
      expect(shared['contact_pref'], 'whatsapp');
      expect(build(share: true, note: null)!.toParams()['share_stage'], isFalse);
    });

    test('a question needs consent and at least 10 characters', () {
      expect(smCanAsk(consent: false, question: 'A long enough question'), isFalse);
      expect(smCanAsk(consent: true, question: ' short '), isFalse);
      expect(smCanAsk(consent: true, question: '1234567890'), isTrue);
    });
  });

  group('stage note', () {
    final now = DateTime.utc(2026, 12, 12, 10);
    test('computes the pregnancy week and baby age', () {
      expect(pregnancyWeekFromDue(DateTime.utc(2027, 3, 20, 10), now), 26);
      expect(babyMonths(DateTime.utc(2026, 9, 1, 10), now), 3);
      expect(babyMonths(DateTime.utc(2027, 1, 1, 10), now), isNull);
    });
    test('writes a note only for bump and mommy stages', () {
      String? note(String stage, {DateTime? due, DateTime? birth}) =>
          stageNote(lifeStage: stage, dueDate: due, babyBirthDate: birth, now: now, stageWeek: '{n}. həftə', stageBaby: 'Körpə {n} aylıq');
      expect(note('bump', due: DateTime.utc(2027, 3, 20, 10)), '26. həftə');
      expect(note('mommy', birth: DateTime.utc(2026, 9, 1, 10)), 'Körpə 3 aylıq');
      expect(note('flow'), isNull);
    });
  });

  group('copy', () {
    test('az, ru and en come from the React strings; other languages read English', () {
      expect(smText('emergency', 'en'), 'In an emergency, call 103 or 112.');
      expect(smText('emergency', 'tr'), 'In an emergency, call 103 or 112.');
      expect(smText('disclaimer', 'en'), 'Answers are general information, not medical advice. Talk to your doctor about your situation.');
      expect(smText('lessons', 'en', {'n': 6}), '6 lessons');
      expect(smText('home_title', 'az'), isNot('home_title'));
      expect(smText('home_title', 'ru'), isNot(smText('home_title', 'en')));
      expect(supermamaTileText('ru').name, 'Supermama');
      expect(supermamaTileText('az').description, 'Analar üçün studiya: məşğələlər, video kurslar və mütəxəssislər');
      const t = SmText('en');
      expect(t.error(const SmError('SM_RATE_LIMIT')), 'Too many requests. Please try again a little later.');
      expect(t.error(const SmError('nope')), 'Something went wrong. Please try again.');
      expect(t.error(StateError('x')), 'Something went wrong. Please try again.');
    });
  });
}
