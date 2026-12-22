// Ported from: src/lib/supermama/api.ts
//
// Typed calls to the Supermama RPCs and functions. The database decides everything (flags, prices, access); these
// wrappers only shape the answers. All calls go through [SupermamaBackend], so tests swap one object.
//
// Payments: `epointReady`, `epointStart` and `orderStatus` of supermama-pay (Epoint card checkout, the only way to buy a
// course, see purchase.dart). Not ported: `storeConfirm` (there are no store products for Supermama courses).
// `staffLabels` feeds the community author label (ui/supermama_label.dart).
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, HttpMethod, PostgrestException;

import '../../../core/data/db.dart';
import 'flags.dart';

/// A refusal of the server, by its stable code (`SM_FEATURE_OFF`, `SM_RATE_LIMIT`, `purchase_not_found`, ...).
class SmError implements Exception {
  const SmError(this.code);
  final String code;
  @override
  String toString() => 'SmError($code)';
}

/// `smCode(message)`: the stable code of a database refusal.
String smCode(Object? message) {
  final match = message is String ? RegExp(r'\b(SM_[A-Z_]+|ADMIN_ONLY)\b').firstMatch(message) : null;
  return match?.group(1) ?? 'SM_UNAVAILABLE';
}

/// Server copy exists in az, ru and en; other app languages read English.
String smLanguage(String language) => language == 'az' || language == 'ru' ? language : 'en';

const String kSmContactConsent = 'supermama-contact-v1';
const String kSmQuestionConsent = 'supermama-question-v1';

/// Transport for the Supermama RPCs and edge functions. All throw [SmError] on a refusal.
abstract interface class SupermamaBackend {
  Future<Object?> rpc(String name, [Map<String, dynamic>? params]);

  /// POST with a JSON body.
  Future<Object?> invoke(String name, Map<String, dynamic> body);

  /// GET without a body (`functions.invoke(name, { method: 'GET' })`).
  Future<Object?> invokeGet(String name);
}

/// [SupermamaBackend] on the app's Supabase client.
class DbSupermamaBackend implements SupermamaBackend {
  const DbSupermamaBackend(this.db);
  final Db db;

  @override
  Future<Object?> rpc(String name, [Map<String, dynamic>? params]) async {
    final result = await db.rpcResult(name, params: params);
    final error = result.error;
    if (error == null) return result.data;
    throw SmError(smCode(error is PostgrestException ? error.message : '$error'));
  }

  @override
  Future<Object?> invoke(String name, Map<String, dynamic> body) async {
    final result = await db.invoke(name, body: body, method: HttpMethod.post);
    final error = result.error;
    if (error == null) return result.data;
    throw SmError(functionErrorCode(error));
  }

  @override
  Future<Object?> invokeGet(String name) async {
    final result = await db.invoke(name, method: HttpMethod.get);
    final error = result.error;
    if (error == null) return result.data;
    throw SmError(functionErrorCode(error));
  }
}

/// The function's `{error: code}` body, else `SM_UNAVAILABLE`.
@visibleForTesting
String functionErrorCode(Object? error) {
  final details = error is FunctionException ? error.details : error;
  if (details is Map && details['error'] is String) return details['error'] as String;
  return 'SM_UNAVAILABLE';
}

// ── JSON helpers ──

typedef Json = Map<String, dynamic>;

