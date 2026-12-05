// Ported from: src/components/ForceUpdateScreen.tsx
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../../design/a_icon.dart';
import '../../design/icons.g.dart' show AIcons;
import '../../design/motion.dart' show ACurves, animationsDisabled;
import '../../design/theme.dart';
import '../../design/widgets/a_v4.dart';
import '../../design/widgets/v4.dart';
import 'app_update/app_update.dart' show openStoreUrl;
import 'app_update_copy.dart';

/// Full-screen forced update (cannot be dismissed). Texts come from the update rule in the user's language; any
/// missing text uses the built-in 25-language labels.
class ForceUpdateScreen extends StatefulWidget {
  const ForceUpdateScreen({
    super.key,
    this.title,
    this.message,
    required this.androidUrl,
    required this.iosUrl,
    this.currentVersion,
    this.buttonLabel,
    this.language,
    this.isIos,
    this.onOpenStore,
  });

  final String? title;
  final String? message;
  final String androidUrl;
  final String iosUrl;

  /// Installed version, shown under the button so support can see it in screenshots.
  final String? currentVersion;
  final String? buttonLabel;

  /// `readAppLanguage()` (defaults to the i18n runtime's language).
  final String? language;

  /// `Capacitor.getPlatform() === 'ios'` (defaults to the target platform).
  final bool? isIos;

  /// Test hook; default opens the store URL externally.
  final void Function(String url)? onOpenStore;

  @override
  State<ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

/// JS `a || b` for optional texts.
String _or(String? a, String b) => (a != null && a.isNotEmpty) ? a : b;

class _ForceUpdateScreenState extends State<ForceUpdateScreen> with TickerProviderStateMixin {
  // initial={{ opacity: 0 }} animate={{ opacity: 1 }} (framer default tween, 300 ms).
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 300))
    ..forward();
  // Icon: scale 0.85 → 1 and opacity 0 → 1 with { type: 'spring', stiffness: 220 } (damping 10, mass 1).
  late final AnimationController _spring = AnimationController.unbounded(vsync: this, value: 0);
  bool _started = false;
  bool _pressed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduce = animationsDisabled(context) || AnacanTokens.of(context).lite;
    _spring.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 220, damping: 10), 0, 1, 0));
    _reduceTransform = reduce;
  }

  bool _reduceTransform = false;

  @override
  void dispose() {
    _fade.dispose();
    _spring.dispose();
    super.dispose();
  }

  bool get _ios => widget.isIos ?? defaultTargetPlatform == TargetPlatform.iOS;

  void _update() {
    final url = _ios ? widget.iosUrl : widget.androidUrl;
    final hook = widget.onOpenStore;
    if (hook != null) {
      hook(url);
    } else {
      openStoreUrl(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AnacanTokens.of(context).a;
    final lang = widget.language;
    final pad = MediaQuery.paddingOf(context);
    final version = widget.currentVersion;
    final footer =
        '${_ios ? 'App Store' : 'Google Play'}'
        '${version != null && version.isNotEmpty ? ' · ${updateText(AppUpdateText.yourVersion, lang)}: $version' : ''}';

    final icon = AnimatedBuilder(
      animation: _spring,
      builder: (context, child) {
        final v = _spring.value;
        final scale = _reduceTransform ? 1.0 : 0.85 + 0.15 * v;
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      // v4 icon tile: white 80 px, radius 26, coral tint inner tile.
      child: Container(
        width: 80,
        height: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(26), boxShadow: V4.heroShadow),
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: t.coralSoft, borderRadius: BorderRadius.circular(18)),
          child: AIcon(AIcons.circleArrowUp, size: 30, strokeWidth: 1.8, color: t.coralText),
        ),
      ),
    );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            _or(widget.title, updateText(AppUpdateText.required, lang)),
            textAlign: TextAlign.center,
            style: AV4.text(24, weight: FontWeight.w600, ls: -0.01, height: 1.3, color: t.onBg),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _or(widget.message, updateText(AppUpdateText.requiredBody, lang)),
          textAlign: TextAlign.center,
          style: AV4.text(15, weight: FontWeight.w500, height: 1.55, color: AV4.soft2(context)),
        ),
        const SizedBox(height: 32),
        Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTapUp: (_) => setState(() => _pressed = false),
            onTap: _update,
            child: Opacity(
              opacity: _pressed ? 0.9 : 1,
              // v4 main action: solid coral pill 60, `0 12px 28px rgba(217,58,64,.35)`.
              child: Container(
                width: double.infinity,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.coral,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [v4Shadow(12, 28, const V4Auto(0x59D93A40))],
                ),
                child: Text(
                  _or(widget.buttonLabel, updateText(AppUpdateText.update, lang)),
                  textAlign: TextAlign.center,
                  style: AV4.text(16, weight: FontWeight.w600, height: 1.2, color: t.onCoral),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          footer,
          textAlign: TextAlign.center,
          style: AV4.text(12.5, weight: FontWeight.w500, height: 1.5, color: t.onBgSoft),
        ),
      ],
    );

    return AScope(
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _fade, curve: ACurves.framerDefault),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          label: _or(widget.title, updateText(AppUpdateText.required, lang)),
          child: V4AdaptiveBackground(
            child: Padding(
              padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom, left: 20, right: 20),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 384), child: body),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
