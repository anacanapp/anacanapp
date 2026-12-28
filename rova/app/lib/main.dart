import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/repo.dart';
import 'logic/notifier.dart';
import 'logic/voice.dart';
import 'theme.dart';
import 'ui/auth_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  Timer? debounce;
  state.onDataChanged = () {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 800), () => Notifier.instance.reschedule(state));
  };
  state.onImportantMessages = (list) {
    final first = list.first;
    final title = list.length == 1 ? 'Vacib: ${first['from'] ?? ''}' : '${list.length} vacib müraciət';
    unawaited(Notifier.instance.showNow(title, '${first['subject'] ?? ''}'));
  };
  unawaited(state.init());
  runApp(RovaApp(state: state));
}

class RovaApp extends StatefulWidget {
  const RovaApp({super.key, required this.state});
  final AppState state;
  @override
  State<RovaApp> createState() => _RovaAppState();
}

class _RovaAppState extends State<RovaApp> with WidgetsBindingObserver {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  /// While the app is open, pull new mail/messages every 3 minutes.
  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(minutes: 3), (_) => unawaited(widget.state.sync()));
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _startPolling();
      unawaited(widget.state.sync());
      unawaited(widget.state.loadIntegrations());
      widget.state.onDataChanged?.call();
    } else if (s == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.state),
        ChangeNotifierProvider.value(value: Voice.instance),
      ],
      child: MaterialApp(
        title: 'Rova',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('az'),
        supportedLocales: const [Locale('az'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const _Gate(),
      ),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return AnimatedSwitcher(
      duration: kIsWeb ? Duration.zero : const Duration(milliseconds: 250),
      child: switch (s.mode) {
        AppMode.loading => const Scaffold(key: ValueKey('loading'), body: Center(child: CircularProgressIndicator())),
        AppMode.signedOut => const AuthScreen(key: ValueKey('auth')),
        _ when s.syncing && !s.profile.onboarded && s.lastSync == null =>
          const Scaffold(key: ValueKey('sync'), body: Center(child: CircularProgressIndicator())),
        _ when !s.profile.onboarded => const OnboardingScreen(key: ValueKey('onboarding')),
        _ => const Shell(key: ValueKey('shell')),
      },
    );
  }
}