Json _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Json> _list(Object? v) => v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];
String _s(Object? v) => v is String ? v : (v == null ? '' : '$v');
String? _sn(Object? v) => v is String && v.isNotEmpty ? v : null;
double? _dn(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int _i(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) ?? 0 : 0);
int? _in(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
bool _b(Object? v) => v == true;

// ── Models ──

@immutable
class SmService {
  const SmService({required this.id, required this.slug, required this.title, this.body = '', this.imageKey, this.imageUrl, this.price, this.durationMin, this.bookable = false});
  factory SmService.fromJson(Json j) => SmService(
      id: _s(j['id']), slug: _s(j['slug']), title: _s(j['title']), body: _s(j['body']), imageKey: _sn(j['image_key']), imageUrl: _sn(j['image_url']),
      price: _dn(j['price']), durationMin: _in(j['duration_min']), bookable: _b(j['bookable']));
  final String id, slug, title, body;
  final String? imageKey, imageUrl;
  final double? price;
  final int? durationMin;
  final bool bookable;
}

@immutable
class SmExpert {
  const SmExpert({required this.id, required this.name, this.role = '', this.bio = '', this.photoUrl, this.answersQuestions = false});
  factory SmExpert.fromJson(Json j) => SmExpert(
      id: _s(j['id']), name: _s(j['name']), role: _s(j['role']), bio: _s(j['bio']), photoUrl: _sn(j['photo_url']), answersQuestions: _b(j['answers_questions']));
  final String id, name, role, bio;
  final String? photoUrl;
  final bool answersQuestions;
}

@immutable
class SmCourse {
  const SmCourse({
    required this.id,
    required this.title,
    this.body = '',
    this.coverUrl,
    this.coverKey,
    required this.price,
    this.compareAt,
    this.currency = 'AZN',
    this.lessons = 0,
    this.freeLessons = 0,
    this.durationSec = 0,
    this.owned = false,
    this.medicalReviewer,
  });
  factory SmCourse.fromJson(Json j) => SmCourse(
        id: _s(j['id']),
        title: _s(j['title']),
        body: _s(j['body']),
        coverUrl: _sn(j['cover_url']),
        coverKey: _sn(j['cover_key']),
        price: _dn(j['price']) ?? 0,
        compareAt: _dn(j['compare_at']),
        currency: _sn(j['currency']) ?? 'AZN',
        lessons: _i(j['lessons']),
        freeLessons: _i(j['free_lessons']),
        durationSec: _i(j['duration_sec']),
        owned: _b(j['owned']),
        medicalReviewer: _sn(j['medical_reviewer']),
      );
  final String id, title, body, currency;
  final String? coverUrl, coverKey, medicalReviewer;
  final double price;
  final double? compareAt;
  final int lessons, freeLessons, durationSec;
  final bool owned;
}

@immutable
class SmBanner {
  const SmBanner({required this.id, required this.title, this.subtitle = '', this.cta = '', this.imageUrl, this.target = 'hub', this.courseId});
  factory SmBanner.fromJson(Json j) => SmBanner(
      id: _s(j['id']), title: _s(j['title']), subtitle: _s(j['subtitle']), cta: _s(j['cta']), imageUrl: _sn(j['image_url']),
      target: _sn(j['target']) ?? 'hub', courseId: _sn(j['course_id']));
  final String id, title, subtitle, cta, target;
  final String? imageUrl, courseId;
}

@immutable
class SmPartner {
  const SmPartner({this.name = '', this.phone, this.whatsapp, this.address, this.instagram});
  factory SmPartner.fromJson(Json j) =>
      SmPartner(name: _s(j['name']), phone: _sn(j['phone']), whatsapp: _sn(j['whatsapp']), address: _sn(j['address']), instagram: _sn(j['instagram']));
  final String name;
  final String? phone, whatsapp, address, instagram;
}

@immutable
class SmCatalog {
  const SmCatalog({required this.enabled, this.flags, this.partner, this.services = const [], this.experts = const [], this.courses = const [], this.banner});
  factory SmCatalog.fromJson(Object? raw) {
    final j = _map(raw);
    return SmCatalog(
      enabled: _b(j['enabled']),
      flags: j['flags'] == null ? null : parseSupermamaFlags(j['flags']),
      partner: j['partner'] is Map ? SmPartner.fromJson(_map(j['partner'])) : null,
      services: [for (final s in _list(j['services'])) SmService.fromJson(s)],
      experts: [for (final e in _list(j['experts'])) SmExpert.fromJson(e)],
      courses: [for (final c in _list(j['courses'])) SmCourse.fromJson(c)],
      banner: j['banner'] is Map ? SmBanner.fromJson(_map(j['banner'])) : null,
    );
  }
  final bool enabled;
  final SupermamaFlags? flags;
  final SmPartner? partner;
  final List<SmService> services;
  final List<SmExpert> experts;
  final List<SmCourse> courses;
  final SmBanner? banner;
}

@immutable
class SmMyBooking {
  const SmMyBooking({required this.id, required this.status});
  final String id;

  /// `booked` | `waitlist`.
  final String status;
}

@immutable
class SmClass {
  const SmClass({
    required this.id,
    required this.title,
    this.expert,
    required this.startsAt,
    this.durationMin = 0,
    this.location = 'studio',
    this.price,
    this.capacity = 0,
    this.free = 0,
    this.myBooking,
  });
  factory SmClass.fromJson(Json j) {
    final mine = j['my_booking'];
    return SmClass(
      id: _s(j['id']),
      title: _s(j['title']),
      expert: _sn(j['expert']),
      startsAt: DateTime.tryParse(_s(j['starts_at']))?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
      durationMin: _i(j['duration_min']),
      location: _sn(j['location']) ?? 'studio',
      price: _dn(j['price']),
      capacity: _i(j['capacity']),
      free: _i(j['free']),
      myBooking: mine is Map ? SmMyBooking(id: _s(mine['id']), status: _s(mine['status'])) : null,
    );
  }
  final String id, title, location;
  final String? expert;
  final DateTime startsAt;
  final int durationMin, capacity, free;
  final double? price;
  final SmMyBooking? myBooking;
}

@immutable
class SmLessonProgress {
  const SmLessonProgress({this.positionSec = 0, this.completed = false});
  final int positionSec;
  final bool completed;
}

@immutable
class SmLesson {
  const SmLesson({
    required this.id,
    required this.title,
    this.body = '',
    this.position = 0,
    this.durationSec,
    this.hasVideo = false,
    this.freePreview = false,
    this.playable = false,
    this.progress,
  });
  factory SmLesson.fromJson(Json j) {
    final p = j['progress'];
    return SmLesson(
      id: _s(j['id']),
      title: _s(j['title']),
      body: _s(j['body']),
      position: _i(j['position']),
      durationSec: _in(j['duration_sec']),
      hasVideo: _b(j['has_video']),
      freePreview: _b(j['free_preview']),
      playable: _b(j['playable']),
      progress: p is Map ? SmLessonProgress(positionSec: _i(p['position_sec']), completed: _b(p['completed'])) : null,
    );
  }
  final String id, title, body;
  final int position;
  final int? durationSec;
  final bool hasVideo, freePreview, playable;
  final SmLessonProgress? progress;
}

@immutable
class SmCourseDetail {
  const SmCourseDetail({required this.course, this.purchase = false, this.promoCodes = false, this.expertName, this.expertRole, this.lessons = const []});
  factory SmCourseDetail.fromJson(Object? raw) {
    final j = _map(raw);
    final expert = j['expert'];
    return SmCourseDetail(
      course: SmCourse.fromJson(j),
      purchase: _b(j['purchase']),
      promoCodes: _b(j['promo_codes']),
      expertName: expert is Map ? _sn(expert['name']) : null,
      expertRole: expert is Map ? _sn(expert['role']) : null,
      lessons: [for (final l in _list(j['lesson_list'])) SmLesson.fromJson(l)],
    );
  }
  final SmCourse course;

  /// The `purchase` flag for this course (the server's answer).
  final bool purchase;
  final bool promoCodes;
  final String? expertName, expertRole;
  final List<SmLesson> lessons;
}

@immutable
class SmQuestion {
  const SmQuestion({required this.id, required this.question, this.answer, this.status = 'open', this.expert, required this.createdAt});
  factory SmQuestion.fromJson(Json j) => SmQuestion(
      id: _s(j['id']), question: _s(j['question']), answer: _sn(j['answer']), status: _sn(j['status']) ?? 'open', expert: _sn(j['expert']),
      createdAt: DateTime.tryParse(_s(j['created_at']))?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0));
  final String id, question, status;
  final String? answer, expert;
  final DateTime createdAt;
}

