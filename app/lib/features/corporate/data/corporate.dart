// Ported from: src/lib/corporate.ts (normalizeCorpCode, corporateJoin, fetchCorporateMembership, CORP_FINAL,
//              corpErrorText, corpCodeFromUrl, savePendingCorp / readPendingCorp / clearPendingCorp,
//              PREMIUM_QUERY_KEYS), src/data/corporate/index.ts (useCorporateText), the `corporate-membership` query of
//              src/components/corporate/CorporateJoinDialog.tsx
//
// Company programme (supabase/migrations/20261202120000_corporate_program.sql, functions/corporate-join). An employee
// joins with a company code (/sirket/<CODE> QR link or typed) or a verified work e-mail; Premium then comes from a
// web_subscriptions row 'corp_<member>' that lives until the contract ends. The company sees counts only.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_providers.dart' show authUserProvider;
import '../../../core/cache/cache.dart';
import '../../../core/data/db.dart';
import '../../../core/i18n/i18n.dart' show currentLanguage, normalizeAppLanguage;
import '../../../shell/links/js_url.dart';
import '../../../state/local_store.dart';
import '../corporate_copy.g.dart';

// ── copy ─────────────────────────────────────────────────────────────────────────────────────────────────────

/// `useCorporateText(language)[key]`: own language, else English, else Azerbaijani; the key when none has it.
String corpText(String key, [String? language]) =>
    kCorporateCopy.lookup(key, normalizeAppLanguage(language ?? currentLanguage())) ?? key;

/// `fill(template, values)`: `{name}` placeholders; unknown ones stay.
String corpFill(String template, Map<String, Object?> values) =>
    template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => values.containsKey(m[1]) ? '${values[m[1]]}' : m[0]!);

// ── codes ────────────────────────────────────────────────────────────────────────────────────────────────────

final RegExp kCorpCodeRe = RegExp(r'^[A-Z0-9][A-Z0-9-]{3,31}$');

