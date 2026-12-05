// Ported from: src/components/LanguageSelector.tsx
//
// Row + picker modal. `change`: ensureLanguageReady (error → retry text) → userStore.setLanguage → bounded (3 s)
// `user_preferences.language` upsert. The web reloads; here every widget watching the language rebuilds.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/data/data.dart' show dbProvider;
import '../../../core/i18n/i18n.dart';
import '../../../design/design.dart';
import '../../../state/state.dart';

/// Persists the choice server-side (`user_preferences` upsert on `user_id`); throws on failure.
typedef LanguagePreferenceWriter = Future<void> Function(String userId, String language);

final languagePreferenceWriterProvider = Provider<LanguagePreferenceWriter>((ref) => (userId, language) async {
      await ref.read(dbProvider).from('user_preferences').upsert({'user_id': userId, 'language': language}, onConflict: 'user_id');
    });

/// Makes a language's copy ready before the switch (`ensureLanguageReady`); throws when it cannot be loaded.
final languageReadyProvider = Provider<Future<void> Function(String code)>((ref) => (code) => ref.read(i18nRuntimeProvider).ensureLanguageReady(code));

typedef _Lang = ({String code, String native});

class LanguageSelector extends ConsumerStatefulWidget {
  const LanguageSelector({super.key});
  @override
  ConsumerState<LanguageSelector> createState() => _LanguageSelectorState();
}

class _LanguageSelectorState extends ConsumerState<LanguageSelector> {
  List<_Lang> _langs(WidgetRef ref) {
    final remote = ref.watch(activeLanguagesProvider).value;
    if (remote != null && remote.isNotEmpty) return [for (final l in remote) (code: l.code, native: l.nativeName)];
    return [for (final l in kAppLanguages) (code: l.code, native: l.nativeName)];
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(userStoreProvider.select((s) => s.language));
    final langs = _langs(ref);
    final current = langs.where((l) => l.code == language).firstOrNull ?? langs.first;
    final a = context.a;
    // v4 list card row: white radius 24, 44px tinted icon tile, 15px w600 title, soft sub.
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
          child: Row(children: <Widget>[
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(14)),
              child: AIcon(AIcons.globe, size: 20, color: a.coralText),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(tr('untranslated_dil_language_7oaxzb', 'Dil / Language'), style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                Text(current.native, style: AV4.text(12.5, weight: FontWeight.w500, color: AV4.soft2(context))),
              ]),
            ),
            Text(current.code.toUpperCase(), style: AV4.text(13, weight: FontWeight.w600, color: a.coralText)),
          ]),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) => showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierLabel: 'language',
        barrierColor: const Color(0x80000000),
        transitionDuration: Duration.zero,
        pageBuilder: (ctx, _, _) => const LanguagePickerModal(),
      );
}

/// The `createPortal` modal of LanguageSelector.
class LanguagePickerModal extends ConsumerStatefulWidget {
  const LanguagePickerModal({super.key});
  @override
  ConsumerState<LanguagePickerModal> createState() => _LanguagePickerModalState();
}

class _LanguagePickerModalState extends ConsumerState<LanguagePickerModal> {
  bool _switching = false;
  bool _loadError = false;

  Future<void> _change(String code, String language) async {
    if (_switching) return;
    final nav = Navigator.of(context);
    if (code == language) {
      nav.pop();
      return;
    }
    setState(() {
      _switching = true;
      _loadError = false;
    });
    try {
      await ref.read(languageReadyProvider)(code);
    } catch (_) {
      if (mounted) {
        setState(() {
          _switching = false;
          _loadError = true;
        });
      }
      return;
    }
    ref.read(userStoreProvider.notifier).setLanguage(code);
    final actor = ref.read(userStoreProvider).userId;
    final sessionUser = ref.read(authUserProvider)?.id;
    if (actor != null && sessionUser == actor) {
      try {
        await ref.read(languagePreferenceWriterProvider)(actor, code).timeout(const Duration(seconds: 3));
      } catch (_) {
        // Local selection is durable even while the backend is offline.
      }
    }
    if (!mounted) return;
    setState(() => _switching = false);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(userStoreProvider.select((s) => s.language));
    final remote = ref.watch(activeLanguagesProvider).value;
    final langs = remote != null && remote.isNotEmpty
        ? [for (final l in remote) (code: l.code, native: l.nativeName)]
        : [for (final l in kAppLanguages) (code: l.code, native: l.nativeName)];
    final s = _V4S(context);
    final a = context.a;
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!_switching) Navigator.of(context).pop();
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: GestureDetector(
              onTap: () {},
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  constraints: BoxConstraints(maxWidth: 384, maxHeight: maxH),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: a.surface,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: V4.heroShadow,
                  ),
                  child: AScope(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(tr('untranslated_dil_language_7oaxzb', 'Dil / Language'), style: AV4.text(18, weight: FontWeight.w600, color: a.ink, ls: -0.01)),
                      ),
                      if (_loadError)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(liveRegion: true, child: Text(tr('language_bundle_retry', 'Dil yüklənmədi. Yenidən cəhd edin.'), style: AV4.text(13.5).copyWith(color: s.destructive))),
                        ),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: langs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (ctx, i) {
                            final l = langs[i];
                            final on = l.code == language;
                            return Opacity(
                              opacity: _switching ? 0.5 : 1,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _switching ? null : () => _change(l.code, language),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: on ? a.coralSoft : AV4.fieldFill(context, inCard: true),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(color: on ? a.coral : a.line, width: 1.5),
                                  ),
                                  child: Row(children: <Widget>[
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                                        Text(l.native, style: AV4.text(15, weight: FontWeight.w600, color: on ? a.coralText : a.ink)),
                                        Text(l.code.toUpperCase(), style: AV4.text(11.5, weight: FontWeight.w500, color: AV4.soft2(context))),
                                      ]),
                                    ),
                                    if (on)
                                      Container(
                                        width: 26,
                                        height: 26,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(color: a.coral, shape: BoxShape.circle),
                                        child: AIcon(AIcons.check, size: 14, strokeWidth: 2.4, color: a.onCoral),
                                      ),
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                        child: Text(
                          tr('languageselector_dili_deyisdikden_sonra_tetbiq__ad3607', 'Dili dəyişdikdən sonra tətbiq yenilənəcək. / The app will reload after changing language.'),
                          style: AV4.text(12, color: AV4.soft2(context), height: 1.55),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// v4 colours under the old shadcn token names (light: the v4 hexes; dark: the dark theme tokens).
class _V4S {
  _V4S(this.c);
  final BuildContext c;
  Color get primary => c.a.coral;
  Color get primaryForeground => c.a.onCoral;
  Color get foreground => c.a.ink;
  Color get cardForeground => c.a.ink;
  Color get mutedForeground => AV4.soft2(c);
  Color get muted => AV4.fieldFill(c, inCard: true);
  Color get background => c.a.surface;
  Color get card => c.a.surface;
  Color get border => c.a.line;
  Color get input => c.a.line;
  Color get destructive => c.a.coralText;
  Color get destructiveForeground => c.a.onCoral;
  Color get accent => c.a.coralSoft;
  Color get secondary => c.a.coralSoft;
  Color get secondaryForeground => c.a.coralText;
  Color get partner => c.a.lavInk;
  Color get ring => c.a.coral;
  Color get popover => c.a.surface;
  Color get popoverForeground => c.a.ink;
  Color get accentForeground => c.a.coralText;
}
