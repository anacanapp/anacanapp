// Ported from: src/lib/supermama/app.ts (smApi, useSupermamaFlags), src/data/supermama/index.ts (useSupermamaText),
//              the useQuery calls of src/components/supermama/*.tsx (keys, staleTime, persist: false)
//
// Payments are Epoint only (data/purchase.dart): the checkout opens in the system browser, the pending order waits
// here until the server answers `paid`, and a QR promo code (`/tool/supermama?promo=CODE`) waits for the course page.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_providers.dart' show authUserProvider;
import '../../core/cache/cache.dart';
import '../../core/data/db.dart';
import '../../core/i18n/language_controller.dart' show appLanguageProvider;
import 'data/api.dart';
import 'data/flags.dart';
import 'data/purchase.dart' show kSmPayPollWaits;
import 'data/stage.dart' show smFill;
import 'supermama_copy.g.dart';

/// `useSupermamaText(language)[key]` with `{name}` placeholders filled. az, ru, en; other languages read English.
String smText(String key, String language, [Map<String, Object?> vars = const {}]) {
  final text = kSupermamaCopy.lookup(key, language) ?? key;
  return vars.isEmpty ? text : smFill(text, vars);
}

/// `supermamaTileText(language)`: the Tools tile copy.
({String name, String description}) supermamaTileText(String language) => (name: 'Supermama', description: smText('tool_desc', language));

/// Copy bound to a language (the `t` of the React screens).
@immutable
class SmText {
  const SmText(this.language);
  final String language;
  String call(String key, [Map<String, Object?> vars = const {}]) => smText(key, language, vars);

  /// `t[key]` or null when the key has no text (`err_<code>`, `promo_err_<code>` lookups).
  String? maybe(String key) => kSupermamaCopy.lookup(key, language);

  /// `smErrorText(t, error)`: message for a server refusal code, generic fallback.
  String error(Object? error) => (error is SmError ? maybe('err_${error.code}') : null) ?? call('err_generic');
}

final smTextProvider = Provider<SmText>((ref) => SmText(ref.watch(appLanguageProvider)));

/// `smApi`: the shared API bound to the main session.
final supermamaApiProvider = Provider<SupermamaApi>((ref) => SupermamaApi(DbSupermamaBackend(ref.watch(dbProvider))));

const QueryKey kSupermamaFlagsKey = ['supermama', 'flags'];
const Map<String, Object?> _noPersist = {'persist': false};

/// `useSupermamaFlags()` query: only for a signed-in person (the RPCs refuse anonymous callers).
final supermamaFlagsQuery = queryProvider<SupermamaFlags>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u?.id));
  return QueryOptions<SupermamaFlags>(
    queryKey: kSupermamaFlagsKey,
    enabled: uid != null,
    staleTime: const Duration(minutes: 5),
    retry: retryTimes(1),
    meta: _noPersist,
    queryFn: (_) => ref.read(supermamaApiProvider).flags(),
  );
}, name: 'supermamaFlagsQuery');

/// Flags from the server; everything off while loading, on error or when signed out.
final supermamaFlagsProvider = Provider<SupermamaFlags>((ref) => ref.watch(supermamaFlagsQuery).data ?? SupermamaFlags.off,
    name: 'supermamaFlagsProvider');

final supermamaCatalogQuery = queryProviderFamily<SmCatalog, String>((ref, language) => QueryOptions<SmCatalog>(
      queryKey: ['supermama', 'catalog', language],
      staleTime: const Duration(seconds: 60),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).catalog(language),
    ), name: 'supermamaCatalogQuery');

final supermamaScheduleQuery = queryProvider<List<SmClass>>((ref) => QueryOptions<List<SmClass>>(
      queryKey: const ['supermama', 'schedule'],
      staleTime: const Duration(seconds: 30),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).schedule(14),
    ), name: 'supermamaScheduleQuery');

final supermamaActivityQuery = queryProvider<List<SmBookingRow>>((ref) => QueryOptions<List<SmBookingRow>>(
      queryKey: const ['supermama', 'activity'],
      staleTime: const Duration(seconds: 30),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).myBookings(),
    ), name: 'supermamaActivityQuery');

final supermamaCourseQuery = queryProviderFamily<SmCourseDetail, ({String id, String language})>((ref, a) => QueryOptions<SmCourseDetail>(
      queryKey: ['supermama', 'course', a.id, a.language],
      staleTime: const Duration(seconds: 15),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).course(a.id, a.language),
    ), name: 'supermamaCourseQuery');

final supermamaMyCoursesQuery = queryProviderFamily<List<SmCourse>, String>((ref, language) => QueryOptions<List<SmCourse>>(
      queryKey: ['supermama', 'my-courses', language],
      staleTime: const Duration(seconds: 15),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).myCourses(language),
    ), name: 'supermamaMyCoursesQuery');

final supermamaQuestionsQuery = queryProvider<List<SmQuestion>>((ref) => QueryOptions<List<SmQuestion>>(
      queryKey: const ['supermama', 'questions'],
      staleTime: const Duration(seconds: 15),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).myQuestions(),
    ), name: 'supermamaQuestionsQuery');

/// `queryClient.invalidateQueries({ queryKey: [...] })`.
void invalidateSupermama(WidgetRef ref, [QueryKey key = const ['supermama']]) =>
    ref.read(queryClientProvider).invalidateQueries(queryKey: key);

/// `useQuery(['supermama', 'epoint-ready'])`: whether Epoint card checkout can start (GET supermama-pay).
final supermamaEpointReadyQuery = queryProvider<bool>((ref) => QueryOptions<bool>(
      queryKey: const ['supermama', 'epoint-ready'],
      staleTime: const Duration(minutes: 5),
      meta: _noPersist,
      queryFn: (_) => ref.read(supermamaApiProvider).epointReady(),
    ), name: 'supermamaEpointReadyQuery');

/// Opens the Epoint checkout page in the system browser (`window.location.assign(url)` on the web).
final supermamaCheckoutOpenerProvider = Provider<Future<bool> Function(String url)>(
  (ref) => (url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((Object _) => false),
  name: 'supermamaCheckoutOpenerProvider',
);

/// Spacing of the order status checks after the person comes back from the checkout (tests shorten it).
final supermamaPayPollWaitsProvider = Provider<List<int>>((ref) => kSmPayPollWaits, name: 'supermamaPayPollWaitsProvider');

/// The promo code of the last `/tool/supermama?promo=CODE` link (QR on the partner's promo screen); the course page
/// starts with it filled in, and it is cleared once a checkout started with it.
class SupermamaPendingPromo extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? code) => state = code;
}

final supermamaPendingPromoProvider = NotifierProvider<SupermamaPendingPromo, String?>(SupermamaPendingPromo.new, name: 'supermamaPendingPromoProvider');

/// Epoint orders opened in the browser and not confirmed yet: course id → order id. Kept while the app runs, so the
/// course page can check the payment again after the person leaves and reopens it.
class SupermamaPendingOrders extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};
  void put(String courseId, String orderId) => state = {...state, courseId: orderId};
  void remove(String courseId) => state = {...state}..remove(courseId);
}

final supermamaPendingOrdersProvider =
    NotifierProvider<SupermamaPendingOrders, Map<String, String>>(SupermamaPendingOrders.new, name: 'supermamaPendingOrdersProvider');
