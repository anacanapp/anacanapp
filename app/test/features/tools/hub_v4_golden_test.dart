// v4 "Yeni Dizayn" golden of the Tools hub (artboard `Aletler`, 390×844 light az): header + Premium pill, search,
// category chips, featured card and the category rows, for a free mommy user with a catalogue like the artboard's.
import 'package:anacan/design/design.dart';
import 'package:anacan/features/tools/hub/hub_model.dart';
import 'package:anacan/features/tools/tools_hub.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialApp, MaterialType;

import '../../design/harness.dart';
import '../../support/i18n_fakes.dart';
import 'hub/v4_fonts.dart';
import 'support/tools_harness.dart';

const _all = ['flow', 'bump', 'mommy'];

Map<String, dynamic> _t(String id, String name, String icon, bool premium) =>
    cfg(id, name, {'icon': icon, 'is_premium': premium, 'life_stages': _all, 'description': ''});

final _rows = <Map<String, dynamic>>[
  _t('vaccine-calendar', 'Peyvənd Təqvimi', 'Syringe', false),
  _t('baby-tracker', 'Körpə İzləyicisi', 'Baby', true),
  _t('cry-translator', 'Ağlama Analizi', 'Mic', true),
  _t('whitenoise', 'Bəyaz Küylər', 'Volume2', true),
  _t('danger-signs', 'Təhlükə Əlamətləri', 'ShieldAlert', false),
  _t('baby-album', 'Körpə Albomu', 'Camera', false),
  _t('kick', 'Təpik Sayğacı', 'Footprints', true),
  _t('contraction', 'Sancı Ölçən', 'Timer', true),
  _t('fetal-growth', 'Fetal Böyümə', 'TrendingUp', true),
  _t('names', 'Körpə Adları', 'Baby', true),
  _t('hospital', 'Xəstəxana Çantası', 'Briefcase', false),
  _t('mental-health', 'Mental Sağlamlıq', 'Heart', true),
  _t('exercise', 'Məşqlər', 'Activity', true),
  _t('doctors', 'Həkim və Klinikalar', 'Stethoscope', false),
  _t('recipes', 'Reseptlər', 'ChefHat', false),
  _t('mini-games', 'Mini Oyunlar', 'Gamepad2', false),
  _t('fairy-tale', 'Sehrli Nağılçı', 'BookHeart', true),
  _t('photoshoot', 'Fotosessiya', 'Camera', true),
];

void main() {
  setUpAll(loadHubV4Fonts);

  testWidgets('golden: v4 Alətlər (free mommy, 390×844 light az)', (tester) async {
    final h = HubHarness(
      context: HubContext(lifeStage: 'mommy', language: 'az', countryCode: 'AZ', disabledTools: const ['cakes'], now: DateTime(2026, 12, 2, 9)),
      rows: _rows,
    );
    installTestI18n();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: h.overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAnacanTheme(Brightness.light, locale: const Locale('az'), lite: false),
        builder: (context, nav) => MediaQuery(data: const MediaQueryData(size: Size(390, 844), disableAnimations: true), child: nav!),
        home: const Material(
          type: MaterialType.transparency,
          child: V4PageBackground(
            child: AToastHost(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SizedBox(height: 47), ToolsHub()]),
              ),
            ),
          ),
        ),
      ),
    ));
    await settleSvgs(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v4_aletler.png'));
    await tearDownTree(tester);
  });
}
