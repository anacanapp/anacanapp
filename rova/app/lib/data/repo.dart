import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'api.dart';
import 'auth.dart';
import 'models.dart';
import 'seed.dart';

enum AppMode { loading, signedOut, local, cloud }

class ChatMessage {
  ChatMessage({required this.role, required this.text, DateTime? at, this.actions = const [], this.error = false})
      : at = at ?? DateTime.now();
  final String role; // user | assistant
  final String text;
  final DateTime at;
  final List<String> actions;
  final bool error;

  Map<String, dynamic> toJson() => {'role': role, 'text': text, 'at': at.toIso8601String(), 'actions': actions, 'error': error};
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['role'] as String,
        text: j['text'] as String,
        at: DateTime.tryParse(j['at'] as String? ?? ''),
        actions: (j['actions'] as List? ?? []).cast<String>(),
        error: j['error'] == true,
      );
}

/// All app data, kept on the device and (in cloud mode) synced with the backend.
/// Writes apply locally first; when the network is down they wait in an outbox.
class AppState extends ChangeNotifier {
  AppState({CognitoAuth? auth}) : auth = auth ?? CognitoAuth() {
    api = Api(this.auth);
  }

  final CognitoAuth auth;
  late final Api api;
  SharedPreferences? _prefs;

  AppMode mode = AppMode.loading;
  Profile profile = Profile.fromJson(null);
  final Map<String, List<Item>> items = {for (final c in collections) c: <Item>[]};
  List<Map<String, dynamic>> _outbox = [];
  List<ChatMessage> chatLog = [];
  bool syncing = false;
  bool chatBusy = false;
  String? lastSyncError;
  DateTime? lastSync;

  /// Called after any data change (notifications are rescheduled from here).
  VoidCallback? onDataChanged;

  /// Called with inbox items that arrived since the last sync and are marked important.
  void Function(List<Item> items)? onImportantMessages;

  /// Connected Gmail / WhatsApp / Instagram, as GET /v1/integrations returns it.
  Map<String, dynamic>? integrations;
  bool integrationsLoading = false;

  String get email => auth.session?.email ?? '';
  bool get isCloud => mode == AppMode.cloud;
  int get pendingWrites => _outbox.length;

  List<Item> list(String col) => items[col]!;
  Item? find(String col, String? id) {
    if (id == null) return null;
    for (final it in items[col]!) {
      if (it['id'] == id) return it;
    }
    return null;
  }

  Item? business(String? id) => find('businesses', id);

  // ---------- persistence ----------

  static const _kMode = 'rova.mode';
  static const _kProfile = 'rova.profile';
  static const _kItems = 'rova.items.';
  static const _kOutbox = 'rova.outbox';
  static const _kChat = 'rova.chat';

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs!;
    final savedMode = p.getString(_kMode);
    profile = Profile.fromJson(_decodeMap(p.getString(_kProfile)));
    for (final c in collections) {
      final raw = p.getString('$_kItems$c');
      if (raw != null) items[c] = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    }
    _outbox = ((jsonDecode(p.getString(_kOutbox) ?? '[]')) as List).cast<Map<String, dynamic>>();
    chatLog = ((jsonDecode(p.getString(_kChat) ?? '[]')) as List)
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();

