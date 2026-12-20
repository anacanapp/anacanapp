import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rova/data/repo.dart';
import 'package:rova/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('first run: start without account, onboard, reach today screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = AppState();
    await state.init();
    await tester.pumpWidget(RovaApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('Rova'), findsWidgets);
    await tester.tap(find.text('Başla'));
    await tester.pumpAndSettle();

    expect(find.text('Salam. Mən Rova-yam.'), findsOneWidget);
    await tester.tap(find.text('Başlayaq'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Türkan');
    await tester.pumpAndSettle();
    expect(find.textContaining('Türkan xanım, 35 dəqiqə sonra'), findsOneWidget);
    await tester.tap(find.text('Davam'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Parla');
    await tester.tap(find.byTooltip('Əlavə et'));
    await tester.pumpAndSettle();
    expect(find.text('Parla'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Davam'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Rova-nı başlat'));
    await tester.pumpAndSettle();

    expect(state.profile.onboarded, isTrue);
    expect(state.profile.address, 'Türkan xanım');
    expect(state.list('businesses').single['name'], 'Parla');
    expect(find.text('Bu gün'), findsWidgets);
    expect(find.text('Rova · səhər brifi'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Əsas işlər'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Əsas işlər'), findsOneWidget);

    // Every tab renders.
    for (final tab in ['Təqvim', 'Rova', 'Maliyyə', 'Daha çox']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('Bizneslər'), findsOneWidget);
  });
}
