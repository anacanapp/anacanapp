// Ported from: src/components/tools/BabyPhotoshoot.tsx
//
// AI baby photoshoot (`photoshoot`): photo + gender → image style + background → eye / hair colour, hair style,
// outfit, then `generate-baby-photo`. Premium-only since 2026-11-09 (free users browse the options; creating opens
// the paywall). The gallery of earlier photos (signed `baby-photos` URLs) is always shown; the step buttons stay
// fixed above the bottom navigation. v4 layout: design artboard Fotosessiya.dc.html.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../shell/nav/shell_controller.dart' show scrollMemoryProvider;
import '../../../state/user_store.dart';
import '../../settings/ui/settings_ui.dart' show ALoader, FadeRise, px;
import '../data/data.dart'
    show
        photoshootBackgroundsQuery,
        photoshootEyeColorsQuery,
        photoshootHairColorsQuery,
        photoshootHairStylesQuery,
        photoshootImageStylesQuery,
        photoshootOutfitsQuery;
import '../health_common/health_db.dart' show HQuery, eqF;
import '../health_common/health_ui.dart';
import '../v4_common/v4_tool.dart';
import '../media_common/media_ports.dart';
import 'photo_gallery_viewer.dart';

/// `gradientToHex`: the Tailwind gradient classes stored in the colour tables.
const Map<String, (Color, Color)> kPhotoshootGradients = {
  'from-gray-300 to-gray-400': (Color(0xFFD1D5DB), Color(0xFF9CA3AF)),
  'from-blue-400 to-blue-600': (Color(0xFF60A5FA), Color(0xFF2563EB)),
  'from-green-400 to-emerald-600': (Color(0xFF4ADE80), Color(0xFF059669)),
  'from-amber-600 to-amber-800': (Color(0xFFD97706), Color(0xFF92400E)),
  'from-amber-400 to-green-600': (Color(0xFFFBBF24), Color(0xFF16A34A)),
  'from-gray-400 to-slate-600': (Color(0xFF9CA3AF), Color(0xFF475569)),
  'from-amber-500 to-orange-600': (Color(0xFFF59E0B), Color(0xFFEA580C)),
  'from-violet-400 to-purple-600': (Color(0xFFA78BFA), Color(0xFF9333EA)),
  'from-yellow-300 to-amber-400': (Color(0xFFFDE047), Color(0xFFFBBF24)),
  'from-amber-700 to-amber-900': (Color(0xFFB45309), Color(0xFF78350F)),
  'from-gray-800 to-black': (Color(0xFF1F2937), Color(0xFF000000)),
  'from-orange-600 to-red-700': (Color(0xFFEA580C), Color(0xFFB91C1C)),
  'from-orange-300 to-pink-400': (Color(0xFFFDBA74), Color(0xFFF472B6)),
  'from-gray-100 to-gray-300': (Color(0xFFF3F4F6), Color(0xFFD1D5DB)),
  'from-red-800 to-amber-900': (Color(0xFF991B1B), Color(0xFF78350F)),
  'from-amber-800 to-red-900': (Color(0xFF92400E), Color(0xFF7F1D1D)),
};

/// `getGradientStyle(hexValue)`: `linear-gradient(to right, a, b)`, grey for unknown classes.
LinearGradient photoshootGradient(String hexValue) {
  final c = kPhotoshootGradients[hexValue] ?? kPhotoshootGradients['from-gray-300 to-gray-400']!;
  return LinearGradient(colors: [c.$1, c.$2]);
}

String? _str(Map<String, dynamic> r, String k) => r[k] is String && (r[k] as String).isNotEmpty ? r[k] as String : null;

/// `c[`field_${language}`] || c.field_az || c.field`.
String photoshootName(Map<String, dynamic> r, String field, String language) =>
    _str(r, '${field}_$language') ?? _str(r, '${field}_az') ?? _str(r, field) ?? '';

typedef PhotoshootBackground = ({String id, String name, String category, bool premium, String emoji, String description});

/// `currentBackgrounds`: grouped by category in first-seen order.
List<PhotoshootBackground> photoshootBackgrounds(List<Map<String, dynamic>> rows, String language) {
  final grouped = <String, List<PhotoshootBackground>>{};
  for (final bg in rows) {
    final cat = photoshootName(bg, 'category_name', language);
    (grouped[cat] ??= []).add((
      id: '${bg['theme_id']}',
      name: photoshootName(bg, 'theme_name', language),
      category: cat,
      premium: false,
      emoji: _str(bg, 'theme_emoji') ?? '🎨',
      description: _str(bg, 'prompt_template') ?? '',
    ));
  }
  return [for (final list in grouped.values) ...list];
}

