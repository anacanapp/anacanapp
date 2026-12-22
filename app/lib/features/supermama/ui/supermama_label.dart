// Ported from: src/components/supermama/SupermamaLabel.tsx
//
// "Supermama" label next to a community author who is Supermama staff (flag community_label). The community feature
// renders it through `communityAuthorLabelProvider` (community_slots.dart); trees without that wiring show nothing,
// like the React label without a query client.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_providers.dart' show authUserProvider;
import '../../../design/design.dart';
import '../data/labels.dart';
import '../supermama_providers.dart' show supermamaApiProvider, supermamaFlagsProvider;
import 'sm_ui.dart' show kSmMark;

/// One batcher per signed-in person (the answers are cached for the session).
final supermamaLabelBatcherProvider = Provider<SmLabelBatcher>((ref) {
  ref.watch(authUserProvider.select((u) => u?.id));
  final api = ref.watch(supermamaApiProvider);
  final batcher = SmLabelBatcher(api.staffLabels);
  ref.onDispose(batcher.dispose);
  return batcher;
}, name: 'supermamaLabelBatcherProvider');

/// `CommunityAuthorLabelBuilder` for the community wiring: `<SupermamaLabel userId />`.
Widget supermamaCommunityLabelSlot(BuildContext context, String? userId) =>
    userId == null || userId.isEmpty ? const SizedBox.shrink() : SupermamaLabel(userId: userId);

class SupermamaLabel extends ConsumerStatefulWidget {
  const SupermamaLabel({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<SupermamaLabel> createState() => _SupermamaLabelState();
}

class _SupermamaLabelState extends ConsumerState<SupermamaLabel> {
  bool _staff = false;
  SmLabelBatcher? _asked;
  String? _askedId;

  void _lookup(SmLabelBatcher batcher) {
    if (identical(batcher, _asked) && _askedId == widget.userId) return;
    _asked = batcher;
    _askedId = widget.userId;
    final id = widget.userId;
    final cached = batcher.known(id);
    _staff = cached ?? false;
    if (cached != null) return;
    batcher.isStaff(id).then((value) {
      if (mounted && identical(_asked, batcher) && _askedId == id && value != _staff) setState(() => _staff = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(supermamaFlagsProvider.select((f) => f.communityLabel));
    if (!on) return const SizedBox.shrink();
    _lookup(ref.watch(supermamaLabelBatcherProvider));
    if (!_staff) return const SizedBox.shrink();
    return Semantics(
      label: 'Supermama',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('supermama-label'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        // SupermamaLabel.tsx literals: background #fff3c4, color #1c5a80.
        decoration: BoxDecoration(color: const V4Auto(0xFFFFF3C4), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Image.asset(kSmMark, width: 8, height: 12, errorBuilder: (_, _, _) => const SizedBox(width: 8, height: 12)),
          const SizedBox(width: 3),
          Text('Supermama', style: V4.t(10.5, weight: FontWeight.w800, color: const V4Auto(0xFF1C5A80), height: 1.3)),
        ]),
      ),
    );
  }
}
