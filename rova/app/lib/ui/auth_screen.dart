import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/auth.dart';
import '../data/repo.dart';
import '../theme.dart';
import 'widgets.dart';

enum _Step { signIn, signUp, confirm, forgot, reset }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  var step = _Step.signIn;
  final email = TextEditingController();
  final password = TextEditingController();
  final code = TextEditingController();
  bool busy = false;
  bool hide = true;
  String? error;
  String? info;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      await f();
    } on AuthError catch (e) {
      if (e.code == 'UserNotConfirmedException') step = _Step.confirm;
      error = e.message;
    } catch (_) {
      error = 'İnternet bağlantısını yoxlayın.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  CognitoAuth get auth => context.read<AppState>().auth;
  String get mail => email.text.trim().toLowerCase();

  Future<void> _submit() => _run(() async {
        final s = context.read<AppState>();
        switch (step) {
          case _Step.signIn:
            await auth.signIn(mail, password.text);
            await s.onSignedIn();
          case _Step.signUp:
            await auth.signUp(mail, password.text);
            step = _Step.confirm;
            info = '$mail ünvanına təsdiq kodu göndərdik.';
          case _Step.confirm:
            await auth.confirm(mail, code.text.trim());
            await auth.signIn(mail, password.text);
            await s.onSignedIn();
          case _Step.forgot:
            await auth.forgotPassword(mail);
            step = _Step.reset;
            info = 'Kodu e-poçtunuza göndərdik. Kodu və yeni şifrəni yazın.';
          case _Step.reset:
            await auth.resetPassword(mail, code.text.trim(), password.text);
            step = _Step.signIn;
            info = 'Şifrə yeniləndi. İndi daxil olun.';
        }
      });

  @override
  Widget build(BuildContext context) {
    final cloud = Config.cloudConfigured;
    final title = switch (step) {
      _Step.signIn => 'Daxil olun',
      _Step.signUp => 'Hesab yaradın',
      _Step.confirm => 'E-poçtu təsdiqləyin',
      _Step.forgot => 'Şifrəni bərpa edin',
      _Step.reset => 'Yeni şifrə',
    };
    final button = switch (step) {
      _Step.signIn => 'Daxil ol',
      _Step.signUp => 'Hesab yarat',
      _Step.confirm => 'Təsdiqlə',
      _Step.forgot => 'Kod göndər',
      _Step.reset => 'Şifrəni yenilə',
    };
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: RC.gradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .8), shape: BoxShape.circle),
                      child: const Center(child: RovaMark(size: 34)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('Rova', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -.8)),
                  const SizedBox(height: 6),
                  const Text(
                    'İşiniz, ailəniz və vaxtınız üçün şəxsi katibə',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: RC.muted, fontSize: 15),
                  ),
                  const SizedBox(height: 28),
                  if (cloud)
                    RCard(
                      padding: const EdgeInsets.all(20),
                      child: AutofillGroup(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 16),
                          TextField(
                            controller: email,
                            enabled: step != _Step.confirm && step != _Step.reset,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            autocorrect: false,
                            decoration: const InputDecoration(hintText: 'E-poçt'),
                          ),
                          if (step == _Step.confirm || step == _Step.reset) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: code,
                              keyboardType: TextInputType.number,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              decoration: const InputDecoration(hintText: 'Təsdiq kodu'),
                            ),
                          ],
                          if (step != _Step.forgot && step != _Step.confirm) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: password,
                              obscureText: hide,
                              autofillHints: [step == _Step.signIn ? AutofillHints.password : AutofillHints.newPassword],
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                hintText: step == _Step.reset ? 'Yeni şifrə' : 'Şifrə',
                                helperText: step == _Step.signIn ? null : 'Ən azı 8 simvol, hərf və rəqəm',
                                suffixIcon: IconButton(
                                  tooltip: hide ? 'Göstər' : 'Gizlət',
                                  icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                  onPressed: () => setState(() => hide = !hide),
                                ),
                              ),
                            ),
                          ],
                          if (error != null) ...[
                            const SizedBox(height: 12),
                            Text(error!, style: const TextStyle(color: RC.danger)),
                          ],
                          if (info != null) ...[
                            const SizedBox(height: 12),
                            Text(info!, style: const TextStyle(color: RC.ok)),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: busy ? null : _submit,
                            child: busy
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(button),
                          ),
                          const SizedBox(height: 8),
                          if (step == _Step.signIn) ...[
                            TextButton(onPressed: () => setState(() => step = _Step.signUp), child: const Text('Hesabım yoxdur · yarat')),
                            TextButton(onPressed: () => setState(() => step = _Step.forgot), child: const Text('Şifrəni unutmuşam')),
                          ] else ...[
                            if (step == _Step.confirm)
                              TextButton(
                                onPressed: busy ? null : () => _run(() async {
                                      await auth.resendCode(mail);
                                      info = 'Yeni kod göndərildi.';
                                    }),
                                child: const Text('Kodu yenidən göndər'),
                              ),
                            TextButton(onPressed: () => setState(() => step = _Step.signIn), child: const Text('Geri · daxil ol')),
                          ],
                        ]),
                      ),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: .6)),
                    onPressed: busy ? null : () => context.read<AppState>().startLocal(),
                    child: Text(cloud ? 'Hesabsız sına (yalnız bu telefonda)' : 'Başla'),
                  ),
                  if (!cloud) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Bu versiyada server qoşulmayıb: məlumatlar yalnız bu telefonda saxlanır, AI söhbəti işləmir.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: RC.muted, fontSize: 13),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