/// `normalizeCorpCode(raw)`: trimmed, upper-cased, without spaces; null when it is not a code.
String? normalizeCorpCode(String? raw) {
  final code = (raw ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  return kCorpCodeRe.hasMatch(code) ? code : null;
}

/// `corpCodeFromUrl(url)`: the code of a `/sirket/<CODE>` link (web path, universal link or `anacan://sirket/<CODE>`)
/// or of `/sirket?kod=<CODE>`.
String? corpCodeFromUrl(String url) {
  final parsed = JsUrl.parse(url, base: 'https://app.anacan.az');
  if (parsed == null) return null;
  final host = parsed.port.isEmpty ? parsed.hostname : '${parsed.hostname}:${parsed.port}';
  final path = parsed.protocol == 'anacan:' ? '/$host${parsed.pathname}' : parsed.pathname;
  final match = RegExp(r'^/sirket(?:/([^/?#]+))?/?$', caseSensitive: false).firstMatch(path);
  if (match == null) return null;
  try {
    return normalizeCorpCode(match.group(1) != null ? Uri.decodeComponent(match.group(1)!) : parsed.searchParams.get('kod'));
  } catch (_) {
    return null;
  }
}

// ── pending QR code (kept until a session exists) ───────────────────────────────────────────────────────────

/// LocalStore key (`anacan:corp-code` = `{code, at}`).
const String kPendingCorpKey = 'anacan:corp-code';
const Duration kPendingCorpTtl = Duration(days: 30);

/// Broadcast of `CORP_PENDING_EVENT` (`anacan:corp-pending`) for the redeemer.
final StreamController<String> corpPendingEvents = StreamController<String>.broadcast();

String? savePendingCorp(LocalStore store, String raw, {DateTime? now}) {
  final code = normalizeCorpCode(raw);
  if (code == null) return null;
  try {
    store.writeJson(kPendingCorpKey, {'code': code, 'at': (now ?? DateTime.now()).millisecondsSinceEpoch});
  } catch (_) {}
  corpPendingEvents.add(code);
  return code;
}

String? readPendingCorp(LocalStore store, {DateTime? now}) {
  try {
    final value = store.readJson(kPendingCorpKey);
    if (value is! Map) return null;
    final at = value['at'];
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (at is! num || t - at > kPendingCorpTtl.inMilliseconds) {
      store.removeItem(kPendingCorpKey);
      return null;
    }
    return normalizeCorpCode(value['code'] as String?);
  } catch (_) {
    return null;
  }
}

void clearPendingCorp(LocalStore store) {
  try {
    store.removeItem(kPendingCorpKey);
  } catch (_) {}
}

// ── backend ──────────────────────────────────────────────────────────────────────────────────────────────────

/// The two server calls of the programme (`supabase.functions.invoke` / `supabase.rpc`), swappable in tests.
abstract interface class CorporateBackend {
  Future<DbResult<Object?>> invoke(String name, Object? body);
  Future<DbResult<Object?>> rpc(String fn, [Map<String, dynamic>? params]);
}

class DbCorporateBackend implements CorporateBackend {
  DbCorporateBackend(this._db);
  final Db _db;

  @override
  Future<DbResult<Object?>> invoke(String name, Object? body) => _db.invoke(name, body: body);

  @override
  Future<DbResult<Object?>> rpc(String fn, [Map<String, dynamic>? params]) => _db.rpcResult(fn, params: params);
}

final corporateBackendProvider = Provider<CorporateBackend>((ref) => DbCorporateBackend(ref.watch(dbProvider)), name: 'corporateBackendProvider');

/// `CorpJoin | CorpFail | {ok: true, sent: true, account}`.
@immutable
class CorpResult {
  const CorpResult.joined({this.account, this.endsAt, this.already = false})
      : ok = true,
        sent = false,
        error = null,
        retryIn = null;
  const CorpResult.sent({this.account})
      : ok = true,
        sent = true,
        already = false,
        endsAt = null,
        error = null,
        retryIn = null;
  const CorpResult.failed(String this.error, {this.retryIn})
      : ok = false,
        sent = false,
        already = false,
        account = null,
        endsAt = null;

  final bool ok;

  /// The e-mail code was sent (e-mail step one).
  final bool sent;
  final bool already;
  final String? account;
  final String? endsAt;
  final String? error;
  final int? retryIn;

  /// A joined result (not the e-mail "sent" step).
  bool get joined => ok && !sent;

  @override
  bool operator ==(Object other) =>
      other is CorpResult &&
      other.ok == ok &&
      other.sent == sent &&
      other.already == already &&
      other.account == account &&
      other.endsAt == endsAt &&
      other.error == error &&
      other.retryIn == retryIn;

  @override
  int get hashCode => Object.hash(ok, sent, already, account, endsAt, error, retryIn);

  @override
  String toString() => ok
      ? (sent ? '{ok: true, sent: true, account: $account}' : '{ok: true, account: $account, ends_at: $endsAt, already: $already}')
      : '{ok: false, error: $error${retryIn == null ? '' : ', retry_in: $retryIn'}}';
}

String? _str(Object? v) => v is String ? v : null;

/// `corporateJoin(body)`: POST corporate-join. Outcomes come back as 200 `{ok, ...}`; anything else is 'unavailable'.
Future<CorpResult> corporateJoin(CorporateBackend backend, Map<String, Object?> body) async {
  try {
    final res = await backend.invoke('corporate-join', body);
    final data = res.data;
    if (res.error == null && data is Map && data['ok'] is bool) {
      if (data['ok'] != true) {
        final error = _str(data['error']) ?? 'unavailable';
        final retry = data['retry_in'];
        return CorpResult.failed(error, retryIn: retry is num ? retry.toInt() : null);
      }
      if (data['sent'] == true) return CorpResult.sent(account: _str(data['account']));
      return CorpResult.joined(account: _str(data['account']), endsAt: _str(data['ends_at']), already: data['already'] == true);
    }
    return const CorpResult.failed('unavailable');
  } catch (_) {
    return const CorpResult.failed('unavailable');
  }
}

/// `CorpMembership`: `{account: null}` when the person is in no programme.
@immutable
class CorpMembership {
  const CorpMembership({this.account, this.endsAt, this.live, this.joinedAt});
  static const CorpMembership none = CorpMembership();

  final String? account;
  final String? endsAt;

  /// `_corp_live(account)`: false while the company's programme is paused or over.
  final bool? live;
  final String? joinedAt;

  bool get isMember => account != null && account!.isNotEmpty;

  /// Premium comes through the employer right now.
  bool get premiumActive => isMember && live != false;

  factory CorpMembership.fromJson(Object? json) {
    if (json is! Map) return none;
    final live = json['live'];
    return CorpMembership(
      account: _str(json['account']),
      endsAt: _str(json['ends_at']),
      live: live is bool ? live : null,
      joinedAt: _str(json['joined_at']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CorpMembership && other.account == account && other.endsAt == endsAt && other.live == live && other.joinedAt == joinedAt;
  @override
  int get hashCode => Object.hash(account, endsAt, live, joinedAt);
}

/// `fetchCorporateMembership()`: an error reads as "no membership".
Future<CorpMembership> fetchCorporateMembership(CorporateBackend backend) async {
  try {
    final res = await backend.rpc('corporate_my_membership_v1');
    if (res.error != null) return CorpMembership.none;
    return CorpMembership.fromJson(res.data);
  } catch (_) {
    return CorpMembership.none;
  }
}

/// `['corporate-membership']` (per signed-in person), 30 s fresh like the dialog's query.
final corporateMembershipQuery = queryProvider<CorpMembership>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u?.id));
  return QueryOptions<CorpMembership>(
    queryKey: ['corporate-membership', uid],
    enabled: uid != null,
    staleTime: const Duration(seconds: 30),
    meta: const {'persist': false},
    queryFn: (_) => fetchCorporateMembership(ref.read(corporateBackendProvider)),
  );
}, name: 'corporateMembershipQuery');

