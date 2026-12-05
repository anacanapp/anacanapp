// Ported from: src/components/AppIntroduction.tsx, src/components/onboarding/OnboardingFrame.tsx (frame + primary
//              button, `introduction` step), src/components/onboarding/OnboardingCompanion.tsx (OnboardingFamily),
//              src/lib/onboarding-i18n.ts (onboardingText), src/lib/stage-names.ts (lifeStageName),
//              src/styles/onboarding.css (.onboarding, .onb-* rules used here)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart' hide rtlX;
import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../data/intro_copy.g.dart';
import '../widgets/entry_widgets.dart';

/// `onboardingText(language, key, values)` for the keys the introduction uses.
String introText(String language, String key, [Map<String, Object?> values = const {}]) {
  final index = kOnboardingLanguages.indexOf(language);
  final copy = I18nRuntime.instance.store.lookup('onboarding.$key', language) ?? kIntroCopy[key]![index < 0 ? 0 : index];
  return copy.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => values.containsKey(m[1]) ? '${values[m[1]]}' : m[0]!);
}

/// `lifeStageName(stage, language)`.
String lifeStageName(String stage, String language) =>
    kStageNames[normalizeAppLanguage(language)]![stage == 'flow' ? 0 : stage == 'bump' ? 1 : 2];

/// `COMPANIONS[stage].file` → welcome pose asset.
String companionWelcomeAsset(String stage) =>
    'assets/images/entry/onboarding/${const {'flow': 'cycle', 'bump': 'pregnancy', 'mommy': 'mother'}[stage]}-welcome.webp';

class AppIntroduction extends ConsumerWidget {
  const AppIntroduction({super.key, required this.onComplete});
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(userStoreProvider.select((s) => s.language));
    final a = context.a;
    final mq = MediaQuery.of(context);
    String t(String key) => introText(language, key);
    final arabic = language == 'ar';
    // v4 type: Plus Jakarta Sans (Noto Sans Arabic under `ar`), 15px, line-height 1.5.
    final base = TextStyle(
      fontFamily: arabic ? AFonts.notoArabic : AFonts.ui,
      fontFamilyFallback: arabic ? const [AFonts.ui, AFonts.inter] : const [AFonts.inter, AFonts.notoArabic],
      fontSize: 15,
      height: 1.5,
      leadingDistribution: TextLeadingDistribution.even,
      color: a.ink,
    );
    final soft = AV4.soft2(context);
    final companionHeight = mq.size.height <= 700 ? 140.0 : (mq.size.width <= 360 ? 145.0 : 180.0);
    final h1Size = (mq.size.width * 0.068).clamp(24.0, 30.0);
    final inset = mq.size.width <= 360 ? 16.0 : 20.0;

    // Feature tiles: tinted v4 icon tiles (coral, lavender, green).
    Widget feature(AIconData icon, String label, Color tint, Color ink) => Expanded(
          child: Column(children: [
            V4IconTile(icon: icon, tint: tint, ink: ink, size: 48, radius: 16, iconSize: 22),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: base.copyWith(fontSize: 12, fontWeight: FontWeight.w600, height: 1.35, color: a.ink)),
          ]),
        );

    return Material(
      type: MaterialType.transparency,
      child: Directionality(
        textDirection: language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: DefaultTextStyle(
          style: base,
          child: V4AdaptiveBackground(
            child: SizedBox.expand(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: EdgeInsets.only(top: mq.padding.top),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      // .onb-header
                      Container(
                        constraints: const BoxConstraints(minHeight: 68),
                        padding: EdgeInsets.symmetric(horizontal: inset, vertical: 11),
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: a.surface, shape: BoxShape.circle, boxShadow: a.cardShadow),
                          child: const BrandMark(size: 34),
                        ),
                      ),
                      // .onb-content
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(inset, 0, inset, 20),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            // .onb-family
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 20),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                for (final (i, stage) in const ['flow', 'bump', 'mommy'].indexed) ...[
                                  if (i > 0) const SizedBox(width: 5),
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0),
                                      child: Column(children: [
                                        SizedBox(
                                          height: companionHeight,
                                          child: Image.asset(
                                            companionWelcomeAsset(stage),
                                            fit: BoxFit.contain,
                                            semanticLabel: introText(language, 'companion', {'name': lifeStageName(stage, language)}),
                                          ),
                                        ),
                                        const SizedBox(height: 9),
                                        Text(lifeStageName(stage, language),
                                            textAlign: TextAlign.center,
                                            style: base.copyWith(fontSize: 11, fontWeight: FontWeight.w600, color: soft)),
                                      ]),
                                    ),
                                  ),
                                ],
                              ]),
                            ),
                            // .onb-center
                            Text(cssUppercase(t('welcome_eyebrow'), language),
                                textAlign: TextAlign.center,
                                style: base.copyWith(
                                    fontSize: 11, letterSpacing: 0.88, height: 1.4, color: a.onBgSoft, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 10),
                            Semantics(
                              header: true,
                              child: Text(t('welcome_title'),
                                  textAlign: TextAlign.center,
                                  style: base.copyWith(
                                      fontSize: h1Size,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -0.02 * h1Size,
                                      height: 1.2,
                                      color: a.onBg)),
                            ),
                            const SizedBox(height: 10),
                            Text(t('welcome_sub'),
                                textAlign: TextAlign.center, style: base.copyWith(fontSize: 14.5, height: 1.55, color: a.onBgSoft)),
                            const SizedBox(height: 22),
                            // .onb-feature-grid: one white v4 card
                            Container(
                              padding: const EdgeInsets.fromLTRB(12, 18, 12, 16),
                              decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: a.cardShadow),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                feature(AIcons.calendarDays, t('feature_tracking'), a.coralSoft, a.coralText),
                                const SizedBox(width: 8),
                                feature(AIcons.layoutGrid, t('feature_tools'), a.lav1, a.lavInk),
                                const SizedBox(width: 8),
                                feature(AIcons.heartHandshake, t('feature_community'), a.green1, a.greenInk),
                              ]),
                            ),
                            const SizedBox(height: 18),
                            Text(t('own_pace'), textAlign: TextAlign.center, style: base.copyWith(fontSize: 12, height: 1.5, color: soft)),
                          ]),
                        ),
                      ),
                      // .onb-footer
                      Padding(
                        padding: EdgeInsets.fromLTRB(inset, 8, inset, mq.padding.bottom > 16 ? mq.padding.bottom : 16),
                        child: OnboardingPrimaryButton(onTap: onComplete, label: t('start')),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// v4 main bottom action (`.onb-primary` in the old style): full width, height 60, solid coral pill with the coral
/// shadow, white 16px w600 label.
class OnboardingPrimaryButton extends StatelessWidget {
  const OnboardingPrimaryButton({super.key, required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return EntryPrimaryButton(
      gestureKey: const ValueKey('intro-start'),
      onTap: onTap,
      animate: false,
      child: Text(label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: DefaultTextStyle.of(context).style.copyWith(
              fontSize: 16, fontWeight: FontWeight.w600, height: 1.25, color: const Color(0xFFFFFFFF))),
    );
  }
}
