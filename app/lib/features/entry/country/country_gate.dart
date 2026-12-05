// Ported from: src/components/CountryGate.tsx
//
// Mandatory country choice for a profile without `country_code` (Apple/Google sign-ups, old accounts). Shown once;
// cannot be skipped.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../entry_services.dart';
import '../widgets/entry_widgets.dart';
import 'country_select.dart';

class CountryGate extends ConsumerStatefulWidget {
  const CountryGate({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  ConsumerState<CountryGate> createState() => _CountryGateState();
}

class _CountryGateState extends ConsumerState<CountryGate> {
  String? _selected;
  bool _saving = false;

  Future<void> _save() async {
    final userId = ref.read(authUserProvider)?.id;
    final selected = _selected;
    if (selected == null || userId == null) return;
    setState(() => _saving = true);
    final toasts = AToastHost.of(context);
    try {
      await ref.read(profileCountryWriterProvider)(userId, selected);
      ref.read(userStoreProvider.notifier).setCountryCode(selected);
      await ref.read(entryAuthActionsProvider).refreshProfile();
      widget.onDone();
    } catch (e) {
      String message;
      try {
        message = '${(e as dynamic).message}';
      } catch (_) {
        message = '$e';
      }
      toasts.show(title: tr('countrygate_error', 'Xəta baş verdi'), description: message, destructive: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final disabled = _selected == null || _saving;
    return EntryPage(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: EntryIconTile(icon: AIcons.earth, tint: a.surface, ink: a.coralText, size: 72, iconSize: 32, radius: 26, shadow: a.cardShadow),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    header: true,
                    child: Text(tr('countrygate_title', 'Hansı ölkədə yaşayırsınız?'),
                        textAlign: TextAlign.center,
                        style: AV4.text(22, weight: FontWeight.w600, ls: -0.01, height: 1.25, color: a.onBg)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Text(
                    tr('countrygate_subtitle',
                        'Ölkənizə uyğun məzmun, peyvənd təqvimi və community üçün bu məlumat lazımdır. Yalnız bir dəfə soruşulur.'),
                    textAlign: TextAlign.center,
                    style: AV4.text(14, height: 1.5, color: a.onBgSoft),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: CountrySelect(value: _selected, onChanged: (c) => setState(() => _selected = c)),
                ),
                EntryPrimaryButton(
                  gestureKey: const ValueKey('country-gate-save'),
                  onTap: disabled ? null : _save,
                  enabled: !disabled,
                  dimmed: disabled,
                  animate: false,
                  child: _saving
                      ? const EntryLoader(size: 18, color: Color(0xFFFFFFFF))
                      : Text(tr('countrygate_save', 'Davam et')),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
