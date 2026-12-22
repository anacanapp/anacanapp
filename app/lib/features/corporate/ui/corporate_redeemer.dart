// Ported from: src/components/corporate/CorporateRedeemer.tsx
//
// Joins the company programme from a saved /sirket/<CODE> QR code once a session exists (after signup, login or on
// the next start). Final refusals drop the code with an error toast; network or server failures keep it.
// The code arrives through app/deep_links.dart (`/sirket/<CODE>` → savePendingCorp → corpPendingEvents).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_providers.dart' show authUserProvider;
import '../../../core/cache/cache.dart';
import '../../../core/i18n/i18n.dart' show currentLanguage;
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../settings/ui/settings_ui.dart' show toasts;
import '../data/corporate.dart';

/// Headless redeemer mounted once inside the signed-in frame (App.tsx `<CorporateRedeemer />`).
class CorporateRedeemer extends ConsumerStatefulWidget {
  const CorporateRedeemer({super.key});

  @override
  ConsumerState<CorporateRedeemer> createState() => _CorporateRedeemerState();
}

class _CorporateRedeemerState extends ConsumerState<CorporateRedeemer> {
  bool _busy = false;
  StreamSubscription<String>? _pending;

  Future<void> _run() async {
    final userId = ref.read(authUserProvider)?.id;
    if (userId == null || _busy) return;
    final store = ref.read(localStoreProvider);
    final code = readPendingCorp(store);
    if (code == null) return;
    _busy = true;
    final toast = toasts(context);
    final client = ref.read(queryClientProvider);
    try {
      final language = currentLanguage();
      final result = await corporateJoin(ref.read(corporateBackendProvider), {'action': 'code', 'code': code, 'language': language});
      if (!mounted) return;
      if (!result.ok) {
        if (kCorpFinalErrors.contains(result.error)) {
          clearPendingCorp(store);
          toast.error(corpErrorText(result, language));
        }
      } else if (!result.sent) {
        clearPendingCorp(store);
        toast.success(corpJoinedText(result, language));
        refreshCorpPremium(client);
      }
    } finally {
      _busy = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _pending = corpPendingEvents.stream.listen((_) => unawaited(_run()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run());
    });
    ref.listenManual(authUserProvider.select((u) => u?.id), (_, next) {
      if (next != null) unawaited(_run());
    });
  }

  @override
  void dispose() {
    unawaited(_pending?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
