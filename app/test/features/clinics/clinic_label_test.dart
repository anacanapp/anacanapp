// The partner clinic's logo next to its doctors in the community (lib/features/clinics/clinic_label.dart).
import 'package:anacan/core/auth/auth_providers.dart' show authUserProvider;
import 'package:anacan/features/clinics/clinic_label.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _doctor = 'b3000000-0000-4000-8000-00000000000b';
const _mum = 'd3000000-0000-4000-8000-00000000000d';
const _info = ClinicLabelInfo(clinic: 'Sağlam Ailə', logoUrl: 'https://saglamaile.az/logo.png');

void main() {
  test('parses only rows with a name and an https logo', () {
    expect(
      parseClinicLabels([
        {'user_id': _doctor, 'clinic': ' Sağlam Ailə ', 'logo_url': 'https://saglamaile.az/logo.png'},
        {'user_id': 'x', 'clinic': 'Bad', 'logo_url': 'http://x.test/l.png'},
        {'user_id': 'y', 'clinic': '', 'logo_url': 'https://x.test/l.png'},
        'junk',
      ]),
      {_doctor: _info},
    );
    expect(parseClinicLabels(null), isEmpty);
  });

  test('batches lookups into one call and caches the answer', () async {
    final calls = <List<String>>[];
    final batcher = ClinicLabelBatcher((ids) async {
      calls.add(ids);
      return {_doctor: _info};
    }, delay: Duration.zero);
    final a = batcher.clinicOf(_doctor), b = batcher.clinicOf(_mum);
    expect(await a, _info);
    expect(await b, isNull);
    expect(calls, [
      [_doctor, _mum],
    ]);
    expect(await batcher.clinicOf(_doctor), _info);
    expect(batcher.isKnown(_mum), isTrue);
    expect(calls, hasLength(1));
    batcher.dispose();
  });

  test('a failed call shows no labels', () async {
    final batcher = ClinicLabelBatcher((ids) async => throw StateError('offline'), delay: Duration.zero);
    expect(await batcher.clinicOf(_doctor), isNull);
    batcher.dispose();
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        authUserProvider.overrideWithValue(null),
        clinicLabelFetchProvider.overrideWithValue(
          (ids) async => {
            for (final id in ids)
              if (id == _doctor) id: _info,
          },
        ),
      ],
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: child),
      ),
    ),
  );

  testWidgets('a doctor gets the pill with the clinic name, others nothing', (tester) async {
    await pump(
      tester,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClinicLabel(userId: _doctor),
          ClinicLabel(userId: _mum),
        ],
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(find.byKey(const ValueKey('clinic-label')), findsOneWidget);
    expect(find.text('Sağlam Ailə'), findsOneWidget);
  });

  testWidgets('next to a professional badge only the logo shows, named for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const ClinicLabel(userId: _doctor, compact: true));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(find.byKey(const ValueKey('clinic-mark')), findsOneWidget);
    expect(find.text('Sağlam Ailə'), findsNothing);
    expect(find.bySemanticsLabel('Sağlam Ailə'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('clinic-mark'))), const Size(17, 17));
    semantics.dispose();
  });

  testWidgets('the combined slot keeps the Supermama label first', (tester) async {
    await pump(
      tester,
      Builder(builder: (context) => clinicAndSupermamaLabels(const Text('SM', key: ValueKey('sm')), context, _doctor)),
    );
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('sm'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('clinic-label'))).dx),
    );
  });
}
