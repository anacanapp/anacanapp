// Hero illustration of the mommy home by age stage and gender: soft 3D renders (Nano Banana on Vertex, transparent
// background) in assets/images/baby_hero/, in the hero card's palette (coral for a girl, sky blue for a boy).

/// Age stage of the hero illustration: 0–3 months swaddled newborn, 4–8 sitting baby, 9–17 standing toddler,
/// 18+ walking child (about when babies sit, around 6 months, and walk, around 12–15 months).
enum BabyArtStage { newborn, sitting, standing, walking }

BabyArtStage babyArtStageFor(int months) {
  if (months < 4) return BabyArtStage.newborn;
  if (months < 9) return BabyArtStage.sitting;
  if (months < 18) return BabyArtStage.standing;
  return BabyArtStage.walking;
}

/// Asset of the hero illustration for [months] (corrected age for a premature child), [boy] or girl.
String babyHeroAsset({required bool boy, required int months}) =>
    'assets/images/baby_hero/${boy ? 'boy' : 'girl'}_${babyArtStageFor(months).name}.webp';

/// Every hero illustration, for precaching in tests.
final List<String> kBabyHeroAssets = [
  for (final g in ['girl', 'boy'])
    for (final s in ['newborn', 'sitting', 'standing', 'walking']) 'assets/images/baby_hero/${g}_$s.webp',
];
