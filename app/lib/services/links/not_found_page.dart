// Ported from: src/pages/NotFound.tsx
//
// The 404 page of the outer router (any path that is neither a native route nor a known app path; AppPathLink's
// "known path" branch is shell/router.dart). "Return to Home" is `<a href="/">`: the app root.
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/tr.dart';
import '../../design/design.dart';

class NotFoundPage extends StatefulWidget {
  const NotFoundPage({super.key, required this.path, this.onHome});

  /// `location.pathname` the user tried (logged like React's console.error).
  final String path;

  /// Defaults to `GoRouter.of(context).go('/')`.
  final VoidCallback? onHome;

  @override
  State<NotFoundPage> createState() => _NotFoundPageState();
}

class _NotFoundPageState extends State<NotFoundPage> {
  void _log() => debugPrint('404 Error: User attempted to access non-existent route: ${widget.path}');

  @override
  void initState() {
    super.initState();
    _log();
  }

  @override
  void didUpdateWidget(NotFoundPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _log();
  }

  void _home() {
    final onHome = widget.onHome;
    if (onHome != null) {
      onHome();
      return;
    }
    GoRouter.of(context).go('/');
  }

  @override
  Widget build(BuildContext context) {
    final a = AnacanTokens.of(context).a;
    // v4: adaptive page background, white radius-28 card, coral tint tile, 52px solid coral pill.
    return V4AdaptiveBackground(
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 28),
              decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: a.cardShadow),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(20)),
                    child: const Text('🧭', style: TextStyle(fontSize: 28)),
                  ),
                  const SizedBox(height: 16),
                  Text('404', textAlign: TextAlign.center, style: AV4.text(40, weight: FontWeight.w700, color: a.ink, ls: -0.02, height: 1.2)),
                  const SizedBox(height: 8),
                  Text(tr('notfound_oops_page_not_found', 'Oops! Page not found'),
                      textAlign: TextAlign.center, style: AV4.text(15, color: a.inkSoft, height: 1.5)),
                  const SizedBox(height: 22),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _home,
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(26), boxShadow: a.coralShadow),
                      child: Text(tr('notfound_return_to_home', 'Return to Home'),
                          style: AV4.text(15, weight: FontWeight.w600, color: a.onCoral)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
