// v4 "Yeni Dizayn" golden of the Profile tab (artboard `Profil`, 390×844 light az): header, user row with the
// Premium pill, QayğıCash card, Uşaqlarım, partner card and the menu list, for a Premium mommy with one child.
import 'package:anacan/design/design.dart';
import 'package:anacan/features/profile/profile_interfaces.dart';
import 'package:anacan/features/profile/profile_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../settings/support/harness.dart';
import '../tools/hub/v4_fonts.dart';
import 'profile_screen_test.dart' show FakeChildren, profileOverrides;

void main() {
  setUpAll(loadHubV4Fonts);

  screenTest('golden: v4 Profil (Premium mommy, 390×844 light az)', (tester) async {
    await pumpApp(
      tester,
      V4PageBackground(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 47),
            ProfileScreen(onNavigate: (_) {}),
          ]),
        ),
      ),
      scroll: false,
      overrides: [
        ...profileOverrides(
          stage: 'mommy',
          premium: true,
          children: FakeChildren([
            {'id': 'c1', 'name': 'Atlas', 'birth_date': '2025-10-28', 'gender': 'boy', 'avatar_emoji': '👦', 'is_active': true},
          ]),
        ),
        qaygiCashRowProvider.overrideWithValue(const ProfileRowData(id: 'qaygicash', label: 'QayğıCash', badge: '0,11 ₼')),
      ],
    );
    await tester.pumpAndSettle();
    await expectGolden(tester, 'v4_profil');
  });
}
