// Flutter addition (Sağlam Ailə offer, 2026-12-23): the partner clinic's logo next to its doctors in the community.
//
// A clinic doctor is an account the admin linked to a partner clinic (partner_clinic_doctors, migration
// 20261223100000_clinic_partners.sql). Lookups from many post cards and comments are batched into one
// community_clinic_labels_v1 call (at most 200 ids) and cached for the session, like the Supermama label.
//
// Next to a professional badge (Ginekoloq / Pediatr / Ekspert) the label is `compact`: only the clinic logo on a small
// white rounded tile, so badge and logo read as one group (accessible label: the clinic name). Elsewhere it is a pill
// with the logo and the clinic name. A paused clinic or a removed doctor shows nothing.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart' show authUserProvider;
import '../../core/data/db.dart' show dbProvider;
import '../../design/design.dart';

/// The clinic shown next to one doctor.
@immutable
class ClinicLabelInfo {
  const ClinicLabelInfo({required this.clinic, required this.logoUrl});
  final String clinic;
  final String logoUrl;

  @override
  bool operator ==(Object other) => other is ClinicLabelInfo && other.clinic == clinic && other.logoUrl == logoUrl;
  @override
  int get hashCode => Object.hash(clinic, logoUrl);
}

typedef ClinicLabelFetch = Future<Map<String, ClinicLabelInfo>> Function(List<String> ids);

/// Parses the RPC answer `[{user_id, clinic, logo_url}]`; rows without an https logo or a name are skipped.
Map<String, ClinicLabelInfo> parseClinicLabels(Object? data) {
  final out = <String, ClinicLabelInfo>{};
  if (data is! List) return out;
  for (final row in data) {
    if (row is! Map) continue;
    final id = row['user_id'], clinic = row['clinic'], logo = row['logo_url'];
    if (id is String && clinic is String && clinic.trim().isNotEmpty && logo is String && logo.startsWith('https://')) {
      out[id] = ClinicLabelInfo(clinic: clinic.trim(), logoUrl: logo);
    }
  }
  return out;
}

/// Batches lookups into one call of at most [maxIds] ids and caches the answers (null = not a clinic doctor).
class ClinicLabelBatcher {
  ClinicLabelBatcher(this._fetch, {this.delay = const Duration(milliseconds: 40)});

  final ClinicLabelFetch _fetch;
  final Duration delay;
  static const int maxIds = 200;

  final Map<String, ClinicLabelInfo?> _known = {};
  final Map<String, List<Completer<void>>> _queue = {};
  Timer? _timer;

  /// Whether [userId] was already answered.
  bool isKnown(String userId) => _known.containsKey(userId);

  /// The cached clinic of [userId] (null while unknown or for a person without a clinic).
  ClinicLabelInfo? known(String userId) => _known[userId];

  Future<void> _flush() async {
    _timer = null;
    final ids = _queue.keys.take(maxIds).toList();
    final done = [for (final id in ids) ...?_queue.remove(id)];
    var found = const <String, ClinicLabelInfo>{};
    try {
      found = await _fetch(ids);
    } catch (_) {
      found = const {};
    }
    for (final id in ids) {
      _known[id] = found[id];
    }
    for (final c in done) {
      if (!c.isCompleted) c.complete();
    }
    if (_queue.isNotEmpty) _timer = Timer(delay, () => unawaited(_flush()));
  }

  Future<ClinicLabelInfo?> clinicOf(String userId) async {
    if (_known.containsKey(userId)) return _known[userId];
    final waiter = Completer<void>();
    (_queue[userId] ??= []).add(waiter);
    _timer ??= Timer(delay, () => unawaited(_flush()));
    await waiter.future;
    return _known[userId];
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    final waiting = [for (final list in _queue.values) ...list];
    _queue.clear();
    for (final c in waiting) {
      if (!c.isCompleted) c.complete();
    }
  }
}

/// The server lookup; tests override it.
final clinicLabelFetchProvider = Provider<ClinicLabelFetch>((ref) {
  final db = ref.watch(dbProvider);
  return (ids) async {
    final result = await db.rpcResult('community_clinic_labels_v1', params: {'p_users': ids});
    // Until the migration is applied the RPC does not exist: no labels, no error.
    return result.error == null ? parseClinicLabels(result.data) : const {};
  };
}, name: 'clinicLabelFetchProvider');

/// One batcher per signed-in person (the answers are cached for the session).
final clinicLabelBatcherProvider = Provider<ClinicLabelBatcher>((ref) {
  ref.watch(authUserProvider.select((u) => u?.id));
  final batcher = ClinicLabelBatcher(ref.watch(clinicLabelFetchProvider));
  ref.onDispose(batcher.dispose);
  return batcher;
}, name: 'clinicLabelBatcherProvider');

const _kClinicInk = V4Auto(0xFF1C5A80);
const _kClinicPill = V4Auto(0xFFEAF3FA);

class ClinicLabel extends ConsumerStatefulWidget {
  const ClinicLabel({super.key, required this.userId, this.compact = false, this.scale = 1});
  final String userId;
  final bool compact;
  final double scale;

  @override
  ConsumerState<ClinicLabel> createState() => _ClinicLabelState();
}

class _ClinicLabelState extends ConsumerState<ClinicLabel> {
  ClinicLabelInfo? _info;
  ClinicLabelBatcher? _asked;
  String? _askedId;

  void _lookup(ClinicLabelBatcher batcher) {
    if (identical(batcher, _asked) && _askedId == widget.userId) return;
    _asked = batcher;
    _askedId = widget.userId;
    final id = widget.userId;
    _info = batcher.known(id);
    if (batcher.isKnown(id)) return;
    batcher.clinicOf(id).then((value) {
      if (mounted && identical(_asked, batcher) && _askedId == id && value != _info) setState(() => _info = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    _lookup(ref.watch(clinicLabelBatcherProvider));
    final info = _info;
    if (info == null) return const SizedBox.shrink();
    final k = widget.scale;
    Widget logo(double size) => ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: Image.network(
        info.logoUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
      ),
    );
    if (widget.compact) {
      return Semantics(
        label: info.clinic,
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: 4 * k),
          child: Container(
            key: const ValueKey('clinic-mark'),
            width: 17 * k,
            height: 17 * k,
            padding: EdgeInsets.all(1.5 * k),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(5 * k),
              border: Border.all(color: const Color(0x1A1C5A80), width: 0.6),
            ),
            child: logo(14 * k),
          ),
        ),
      );
    }
    return Semantics(
      label: info.clinic,
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('clinic-label'),
        padding: const EdgeInsetsDirectional.fromSTEB(3, 1, 7, 1),
        decoration: BoxDecoration(color: _kClinicPill, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            logo(13),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                info.clinic,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: V4.t(10.5, weight: FontWeight.w800, color: _kClinicInk, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `CommunityAuthorLabelBuilder` for the app wiring: the Supermama label and the clinic logo side by side (each shows
/// nothing for an author it does not apply to).
Widget clinicAndSupermamaLabels(
  Widget supermama,
  BuildContext context,
  String? userId, {
  bool compact = false,
  double scale = 1,
}) {
  if (userId == null || userId.isEmpty) return supermama;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      supermama,
      Flexible(
        child: ClinicLabel(userId: userId, compact: compact, scale: scale),
      ),
    ],
  );
}
