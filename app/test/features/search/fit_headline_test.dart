// Flutter-only (no React counterpart): the home headline next to the search button.
import 'package:anacan/features/search/fit_headline.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpAt(WidgetTester tester, double width, {double textScale = 1}) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: const FitHeadline(child: Text('Həftə 24 · Gün 2\n2-ci trimester', key: ValueKey('t'), style: TextStyle(fontSize: 20))),
            ),
          ),
        ),
      ),
    );

double naturalWidth(WidgetTester tester) {
  final p = TextPainter(
    text: const TextSpan(text: 'Həftə 24 · Gün 2', style: TextStyle(fontSize: 20)),
    textDirection: TextDirection.ltr,
  )..layout();
  final w = p.width;
  p.dispose();
  return w;
}

void main() {
  testWidgets('fits as is, scales a slightly too wide line, wraps a much too wide one', (tester) async {
    final natural = naturalWidth(tester);

    await pumpAt(tester, natural + 20);
    expect(find.byType(FittedBox), findsNothing);

    await pumpAt(tester, natural * 0.9);
    expect(find.byType(FittedBox), findsOneWidget);
    expect(tester.getSize(find.byType(FitHeadline)).width, lessThanOrEqualTo(natural * 0.9));

    await pumpAt(tester, natural * 0.6);
    expect(find.byType(FittedBox), findsNothing);

    // Large text settings are not undone by the scaling.
    await pumpAt(tester, natural * 1.1, textScale: 1.5);
    expect(find.byType(FittedBox), findsNothing);
  });
}
