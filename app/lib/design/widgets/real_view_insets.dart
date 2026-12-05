// Full-screen layers drawn through an OverlayPortal inherit the MediaQuery of the place they are declared. Inside
// the shell's scroll body and sub screens that MediaQuery has the status-bar inset removed (the frame paints its
// own top spacer), so a full-screen layer would put its header under the status bar / notch. These helpers give
// such layers the real view insets back.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// [MediaQuery.of] with `padding` / `viewPadding` widened to the view's real insets (never narrowed, so a
/// MediaQuery set on purpose, e.g. in widget tests, still wins when it is larger).
MediaQueryData realViewInsetsMediaQuery(BuildContext context) {
  final media = MediaQuery.of(context);
  final view = View.maybeOf(context);
  if (view == null) return media;
  final real = MediaQueryData.fromView(view);
  EdgeInsets widest(EdgeInsets a, EdgeInsets b) =>
      EdgeInsets.fromLTRB(math.max(a.left, b.left), math.max(a.top, b.top), math.max(a.right, b.right), math.max(a.bottom, b.bottom));
  return media.copyWith(padding: widest(media.padding, real.padding), viewPadding: widest(media.viewPadding, real.viewPadding));
}

/// Wraps a full-screen layer so everything below reads the real view insets. Holds no render object, so a
/// [Positioned] child still reaches the overlay's stack.
class RealViewInsets extends StatelessWidget {
  const RealViewInsets({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(data: realViewInsetsMediaQuery(context), child: child);
}