@immutable
class SmBookingRow {
  const SmBookingRow({required this.id, required this.status, required this.title, required this.startsAt});
  final String id, status, title;
  final DateTime startsAt;
}

@immutable
class SmBookResult {
  const SmBookResult({required this.id, required this.status, this.already = false});
  final String id, status;
  final bool already;
}

@immutable
class SmSignedVideo {
  const SmSignedVideo({required this.url, required this.expiresAt});
  final String url;

  /// Epoch milliseconds (NaN-like `-1` when the server sent no parsable time: refreshed at once).
  final int expiresAt;
}

/// `SmQuote` (supermama_quote_v1).
@immutable
class SmQuote {
  const SmQuote({required this.courseId, required this.list, this.compareAt, this.discount = 0, required this.amount, this.currency = 'AZN', this.promoCode, this.promoError});
  factory SmQuote.fromJson(Json j) => SmQuote(
      courseId: _s(j['course_id']), list: _dn(j['list']) ?? 0, compareAt: _dn(j['compare_at']), discount: _dn(j['discount']) ?? 0,
      amount: _dn(j['amount']) ?? 0, currency: _sn(j['currency']) ?? 'AZN', promoCode: _sn(j['promo_code']), promoError: _sn(j['promo_error']));
  final String courseId, currency;
  final double list, discount, amount;
  final double? compareAt;
  final String? promoCode, promoError;
}

