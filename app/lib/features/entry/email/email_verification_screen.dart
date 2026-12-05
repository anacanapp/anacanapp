// Ported from: src/components/EmailVerificationScreen.tsx, src/data/email-verification/index.ts (ui copy,
//              own → en → az)
//
// New e-mail/password accounts confirm their e-mail with a 6-digit code before onboarding. The first code is sent
// automatically (once per app session), resend has a 60 s timer, the field accepts one-time-code autofill.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../data/email_verification_copy.g.dart';
import '../entry_services.dart';
import '../widgets/entry_widgets.dart';

/// `useEmailVerificationText(language).ui`.
Map<String, String> emailVerificationText(String language) =>
    kEmailVerificationCopy[language] ?? kEmailVerificationCopy['en'] ?? kEmailVerificationCopy['az']!;

/// sessionStorage `anacan_email_code_sent_v1:<userId>` (per app process).
final Set<String> emailCodeSentThisSession = <String>{};

class EmailVerificationScreen extends ConsumerStatefulWidget {
  const EmailVerificationScreen({super.key, required this.email, required this.onVerified});
  final String email;
  final VoidCallback onVerified;

  @override
  ConsumerState<EmailVerificationScreen> createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends ConsumerState<EmailVerificationScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  String? _busy; // 'send' | 'confirm'
  String? _error;
  String? _notice;
  int _wait = 0;
  bool _done = false;
  Timer? _tick;
  Timer? _verified;

  String get _language {
    final l = ref.read(userStoreProvider).language;
    return l.isEmpty ? 'az' : l;
  }

  @override
  void initState() {
    super.initState();
    final userId = ref.read(authUserProvider)?.id;
    if (userId != null) {
      if (!emailCodeSentThisSession.contains(userId)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _send());
      } else {
        _wait = 0;
      }
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _verified?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _startWait(int seconds) {
    _tick?.cancel();
    setState(() => _wait = seconds);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait -= 1);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    if (_busy != null || !mounted) return;
    setState(() {
      _busy = 'send';
      _error = null;
      _notice = null;
    });
    final result = await ref.read(emailVerificationApiProvider).send(_language);
    if (!mounted) return;
    setState(() => _busy = null);
    if (result.ok) {
      _startWait((result.retryIn ?? 60).toInt());
      setState(() => _notice = 'sent');
      final userId = ref.read(authUserProvider)?.id;
      if (userId != null) emailCodeSentThisSession.add(userId);
    } else {
      setState(() => _error = result.error ?? 'send_failed');
      if (result.retryIn != null && result.retryIn! > 0) _startWait(result.retryIn!.toInt());
    }
    _focus.requestFocus();
  }

