// Ported from: src/lib/supermama/labels.ts (createLabelBatcher)
//
// Community "Supermama" label: which post authors are Supermama staff. Lookups from many post cards and comments are
// batched into one supermama_staff_labels_v1 call (at most 200 ids; more follow in the next call) and cached for the
// session. The server answers nothing while the community_label flag is off.
import 'dart:async';

/// `(ids) => smApi.staffLabels(ids)`.
typedef SmStaffFetch = Future<List<String>> Function(List<String> ids);

/// `createLabelBatcher(fetchIds, delayMs)`.
class SmLabelBatcher {
  SmLabelBatcher(this._fetch, {this.delay = const Duration(milliseconds: 40)});

  final SmStaffFetch _fetch;
  final Duration delay;

  /// At most this many ids per call (the RPC answers nothing above it).
  static const int maxIds = 200;

  final Map<String, bool> _known = {};

  /// Ids waiting for the next call, each with its waiting lookups (insertion order = call order).
  final Map<String, List<Completer<void>>> _queue = {};
  Timer? _timer;

  /// The cached answer for [userId], null while unknown.
  bool? known(String userId) => _known[userId];

  Future<void> _flush() async {
    _timer = null;
    final ids = _queue.keys.take(maxIds).toList();
    final done = [for (final id in ids) ...?_queue.remove(id)];
    var staff = const <String>[];
    try {
      staff = await _fetch(ids);
    } catch (_) {
      staff = const [];
    }
    final set = staff.toSet();
    for (final id in ids) {
      _known[id] = set.contains(id);
    }
    for (final c in done) {
      if (!c.isCompleted) c.complete();
    }
    if (_queue.isNotEmpty) _timer = Timer(delay, () => unawaited(_flush()));
  }

  /// `isStaff(userId)`.
  Future<bool> isStaff(String userId) async {
    final cached = _known[userId];
    if (cached != null) return cached;
    final waiter = Completer<void>();
    (_queue[userId] ??= []).add(waiter);
    _timer ??= Timer(delay, () => unawaited(_flush()));
    await waiter.future;
    return _known[userId] ?? false;
  }

  /// `clear()`.
  void clear() => _known.clear();

  /// Stops a pending batch (the waiting lookups answer false).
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
