// Ported from: src/components/tools/WeatherClothing.tsx
//
// Weather & clothing (`weather-clothing`): the device position (Baku when location is unavailable, labelled as
// such), the user's context (baby age / pregnancy week / stage) and `weather-clothing` → outdoor and indoor clothing,
// room temperature, outing advice, warnings, pollen and UV. v4 layout: design artboard HavaGeyim.dc.html.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/data/data.dart' show RowFields;
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/pregnancy/pregnancy_utils.dart' show getPregnancyWeek;
import '../../../state/calendar_utils.dart' show differenceInCalendarDays;
import '../../../state/user_store.dart';
import '../../settings/ui/settings_ui.dart' show FadeRise;
import '../health_common/health_ui.dart' show vgap;
import '../v4_common/v4_tool.dart';
import '../media_common/media_ports.dart';

/// date-fns `differenceInMonths(later, earlier)`.
int differenceInMonthsFns(DateTime left, DateTime right) {
  final sign = left.isBefore(right) ? -1 : (left.isAfter(right) ? 1 : 0);
  if (sign == 0) return 0;
  final later = sign > 0 ? left : right;
  final earlier = sign > 0 ? right : left;
  var months = (later.year - earlier.year) * 12 + later.month - earlier.month;
  final lastDayOfLater = DateTime(later.year, later.month + 1, 0).day;
  final anchor = DateTime(
    earlier.year,
    earlier.month + months,
    earlier.day > lastDayOfLater ? lastDayOfLater : earlier.day,
    earlier.hour,
    earlier.minute,
    earlier.second,
    earlier.millisecond,
  );
  if (anchor.isAfter(later)) months -= 1;
  final r = sign * (months < 0 ? 0 : months);
  return r == 0 ? 0 : r;
}

/// date-fns `differenceInDays(left, right)`: whole days, the last partial day not counted.
int differenceInDaysFns(DateTime left, DateTime right) {
  int cmp(DateTime a, DateTime b) => a.isBefore(b) ? -1 : (a.isAfter(b) ? 1 : 0);
  final sign = cmp(left, right);
  final diff = differenceInCalendarDays(left, right).abs();
  final moved = DateTime(left.year, left.month, left.day - sign * diff, left.hour, left.minute, left.second, left.millisecond);
  final notFull = cmp(moved, right) == -sign ? 1 : 0;
  final r = sign * (diff - notFull);
  return r == 0 ? 0 : r;
}

/// `getUserContext()`.
typedef WeatherUserContext = ({String? lifeStage, int? babyAgeMonths, int? babyAgeDays, int? pregnancyWeek});

WeatherUserContext weatherUserContext({UserState? store, Profile? profile, DateTime? now}) {
  final lifeStage = (store?.lifeStage?.isNotEmpty ?? false) ? store!.lifeStage : profile?.lifeStage;
  final at = now ?? DateTime.now();
  final babyDob = store?.babyBirthDate ?? profile?.row.date('baby_birth_date');
  int? months, days, week;
  if (babyDob != null) {
    months = differenceInMonthsFns(at, babyDob);
    days = differenceInDaysFns(at, babyDob);
  }
  final lmp = store?.lastPeriodDate ?? profile?.row.date('last_period_date');
  if (lmp != null && lifeStage == 'bump') week = getPregnancyWeek(lmp).toInt();
  return (lifeStage: lifeStage, babyAgeMonths: months, babyAgeDays: days, pregnancyWeek: week);
}

Map<String, Object?> weatherUserContextJson(WeatherUserContext c) => {
  'lifeStage': ?c.lifeStage,
  'babyAgeMonths': ?c.babyAgeMonths,
  'babyAgeDays': ?c.babyAgeDays,
  'pregnancyWeek': ?c.pregnancyWeek,
};

/// `WeatherAdvice`.
class WeatherAdvice {
  WeatherAdvice(this.j);
  final Map<String, dynamic> j;
  num _n(String k) => j[k] is num ? j[k] as num : 0;
  String? _s(String k) => j[k] is String && (j[k] as String).isNotEmpty ? j[k] as String : null;
  List<String> _l(String k) => [for (final v in (j[k] is List ? j[k] as List : const [])) '$v'];

