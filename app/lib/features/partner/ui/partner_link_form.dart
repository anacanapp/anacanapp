// Ported from: src/components/partner/v2/PartnerLinkForm.tsx
//
// In-app pairing for a partner account that is not linked (or was unlinked).
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/i18n/tr.dart' show trInline;
import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show toasts;
import '../partner_copy.dart';
import 'partner_ui.dart';

/// `useAuth().linkPartner(code)`.
final partnerLinkActionProvider =
    Provider<Future<AuthResult<void>> Function(String code)>((ref) => (code) => ref.read(authControllerProvider.notifier).linkPartner(code));

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

class PartnerLinkForm extends ConsumerStatefulWidget {
  const PartnerLinkForm({super.key, this.onLinked});
  final VoidCallback? onLinked;

  @override
  ConsumerState<PartnerLinkForm> createState() => _PartnerLinkFormState();
}

class _PartnerLinkFormState extends ConsumerState<PartnerLinkForm> {
  final TextEditingController _code = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _code.text.trim().isEmpty) return;
    final toast = toasts(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(partnerLinkActionProvider)(_code.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.error != null) {
      setState(() => _error = getPartnerLinkErrorMessage(result.error));
      return;
    }
    toast.show(title: feature37Text('partner_linked_ok'));
    widget.onLinked?.call();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final disabled = _busy || _code.text.trim().isEmpty;
    // `.a-input` (13px) loses to keyboard.css on phones (16px); letter-spacing is 0.06em of the used size.
    final inputSize = phoneInputFontSize(context, 13);
    final inputStyle = pText(inputSize, color: a.ink).copyWith(fontFamily: 'monospace', letterSpacing: inputSize * 0.06);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 384),
      child: PartnerCard(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(feature37Text('partner_link_title'), style: AV4.text(17, weight: FontWeight.w600, color: a.ink, ls: -0.01)),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(feature37Text('partner_link_hint'), style: AV4.text(13, color: AV4.soft2(context), height: 1.45)),
          ),
          Material(
            type: MaterialType.transparency,
            // v4 field inside a white card: soft fill, 1px line (coral on focus), radius 24, height 52.
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: AV4.fieldFill(context, inCard: true),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _focus.hasFocus ? a.coral : a.line),
              ),
              child: TextField(
                key: const ValueKey('partner-link-code'),
                controller: _code,
                focusNode: _focus,
                maxLength: 32,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [_UpperCase()],
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _submit(),
                style: inputStyle,
                cursorColor: a.peach2,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  counterText: '',
                  hintText: trInline('PartnerLinkForm.tsx', 'ANACAN-XXXXXX'),
                  hintStyle: inputStyle.copyWith(color: AV4.placeholder(context)),
                ),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                // var(--a-coral-strong, #d93a40)
                child: Text(_error!, style: AV4.text(13, weight: FontWeight.w600, color: a.coralStrong)),
              ),
            ),
          const SizedBox(height: 14),
          PartnerTap(
            onTap: disabled ? null : _submit,
            scale: 1,
            child: Opacity(
              opacity: disabled ? 0.45 : 1,
              // v4 primary pill in a card: 52, #D93A40, white 15 w600.
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(26)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  // .a-btn-solid: white text on --a-peach-2
                  const AIcon(AIcons.link2, size: 17, color: Color(0xFFFFFFFF)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(feature37Text('partner_link_submit'),
                        style: AV4.text(15, weight: FontWeight.w600, color: const Color(0xFFFFFFFF))),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// `profileSlotsProvider.partnerLinkForm`.
Widget partnerLinkFormSlot(BuildContext context) => const PartnerLinkForm();