/// supermama-pay `epoint_start` answer.
@immutable
class SmEpointStart {
  const SmEpointStart({this.free = false, this.orderId = '', this.checkoutUrl, this.amount});
  final bool free;
  final String orderId;
  final String? checkoutUrl;
  final double? amount;
}

/// supermama-pay `order_status` answer: `pending` | `paid` | `failed` | `refunded` | `cancelled`.
@immutable
class SmOrderStatus {
  const SmOrderStatus({required this.status, this.courseId = '', this.amount});
  final String status, courseId;
  final double? amount;
}

/// The one-tap request (`SmRequestInput`).
@immutable
class SmRequestInput {
  const SmRequestInput({required this.name, required this.phone, this.serviceId, this.contactPref = 'call', this.preferredTime, this.message, this.stageNote, this.shareStage = false});
  final String name, phone, contactPref;
  final String? serviceId, preferredTime, message, stageNote;
  final bool shareStage;

  /// The `p` argument of supermama_request_v1 (unset optional fields are left out, like `undefined` in JSON).
  Json toParams() => {
        'name': name,
        'phone': phone,
        'service_id': serviceId,
        'contact_pref': contactPref,
        'preferred_time': preferredTime,
        if (message != null) 'message': message,
        if (stageNote != null) 'stage_note': stageNote,
        'share_stage': shareStage,
        'consent': kSmContactConsent,
      };
}

/// `createSupermamaApi(client)`.
class SupermamaApi {
  const SupermamaApi(this.backend);
  final SupermamaBackend backend;

  Future<SupermamaFlags> flags() async => parseSupermamaFlags(await backend.rpc('supermama_flags_v1'));

  Future<SmCatalog> catalog(String language) async => SmCatalog.fromJson(await backend.rpc('supermama_catalog_v1', {'p_language': smLanguage(language)}));

  Future<List<SmClass>> schedule([int days = 14]) async =>
      [for (final c in _list(await backend.rpc('supermama_schedule_v1', {'p_days': days}))) SmClass.fromJson(c)];

  Future<SmBookResult> book(String classId, String name, String phone) async {
    final j = _map(await backend.rpc('supermama_book_v1', {'p_class': classId, 'p_name': name, 'p_phone': phone, 'p_consent': kSmContactConsent}));
    return SmBookResult(id: _s(j['id']), status: _s(j['status']), already: _b(j['already']));
  }

