// Ported from: (design test, Sakit) age-based baby illustration of the mommy hero card
//
// The hero shows the baby illustration of the child's age group (chronological whole months from the birth date
// the hero's day count uses). Without a known age it keeps the orange baby mascot.

/// The Sakit art name (`assets/design_sakit/<name>.png`) for a baby of [months] whole months; `null` / negative →
/// the orange baby mascot.
String mommyHeroBabyArt(int? months) {
  if (months == null || months < 0) return 'm_orange_baby';
  if (months < 3) return 'baby_D_00_03';
  if (months < 6) return 'baby_D_03_06';
  if (months < 9) return 'baby_D_06_09';
  if (months < 12) return 'baby_D_09_12';
  if (months < 18) return 'baby_D_12_18';
  if (months < 24) return 'baby_D_18_24';
  return 'baby_D_24_36';
}
