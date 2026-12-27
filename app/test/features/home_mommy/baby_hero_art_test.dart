import 'dart:io';

import 'package:anacan/features/home_mommy/widgets/baby_hero_art.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stage follows the age in months', () {
    expect(babyArtStageFor(0), BabyArtStage.newborn);
    expect(babyArtStageFor(3), BabyArtStage.newborn);
    expect(babyArtStageFor(4), BabyArtStage.sitting);
    expect(babyArtStageFor(8), BabyArtStage.sitting);
    expect(babyArtStageFor(9), BabyArtStage.standing);
    expect(babyArtStageFor(17), BabyArtStage.standing);
    expect(babyArtStageFor(18), BabyArtStage.walking);
    expect(babyArtStageFor(36), BabyArtStage.walking);
  });

  test('a boy gets the boy picture, a girl the girl picture', () {
    expect(babyHeroAsset(boy: true, months: 1), 'assets/images/baby_hero/boy_newborn.webp');
    expect(babyHeroAsset(boy: false, months: 6), 'assets/images/baby_hero/girl_sitting.webp');
    expect(babyHeroAsset(boy: true, months: 14), 'assets/images/baby_hero/boy_standing.webp');
    expect(babyHeroAsset(boy: false, months: 24), 'assets/images/baby_hero/girl_walking.webp');
  });

  test('every picture is bundled', () {
    expect(kBabyHeroAssets, hasLength(8));
    for (final a in kBabyHeroAssets) {
      expect(File(a).existsSync(), isTrue, reason: a);
    }
  });
}