  Future<void> cancelBooking(String bookingId) => backend.rpc('supermama_booking_cancel_v1', {'p_booking': bookingId});

  Future<String> request(SmRequestInput input) async => _s(_map(await backend.rpc('supermama_request_v1', {'p': input.toParams()}))['id']);

  /// `activity().bookings`.
  Future<List<SmBookingRow>> myBookings() async {
    final j = _map(await backend.rpc('supermama_my_activity_v1'));
    return [
      for (final b in _list(j['bookings']))
        SmBookingRow(
          id: _s(b['id']),
          status: _s(b['status']),
          title: _s(b['title']),
          startsAt: DateTime.tryParse(_s(b['starts_at']))?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
        ),
    ];
  }

  Future<SmCourseDetail> course(String courseId, String language) async =>
      SmCourseDetail.fromJson(await backend.rpc('supermama_course_v1', {'p_course': courseId, 'p_language': smLanguage(language)}));

  Future<List<SmCourse>> myCourses(String language) async =>
      [for (final c in _list(await backend.rpc('supermama_my_courses_v1', {'p_language': smLanguage(language)}))) SmCourse.fromJson(c)];

  Future<void> saveProgress(String lessonId, num position, {bool completed = false}) => backend.rpc('supermama_progress_save_v1', {
        'p_lesson': lessonId,
        'p_position': position < 0 ? 0 : position.floor(),
        'p_completed': completed,
      });

  Future<String> ask(String? expertId, String question) async =>
      _s(_map(await backend.rpc('supermama_ask_v1', {'p_expert': expertId, 'p_question': question, 'p_consent': kSmQuestionConsent}))['id']);

  Future<List<SmQuestion>> myQuestions() async => [for (final q in _list(await backend.rpc('supermama_my_questions_v1'))) SmQuestion.fromJson(q)];

  /// `staffLabels(userIds)`: which of these authors (at most 200) are Supermama staff; empty while the
  /// `community_label` flag is off.
  Future<List<String>> staffLabels(List<String> userIds) async {
    final v = await backend.rpc('supermama_staff_labels_v1', {'p_users': userIds});
    return v is List ? [for (final id in v) if (id is String) id] : const [];
  }

  Future<SmSignedVideo> videoUrl(String lessonId) async {
    final j = _map(await backend.invoke('supermama-video', {'lesson_id': lessonId}));
    final expires = DateTime.tryParse(_s(j['expires_at']));
    return SmSignedVideo(url: _s(j['url']), expiresAt: expires?.millisecondsSinceEpoch ?? -1);
  }

  /// `quote(courseId, promo)`: the server price of the course with an optional promo code.
  Future<SmQuote> quote(String courseId, String? promo) async =>
      SmQuote.fromJson(_map(await backend.rpc('supermama_quote_v1', {'p_course': courseId, 'p_promo': promo == null || promo.isEmpty ? null : promo})));

  /// `epointReady()`: GET supermama-pay → `{epoint}`; false on any failure.
  Future<bool> epointReady() async {
    try {
      return _map(await backend.invokeGet('supermama-pay'))['epoint'] == true;
    } catch (_) {
      return false;
    }
  }

  /// `epointStart(courseId, promo, language)`: the server-priced order and its Epoint checkout URL, or `free`.
  Future<SmEpointStart> epointStart(String courseId, String? promo, String language) async {
    final j = _map(await backend.invoke('supermama-pay', {'action': 'epoint_start', 'course_id': courseId, 'promo': promo, 'language': language}));
    return SmEpointStart(free: _b(j['free']), orderId: _s(j['order_id']), checkoutUrl: _sn(j['checkout_url']), amount: _dn(j['amount']));
  }

  /// `orderStatus(orderId)`: the caller's own order.
  Future<SmOrderStatus> orderStatus(String orderId) async {
    final j = _map(await backend.invoke('supermama-pay', {'action': 'order_status', 'order_id': orderId}));
    return SmOrderStatus(status: _s(j['status']), courseId: _s(j['course_id']), amount: _dn(j['amount']));
  }
}