List<Map<String, dynamic>> _fallbackEyeColors() => [
  {
    'color_id': 'keep',
    'color_name': tr('babyphotoshoot_oldugu_kimi_39efcb', 'Olduğu kimi'),
    'color_name_az': tr('babyphotoshoot_oldugu_kimi_39efcb', 'Olduğu kimi'),
    'hex_value': 'from-gray-300 to-gray-400',
  },
  {'color_id': 'blue', 'color_name': 'Blue', 'color_name_az': 'Mavi', 'hex_value': 'from-blue-400 to-blue-600'},
  {
    'color_id': 'green',
    'color_name': 'Green',
    'color_name_az': tr('babyphotoshoot_yasil_b257f4', 'Yaşıl'),
    'hex_value': 'from-green-400 to-emerald-600',
  },
  {
    'color_id': 'brown',
    'color_name': 'Brown',
    'color_name_az': tr('babyphotoshoot_qehveyi_b14379', 'Qəhvəyi'),
    'hex_value': 'from-amber-600 to-amber-800',
  },
];

List<Map<String, dynamic>> _fallbackHairColors() => [
  {
    'color_id': 'keep',
    'color_name': 'Keep',
    'color_name_az': tr('babyphotoshoot_oldugu_kimi_39efcb', 'Olduğu kimi'),
    'hex_value': 'from-gray-300 to-gray-400',
  },
  {
    'color_id': 'blonde',
    'color_name': 'Blonde',
    'color_name_az': tr('babyphotoshoot_sarisin_4a1ef8', 'Sarışın'),
    'hex_value': 'from-yellow-300 to-amber-400',
  },
  {
    'color_id': 'brown',
    'color_name': 'Brown',
    'color_name_az': tr('babyphotoshoot_sabalidi_b768cd', 'Şabalıdı'),
    'hex_value': 'from-amber-700 to-amber-900',
  },
  {'color_id': 'black', 'color_name': 'Black', 'color_name_az': 'Qara', 'hex_value': 'from-gray-800 to-black'},
];

List<Map<String, dynamic>> _fallbackHairStyles() => [
  {'style_id': 'keep', 'style_name': 'Keep', 'style_name_az': tr('babyphotoshoot_oldugu_kimi_39efcb', 'Olduğu kimi'), 'emoji': '✨'},
  {'style_id': 'curly', 'style_name': 'Curly', 'style_name_az': 'Buruq', 'emoji': '🌀'},
  {'style_id': 'straight', 'style_name': 'Straight', 'style_name_az': tr('babyphotoshoot_duz_d6038a', 'Düz'), 'emoji': '📏'},
  {'style_id': 'wavy', 'style_name': 'Wavy', 'style_name_az': tr('babyphotoshoot_dalgali_bc8abd', 'Dalğalı'), 'emoji': '🌊'},
];

/// `CustomizationOptions`.
class PhotoshootCustomization {
  const PhotoshootCustomization({
    this.gender = 'boy',
    this.eyeColor = 'keep',
    this.hairColor = 'keep',
    this.hairStyle = 'keep',
    this.outfit = 'keep',
    this.background = '',
    this.imageStyle = 'realistic',
  });
  final String gender;
  final String eyeColor;
  final String hairColor;
  final String hairStyle;
  final String outfit;
  final String background;
  final String imageStyle;

  PhotoshootCustomization copyWith({
    String? gender,
    String? eyeColor,
    String? hairColor,
    String? hairStyle,
    String? outfit,
    String? background,
    String? imageStyle,
  }) => PhotoshootCustomization(
    gender: gender ?? this.gender,
    eyeColor: eyeColor ?? this.eyeColor,
    hairColor: hairColor ?? this.hairColor,
    hairStyle: hairStyle ?? this.hairStyle,
    outfit: outfit ?? this.outfit,
    background: background ?? this.background,
    imageStyle: imageStyle ?? this.imageStyle,
  );
}

/// `canProceed()` of a step.
bool photoshootCanProceed(int step, PhotoshootCustomization c, bool hasSource) => switch (step) {
  0 => hasSource && c.gender.isNotEmpty,
  1 => c.background.isNotEmpty,
  2 => c.background.isNotEmpty && hasSource,
  _ => false,
};

class BabyPhotoshoot extends ConsumerStatefulWidget {
  const BabyPhotoshoot({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<BabyPhotoshoot> createState() => _BabyPhotoshootState();
}

class _BabyPhotoshootState extends ConsumerState<BabyPhotoshoot> {
  int _step = 0;
  PhotoshootCustomization _c = const PhotoshootCustomization();
  bool _isGenerating = false;
  List<GalleryPhoto> _photos = [];
  bool _loadingPhotos = true;
  String? _sourceImage;
  PickedImage? _preview;
  OverlayEntry? _bar;

  @override
  void initState() {
    super.initState();
    unawaited(_fetchPhotos());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _bar = OverlayEntry(builder: (_) => _bottomBar());
      Overlay.of(context).insert(_bar!);
    });
  }

  @override
  void dispose() {
    _bar?.remove();
    _bar = null;
    super.dispose();
  }

  void _refreshBar() => WidgetsBinding.instance.addPostFrameCallback((_) => _bar?.markNeedsBuild());

  void _toast(MediaToastData t) {
    if (mounted) ref.read(mediaToastProvider)(context, t);
  }