  Future<void> _confirm([String? value]) async {
    final v = value ?? _code.text;
    if (_busy != null || v.length != 6) return;
    setState(() {
      _busy = 'confirm';
      _error = null;
    });
    final result = await ref.read(emailVerificationApiProvider).confirm(v, _language);
    if (!mounted) return;
    setState(() => _busy = null);
    if (result.ok) {
      setState(() => _done = true);
      _verified = Timer(const Duration(milliseconds: 900), widget.onVerified);
    } else {
      setState(() => _error = result.error ?? 'send_failed');
      if (result.error == 'wrong_code') _code.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(userStoreProvider.select((s) => s.language));
    final t = emailVerificationText(language.isEmpty ? 'az' : language);
    final a = context.a;
    final invalid = _error != null && _error != 'rate_limited';
    final parts = t['subtitle']!.split('{email}');
    final canConfirm = _busy == null && _code.text.length == 6;
    final canResend = _wait <= 0 && _busy == null;

    return EntryPage(
      child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      MotionIn(
                        offset: const Offset(0, 14),
                        child: ACard(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: EntryIconTile(
                                    icon: AIcons.mailCheck, tint: a.coralSoft, ink: a.coralText, size: 64, iconSize: 28),
                              ),
                            ),
                            Semantics(
                              header: true,
                              child: Text(_done ? t['verified']! : t['title']!,
                                  textAlign: TextAlign.center,
                                  style: AV4.text(22, weight: FontWeight.w600, ls: -0.01, color: a.ink, height: 1.25)),
                            ),
                            if (!_done) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 8, bottom: 4),
                                child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: parts.first),
                                    TextSpan(
                                        text: '\u2066${widget.email}\u2069', // <b dir="ltr">
                                        style: TextStyle(fontWeight: FontWeight.w700, color: a.ink)),
                                    if (parts.length > 1) TextSpan(text: parts[1]),
                                  ]),
                                  textAlign: TextAlign.center,
                                  style: AV4.text(14, color: a.bodyText, height: 1.5),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 18),
                                child: Text(t['why']!,
                                    textAlign: TextAlign.center, style: AV4.text(12.5, height: 1.45, color: AV4.soft2(context))),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                                  decoration: BoxDecoration(
                                    color: AV4.fieldFill(context, inCard: true),
                                    borderRadius: BorderRadius.circular(24),
                                    border: invalid ? Border.all(width: 1.5, color: a.coral) : Border.all(color: a.line),
                                  ),
                                  child: TextField(
                                    key: const ValueKey('email-code'),
                                    controller: _code,
                                    focusNode: _focus,
                                    autofocus: true,
                                    keyboardType: TextInputType.number,
                                    autofillHints: const [AutofillHints.oneTimeCode],
                                    textAlign: TextAlign.center,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                                    style: AV4.text(30, weight: FontWeight.w700, color: a.ink, height: 1.2).copyWith(letterSpacing: 12),
                                    cursorColor: a.coral,
                                    decoration: InputDecoration(
                                      isCollapsed: true,
                                      border: InputBorder.none,
                                      hintText: '••••••',
                                      hintStyle: AV4.text(30, weight: FontWeight.w700, color: AV4.placeholder(context), height: 1.2)
                                          .copyWith(letterSpacing: 12),
                                      semanticCounterText: t['code_label'],
                                    ),
                                    onChanged: (value) {
                                      setState(() => _error = null);
                                      if (value.length == 6) _confirm(value);
                                    },
                                  ),
                                ),
                              ),
                              Container(
                                constraints: const BoxConstraints(minHeight: 22),
                                margin: const EdgeInsets.only(top: 10, bottom: 6),
                                alignment: Alignment.center,
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _error != null ? (t[_error!] ?? t['send_failed']!) : _notice == 'sent' ? '${t['sent']} ✓' : '',
                                    textAlign: TextAlign.center,
                                    style: AV4.text(13, weight: FontWeight.w600, color: _error != null ? a.alertInk : a.greenInk),
                                  ),
                                ),
                              ),
                              EntryPrimaryButton(
                                gestureKey: const ValueKey('email-confirm'),
                                height: 52,
                                onTap: canConfirm ? () => _confirm() : null,
                                enabled: canConfirm,
                                dimmed: !canConfirm,
                                animate: false,
                                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  if (_busy == 'confirm') ...[
                                    const EntryLoader(size: 16, color: Color(0xFFFFFFFF)),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(' ${t['confirm']}'),
                                ]),
                              ),
                              GestureDetector(
                                key: const ValueKey('email-resend'),
                                behavior: HitTestBehavior.opaque,
                                onTap: canResend ? _send : null,
                                child: Container(
                                  margin: const EdgeInsets.only(top: 10),
                                  padding: const EdgeInsets.all(12),
                                  alignment: Alignment.center,
                                  child: _busy == 'send'
                                      ? EntryLoader(size: 15, color: a.coral)
                                      : Text(
                                          _wait > 0 ? t['resend_in']!.replaceFirst('{s}', '$_wait') : t['resend']!,
                                          textAlign: TextAlign.center,
                                          style: AV4.text(14,
                                              weight: FontWeight.w600, color: _wait > 0 ? AV4.placeholder(context) : a.coralText),
                                        ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(t['spam_hint']!,
                                    textAlign: TextAlign.center, style: AV4.text(12, height: 1.45, color: AV4.soft2(context))),
                              ),
                            ],
                          ]),
                        ),
                      ),
                      if (!_done)
                        GestureDetector(
                          key: const ValueKey('email-wrong'),
                          onTap: () => ref.read(entryAuthActionsProvider).signOut(),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Text(t['wrong_email']!,
                                textAlign: TextAlign.center,
                                style: AV4.text(13, weight: FontWeight.w600, color: a.onBgSoft, height: 1.5)
                                    .copyWith(decoration: TextDecoration.underline, decorationColor: a.onBgSoft)),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
    );
  }
}
