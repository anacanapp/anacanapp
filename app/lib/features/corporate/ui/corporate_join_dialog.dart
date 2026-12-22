// Ported from: src/components/corporate/CorporateJoinDialog.tsx
//
// Profile › Şirkət proqramı: join the employer's programme with a company code or a verified work e-mail (6-digit
// code). A member sees the company and until when Premium is active instead of the form.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/cache.dart';
import '../../../core/i18n/i18n.dart' show currentLanguage;
import '../../../design/design.dart';
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../baby/locale_format.dart' show localeDate;
import '../../settings/ui/settings_ui.dart' show ShadButton, ShadButtonVariant, ShadDialogFrame, ShadInput, shadDescription, shadTitle, showShadDialog, toasts;
import '../data/corporate.dart';

/// `<CorporateJoinDialog open onClose />`: shows the dialog; completes when it closes.
Future<void> showCorporateJoinDialog(BuildContext context) =>
    showShadDialog<void>(context, builder: (_) => const CorporateJoinDialog());

/// "Premium is active until {date}." / "paused" line of a membership.
String corpMemberLine(CorpMembership member, [String? language]) {
  if (member.live == false) return corpText('member_paused', language);
  final ends = member.endsAt == null ? null : DateTime.tryParse(member.endsAt!);
  return corpFill(corpText('member_until', language), {'date': ends == null ? '' : localeDate(ends, language: language)});
}

class CorporateJoinDialog extends ConsumerStatefulWidget {
  const CorporateJoinDialog({super.key});

  @override
  ConsumerState<CorporateJoinDialog> createState() => _CorporateJoinDialogState();
}

enum _Tab { code, email }

