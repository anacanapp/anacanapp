// Ported from: (v4 golden of weather & clothing, design artboard HavaGeyim.dc.html, 390×844 light az)
import 'package:anacan/features/tools/media_common/media_ports.dart';
import 'package:anacan/features/tools/weather/weather_clothing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../media_common/media_harness.dart';
import '../v4_common/v4_golden_harness.dart';

void main() {
  testWidgets('golden: weather hero and outfit checklist (HavaGeyim)', (tester) async {
    final env = MediaEnv(user: {'lifeStage': 'mommy', 'babyBirthDate': DateTime.now().subtract(const Duration(days: 400)).toIso8601String()});
    env.db.functions['weather-clothing'] = (_) => {
      'success': true,
      'cityName': 'Bakı',
      'advice': {
        'temperature': 4.6,
        'feelsLike': 0.2,
        'humidity': 76,
        'windSpeed': 20,
        'uvIndex': 0.65,
        'weatherDescription': 'Soyuq, küləkli',
        'clothingAdvice': 'Qat-qat geyindirin, boyun və qulaqları küləkdən qoruyun.',
        'clothingItems': ['Qalın palto', 'İsti şalvar', 'Əlcək', 'Papaq', 'Qalın corab'],
        'warnings': <String>[],
        'outdoorAdvice': 'Qısa gəzinti olar.',
        'safeToGoOut': true,
        'alertLevel': 'safe',
      },
    };
    await pumpV4Tool(tester, WeatherClothing(onBack: () {}, clock: () => DateTime(2026, 12, 2, 15, 34)), overrides: [
      ...env.overrides,
      geolocationProvider.overrideWithValue(() async => const GeoPosition(40.4, 49.9)),
    ]);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('weather-item-0')));
    await settle(tester);
    await expectV4Golden(tester, 'v4_weather');
  });
}