  Future<void> _fetchPhotos() async {
    final userId = ref.read(mediaAuthUserIdProvider);
    if (userId == null) return;
    try {
      final db = ref.read(mediaDbProvider);
      final rows = await db.select(
        HQuery('baby_photos', filters: [eqF('user_id', userId)], order: const [(column: 'created_at', ascending: false)]),
      );
      final photos = await Future.wait(
        rows.map(
          (p) async => GalleryPhoto(
            id: '${p['id']}',
            url: await db.signedUrl('baby-photos', '${p['storage_path']}', 60 * 60 * 24) ?? '',
            theme: p['background_theme'] as String?,
            createdAt: p['created_at'] as String?,
          ),
        ),
      );
      if (mounted) setState(() => _photos = photos);
    } catch (_) {
      debugPrint('Error fetching photos');
    } finally {
      if (mounted) setState(() => _loadingPhotos = false);
    }
  }

  Future<void> _pickImage() async {
    try {
      final file = await ref.read(mediaImagePickerProvider)(MediaImageSource.file);
      if (file == null) return;
      if (file.size > 5 * 1024 * 1024) {
        _toast(
          MediaToastData(
            title: tr('babyphotoshoot_fayl_cox_boyukdur_f5cf61', 'Fayl çox böyükdür'),
            description: tr('babyphotoshoot_maksimum_5mb_sekil_yukleye_bilersiniz_6129b3', 'Maksimum 5MB şəkil yükləyə bilərsiniz'),
            destructive: true,
          ),
        );
        return;
      }
      if (!file.mimeType.startsWith('image/')) {
        _toast(
          MediaToastData(
            title: tr('babyphotoshoot_yanlis_fayl_tipi_96b7fc', 'Yanlış fayl tipi'),
            description: tr('babyphotoshoot_yalniz_sekil_fayllari_yukleye_bilersiniz_ed2541', 'Yalnız şəkil faylları yükləyə bilərsiniz'),
            destructive: true,
          ),
        );
        return;
      }
      if (mounted) {
        setState(() {
          _sourceImage = file.dataUrl;
          _preview = file;
        });
        _refreshBar();
      }
    } catch (_) {}
  }

  void _openPremium(String feature) => ref.read(mediaPremiumModalProvider)(context, feature);

  void _selectBackground(String id, bool premiumBg) {
    if (premiumBg && !ref.read(mediaUsageProvider).isPremium) {
      _openPremium(tr('babyphotoshoot_premium_fonlar', 'Premium fonlar'));
      return;
    }
    setState(() => _c = _c.copyWith(background: id));
    _refreshBar();
  }

  void _selectOutfit(String id, bool premiumOutfit) {
    if (premiumOutfit && !ref.read(mediaUsageProvider).isPremium) {
      _openPremium(tr('babyphotoshoot_premium_geyimler_3cf1de', 'Premium geyimlər'));
      return;
    }
    setState(() => _c = _c.copyWith(outfit: id));
  }

  Future<void> _generate() async {
    final usage = ref.read(mediaUsageProvider);
    if (!usage.isPremium) {
      _openPremium(tr('babyphotoshoot_daha_cox_foto_yaratmaq_a5deeb', 'Daha çox foto yaratmaq'));
      return;
    }
    if (_c.background.isEmpty) {
      _toast(
        MediaToastData(
          title: tr('babyphotoshoot_fon_secin_4449cc', 'Fon seçin'),
          description: tr('babyphotoshoot_zehmet_olmasa_bir_fon_secin_270d75', 'Zəhmət olmasa bir fon seçin'),
          destructive: true,
        ),
      );
      return;
    }
    final source = _sourceImage;
    if (source == null) {
      _toast(
        MediaToastData(
          title: tr('babyphotoshoot_sekil_yukleyin_1e520a', 'Şəkil yükləyin'),
          description: tr('babyphotoshoot_zehmet_olmasa_korpenin_seklini_yukleyin_cfd8d4', 'Zəhmət olmasa körpənin şəklini yükləyin'),
          destructive: true,
        ),
      );
      return;
    }
    final allowed = await usage.canUseBabyPhotoshoot();
    if (!mounted) return;
    if (!allowed.allowed) {
      _openPremium(tr('babyphotoshoot_daha_cox_foto_yaratmaq_a5deeb', 'Daha çox foto yaratmaq'));
      return;
    }
    setState(() => _isGenerating = true);
    _refreshBar();
    final haptics = ref.read(mediaHapticsProvider);
    try {
      await haptics.medium();
    } catch (_) {}
    try {
      final res = await ref
          .read(mediaDbProvider)
          .invoke(
            'generate-baby-photo',
            body: {
              'backgroundTheme': _c.background,
              'sourceImageBase64': source,
              'customization': {
                'gender': _c.gender,
                'eyeColor': _c.eyeColor,
                'hairColor': _c.hairColor,
                'hairStyle': _c.hairStyle,
                'outfit': _c.outfit,
                'imageStyle': _c.imageStyle,
              },
            },
          );
      if (res.error != null) throw res.error!;
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (data?['error'] != null) throw _GenerationError('${data!['error']}');
      final photo = data?['photo'];
      if (photo is Map) {
        final p = Map<String, dynamic>.from(photo);
        final created = GalleryPhoto(
          id: '${p['id']}',
          url: '${p['url'] ?? ''}',
          theme: p['theme'] as String?,
          createdAt: p['createdAt'] as String?,
        );
        if (mounted) setState(() => _photos = [created, ..._photos]);
        if (mounted) unawaited(_openGallery(0));
        try {
          await haptics.heavy();
        } catch (_) {}
        _toast(
          MediaToastData(
            title: tr('babyphotoshoot_foto_hazirdir_5183c4', 'Foto hazırdır! 📸'),
            description: tr('babyphotoshoot_yeni_foto_ugurla_yaradildi_849a22', 'Yeni foto uğurla yaradıldı'),
          ),
        );
      }
    } catch (error) {
      debugPrint('Generation error: $error');
      final message = error is _GenerationError ? error.message : '';
      _toast(
        MediaToastData(
          title: tr('babyphotoshoot_xeta_bas_verdi_f22fba', 'Xəta baş verdi'),
          description: message.isNotEmpty ? message : tr('babyphotoshoot_foto_yaradila_bilmedi_9792b9', 'Foto yaradıla bilmədi'),
          destructive: true,
        ),
      );
    } finally {
      if (mounted) setState(() => _isGenerating = false);
      _refreshBar();
    }
  }

