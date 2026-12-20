import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config.dart';

class AuthError implements Exception {
  AuthError(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class Session {
  Session({required this.accessToken, required this.refreshToken, required this.expiresAt, required this.email});
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String email;

  Map<String, String> toJson() => {
        'access': accessToken,
        'refresh': refreshToken,
        'exp': expiresAt.toIso8601String(),
        'email': email,
      };
}

/// Talks to Amazon Cognito's public JSON API directly (no SDK, no client secret).
class CognitoAuth {
  CognitoAuth({http.Client? client}) : _http = client ?? http.Client();
  final http.Client _http;
  static const _storage = FlutterSecureStorage();
  static const _key = 'rova.session';
  Session? _session;

  Session? get session => _session;

  Future<Map<String, dynamic>> _call(String action, Map<String, dynamic> body) async {
    final res = await _http.post(
      Uri.parse('https://cognito-idp.${Config.cognitoRegion}.amazonaws.com/'),
      headers: {
        'Content-Type': 'application/x-amz-json-1.1',
        'X-Amz-Target': 'AWSCognitoIdentityProviderService.$action',
      },
      body: jsonEncode({'ClientId': Config.cognitoClientId, ...body}),
    );
    final data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      final type = (data['__type'] as String? ?? 'Error').split('#').last;
      throw AuthError(type, _message(type, data['message'] as String?));
    }
    return data;
  }

  static String _message(String type, String? raw) => switch (type) {
        'UserNotConfirmedException' => 'E-poçt hələ təsdiqlənməyib. Gələn kodu daxil edin.',
        'NotAuthorizedException' => 'E-poçt və ya şifrə yanlışdır.',
        'UserNotFoundException' => 'E-poçt və ya şifrə yanlışdır.',
        'UsernameExistsException' => 'Bu e-poçtla hesab artıq var. Daxil olun.',
        'CodeMismatchException' => 'Kod yanlışdır.',
        'ExpiredCodeException' => 'Kodun vaxtı keçib. Yenisini istəyin.',
        'InvalidPasswordException' => 'Şifrə ən azı 8 simvol olmalı, kiçik hərf və rəqəm daxil etməlidir.',
        'InvalidParameterException' => 'Məlumatları yoxlayın.',
        'LimitExceededException' || 'TooManyRequestsException' || 'TooManyFailedAttemptsException' =>
          'Çox cəhd oldu. Bir az sonra yenidən yoxlayın.',
        _ => raw ?? 'Xəta baş verdi.',
      };

  Future<Session?> restore() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _session = Session(
        accessToken: j['access'] as String,
        refreshToken: j['refresh'] as String,
        expiresAt: DateTime.parse(j['exp'] as String),
        email: j['email'] as String? ?? '',
      );
      return _session;
    } catch (_) {
      await _storage.delete(key: _key);
      return null;
    }
  }

  Future<void> signUp(String email, String password) => _call('SignUp', {
        'Username': email,
        'Password': password,
        'UserAttributes': [
          {'Name': 'email', 'Value': email},
        ],
      });

  Future<void> confirm(String email, String code) => _call('ConfirmSignUp', {'Username': email, 'ConfirmationCode': code});

  Future<void> resendCode(String email) => _call('ResendConfirmationCode', {'Username': email});

  Future<void> forgotPassword(String email) => _call('ForgotPassword', {'Username': email});

  Future<void> resetPassword(String email, String code, String password) =>
      _call('ConfirmForgotPassword', {'Username': email, 'ConfirmationCode': code, 'Password': password});

  Future<Session> signIn(String email, String password) async {
    final r = await _call('InitiateAuth', {
      'AuthFlow': 'USER_PASSWORD_AUTH',
      'AuthParameters': {'USERNAME': email, 'PASSWORD': password},
    });
    final a = r['AuthenticationResult'] as Map<String, dynamic>?;
    if (a == null) throw AuthError('Challenge', 'Bu giriş növü dəstəklənmir.');
    return _save(Session(
      accessToken: a['AccessToken'] as String,
      refreshToken: a['RefreshToken'] as String,
      expiresAt: DateTime.now().add(Duration(seconds: (a['ExpiresIn'] as num).toInt() - 60)),
      email: email,
    ));
  }

  /// A valid access token, refreshed when close to expiry.
  Future<String> accessToken() async {
    final s = _session;
    if (s == null) throw AuthError('NoSession', 'Daxil olun.');
    if (DateTime.now().isBefore(s.expiresAt)) return s.accessToken;
    final r = await _call('InitiateAuth', {
      'AuthFlow': 'REFRESH_TOKEN_AUTH',
      'AuthParameters': {'REFRESH_TOKEN': s.refreshToken},
    });
    final a = r['AuthenticationResult'] as Map<String, dynamic>;
    final next = await _save(Session(
      accessToken: a['AccessToken'] as String,
      refreshToken: (a['RefreshToken'] as String?) ?? s.refreshToken,
      expiresAt: DateTime.now().add(Duration(seconds: (a['ExpiresIn'] as num).toInt() - 60)),
      email: s.email,
    ));
    return next.accessToken;
  }

  Future<Session> _save(Session s) async {
    _session = s;
    await _storage.write(key: _key, value: jsonEncode(s.toJson()));
    return s;
  }

  Future<void> signOut() async {
    final s = _session;
    _session = null;
    await _storage.delete(key: _key);
    if (s != null) {
      try {
        await _call('RevokeToken', {'Token': s.refreshToken});
      } catch (_) {}
    }
  }
}
