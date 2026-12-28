import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rova/data/repo.dart';
import 'package:rova/theme.dart';
import 'package:rova/ui/inbox_screen.dart';
import 'package:rova/ui/integrations_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _integrations({bool gmail = true}) => {
      'google': {
        'configured': true,
        'accounts': [
          if (gmail) {'account': 'owner@example.com', 'display': 'owner@example.com', 'status': 'active'},
        ],
      },
      'whatsapp': {'configured': true, 'accounts': []},
      'instagram': {'configured': false, 'accounts': [], 'available': []},
    };

Future<AppState> _cloudState({bool gmail = true}) async {
  SharedPreferences.setMockInitialValues({});
  final s = AppState();
  await s.init();
  s.mode = AppMode.cloud;
  s.integrations = _integrations(gmail: gmail);
  return s;
}

Widget _host(AppState s, Widget child) => ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(theme: buildTheme(), home: child),
    );

void main() {
  test('direct sending only through connected accounts', () async {
    final s = await _cloudState();
    expect(s.canSendVia('email'), isTrue);
    expect(s.canSendVia('whatsapp'), isFalse);
    expect(s.canSendVia('sms'), isFalse);
    s.integrations = _integrations(gmail: false);
    expect(s.canSendVia('email'), isFalse);
    expect(integrationMessage('window_closed'), contains('24 saat'));
  });

  testWidgets('connected accounts screen shows Gmail, WhatsApp and Instagram states', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = await _cloudState();
    await tester.pumpWidget(_host(s, const IntegrationsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.text('owner@example.com'), findsOneWidget);
    expect(find.text('Başqa Gmail qoş'), findsOneWidget);
    expect(find.text('Nömrəni qoş'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Hələ qoşulmayıb'), 200);
    expect(find.text('Hələ qoşulmayıb'), findsOneWidget);
  });

  testWidgets('inbox: mail from Gmail is marked important and replies go out directly', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = await _cloudState();
    s.items['inbox']!.add({
      'id': 'i1',
      'source': 'gmail',
      'channel': 'email',
      'from': 'Leyla',
      'fromAddress': 'leyla@fund.example',
      'subject': 'Investorla görüş',
      'body': 'Cümə 15:00 görüş istəyir.',
      'original': 'Salam, cümə 15:00?',
      'priority': 'high',
      'status': 'new',
      'receivedAt': '2026-12-28T11:30',
    });
    s.items['approvals']!.add({'id': 'a1', 'to': 'Leyla', 'channel': 'email', 'text': 'Salam!', 'status': 'pending', 'replyTo': 'i1', 'createdAt': '2026-12-28T12:00:00'});
    await tester.pumpWidget(_host(s, const InboxScreen()));
    await tester.pumpAndSettle();
    // Approval can be sent from Gmail directly.
    expect(find.widgetWithText(FilledButton, 'Göndər'), findsOneWidget);
    await tester.ensureVisible(find.textContaining('Müraciətlər'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Müraciətlər'));
    await tester.pumpAndSettle();
    expect(find.text('Vacib'), findsOneWidget);
    expect(find.text('Investorla görüş'), findsOneWidget);
    await tester.tap(find.text('Investorla görüş'));
    await tester.pumpAndSettle();
    expect(find.text('Salam, cümə 15:00?'), findsOneWidget);
  });
}