  Future<void> _deletePhoto(String id) async {
    try {
      await ref.read(mediaDbProvider).delete('baby_photos', [eqF('id', id)]);
      if (mounted) setState(() => _photos = _photos.where((p) => p.id != id).toList());
      _toast(
        MediaToastData(
          title: tr('babyphotoshoot_foto_silindi', 'Foto silindi'),
          description: tr('babyphotoshoot_foto_ugurla_silindi_a3226a', 'Foto uğurla silindi'),
        ),
      );
    } catch (_) {
      _toast(
        MediaToastData(
          title: tr('babyphotoshoot_xeta_3cdbb6', 'Xəta'),
          description: tr('babyphotoshoot_foto_siline_bilmedi_55a923', 'Foto silinə bilmədi'),
          destructive: true,
        ),
      );
    }
  }

  Future<void> _openGallery(int index) =>
      ref.read(photoGalleryViewerProvider)(context, photos: List.of(_photos), initialIndex: index, onDelete: _deletePhoto);

  void _goStep(int step) {
    setState(() => _step = step);
    ref.read(scrollMemoryProvider).scrollToTop();
    _refreshBar();
  }

  // ── fixed bottom bar ──

  Widget _bottomBar() {
    if (!mounted) return const SizedBox.shrink();
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return const SizedBox.shrink();
    return Builder(
      builder: (context) {
        final canProceed = photoshootCanProceed(_step, _c, _sourceImage != null);
        final generateDisabled = _isGenerating || _c.background.isEmpty || _sourceImage == null;
        // v4 sticky CTA (Fotosessiya.dc.html): `bottom 104; padding 12px 20px 8px;
        // linear-gradient(180deg, rgba(251,241,239,0), #FBF1EF 40%)`, 56px pill (#D93A40 / disabled #F3D9DA + #9E7B80).
        return PositionedDirectional(
          start: 0,
          end: 0,
          bottom: v4AboveNav(context),
          child: AScope(
            child: DefaultTextStyle(
              style: V4.t(14),
              child: Container(
                key: const ValueKey('photo-bar'),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [V4Auto(0x00FBF1EF), V4.bg, V4.bg],
                    stops: [0, 0.4, 1],
                  ),
                ),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      Expanded(
                        child: _cta(label: tr('common_geri', 'Geri'), ghost: true, onTap: () => _goStep(_step - 1 < 0 ? 0 : _step - 1)),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: _step > 0 ? 2 : 1,
                      child: _step < 2
                          ? _cta(
                              key: const ValueKey('photo-next'),
                              label: canProceed
                                  ? tr('untranslated_davam_et_rchhd5', 'Davam et')
                                  : (_step == 0 && _sourceImage == null
                                        ? trInline('BabyPhotoshoot.tsx', 'Əvvəlcə şəkil seçin')
                                        : tr('untranslated_davam_et_rchhd5', 'Davam et')),
                              onTap: canProceed ? () => _goStep(_step + 1 > 2 ? 2 : _step + 1) : null,
                            )
                          : _cta(
                              key: const ValueKey('photo-generate'),
                              label: _isGenerating
                                  ? tr('babyphotoshoot_yaradilir_9bb5ed', 'Yaradılır...')
                                  : tr('babyphotoshoot_sekil_yarat_6d7c0c', 'Şəkil Yarat'),
                              icon: _isGenerating
                                  ? const ALoader(size: 20, color: Color(0xFFFFFFFF))
                                  : const AIcon(AIcons.sparkles, size: 20, color: Color(0xFFFFFFFF)),
                              onTap: generateDisabled ? null : () => unawaited(_generate()),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _cta({Key? key, required String label, VoidCallback? onTap, Widget? icon, bool ghost = false}) {
    final enabled = onTap != null;
    final bg = ghost ? V4.white : (enabled ? V4.primary : const V4Auto(0xFFF3D9DA));
    final fg = ghost ? V4.ink : (enabled ? V4.onPrimary : const V4Auto(0xFF9E7B80));
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 56,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(28),
            boxShadow: ghost ? V4.cardShadow : (enabled ? [v4Shadow(12, 28, const V4Auto(0x59D93A40))] : null),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[icon, const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V4.t(16, weight: FontWeight.w600, color: fg, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── build ──

  @override
  Widget build(BuildContext context) {
    ModalRoute.of(context); // rebuild (and refresh the bar) when the route stops / starts being current
    _refreshBar();
    final language = ref.watch(userStoreProvider.select((s) => s.language));
    final isPremium = ref.watch(mediaUsageProvider).isPremium;
    final titles = [
      tr('babyphotoshoot_sekil_43e2e3', 'Şəkil'),
      tr('babyphotoshoot_fon_e484a2', 'Fon'),
      tr('babyphotoshoot_detallar_8614ad', 'Detallar'),
    ];

    final Widget content = switch (_step) {
      0 => _stepPhoto(context, isPremium),
      1 => _stepBackground(context, language, isPremium),
      _ => _stepDetails(context, language, isPremium),
    };

    // v4 artboard Fotosessiya.dc.html.
    return V4ToolPage(
      bottom: 104, // room for the sticky CTA
      children: [
        V4ToolTop(
          onBack: widget.onBack,
          gap: 12,
          eyebrow: tr('babyphotoshoot_ai_ile_sehrli_fotolar_0fce8f', 'AI ilə sehrli fotolar'),
          title: tr('babyphotoshoot_korpe_fotosessiyasi_546576', 'Körpə Fotosessiyası'),
        ),
        // Stepper: 3 bars (6px, r3) + 12px labels, gap 10.
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < titles.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: _step == i,
                    child: GestureDetector(
                      key: ValueKey('photo-step-$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _goStep(i),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 6,
                            decoration: BoxDecoration(color: i <= _step ? V4.primary : V4.white, borderRadius: BorderRadius.circular(3)),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '${i + 1} · ${titles[i]}',
                            style: V4.t(
                              12,
                              weight: _step == i ? FontWeight.w700 : FontWeight.w500,
                              color: _step == i ? V4.primaryText : V4.soft,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: KeyedSubtree(
            key: ValueKey('photo-content-$_step'),
            child: FadeRise(dx: 20, dy: 0, child: content),
          ),
        ),
        _gallery(context),
      ],
    );
  }

  Widget _sectionHead(BuildContext context, Widget icon, String title, [String? sub]) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        AListIconBox(size: 40, radius: 14, background: V4.coralTint, child: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: V4.t(17, weight: FontWeight.w600, height: 1.3)),
              if (sub != null) Text(sub, style: V4.t(13, color: V4.soft2, height: 1.4)),
            ],
          ),
        ),
      ],
    ),
  );

  BoxDecoration _off(BuildContext context) =>
      BoxDecoration(color: context.a.surfaceSoft, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.a.surfaceSoft, width: 1.5));
  BoxDecoration _on(BuildContext context) =>
      BoxDecoration(color: context.a.coral, borderRadius: BorderRadius.circular(16), boxShadow: context.a.coralShadow);
  /// v4 "alternate selected": tint background + 1.5px coral border.
  BoxDecoration _onSoft(BuildContext context) => BoxDecoration(
        color: context.a.coralSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.a.coral, width: 1.5),
      );

  Widget _stepPhoto(BuildContext context, bool isPremium) {
    final a = context.a;
    final preview = _preview;
    const face = 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM9 10h.01M15 10h.01M10 15a3.5 3.5 0 0 0 4 0';
    return vgap(14, [
      // Upload card: `radius 28; padding 18; gap 14`.
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('babyphotoshoot_korpenin_seklini_yukleyin_b1c595', 'Körpənin Şəklini Yükləyin'),
              style: V4.t(17, weight: FontWeight.w600, height: 1.3),
            ),
            const SizedBox(height: 2),
            Text(
              tr('babyphotoshoot_uzu_aydin_gorunen_foto_secin_9b42f9', 'Üzü aydın görünən foto seçin'),
              style: V4.t(13, color: V4.soft2, height: 1.4),
            ),
            const SizedBox(height: 14),
            if (preview != null)
              SizedBox(
                height: 176,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Semantics(
                        image: true,
                        label: tr('babyphotoshoot_yuklenmis_sekil_641af4', 'Yüklənmiş şəkil'),
                        child: Image.memory(
                          preview.bytes,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(color: V4Auto(0xFFE6F5EA)),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 12,
                      end: 12,
                      child: ATap(
                        scale: 0.9,
                        semanticLabel: tr('a11y_remove_photo', 'Şəkli sil'),
                        onTap: () {
                          setState(() {
                            _sourceImage = null;
                            _preview = null;
                          });
                          _refreshBar();
                        },
                        child: Container(
                          key: const ValueKey('photo-remove'),
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: V4.white, shape: BoxShape.circle, boxShadow: V4.cardShadow),
                          child: const AIcon(AIcons.x, size: 20, color: V4.ink),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              ATap(
                onTap: _pickImage,
                child: V4DashedBorder(
                  color: const V4Auto(0xFFF0A6AA),
                  child: Container(
                    key: const ValueKey('photo-pick'),
                    height: 176,
                    decoration: BoxDecoration(color: const V4Auto(0xFFFFF7F5), borderRadius: BorderRadius.circular(22)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const V4IconTile(
                          svg: '<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3zM12 10a3 3 0 1 1 0 6 3 3 0 0 1 0-6z"/>',
                          size: 60,
                          radius: 20,
                          tint: V4.coralTint,
                          ink: V4.primaryText,
                          iconSize: 28,
                        ),
                        const SizedBox(height: 10),
                        Text(tr('babyphotoshoot_sekil_secin_e3e1f3', 'Şəkil seçin'), style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
                        const SizedBox(height: 10),
                        Text(tr('untranslated_maksimum_5mb_86tog9', 'Maksimum 5MB'), style: V4.t(12, color: V4.soft2, height: 1.3)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      // Gender card: 2 radio tiles (height 112, radius 22, 2px border).
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('babyphotoshoot_cinsiyyet_secin_186992', 'Cinsiyyət Seçin'), style: V4.t(17, weight: FontWeight.w600, height: 1.3)),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final o in [
                  (
                    id: 'boy',
                    name: tr('babyphotoshoot_oglan_e9715e', 'Oğlan'),
                    d: '${face}M8 4.5c2-1.5 6-1.5 8 0',
                    bg: V4.blueTint,
                    fg: V4.blueInk,
                  ),
                  (
                    id: 'girl',
                    name: tr('babyphotoshoot_qiz_79bf6b', 'Qız'),
                    d: '${face}M5 8c-2 0-2 3 0 3M19 8c2 0 2 3 0 3',
                    bg: V4.pinkTint,
                    fg: V4.primaryText,
                  ),
                ]) ...[
                  if (o.id == 'girl') const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      inMutuallyExclusiveGroup: true,
                      checked: _c.gender == o.id,
                      child: ATap(
                        scale: 0.97,
                        onTap: () {
                          setState(() => _c = _c.copyWith(gender: o.id, background: '', outfit: 'keep'));
                          _refreshBar();
                        },
                        child: Container(
                          key: ValueKey('photo-gender-${o.id}'),
                          height: 112,
                          decoration: BoxDecoration(
                            color: _c.gender == o.id ? o.bg : const V4Auto(0xFFFBF5F3),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: _c.gender == o.id ? o.fg : const Color(0x00FFFFFF), width: 2),
                          ),
                          child: Stack(
                            children: [
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    V4IconTile(
                                      svg: '<path d="${o.d}"/>',
                                      size: 48,
                                      radius: 16,
                                      tint: V4.white,
                                      ink: _c.gender == o.id ? o.fg : V4.ink,
                                      iconSize: 24,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      o.name,
                                      style: V4.t(15, weight: FontWeight.w600, color: _c.gender == o.id ? o.fg : V4.ink, height: 1.3),
                                    ),
                                  ],
                                ),
                              ),
                              if (_c.gender == o.id)
                                PositionedDirectional(
                                  top: 8,
                                  end: 8,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: o.fg, shape: BoxShape.circle),
                                    child: const V4Svg('<path d="M5 12l5 5L20 7"/>', size: 12, color: V4.onPrimary, strokeWidth: 3),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      if (!isPremium)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: const V4Auto(0xFFFFF1DE), borderRadius: BorderRadius.circular(24)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: AIcon(AIcons.crown, size: 20, color: a.warnInk),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('premiumgate_default_title', 'Bu bölmə Premium-dadır'),
                      style: px(14, weight: FontWeight.w700, color: a.warnInk),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Opacity(
                        opacity: 0.85,
                        child: Text(tr('pgate_default_desc_v2', 'Premium ilə açılır'), style: px(12, color: a.warnInk)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ]);
  }

  Widget _stepBackground(BuildContext context, String language, bool isPremium) {
    final a = context.a;
    final styleRows = ref.watch(photoshootImageStylesQuery).data ?? const <Map<String, dynamic>>[];
    final styles = styleRows.isNotEmpty
        ? [
            for (final s in styleRows)
              (id: '${s['style_id']}', name: photoshootName(s, 'style_name', language), emoji: _str(s, 'emoji') ?? '🎨'),
          ]
        : [(id: 'realistic', name: 'Realistik', emoji: '📷'), (id: '3d_disney', name: '3D Disney', emoji: '🏰')];
    final backgrounds = photoshootBackgrounds(ref.watch(photoshootBackgroundsQuery(_c.gender)).data ?? const [], language);
    final grouped = <String, List<PhotoshootBackground>>{};
    for (final bg in backgrounds) {
      (grouped[bg.category] ??= []).add(bg);
    }
    String categoryEmoji(String category) {
      if (category == 'Realist') return '📷';
      if (category == 'Estetik') return '✨';
      if (category == 'Fantaziya') return '🎭';
      if (category == tr('babyphotoshoot_movsumi_a19c3b', 'Mövsümi')) return '🌈';
      if (category == 'Bayram') return '🎉';
      if (category == tr('babyphotoshoot_minimalist_ve_tebii_b2ab8e', 'Minimalist və Təbii')) return '🌿';
      if (category == tr('babyphotoshoot_nagilvari_868d22', 'Nağılvari')) return '📖';
      if (category == tr('babyphotoshoot_yaradici_28b2b1', 'Yaradıcı')) return '🎨';
      if (category == tr('babyphotoshoot_klassik_ve_vintage_994561', 'Klassik və Vintage')) return '🕰️';
      return '';
    }

    return vgap(12, [
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionHead(
              context,
              AIcon(AIcons.sparkles, size: 15, strokeWidth: 2.2, color: a.lav2),
              tr('babyphotoshoot_sekil_novu_c47221', 'Şəkil Növü'),
              tr('babyphotoshoot_foto_stilini_secin_e2d6a1', 'Foto stilini seçin'),
            ),
            AGridCols(
              columns: 4,
              gap: 8,
              children: [
                for (final s in styles)
                  ATap(
                    scale: 0.95,
                    onTap: () => setState(() => _c = _c.copyWith(imageStyle: s.id)),
                    child: Transform.scale(
                      scale: _c.imageStyle == s.id ? 1.03 : 1,
                      child: Container(
                        key: ValueKey('photo-style-${s.id}'),
                        padding: const EdgeInsets.all(12),
                        decoration: _c.imageStyle == s.id
                            ? _onSoft(context)
                            : _off(context),
                        child: Column(
                          children: [
                            Text(s.emoji, style: const TextStyle(fontSize: 20)),
                            const SizedBox(height: 6),
                            Text(
                              s.name,
                              textAlign: TextAlign.center,
                              style: V4.t(11, weight: FontWeight.w600, color: _c.imageStyle == s.id ? a.coralText : a.ink, height: 1.25),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      for (final entry in grouped.entries)
        V4Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('${categoryEmoji(entry.key)}${entry.key}', style: V4.t(16, weight: FontWeight.w600, color: a.ink)),
              ),
              AGridCols(
                columns: 4,
                gap: 6,
                children: [
                  for (final bg in entry.value)
                    ATap(
                      scale: 0.95,
                      onTap: () => _selectBackground(bg.id, bg.premium),
                      child: Transform.scale(
                        scale: _c.background == bg.id ? 1.03 : 1,
                        child: Container(
                          key: ValueKey('photo-bg-${bg.id}'),
                          padding: const EdgeInsets.all(8),
                          decoration: _c.background == bg.id
                              ? _onSoft(context)
                              : _off(context),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Column(
                                children: [
                                  Text(bg.emoji, style: const TextStyle(fontSize: 18)),
                                  const SizedBox(height: 2),
                                  Text(
                                    bg.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: V4.t(
                                      10.5,
                                      weight: FontWeight.w600,
                                      color: _c.background == bg.id ? a.coralText : a.ink,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                              if (bg.premium && !isPremium)
                                PositionedDirectional(
                                  top: -10,
                                  end: -10,
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: a.yellow2, shape: BoxShape.circle),
                                    child: const AIcon(AIcons.lock, size: 10, color: V4Auto(0xFF5A3D00)), // #5a3d00 literal
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
    ]);
  }

  Widget _stepDetails(BuildContext context, String language, bool isPremium) {
    final a = context.a;
    final eyeRows = ref.watch(photoshootEyeColorsQuery).data ?? const <Map<String, dynamic>>[];
    final hairRows = ref.watch(photoshootHairColorsQuery).data ?? const <Map<String, dynamic>>[];
    final styleRows = ref.watch(photoshootHairStylesQuery).data ?? const <Map<String, dynamic>>[];
    final outfitRows = ref.watch(photoshootOutfitsQuery(_c.gender)).data ?? const <Map<String, dynamic>>[];
    List<({String id, String name, String hex})> colors(List<Map<String, dynamic>> rows, List<Map<String, dynamic>> fallback) => [
      for (final c in rows.isNotEmpty ? rows : fallback)
        (id: '${c['color_id']}', name: photoshootName(c, 'color_name', language), hex: _str(c, 'hex_value') ?? 'from-gray-300 to-gray-400'),
    ];
    final eyes = colors(eyeRows, _fallbackEyeColors());
    final hairs = colors(hairRows, _fallbackHairColors());
    final hairStyles = [
      for (final s in styleRows.isNotEmpty ? styleRows : _fallbackHairStyles())
        (id: '${s['style_id']}', name: photoshootName(s, 'style_name', language), emoji: _str(s, 'emoji') ?? '✨'),
    ];
    final outfits = [
      for (final o in outfitRows)
        (id: '${o['outfit_id']}', name: photoshootName(o, 'outfit_name', language), emoji: _str(o, 'emoji') ?? '👕', premium: false),
    ];

    Widget head(AIconData icon, Color color, String title) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          V4IconTile(icon: icon, size: 36, radius: 12, iconSize: 18, tint: a.surfaceSoft, ink: color),
          const SizedBox(width: 10),
          Text(title, style: V4.t(16, weight: FontWeight.w600, color: a.ink)),
        ],
      ),
    );

    Widget swatches(List<({String id, String name, String hex})> list, String selected, ValueChanged<String> onSelect, String prefix) =>
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              for (var i = 0; i < list.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                ATap(
                  scale: 0.95,
                  onTap: () => setState(() => onSelect(list[i].id)),
                  child: Padding(
                    key: ValueKey('$prefix-${list[i].id}'),
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: photoshootGradient(list[i].hex),
                            boxShadow: selected == list[i].id
                                ? [BoxShadow(color: a.surface, spreadRadius: 2), BoxShadow(color: a.coral, spreadRadius: 4)]
                                : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          list[i].name,
                          style: V4.t(11, weight: FontWeight.w600, color: selected == list[i].id ? a.coralText : a.ink),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

    return vgap(12, [
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head(AIcons.eye, a.blue2, tr('babyphotoshoot_goz_rengi_8fe8d7', 'Göz Rəngi')),
            swatches(eyes, _c.eyeColor, (id) => _c = _c.copyWith(eyeColor: id), 'photo-eye'),
          ],
        ),
      ),
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head(AIcons.palette, a.yellow2, tr('babyphotoshoot_sac_rengi_68dd12', 'Saç Rəngi')),
            swatches(hairs, _c.hairColor, (id) => _c = _c.copyWith(hairColor: id), 'photo-hair'),
          ],
        ),
      ),
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head(AIcons.scissors, a.lav2, tr('babyphotoshoot_sac_formasi_5d3388', 'Saç Forması')),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  for (var i = 0; i < hairStyles.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    ATap(
                      scale: 0.95,
                      onTap: () => setState(() => _c = _c.copyWith(hairStyle: hairStyles[i].id)),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 52),
                        padding: const EdgeInsets.all(8),
                        decoration: _c.hairStyle == hairStyles[i].id ? _on(context) : _off(context),
                        child: Column(
                          children: [
                            Text(hairStyles[i].emoji, style: const TextStyle(fontSize: 18)),
                            Text(
                              hairStyles[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V4.t(
                                10.5,
                                weight: FontWeight.w600,
                                color: _c.hairStyle == hairStyles[i].id ? a.onCoral : a.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      V4Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head(AIcons.shirt, a.pink2, tr('untranslated_geyim_hftttf', 'Geyim')),
            AGridCols(
              columns: 5,
              gap: 6,
              children: [
                for (final o in outfits)
                  ATap(
                    scale: 0.95,
                    onTap: () => _selectOutfit(o.id, o.premium),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: _c.outfit == o.id ? _on(context) : _off(context),
                      child: Column(
                        children: [
                          Text(o.emoji, style: const TextStyle(fontSize: 18)),
                          Text(
                            o.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: V4.t(10, weight: FontWeight.w600, color: _c.outfit == o.id ? a.onCoral : a.ink, height: 1.25),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _gallery(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: FadeRise(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        tr('babyphotoshoot_foto_qalereyasi_0ec00d', 'Foto Qalereyası'),
                        style: V4.t(18, weight: FontWeight.w600, height: 1.3),
                      ),
                    ),
                  ),
                  if (_photos.isNotEmpty)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openGallery(0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${_photos.length} ${tr('babyphotoshoot_foto_suffix_3c7a2d', 'foto')}',
                            style: V4.t(14, weight: FontWeight.w600, color: V4.primaryText),
                          ),
                          const SizedBox(width: 2),
                          const V4Svg('<path d="M9 6l6 6-6 6"/>', size: 16, color: V4.primaryText),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (_loadingPhotos)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: ALoader(size: 32, color: V4.primary)),
              )
            else if (_photos.isEmpty)
              V4Card(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                child: Column(
                  children: [
                    const V4IconTile(
                      svg: '<path d="M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM9 8.5a.5.5 0 1 1 0 1 .5.5 0 0 1 0-1M21 15l-5-5L5 21"/>',
                      size: 56,
                      radius: 18,
                      tint: V4.coralTint,
                      ink: V4.primaryText,
                      iconSize: 26,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr('babyphotoshoot_hele_foto_yoxdur_3ce618', 'Hələ foto yoxdur'),
                      textAlign: TextAlign.center,
                      style: V4.t(15, weight: FontWeight.w600, height: 1.3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('babyphotoshoot_sekil_yukleyin_ve_foto_yaradin_7b1eb6', 'Şəkil yükləyin və foto yaradın!'),
                      textAlign: TextAlign.center,
                      style: V4.t(13, color: V4.soft2, height: 1.4),
                    ),
                  ],
                ),
              )
            else
              AGridCols(
                columns: 3,
                gap: 8,
                children: [
                  // The artboard's 2 rows of 3: the `N foto` link opens all of them.
                  for (var i = 0; i < _photos.length && i < 6; i++)
                    GestureDetector(
                      key: ValueKey('photo-thumb-${_photos[i].id}'),
                      onTap: () => _openGallery(i),
                      child: Container(
                        height: 128,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: V4.linear(160, const [V4Auto(0xFFFFE4E6), V4Auto(0xFFFBC4C9)]),
                        ),
                        child: _photos[i].url.isEmpty
                            ? null
                            : Image.network(_photos[i].url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _GenerationError implements Exception {
  const _GenerationError(this.message);
  final String message;
}
