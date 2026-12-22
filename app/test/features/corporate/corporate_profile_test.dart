// Ported from: src/components/ProfileScreen.tsx (row `company-programme` → `<CorporateJoinDialog />`), with the
//              membership state of the corporate feature on the row (Flutter: `Premium · <until date>`).
import 'package:anacan/features/profile/profile_interfaces.dart';
import 'package:anacan/features/profile/profile_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../profile/profile_screen_test.dart' show hasRow, profileOverrides;
import '../settings/support/harness.dart';
import '../tools/hub/v4_fonts.dart';

void main() {
  setUpAll(loadHubV4Fonts);

  Future<List<String>> mount(WidgetTester tester, ProfileRowData? row, {bool expand = false}) async {
    final opened = <String>[];
    await pumpApp(
      tester,
      ProfileScreen(onNavigate: (id) => opened.add('nav $id')),
      overrides: [
        ...profileOverrides(),
        profileSlotsProvider.overrideWithValue(ProfileSlots(corporateDialog: (context) async => opened.add('dialog'))),
        corporateProfileRowProvider.overrideWithValue(row),
      ],
      size: const Size(390, 2400),
    );
    if (expand) {
      await tester.tap(find.byKey(const ValueKey<String>('profile-more')));
      await tester.pump();
    }
    return opened;
  }

  screenTest('not a member: the company programme row sits under "Digər" and opens the join dialog', (tester) async {
    final opened = await mount(tester, const ProfileRowData(id: 'company-programme', label: 'Şirkət proqramı'));
    expect(hasRow('company-programme'), isFalse);
    await tester.tap(find.byKey(const ValueKey<String>('profile-more')));
    await tester.pump();
    expect(hasRow('company-programme'), isTrue);
    expect(find.text('Şirkət proqramı'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey<String>('profile-row-company-programme')));
    await tester.tap(find.byKey(const ValueKey<String>('profile-row-company-programme')));
    await tester.pump();
    expect(opened, ['dialog']);
  });

  screenTest('Premium through the employer: the row is in the menu with the until date', (tester) async {
    final opened = await mount(tester, const ProfileRowData(id: 'company-programme', label: 'Şirkət proqramı', sub: 'Premium · 30.06.2027'));
    expect(hasRow('company-programme'), isTrue);
    expect(find.text('Premium · 30.06.2027'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('profile-row-company-programme')));
    await tester.pump();
    expect(opened, ['dialog']);
  });

  screenTest('no row without the corporate wiring', (tester) async {
    await mount(tester, null, expand: true);
    expect(hasRow('company-programme'), isFalse);
  });
}
