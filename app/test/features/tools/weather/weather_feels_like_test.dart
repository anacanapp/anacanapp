import 'package:anacan/features/tools/weather/weather_clothing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('weatherFeelsLike', () {
    test('wind chill at 10°C or below with wind', () {
      expect(weatherFeelsLike(7, 35, 70), closeTo(2.3, 0.05));
      expect(weatherFeelsLike(5, 20, 76), closeTo(1.1, 0.05));
    });

    test('calm or mild air: the air temperature', () {
      expect(weatherFeelsLike(7, 3, 70), 7);
      expect(weatherFeelsLike(18, 40, 60), 18);
    });

    test('heat index at 27°C or above, never below the air temperature', () {
      expect(weatherFeelsLike(32, 10, 60), closeTo(37.1, 0.1));
      expect(weatherFeelsLike(28, 10, 10), 28);
    });
  });

  group('weatherArtFor', () {
    test('snow only for snow codes', () {
      expect(weatherArtFor(code: 73, windKmh: 10), WeatherArt.snow);
      expect(weatherArtFor(code: 3, windKmh: 10), WeatherArt.cloud);
      expect(weatherArtFor(code: null, windKmh: 10), WeatherArt.partly);
    });

    test('a windy dry day shows wind, not snow', () {
      expect(weatherArtFor(code: 2, windKmh: 45), WeatherArt.wind);
      expect(weatherArtFor(code: null, windKmh: 45), WeatherArt.wind);
    });

    test('rain and storms win over wind', () {
      expect(weatherArtFor(code: 63, windKmh: 45), WeatherArt.rain);
      expect(weatherArtFor(code: 95, windKmh: 45), WeatherArt.storm);
    });
  });
}