// ── errors ───────────────────────────────────────────────────────────────────────────────────────────────────

/// `CORP_FINAL`: errors that will not change by trying again; a saved QR code is dropped.
const Set<String> kCorpFinalErrors = {
  'corp_code_not_found', 'corp_code_inactive', 'corp_code_full', 'corp_not_found', 'corp_inactive', //
  'corp_full', 'corp_other_employer',
};

/// `corpErrorText(text, result)`.
String corpErrorText(CorpResult result, [String? language]) {
  String t(String key) => corpText(key, language);
  switch (result.error) {
    case 'corp_code_not_found':
    case 'corp_not_found':
      return t('err_code');
    case 'corp_code_inactive':
      return t('err_code_off');
    case 'corp_code_full':
      return t('err_code_full');
    case 'corp_full':
      return t('err_full');
    case 'corp_inactive':
      return t('err_inactive');
    case 'corp_other_employer':
      return t('err_other');
    case 'corp_domain_not_found':
      return t('err_domain');
    case 'corp_email_invalid':
      return t('err_email');
    case 'wrong_code':
      return t('err_wrong');
    case 'expired':
    case 'no_code':
      return t('err_expired');
    case 'too_many':
      return t('err_too_many');
    case 'rate_limited':
      return t('err_wait').replaceAll('{seconds}', '${result.retryIn ?? 60}');
    case 'send_failed':
      return t('err_send');
    default:
      return t('err_failed');
  }
}

/// The success toast of a joined result (`already` / `success`).
String corpJoinedText(CorpResult result, [String? language]) =>
    corpFill(corpText(result.already ? 'already' : 'success', language), {'company': result.account ?? ''});

// ── Premium refresh ──────────────────────────────────────────────────────────────────────────────────────────

/// `PREMIUM_QUERY_KEYS`: query roots refreshed after joining (Premium comes from the new web subscription row).
const Set<String> kCorpPremiumRoots = {'premium-access-v1', 'subscription', 'household-premium', 'corporate-membership'};

/// Invalidates every query under [kCorpPremiumRoots].
void refreshCorpPremium(QueryClient client) => unawaited(
    client.invalidateQueries(predicate: (q) => q.queryKey.isNotEmpty && kCorpPremiumRoots.contains('${q.queryKey.first}')));
