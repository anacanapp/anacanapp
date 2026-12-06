// Ported from: (no React test) src/pages/Index.tsx + src/components/ToolsHub.tsx back from a tool — regression for
//              "open a tool and come back: the screen refreshes twice"
import 'package:anacan/design/design.dart';
import 'package:anacan/features/tools/hub/hub_model.dart';
import 'package:anacan/features/tools/register.dart';
import 'package:anacan/native/purchases/purchases.dart';
import 'package:anacan/shell/shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/harness.dart';
import '../../../shell/nav/shell_test_support.dart';
import '../../../support/i18n_fakes.dart';
import '../support/tools_harness.dart';

/// Counts mounts and builds of the Home tab body.
class _HomeProbe extends StatefulWidget {
  const _HomeProbe(this.log);
  final List<String> log;
  @override
  State<_HomeProbe> createState() => _HomeProbeState();
}

class _HomeProbeState extends State<_HomeProbe> {
  @override
  void initState() {
    super.initState();
    widget.log.add('mount');
  }

  @override
  Widget build(BuildContext context) {
    widget.log.add('build');
    return const SizedBox(height: 3000, child: Text('HOME'));
  }
}

void main() {
  setUpAll(loadAnacanFonts);

  late List<String> home;
  late ProviderContainer container;

  ShellController shell() => container.read(shellProvider.notifier);
  ScrollPosition pos(WidgetTester tester) => tester
      .state<ScrollableState>(find.descendant(of: find.byKey(const ValueKey('shell-scroll')), matching: find.byType(Scrollable)).first)
      .position;
  void backFromTool(WidgetTester tester) => tester.widget<FakeTool>(find.byType(FakeTool)).args.onBack();

  Future<void> pumpShell(WidgetTester tester) async {
    installTestI18n();
    home = [];
    final registry = fakeRegistry([ToolId.kick]);
    registerToolsFeature(registry);
    registry.registerTabSlivers(ShellTab.home, (c, a) => ShellSliverBody(sliver: SliverToBoxAdapter(child: _HomeProbe(home))));
    final hub = HubHarness(
      context: const HubContext(lifeStage: 'mommy', countryCode: 'AZ', isPremium: true),
      registry: registry,
      subscription: const SubscriptionState(isPremium: true, entitlementReady: true),
      rows: [cfg('kick', 'Kick', {'is_premium': false})],
    );
    final user = NotifierProvider<TestUser, ShellUser>(() => TestUser(kWoman));
    container = ProviderContainer(overrides: [
      ...hub.overrides,
      shellUserProvider.overrideWith((ref) => ref.watch(user)),
      gateInputsProvider.overrideWithValue(readyInputs),
      gateActionsProvider.overrideWithValue(FakeGateActions()),
      unreadMessagesCountProvider.overrideWithValue(0),
      unreadCommunityPostsCountProvider.overrideWithValue(0),
      bottomNavStyleProvider.overrideWithValue(BottomNavStyle.capsule),
      shellPlatformProvider.overrideWithValue(FakePlatform()),
    ]);
    addTearDown(container.dispose);
    GateHost.brandSplashShown = true;
    tester.view.physicalSize = const Size(390, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAnacanTheme(Brightness.light, locale: const Locale('az'), lite: false),
        builder: (context, child) => AToastHost(child: child!),
        home: const AndroidBackScope(enabled: true, child: GateHost()),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('Tools hub: back from a tool restores the list position once, without a jump to the top and back', (tester) async {
    await pumpShell(tester);
    shell().selectTab(ShellTab.tools);
    await tester.pump(const Duration(seconds: 1));
    // Scroll the list so the tile sits low on the screen, then open the tool from it.
    final tileY = tester.getTopLeft(find.text('Kick')).dy;
    pos(tester).jumpTo((tileY - 150).clamp(0, pos(tester).maxScrollExtent));
    await tester.pump();
    final listOffset = pos(tester).pixels;
    expect(listOffset, greaterThan(100));
    await tester.tap(find.text('Kick').hitTestable().first);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('tool:kick'), findsOneWidget);
    expect(pos(tester).pixels, 0, reason: 'the tool opens at the top');

    backFromTool(tester);
    final offsets = <double>[];
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      offsets.add(pos(tester).pixels);
    }
    expect(find.text('Kick'), findsOneWidget);
    // Before the fix the 60 ms scroll-to-top retry ran after the restore: 347, …, 0 (60 ms), 0, 347 (80 ms).
    expect(offsets, everyElement(listOffset), reason: 'offsets after back: $offsets');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Home: a tool opened from the dashboard returns to one fresh Home (mounted once, no second reset)', (tester) async {
    await pumpShell(tester);
    expect(home, ['mount', 'build']);
    shell().openTool(ToolId.kick);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('tool:kick'), findsOneWidget);
    home.clear();

    backFromTool(tester);
    final offsets = <double>[];
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      offsets.add(pos(tester).pixels);
    }
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(shellProvider).activeTab, ShellTab.home);
    expect(home, ['mount', 'build'], reason: 'one mount and one build of the Home body');
    expect(offsets, everyElement(0));
    await tester.pump(const Duration(seconds: 2));
  });
}
