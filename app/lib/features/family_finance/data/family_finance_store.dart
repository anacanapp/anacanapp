// Ported from: the "Ailə maliyyəsi" v4 prototype (money.js `D` in localStorage `anacan-aile-maliyyesi-v1`, and the
//              session state `S.done / S.qa / S.ck / S.used` of the lessons)
//
// Device-only storage, like the prototype ("xərc, hədəf və ödəniş qeydləri yalnız telefonda saxlanılır və heç yerə
// göndərilmir"): the app's LocalStore, one key per signed-in user (user-written local data survives logout like the
// other per-user notes; another account on the same phone gets its own record). There is no server table and nothing
// is sent anywhere. The prototype seeded demo money data and demo lesson progress; the app starts empty.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_providers.dart' show authUserProvider;
import '../../../domain/js_compat.dart' show DomainClock;
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../domain/money.dart';

/// Shows the prototype's sponsor slots: the "Sponsorluq" labels, the module partner card and the sponsor placement
/// notes. Off: no partnership is confirmed, so nothing may look like one.
final familyFinanceSponsorSlotsProvider = Provider<bool>((ref) => false, name: 'familyFinanceSponsorSlotsProvider');

/// The partner shown on the module card ("Tərəfdaş: ..."), only with the sponsor slots on. None is confirmed.
final familyFinanceSponsorNameProvider = Provider<String?>((ref) => null, name: 'familyFinanceSponsorNameProvider');

/// Offers "Nümunə məlumatı yüklə" (the prototype's demo household with sample amounts). Off by default.
final familyFinanceDemoDataProvider = Provider<bool>((ref) => false, name: 'familyFinanceDemoDataProvider');

/// The clock of the section (tests freeze it).
final familyFinanceClockProvider = Provider<DateTime Function()>((ref) => DomainClock.now, name: 'familyFinanceClockProvider');

/// Whose record is open: the signed-in user's id, `local` without a session.
final familyFinanceScopeProvider = Provider<String>((ref) => ref.watch(authUserProvider)?.id ?? 'local', name: 'familyFinanceScopeProvider');

String ffMoneyKey(String scope) => 'anacan-aile-maliyyesi-v1:$scope';
String ffProgressKey(String scope) => 'anacan-aile-maliyyesi-progress-v1:$scope';

/// Lesson progress: finished lessons (`m-l`), quiz answers (`m-l-p` → option), ticked checklist rows (`m-l-p-i`) and
/// the calculators opened at least once.
@immutable
class FfProgress {
  const FfProgress({this.done = const {}, this.answers = const {}, this.checks = const {}, this.usedTools = const {}});
  final Set<String> done;
  final Map<String, int> answers;
  final Set<String> checks;
  final Set<String> usedTools;

  FfProgress copyWith({Set<String>? done, Map<String, int>? answers, Set<String>? checks, Set<String>? usedTools}) => FfProgress(
        done: done ?? this.done,
        answers: answers ?? this.answers,
        checks: checks ?? this.checks,
        usedTools: usedTools ?? this.usedTools,
      );

  Map<String, Object?> toJson() =>
      {'v': 1, 'done': done.toList(), 'qa': answers, 'ck': checks.toList(), 'used': usedTools.toList()};

  static FfProgress fromJson(Object? j) {
    if (j is! Map || j['v'] != 1) return const FfProgress();
    Set<String> set(Object? raw) => {if (raw is List) for (final e in raw) '$e'};
    final qa = j['qa'];
    return FfProgress(
      done: set(j['done']),
      answers: {if (qa is Map) for (final e in qa.entries) if (e.value is num) '${e.key}': (e.value as num).toInt()},
      checks: set(j['ck']),
      usedTools: set(j['used']),
    );
  }
}

@immutable
class FfState {
  const FfState(this.money, this.progress);
  final FfMoneyData money;
  final FfProgress progress;
}

final familyFinanceStoreProvider = NotifierProvider<FamilyFinanceStore, FfState>(FamilyFinanceStore.new, name: 'familyFinanceStoreProvider');

class FamilyFinanceStore extends Notifier<FfState> {
  late String _scope;

  @override
  FfState build() {
    _scope = ref.watch(familyFinanceScopeProvider);
    final store = ref.watch(localStoreProvider);
    final money = FfMoneyData.fromJson(store.readJson(ffMoneyKey(_scope))) ?? FfMoneyData.empty();
    return FfState(money, FfProgress.fromJson(store.readJson(ffProgressKey(_scope))));
  }

  DateTime get now => ref.read(familyFinanceClockProvider)();

  /// Applies [change] to a copy of the money record, stores it and returns what [change] returned.
  T updateMoney<T>(T Function(FfMoneyData d, DateTime now) change) {
    final d = state.money.copy();
    final result = change(d, now);
    ref.read(localStoreProvider).writeJson(ffMoneyKey(_scope), d.toJson());
    state = FfState(d, state.progress);
    return result;
  }

  void updateProgress(FfProgress Function(FfProgress p) change) {
    final p = change(state.progress);
    ref.read(localStoreProvider).writeJson(ffProgressKey(_scope), p.toJson());
    state = FfState(state.money, p);
  }

  /// `data-reset`: an empty record, or the demo household when [sample].
  void resetMoney({required bool sample}) {
    final d = sample ? ffSampleData(now) : FfMoneyData.empty();
    ref.read(localStoreProvider).writeJson(ffMoneyKey(_scope), d.toJson());
    state = FfState(d, state.progress);
  }

  void markToolUsed(String id) {
    if (state.progress.usedTools.contains(id)) return;
    updateProgress((p) => p.copyWith(usedTools: {...p.usedTools, id}));
  }
}