class _CorporateJoinDialogState extends ConsumerState<CorporateJoinDialog> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _otp = TextEditingController();
  _Tab _tab = _Tab.code;
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _email.dispose();
    _otp.dispose();
    super.dispose();
  }

  void _finish(CorpResult result) {
    final language = currentLanguage();
    if (!result.ok) {
      setState(() => _error = corpErrorText(result, language));
      return;
    }
    if (result.sent) {
      setState(() => _sent = true);
      return;
    }
    clearPendingCorp(ref.read(localStoreProvider));
    toasts(context).success(corpJoinedText(result, language));
    refreshCorpPremium(ref.read(queryClientProvider));
    _code.clear();
    _email.clear();
    _otp.clear();
    Navigator.of(context).pop();
  }

  Future<void> _run(Map<String, Object?> body) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await corporateJoin(ref.read(corporateBackendProvider), {...body, 'language': currentLanguage()});
    if (!mounted) return;
    setState(() => _busy = false);
    _finish(result);
  }

  void _joinCode() {
    final value = normalizeCorpCode(_code.text);
    if (value == null) {
      setState(() => _error = corpText('err_code'));
      return;
    }
    unawaited(_run({'action': 'code', 'code': value}));
  }

  void _sendOtp() => unawaited(_run({'action': 'email_start', 'email': _email.text.trim()}));
  void _confirmOtp() => unawaited(_run({'action': 'email_confirm', 'email': _email.text.trim(), 'code': _otp.text}));

  void _clearError(String _) => setState(() => _error = null);

  Widget _errorLine(BuildContext context) => Semantics(
        liveRegion: true,
        child: Text(_error!, key: const ValueKey('corp-error'), style: AV4.text(14, color: context.a.coralText, height: 1.4)),
      );

  Widget _submit(String label, ValueKey<String> key, bool enabled, VoidCallback onPressed) => ShadButton(
        key: key,
        pill: true,
        expand: true,
        height: 48,
        onPressed: _busy || !enabled ? null : onPressed,
        child: Text(_busy ? corpText('loading') : label, style: const TextStyle(fontWeight: FontWeight.w700)),
      );

  Widget _tabs(BuildContext context) {
    final a = context.a;
    Widget tab(_Tab id, String label) {
      final selected = _tab == id;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: GestureDetector(
            key: ValueKey('corp-tab-${id.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              _tab = id;
              _error = null;
            }),
            child: Container(
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? a.surface : null,
                borderRadius: BorderRadius.circular(999),
                boxShadow: selected ? [v4Shadow(1, 3, const V4Auto(0x14000000))] : null,
              ),
              child: Text(label, style: AV4.text(14, weight: FontWeight.w600, color: selected ? a.ink : a.inkSoft, height: 1.2)),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(999)),
      child: Row(children: [tab(_Tab.code, corpText('tab_code')), const SizedBox(width: 4), tab(_Tab.email, corpText('tab_email'))]),
    );
  }

  List<Widget> _codeForm(BuildContext context) => [
        Semantics(
          label: corpText('tab_code'),
          textField: true,
          child: ShadInput(
            fieldKey: const ValueKey('corp-code-input'),
            controller: _code,
            autofocus: true,
            height: 48,
            radius: 12,
            placeholder: corpText('code_placeholder'),
            style: TextStyle(fontSize: 18, letterSpacing: 0.08 * phoneInputFontSize(context, 18), fontFamily: 'monospace', color: context.a.ink),
            inputFormatters: [
              TextInputFormatter.withFunction((oldValue, newValue) {
                final next = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
                final cut = next.length > 32 ? next.substring(0, 32) : next;
                return TextEditingValue(text: cut, selection: TextSelection.collapsed(offset: cut.length));
              }),
            ],
            onChanged: _clearError,
          ),
        ),
        if (_error != null) _errorLine(context),
        _submit(corpText('join'), const ValueKey('corp-join'), _code.text.isNotEmpty, _joinCode),
      ];

  List<Widget> _emailForm(BuildContext context) => [
        Semantics(
          label: corpText('tab_email'),
          textField: true,
          child: ShadInput(
            fieldKey: const ValueKey('corp-email-input'),
            controller: _email,
            height: 48,
            radius: 12,
            keyboardType: TextInputType.emailAddress,
            placeholder: corpText('email_placeholder'),
            inputFormatters: [LengthLimitingTextInputFormatter(254)],
            onChanged: _clearError,
          ),
        ),
        if (_error != null) _errorLine(context),
        _submit(corpText('send_code'), const ValueKey('corp-send'), _email.text.isNotEmpty, _sendOtp),
      ];

  List<Widget> _otpForm(BuildContext context) => [
        Text(corpFill(corpText('otp_sent'), {'email': _email.text.trim()}), style: shadDescription(context)),
        Semantics(
          label: corpText('otp_placeholder'),
          textField: true,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ShadInput(
              fieldKey: const ValueKey('corp-otp-input'),
              controller: _otp,
              height: 48,
              radius: 12,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              placeholder: corpText('otp_placeholder'),
              style: TextStyle(fontSize: 24, letterSpacing: 0.4 * phoneInputFontSize(context, 24), fontFamily: 'monospace', color: context.a.ink),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              onChanged: _clearError,
            ),
          ),
        ),
        if (_error != null) _errorLine(context),
        _submit(corpText('confirm'), const ValueKey('corp-confirm'), _otp.text.length == 6, _confirmOtp),
        ShadButton(
          key: const ValueKey('corp-change-email'),
          variant: ShadButtonVariant.ghost,
          onPressed: () => setState(() {
            _sent = false;
            _otp.clear();
            _error = null;
          }),
          child: Text(corpText('change_email'), style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final membership = ref.watch(corporateMembershipQuery).data;
    final member = membership != null && membership.isMember ? membership : null;
    return ShadDialogFrame(
      radius: 24,
      maxWidth: 384,
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(corpText('profile_title'), style: shadTitle(context))),
          const SizedBox(height: 6),
          Text(corpText('intro'), style: shadDescription(context)),
        ]),
        if (member != null)
          Container(
            key: const ValueKey('corp-member'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: AIcon(AIcons.building2, size: 20, color: a.coral)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(corpFill(corpText('member_title'), {'company': member.account ?? ''}),
                      style: AV4.text(14, weight: FontWeight.w700, color: a.ink, height: 1.4)),
                  Text(corpMemberLine(member, currentLanguage()), style: AV4.text(14, color: a.inkSoft, height: 1.4)),
                ]),
              ),
            ]),
          )
        else ...[
          _tabs(context),
          ...(_tab == _Tab.code
              ? _codeForm(context)
              : !_sent
                  ? _emailForm(context)
                  : _otpForm(context)),
        ],
      ],
    );
  }
}