  num get temperature => _n('temperature');

  /// "Feels like" as weather apps show it, from the air temperature, wind and humidity (see [weatherFeelsLike]).
  /// The server's value used to be Open-Meteo's apparent temperature, which runs several degrees too cold in wind.
  num get feelsLike => j['temperature'] is num ? weatherFeelsLike(temperature, windSpeed, humidity) : _n('feelsLike');

  /// WMO weather code (null on older servers).
  int? get weatherCode => j['weatherCode'] is num ? (j['weatherCode'] as num).toInt() : null;
  num get humidity => _n('humidity');
  num get windSpeed => _n('windSpeed');
  num get uvIndex => _n('uvIndex');
  String get weatherDescription => _s('weatherDescription') ?? '';
  String get clothingAdvice => _s('clothingAdvice') ?? '';
  List<String> get clothingItems => _l('clothingItems');
  String? get indoorClothingAdvice => _s('indoorClothingAdvice');
  List<String> get indoorClothingItems => _l('indoorClothingItems');
  String? get idealRoomTemperature => _s('idealRoomTemperature');
  String? get roomTemperatureAdvice => _s('roomTemperatureAdvice');
  List<String> get warnings => _l('warnings');
  String? get pollenWarning => _s('pollenWarning');
  String? get uvWarning => _s('uvWarning');
  String get outdoorAdvice => _s('outdoorAdvice') ?? '';
  bool get safeToGoOut => j['safeToGoOut'] == true;
  String get alertLevel => _s('alertLevel') ?? 'safe';
}

/// Weather-app "feels like" (°C): wind chill (Environment Canada / NWS) at 10°C or below with wind over 4.8 km/h,
/// the NWS heat index at 27°C or above, otherwise the air temperature. Mirrors `feelsLikeOf` in the
/// weather-clothing function.
num weatherFeelsLike(num tempC, num windKmh, num humidity) {
  final t = tempC.toDouble(), v = windKmh.toDouble(), rh = humidity.toDouble();
  var f = t;
  if (t <= 10 && v > 4.8) {
    final p = math.pow(v, 0.16);
    f = 13.12 + 0.6215 * t - 11.37 * p + 0.3965 * t * p;
  } else if (t >= 27 && rh > 0) {
    final tf = t * 9 / 5 + 32;
    final hi = -42.379 + 2.04901523 * tf + 10.14333127 * rh - 0.22475541 * tf * rh - 0.00683783 * tf * tf -
        0.05481717 * rh * rh + 0.00122874 * tf * tf * rh + 0.00085282 * tf * rh * rh - 0.00000199 * tf * tf * rh * rh;
    f = math.max(t, (hi - 32) * 5 / 9);
  }
  return (f * 10).round() / 10;
}

/// Hero illustration kinds, from the WMO code (and the wind), never from the temperature alone.
enum WeatherArt { sun, partly, cloud, fog, rain, snow, storm, wind }

WeatherArt weatherArtFor({required int? code, required num windKmh}) {
  final windy = windKmh >= 30;
  final c = code;
  if (c != null) {
    if ((c >= 71 && c <= 77) || c == 85 || c == 86) return WeatherArt.snow;
    if (c >= 95) return WeatherArt.storm;
    if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return WeatherArt.rain;
  }
  if (windy) return WeatherArt.wind;
  return switch (c) {
    0 => WeatherArt.sun,
    1 || 2 => WeatherArt.partly,
    3 => WeatherArt.cloud,
    45 || 48 => WeatherArt.fog,
    _ => WeatherArt.partly,
  };
}

/// JS `Math.round`.
String _round(num v) => '${(v + 0.5).floor()}';

class WeatherClothing extends ConsumerStatefulWidget {
  const WeatherClothing({super.key, required this.onBack, this.clock});
  final VoidCallback onBack;

  /// Test hook: the clock of the "last updated" line.
  final DateTime Function()? clock;

  @override
  ConsumerState<WeatherClothing> createState() => _WeatherClothingState();
}

class _WeatherClothingState extends ConsumerState<WeatherClothing> {
  bool _isLoading = false;
  String? _locationError;
  bool _usingFallbackLocation = false;
  String _cityName = '';
  WeatherAdvice? _advice;
  DateTime? _updatedAt;