    if (savedMode == 'cloud' && Config.cloudConfigured && await auth.restore() != null) {
      mode = AppMode.cloud;
      notifyListeners();
      unawaited(sync().then((_) => loadIntegrations()));
    } else if (savedMode == 'local') {
      mode = AppMode.local;
    } else {
      mode = AppMode.signedOut;
    }
    notifyListeners();
    onDataChanged?.call();
  }

  Map<String, dynamic>? _decodeMap(String? raw) => raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;

  Future<void> _saveCol(String col) async => _prefs?.setString('$_kItems$col', jsonEncode(items[col]));
  Future<void> _saveProfile() async => _prefs?.setString(_kProfile, jsonEncode(profile.toJson()));
  Future<void> _saveOutbox() async => _prefs?.setString(_kOutbox, jsonEncode(_outbox));
  Future<void> _saveChat() async =>
      _prefs?.setString(_kChat, jsonEncode(chatLog.length > 80 ? chatLog.sublist(chatLog.length - 80) : chatLog));

  Future<void> _wipeLocal() async {
    final p = _prefs!;
    for (final k in p.getKeys().where((k) => k.startsWith('rova.')).toList()) {
      await p.remove(k);
    }
    profile = Profile.fromJson(null);
    for (final c in collections) {
      items[c] = [];
    }
    _outbox = [];
    chatLog = [];
  }

  // ---------- modes ----------

  Future<void> startLocal() async {
    await _wipeLocal();
    mode = AppMode.local;
    await _prefs!.setString(_kMode, 'local');
    notifyListeners();
  }

  Future<void> onSignedIn() async {
    await _wipeLocal();
    mode = AppMode.cloud;
    await _prefs!.setString(_kMode, 'cloud');
    notifyListeners();
    await sync();
    unawaited(loadIntegrations());
  }

  Future<void> signOut() async {
    if (isCloud) await auth.signOut();
    await _wipeLocal();
    mode = AppMode.signedOut;
    notifyListeners();
    onDataChanged?.call();
  }

  /// Deletes the account and all its data on the server (or on the device in local mode).
  Future<void> deleteAccount() async {
    if (isCloud) {
      await api.deleteAccount();
      await auth.signOut();
    }
    await _wipeLocal();
    mode = AppMode.signedOut;
    notifyListeners();
    onDataChanged?.call();
  }

  // ---------- sync ----------

  Future<void> sync() async {
    if (!isCloud || syncing) return;
    syncing = true;
    notifyListeners();
    try {
      await _flushOutbox();
      final r = await api.sync();
      final remoteProfile = Profile.fromJson(r['profile'] as Map<String, dynamic>?);
      if (!remoteProfile.onboarded && profile.onboarded) {
        profile = Profile.fromJson(await api.putProfile(profile.toJson()));
      } else {
        profile = remoteProfile;
      }
      final remote = r['items'] as Map<String, dynamic>;
      final known = {for (final i in items['inbox']!) i['id']};
      final firstSync = lastSync == null && known.isEmpty;
      for (final c in collections) {
        items[c] = ((remote[c] as List?) ?? []).cast<Map<String, dynamic>>();
        await _saveCol(c);
      }
      await _saveProfile();
      if (!firstSync) {
        final important = items['inbox']!
            .where((i) => !known.contains(i['id']) && i['priority'] == 'high' && i['status'] == 'new')
            .toList();
        if (important.isNotEmpty) onImportantMessages?.call(important);
      }
      lastSync = DateTime.now();
      lastSyncError = null;
    } on ApiError catch (e) {
      lastSyncError = e.offline ? 'İnternet yoxdur. Dəyişikliklər telefonda saxlanır.' : 'Sinxronlaşma alınmadı (${e.status}).';
    } on AuthError catch (e) {
      lastSyncError = e.message;
      if (e.code == 'NotAuthorizedException') {
        await signOut();
      }
    } finally {
      syncing = false;
      notifyListeners();
      onDataChanged?.call();
    }
  }

  Future<void> _flushOutbox() async {
    while (_outbox.isNotEmpty) {
      final op = _outbox.first;
      try {
        if (op['op'] == 'put') {
          await api.put(op['col'] as String, op['item'] as Map<String, dynamic>);
        } else if (op['op'] == 'delete') {
          await api.remove(op['col'] as String, op['id'] as String);
        } else if (op['op'] == 'profile') {
          await api.putProfile(op['profile'] as Map<String, dynamic>);
        }
      } on ApiError catch (e) {
        if (e.offline || e.status >= 500) rethrow;
        // 4xx: the server will never take this write; drop it so the queue moves.
        debugPrint('dropping rejected write ${op['op']} ${op['col']}: ${e.code}');
      }
      _outbox.removeAt(0);
      await _saveOutbox();
    }
  }

  Future<void> _push(Map<String, dynamic> op) async {
    if (!isCloud) return;
    _outbox.add(op);
    await _saveOutbox();
    try {
      await _flushOutbox();
      lastSyncError = null;
    } on ApiError catch (e) {
      lastSyncError = e.offline ? 'İnternet yoxdur. Dəyişikliklər telefonda saxlanır.' : 'Server cavab vermir.';
    } on AuthError catch (e) {
      lastSyncError = e.message;
    }
    notifyListeners();
  }

  // ---------- connected accounts ----------

  Future<void> loadIntegrations() async {
    if (!isCloud) return;
    integrationsLoading = true;
    notifyListeners();
    try {
      integrations = await api.integrations();
    } catch (_) {
      // offline, signed out or server error: keep the last known state; the screen offers a retry
    } finally {
      integrationsLoading = false;
      notifyListeners();
    }
  }

  List<Map<String, dynamic>> connected(String provider) =>
      (((integrations?[provider] as Map?)?['accounts'] as List?) ?? const []).cast<Map<String, dynamic>>();

  bool canSendVia(String channel) => switch (channel) {
        'email' => connected('google').any((a) => a['status'] != 'needs_reconnect'),
        'whatsapp' => connected('whatsapp').any((a) => a['status'] != 'needs_reconnect'),
        'instagram' => connected('instagram').isNotEmpty,
        _ => false,
      };

  /// Fetch new mail/messages on the server, then pull them in.
  Future<void> refreshMessages() async {
    if (!isCloud) return;
    try {
      await api.refreshMessages();
    } on ApiError catch (_) {
      return;
    }
    // Triage takes a few seconds per message.
    for (final wait in const [6, 20]) {
      await Future<void>.delayed(Duration(seconds: wait));
      await sync();
    }
  }

  /// Sends an approved draft through the server. Returns null on success, else the error code.
  Future<String?> sendApproval(Item a) async {
    try {
      await _flushOutbox(); // the draft (maybe edited) must be on the server first
      final r = await api.sendApproval(a['id'] as String);
      for (final (col, key) in const [('approvals', 'approval'), ('inbox', 'inbox')]) {
        final it = r[key];
        if (it is Map<String, dynamic>) {
          final l = items[col]!;
          final i = l.indexWhere((x) => x['id'] == it['id']);
          if (i >= 0) {
            l[i] = it;
          } else {
            l.add(it);
          }
          await _saveCol(col);
        }
      }
      notifyListeners();
      return null;
    } on ApiError catch (e) {
      return e.offline ? 'offline' : e.code;
    } on AuthError catch (e) {
      return e.code;
    }
  }

  // ---------- writes ----------

  Future<Item> upsert(String col, Item item) async {
    final next = {...item, 'id': item['id'] ?? newId(), 'updatedAt': DateTime.now().toIso8601String()};
    next.removeWhere((_, v) => v == null);
    final l = items[col]!;
    final i = l.indexWhere((x) => x['id'] == next['id']);
    if (i >= 0) {
      l[i] = next;
    } else {
      l.add(next);
    }
    await _saveCol(col);
    notifyListeners();
    onDataChanged?.call();
    unawaited(_push({'op': 'put', 'col': col, 'item': next}));
    return next;
  }

  Future<void> remove(String col, String id) async {
    items[col]!.removeWhere((x) => x['id'] == id);
    await _saveCol(col);
    notifyListeners();
    onDataChanged?.call();
    unawaited(_push({'op': 'delete', 'col': col, 'id': id}));
  }

  Future<void> saveProfile(Profile p) async {
    profile = p;
    await _saveProfile();
    notifyListeners();
    onDataChanged?.call();
    unawaited(_push({'op': 'profile', 'profile': p.toJson()}));
  }

  /// Fills the account with sample data (used from onboarding and settings).
  Future<void> loadSamples() async {
    final data = sampleData(DateTime.now(), list('businesses'), childName: profile.childName);
    for (final e in data.entries) {
      for (final it in e.value) {
        await upsert(e.key, it);
      }
    }
  }

  // ---------- chat ----------

  Future<void> sendChat(String text) async {
    final t = text.trim();
    if (t.isEmpty || chatBusy) return;
    chatLog.add(ChatMessage(role: 'user', text: t));
    chatBusy = true;
    notifyListeners();
    await _saveChat();
    try {
      if (!isCloud) {
        chatLog.add(ChatMessage(
          role: 'assistant',
          text: 'AI söhbəti üçün hesaba daxil olmaq lazımdır. Hazırda tətbiq yalnız bu telefonda işləyir: '
              'təqvim, tapşırıqlar, maliyyə və xatırlatmalar işləyir, mən isə cavab verə bilmirəm.',
          error: true,
        ));
        return;
      }
      final turns = chatLog
          .where((m) => !m.error)
          .map((m) => {'role': m.role, 'text': m.text})
          .toList();
      final history = turns.length > 20 ? turns.sublist(turns.length - 20) : turns;
      final r = await api.chat(history);
      final actions = ((r['actions'] as List?) ?? []).map((a) => (a as Map)['summary'].toString()).toList();
      chatLog.add(ChatMessage(role: 'assistant', text: (r['reply'] as String?) ?? '', actions: actions));
      final changed = ((r['changed'] as List?) ?? []).cast<String>();
      for (final c in changed.where(collections.contains)) {
        items[c] = await api.list(c);
        await _saveCol(c);
      }
      if (changed.isNotEmpty) onDataChanged?.call();
    } on ApiError catch (e) {
      final msg = switch (e.status) {
        0 => 'İnternet bağlantısı yoxdur. Bir az sonra yenidən yazın.',
        429 => 'Bu günlük sorğu limiti doldu. Sabah davam edək.',
        503 => 'AI hələ qoşulmayıb: serverdə Anthropic açarı qurulmalıdır.',
        _ => 'Cavab ala bilmədim (${e.status}). Yenidən cəhd edin.',
      };
      chatLog.add(ChatMessage(role: 'assistant', text: msg, error: true));
    } on AuthError catch (e) {
      chatLog.add(ChatMessage(role: 'assistant', text: e.message, error: true));
    } finally {
      chatBusy = false;
      await _saveChat();
      notifyListeners();
    }
  }

  Future<void> clearChat() async {
    chatLog = [];
    await _saveChat();
    notifyListeners();
  }
}
