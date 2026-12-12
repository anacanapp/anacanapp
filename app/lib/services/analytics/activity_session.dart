// Ported from: src/components/ActivitySession.tsx
//
// App open / resume for the signed-in user: records today's retention row (user_activity_days, once per day,
// independent of analytics consent) and the `app_opened` analytics event (consent-gated inside the analytics
// service, at most once per [kAppOpenResumeGap] for resumes). Mounted by AppSessionHosts while signed in.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart' show authUserProvider;
import '../../core/net/backend_providers.dart' show supabaseClientProvider;
import '../../core/offline/offline_providers.dart' show appResumeEventsProvider;
import '../../state/persisted_store.dart' show localStoreProvider;
import 'activity.dart';
import 'analytics_providers.dart' show analyticsServiceProvider;

/// `APP_OPEN_RESUME_GAP_MS`: a resume within this window is the same visit, so app_opened is not repeated.
const Duration kAppOpenResumeGap = Duration(minutes: 30);

/// The recorder for this app container (Supabase writer, LocalStore marker).
final activityDayRecorderProvider = Provider<ActivityDayRecorder>((ref) {
  final store = ref.watch(localStoreProvider);
  return ActivityDayRecorder(
    write: (userId) async {
      await ref
          .read(supabaseClientProvider)
          .from('user_activity_days')
          .upsert({'user_id': userId}, onConflict: 'user_id,day', ignoreDuplicates: true);
    },
    readMarker: store.getItem,
    writeMarker: store.setItem,
  );
});

/// Decides when an open counts as `app_opened` (launch always, resume after [gap]).
class AppOpenGate {
  AppOpenGate({this.gap = kAppOpenResumeGap, DateTime Function()? now}) : _now = now ?? DateTime.now;
  final Duration gap;
  final DateTime Function() _now;
  DateTime? _lastOpen;

  /// True when `app_opened` should be logged for [trigger] (`launch` | `resume`).
  bool shouldLog(String trigger) {
    final now = _now();
    final last = _lastOpen;
    if (trigger == 'resume' && last != null && now.difference(last) < gap) return false;
    _lastOpen = now;
    return true;
  }
}

class ActivitySessionHost extends ConsumerStatefulWidget {
  const ActivitySessionHost({super.key});

  @override
  ConsumerState<ActivitySessionHost> createState() => _ActivitySessionHostState();
}

class _ActivitySessionHostState extends ConsumerState<ActivitySessionHost> {
  StreamSubscription<void>? _resumes;
  String? _userId;
  AppOpenGate _gate = AppOpenGate();

  @override
  void initState() {
    super.initState();
    _resumes = ref.read(appResumeEventsProvider).listen((_) => _opened('resume'));
    _start(ref.read(authUserProvider)?.id);
    ref.listenManual<String?>(authUserProvider.select((u) => u?.id), (previous, next) {
      if (previous != next) _start(next);
    });
  }

  void _start(String? userId) {
    _userId = userId;
    _gate = AppOpenGate();
    if (userId != null) _opened('launch');
  }

  void _opened(String trigger) {
    final userId = _userId;
    if (!mounted || userId == null) return;
    unawaited(ref.read(activityDayRecorderProvider).record(userId).catchError((Object _) => false));
    if (!_gate.shouldLog(trigger)) return;
    unawaited(ref.read(analyticsServiceProvider).logEvent('app_opened', {'trigger': trigger}).catchError((Object _) {}));
  }

  @override
  void dispose() {
    unawaited(_resumes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