  /// Outfit items the parent has ticked off (local, per fetch).
  final Set<int> _ready = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_fetchWeather());
    });
  }

  WeatherUserContext _context() => weatherUserContext(store: ref.read(userStoreProvider), profile: ref.read(authProfileProvider));

  Future<void> _fetchWeather() async {
    setState(() {
      _isLoading = true;
      _locationError = null;
      _usingFallbackLocation = false;
      _advice = null;
    });
    try {
      double latitude, longitude;
      try {
        final position = await ref.read(geolocationProvider)();
        latitude = position.latitude;
        longitude = position.longitude;
      } catch (_) {
        // Fallback to Baku if geolocation fails entirely.
        latitude = 40.4093;
        longitude = 49.8671;
        if (mounted) setState(() => _usingFallbackLocation = true);
      }
      final res = await ref
          .read(mediaDbProvider)
          .invoke(
            'weather-clothing',
            body: {'lat': latitude, 'lng': longitude, 'userContext': weatherUserContextJson(_context()), 'language': ref.read(mediaLanguageProvider)()},
          );
      if (res.error != null) throw res.error!;
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : const <String, dynamic>{};
      if (data['success'] == true) {
        if (mounted) {
          setState(() {
            _cityName = '${data['cityName'] ?? ''}';
            _updatedAt = (widget.clock ?? DateTime.now)();
            _ready.clear();
            _advice = data['advice'] is Map ? WeatherAdvice(Map<String, dynamic>.from(data['advice'] as Map)) : null;
          });
        }
      } else {
        throw StateError('${data['error'] ?? tr('weatherclothing_hava_melumati_alinmadi_f903fd', 'Hava məlumatı alınmadı')}');
      }
    } catch (error) {
      debugPrint('Weather fetch error: $error');
      final message = tr('weatherclothing_hava_melumati_alinarken_xeta_b_9b0a67', 'Hava məlumatı alınarkən xəta baş verdi.');
      if (mounted) {
        setState(() => _locationError = message);
        ref.read(mediaToastProvider)(context, MediaToastData(title: tr('weatherclothing_xeta_3cdbb6', 'Xəta'), description: message, destructive: true));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Chip colours of the hero status pill per `alertLevel` (safe green, caution amber, warning/danger red).
  (Color, Color) _alertColors(String level, bool safe) => switch (level) {
    'danger' || 'warning' => (V4.pinkTint, V4.primaryText),
    'caution' => (const V4Auto(0xFFFFF1DE), const V4Auto(0xFF7A4700)),
    _ => safe ? (const V4Auto(0xFFE6F5EA), const V4Auto(0xFF1F5C32)) : (V4.pinkTint, V4.primaryText),
  };

  @override
  Widget build(BuildContext context) {
    ref.watch(userStoreProvider);
    ref.watch(authProfileProvider);
    final uc = _context();
    final advice = _advice;
    final eyebrow = uc.babyAgeMonths != null
        ? tr('weatherclothing_baby_age_for', '{months} aylıq körpə üçün').replaceAll('{months}', '${uc.babyAgeMonths}')
        : (uc.pregnancyWeek ?? 0) != 0
        ? tr('weatherclothing_pregnancy_week_for', 'Hamiləliyin {week}. həftəsi üçün').replaceAll('{week}', '${uc.pregnancyWeek}')
        : tr('weatherclothing_korpeniz_ucun_geyim_mesleheti_f5cbde', 'Körpəniz üçün geyim məsləhəti');
    const refresh = '<path d="M21 12a9 9 0 0 1-15.5 6.2L3 16M3 12a9 9 0 0 1 15.5-6.2L21 8M21 3v5h-5M3 21v-5h5"/>';

    // v4 artboard HavaGeyim.dc.html.
    return V4ToolPage(
      children: [
        V4ToolTop(
          onBack: widget.onBack,
          gap: 12,
          eyebrow: eyebrow,
          title: tr('weatherclothing_title', 'Hava & Geyim'),
          trailing: Opacity(
            opacity: _isLoading ? 0.6 : 1,
            child: V4RoundButton(
              key: const ValueKey('weather-refresh'),
              semanticLabel: tr('a11y_refresh', 'Yenilə'),
              onTap: _isLoading ? null : () => unawaited(_fetchWeather()),
              child: _isLoading ? const _Spin(child: V4Svg(refresh, size: 20)) : const V4Svg(refresh, size: 20),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: vgap(14, [
            if (_usingFallbackLocation && advice != null && !_isLoading)
              Semantics(
                liveRegion: true,
                child: V4Note(
                  key: const ValueKey('weather-fallback'),
                  icon: '<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0z"/><circle cx="12" cy="10" r="3"/>',
                  text: tr('weather_location_fallback', 'Məkan təyin edilmədi. Bakı üçün hava göstərilir. Məkan xidmətlərini yoxlayıb yenidən cəhd edin.'),
                ),
              ),
            if (_isLoading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 80),
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: _Spin(seconds: 2, child: AIcon(AIcons.cloudSun, size: 64, color: V4Auto(0xFF63ACDF))),
                    ),
                    Text(tr('weatherclothing_mekan_teyin_edilir_526792', 'Məkan təyin edilir...'), style: V4.t(16, color: V4.soft)),
                  ],
                ),
              ),
            if (_locationError != null && !_isLoading)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: V4.pinkTint, borderRadius: BorderRadius.circular(24)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AIcon(AIcons.triangleAlert, size: 22, color: V4.primaryText),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('weatherclothing_xeta_3cdbb6', 'Xəta'), style: V4.t(16, weight: FontWeight.w700, color: V4.deep)),
                          const SizedBox(height: 4),
                          Text(_locationError!, style: V4.t(14, color: V4.soft3, height: 1.45)),
                          const SizedBox(height: 12),
                          V4Button(
                            label: tr('weatherclothing_yeniden_cehd_et_d273ac', 'Yenidən cəhd et'),
                            height: 44,
                            expand: false,
                            fontSize: 13.5,
                            bg: V4.white,
                            fg: V4.primaryText,
                            onTap: () => unawaited(_fetchWeather()),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (advice != null && !_isLoading) FadeRise(child: _weather(context, advice, uc)),
          ]),
        ),
        if (_updatedAt != null && advice != null && !_isLoading)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Text(
              '${trInline('WeatherClothing.tsx', 'Son yenilənmə:')} ${_two(_updatedAt!.hour)}:${_two(_updatedAt!.minute)}',
              style: V4.t(11, color: V4.soft),
            ),
          ),
      ],
    );
  }

  /// The UV tile's level word (WHO UV index bands: under 3 low, under 6 moderate, else high).
  static String _uvLevel(num uv) => (uv < 3
          ? tr('flowdailylogger_asagi_1c27f1', 'Aşağı')
          : uv < 6
          ? tr('common_orta', 'Orta')
          : tr('flowdailylogger_yuksek_492584', 'Yüksək'))
      .toLowerCase();

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// Hero illustration by the reported condition (WMO code) and wind: snow only when it actually snows.
  String _art(WeatherAdvice advice) {
    const sun = '<circle cx="86" cy="34" r="22" fill="#FFE08A"/>';
    const cloud = '<path d="M36 74a20 20 0 0 1 4-39.6A26 26 0 0 1 89 40a17 17 0 0 1 3 34z" fill="#FFFFFF"/>'
        '<path d="M36 74a20 20 0 0 1-7-2h70a17 17 0 0 1-7 2z" fill="#E3F2FC"/>';
    const greyCloud = '<path d="M36 74a20 20 0 0 1 4-39.6A26 26 0 0 1 89 40a17 17 0 0 1 3 34z" fill="#F4F7FA"/>'
        '<path d="M36 74a20 20 0 0 1-7-2h70a17 17 0 0 1-7 2z" fill="#D5E3EE"/>';
    const snow = '<g stroke="#63ACDF" stroke-width="2.4" stroke-linecap="round" fill="none">'
        '<path d="M44 86v14M37.9 89.5l12.2 7M37.9 96.5l12.2-7"/><path d="M72 84v10M67.7 86.5l8.6 5M67.7 91.5l8.6-5"/>'
        '<path d="M96 90v12M90.8 93l10.4 6M90.8 99l10.4-6"/></g>';
    const rain = '<g stroke="#63ACDF" stroke-width="3" stroke-linecap="round" fill="none">'
        '<path d="M46 84l-4 12M70 84l-4 14M94 84l-4 12"/></g>';
    const bolt = '<path d="M70 78l-10 16h9l-5 14 14-19h-9l5-11z" fill="#FFC94D"/>';
    const fog = '<g stroke="#A9BFD0" stroke-width="3.5" stroke-linecap="round"><path d="M30 86h64M42 98h56"/></g>';
    const wind = '<g stroke="#63ACDF" stroke-width="3.2" stroke-linecap="round" fill="none">'
        '<path d="M18 46h62a11 11 0 1 0-11-11"/><path d="M14 62h86a12 12 0 1 1-12 12"/><path d="M26 78h40"/></g>';
    const bigSun = '<circle cx="70" cy="52" r="28" fill="#FFE08A"/><g stroke="#FFC94D" stroke-width="3" stroke-linecap="round">'
        '<path d="M70 10v8M70 86v8M28 52h8M104 52h8M40.3 22.3l5.7 5.7M94 76l5.7 5.7M40.3 81.7l5.7-5.7M94 28l5.7-5.7"/></g>';
    final body = switch (weatherArtFor(code: advice.weatherCode, windKmh: advice.windSpeed)) {
      WeatherArt.sun => bigSun,
      WeatherArt.partly => '$sun$cloud',
      WeatherArt.cloud => greyCloud,
      WeatherArt.fog => '$greyCloud$fog',
      WeatherArt.rain => '$greyCloud$rain',
      WeatherArt.snow => '$cloud$snow',
      WeatherArt.storm => '$greyCloud$bolt',
      WeatherArt.wind => wind,
    };
    return '<svg xmlns="http://www.w3.org/2000/svg" width="132" height="110" viewBox="0 0 132 110">$body</svg>';
  }

  Widget _weather(BuildContext context, WeatherAdvice advice, WeatherUserContext uc) {
    final chip = _alertColors(advice.alertLevel, advice.safeToGoOut);
    Widget stat(Color ink, String icon, String label, String value) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const V4Auto(0xE6FFFFFF), borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            V4Svg(icon, size: 18, color: ink),
            const SizedBox(height: 4),
            Text(label, style: V4.t(11, color: V4.soft2, height: 1.3)),
            const SizedBox(height: 4),
            Text(value, style: V4.t(15, weight: FontWeight.w700, height: 1.25)),
          ],
        ),
      ),
    );
    final items = advice.clothingItems;
    final done = _ready.where((i) => i < items.length).length;
    return vgap(14, [
      // Weather hero: `radius 30; linear-gradient(150deg, #FFF, #EAF4FC 60%, #D6EAFA); padding 18; gap 14`.
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: V4.linear(150, const [V4.surface, V4Auto(0xFFEAF4FC), V4Auto(0xFFD6EAFA)], const [0, 0.6, 1]),
          boxShadow: [v4Shadow(10, 28, const V4Auto(0x1A1F5E8C))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const V4Svg('<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0z"/><circle cx="12" cy="10" r="3"/>', size: 17, color: V4.primaryText),
                const SizedBox(width: 6),
                Expanded(child: Text(_cityName, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(14, weight: FontWeight.w600, height: 1.3))),
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: chip.$1, borderRadius: BorderRadius.circular(14)),
                  child: Align(
                    widthFactor: 1,
                    child: Text(
                      advice.safeToGoOut
                          ? tr('weatherclothing_cixmaq_olar_ab7b33', '✓ Çıxmaq olar')
                          : tr('weatherclothing_diqqetli_olun_c597f9', '⚠ Diqqətli olun'),
                      style: V4.t(12, weight: FontWeight.w600, color: chip.$2, height: 1.2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_round(advice.temperature)}°', style: V4.t(60, weight: FontWeight.w600, height: 1, ls: -0.04)),
                      const SizedBox(height: 4),
                      Text(advice.weatherDescription, style: V4.t(14, weight: FontWeight.w600, height: 1.35)),
                      const SizedBox(height: 4),
                      Text(
                        '${tr('weatherclothing_feels_like', 'Hiss:')} ${_round(advice.feelsLike)}°C',
                        style: V4.t(12, color: const V4Auto(0xFF5A4A50), height: 1.3),
                      ),
                    ],
                  ),
                ),
                ExcludeSemantics(child: SvgPicture.string(_art(advice), width: 132, height: 110)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                stat(
                  V4.blueInk,
                  '<path d="M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.5s-3.5-4-4-6.5c-.5 2.5-2 4.9-4 6.5C6 11.1 5 13 5 15a7 7 0 0 0 7 7z"/>',
                  tr('weatherclothing_rutubet_3d8e74', 'Rütubət'),
                  '${advice.humidity}%',
                ),
                const SizedBox(width: 8),
                stat(
                  V4.greenInk,
                  '<path d="M17.7 7.7A2.5 2.5 0 1 1 19.5 12H2M9.6 4.6A2 2 0 1 1 11 8H2M12.6 19.4A2 2 0 1 0 14 16H2"/>',
                  tr('weatherclothing_kulek_cc8bf6', 'Külək'),
                  '${_round(advice.windSpeed)} km/h',
                ),
                const SizedBox(width: 8),
                stat(
                  V4.amberInk,
                  '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
                  trInline('WeatherClothing.tsx', 'UV'),
                  '${advice.uvIndex} · ${_uvLevel(advice.uvIndex)}',
                ),
              ],
            ),
          ],
        ),
      ),
      // Outfit: white r28 card, icon tile, checklist progress and toggle chips.
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const V4IconTile(
                  svg: '<path d="M20.4 3.5L16 2a4 4 0 0 1-8 0L3.6 3.5a2 2 0 0 0-1.3 2.2l.6 3.5a1 1 0 0 0 1 .8H6v10a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2V10h2.1a1 1 0 0 0 1-.8l.6-3.5a2 2 0 0 0-1.3-2.2z"/>',
                  size: 44,
                  radius: 14,
                  tint: V4.coralTint,
                  ink: V4.primaryText,
                  iconSize: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        uc.babyAgeMonths != null
                            ? trInline('WeatherClothing.tsx', 'Bayır geyimi')
                            : tr('weatherclothing_bayirda_geyim_tovsiyesi_650ba0', 'Bayırda Geyim Tövsiyəsi'),
                        style: V4.t(17, weight: FontWeight.w600, height: 1.3),
                      ),
                      if (items.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${trInline('WeatherClothing.tsx', 'Hazırladıqca işarələyin')} · $done/${items.length}',
                          style: V4.t(12, color: V4.soft2, height: 1.3),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(advice.clothingAdvice, style: V4.t(14, color: V4.body, height: 1.55)),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 12),
              V4Progress(value: done / items.length, height: 6),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (var i = 0; i < items.length; i++) _itemChip(i, items[i])],
              ),
            ],
          ],
        ),
      ),
      if (advice.indoorClothingAdvice != null || advice.idealRoomTemperature != null)
        V4Card(
          color: const V4Auto(0xFFEFE9FD),
          shadow: const [],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const V4IconTile(icon: AIcons.house, size: 44, radius: 14, tint: V4.white, ink: V4.lavInk, iconSize: 20),
                  const SizedBox(width: 12),
                  Text(tr('weatherclothing_ev_daxilinde_d10128', 'Ev daxilində'), style: V4.t(17, weight: FontWeight.w600, color: V4.lavDeep)),
                ],
              ),
              if (advice.idealRoomTemperature != null)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: const V4Auto(0xB3FFFFFF), borderRadius: BorderRadius.circular(18)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('weatherclothing_ideal_otaq_temperaturu_6bf977', 'İdeal otaq temperaturu'), style: V4.t(12, color: V4.lavInk, height: 1.3)),
                      const SizedBox(height: 4),
                      Text(advice.idealRoomTemperature!, style: V4.t(22, weight: FontWeight.w700, color: V4.lavDeep, height: 1.2)),
                      if (advice.roomTemperatureAdvice != null) ...[
                        const SizedBox(height: 4),
                        Text(advice.roomTemperatureAdvice!, style: V4.t(12, color: V4.lavInk, height: 1.45)),
                      ],
                    ],
                  ),
                ),
              if (advice.indoorClothingAdvice != null) ...[
                const SizedBox(height: 12),
                Text(advice.indoorClothingAdvice!, style: V4.t(14, color: V4.lavDeep, height: 1.55)),
                if (advice.indoorClothingItems.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _chips(advice.indoorClothingItems, const V4Auto(0xB3FFFFFF), V4.lavDeep),
                ],
              ],
            ],
          ),
        ),
      // The artboard has no outing card: the hero's `Çıxmaq olar` badge covers a safe day; the advice shows when it is not.
      if (!advice.safeToGoOut)
        _notice(V4.coralTint, V4.primaryText, AIcons.cloudSun, tr('weatherclothing_bayirda_gezme_0ae215', 'Bayırda gəzmə'), advice.outdoorAdvice),
      if (advice.warnings.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: V4.pinkTint, borderRadius: BorderRadius.circular(24)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const AIcon(AIcons.triangleAlert, size: 20, color: V4.primaryText),
                  const SizedBox(width: 8),
                  Text(tr('weatherclothing_xeberdarliqlar_5542c4', 'Xəbərdarlıqlar'), style: V4.t(16, weight: FontWeight.w700, color: V4.deep)),
                ],
              ),
              const SizedBox(height: 10),
              vgap(8, [
                for (final w in advice.warnings)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(color: V4.primary, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(w, style: V4.t(14, color: V4.soft3, height: 1.5))),
                    ],
                  ),
              ]),
            ],
          ),
        ),
      if (advice.pollenWarning != null)
        _notice(const V4Auto(0xFFFFF1DE), const V4Auto(0xFF7A4700), AIcons.flower2, tr('weatherclothing_polen_xeberdarligi_1ae540', 'Polen Xəbərdarlığı'), advice.pollenWarning!),
      if (advice.uvWarning != null)
        _notice(V4.coralTint, V4.primaryText, AIcons.shield, tr('weatherclothing_uv_xeberdarligi_327432', 'UV Xəbərdarlığı'), advice.uvWarning!),
    ]);
  }

  /// Checklist chip of the outfit card (`min-height 44; radius 22; 1.5px border`; a 24px check dot).
  Widget _itemChip(int i, String label) {
    final on = _ready.contains(i);
    return Semantics(
      button: true,
      toggled: on,
      child: GestureDetector(
        key: ValueKey('weather-item-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => on ? _ready.remove(i) : _ready.add(i)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 14, 6),
          decoration: BoxDecoration(
            color: on ? const V4Auto(0xFFFFF5F5) : V4.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? const V4Auto(0xFFF7C9CB) : const V4Auto(0xFFEFE5E6), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? V4.primary : V4.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: on ? V4.primary : const V4Auto(0xFFD9C9CC), width: 1.5),
                ),
                child: on ? const V4Svg('<path d="M5 12l5 5L20 7"/>', size: 12, color: V4.onPrimary, strokeWidth: 3) : null,
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: V4.t(13, weight: FontWeight.w600, height: 1.3))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chips(List<String> items, Color bg, Color ink) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final item in items)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Text(item, style: V4.t(13, weight: FontWeight.w600, color: ink, height: 1.3)),
        ),
    ],
  );

  Widget _notice(Color bg, Color ink, AIconData icon, String title, String text) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        V4IconTile(icon: icon, size: 40, radius: 14, tint: V4.white, ink: ink, iconSize: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: V4.t(15, weight: FontWeight.w700, color: ink, height: 1.3)),
              const SizedBox(height: 4),
              Text(text, style: V4.t(13.5, color: ink, height: 1.5)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// `animate-spin` (1 s, or [seconds]).
class _Spin extends StatefulWidget {
  const _Spin({required this.child, this.seconds = 1});
  final Widget child;
  final int seconds;
  @override
  State<_Spin> createState() => _SpinState();
}

class _SpinState extends State<_Spin> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.seconds),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (infiniteAnimationsAllowed(context) && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _c, child: widget.child);
}
