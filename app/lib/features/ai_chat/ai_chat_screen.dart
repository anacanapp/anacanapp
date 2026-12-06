// Ported from: src/components/AIChatScreen.tsx, src/styles/anacan-design.css (.a-chat-header*, .a-chat-status-dot,
//              .a-chat-warn*, .a-chat-msg-row, .a-chat-avatar, .a-chat-bubble*, .a-chat-time, .a-chat-suggest-*,
//              .a-chat-input, .a-chat-send, .a-icon-btn)
//
// Anacan.AI (woman) / Ata AI (partner) chat: restored history or the welcome message, the streamed answer with
// Stop, photo questions, copy, suggested questions, the medical warning banner and the "jump to latest" button.
// The shell gives this tab the viewport height minus the nav clearance (`fillsViewport`).
import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/i18n/tr.dart';
import '../../core/offline/connectivity.dart' show onlineStatusProvider;
import '../../design/design.dart';
import '../../domain/dates/local_date.dart' show storedDateKey;
import '../../domain/health/emergency.dart' show fillEmergencyNumber;
import '../../shell/widgets/bottom_nav_capsule.dart' show kPbNav;
import '../../state/persisted_store.dart' show localStoreProvider;
import '../../state/user_store.dart';
import '../home/data/pregnancy_content.dart';
import '../legal/content/content_typography.dart' show ContentTypography, ContentVariant;
import '../legal/content/markdown_content.dart';
import '../legal/medical_disclaimer.dart' show emergencyNumberProvider;
import 'ai_chat_history.dart';
import 'ai_chat_inputs.dart';
import 'ai_chat_logic.dart';
import 'ai_chat_session.dart';
import 'ai_voice.dart';
import 'chat_media.dart';
import 'copy/ai_copy.dart';
import '../chat/platform/chat_audio.dart' show ChatAudioRecorder, getAudioErrorToast;
import '../settings/ui/settings_ui.dart' show ALoader;

const String kAiWarnDismissedKey = 'anacan_ai_warn_dismissed';
const int _maxImageBytes = 15 * 1024 * 1024;
const Color _white = Color(0xFFFFFFFF);

class AIChatScreen extends ConsumerStatefulWidget {
  const AIChatScreen({super.key, this.partner});

  /// Ata AI: the woman's context for the partner persona.
  final AiPartnerContext? partner;

  @override
  ConsumerState<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends ConsumerState<AIChatScreen> implements AiChatSessionUi {
  late final AiChatHistory _history;
  late final AiChatSession _session;
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();
  bool _pinned = true;
  bool _showJumpDown = false;
  bool _warnExpanded = false;
  late bool _warnVisible;
  AiPickedImage? _attached;
  String? _copiedId;
  Timer? _copiedTimer;

  // ── voice question ──
  _VoiceState _voice = _VoiceState.idle;
  ChatAudioRecorder? _recorder;
  DateTime? _voiceStart;
  Duration _voiceElapsed = Duration.zero;
  Timer? _voiceTicker;

  AiPartnerContext? get _partner => widget.partner;

  @override
  void initState() {
    super.initState();
    _warnVisible = ref.read(localStoreProvider).getItem(kAiWarnDismissedKey) == null;
    final userId = ref.read(authUserProvider)?.id;
    _history = AiChatHistory(ref.read(aiChatHistoryStoreProvider), userId: userId, chatType: _partner != null ? 'partner' : 'woman');
    _session = AiChatSession(
      AiChatSessionDeps(
        history: _history,
        consume: ref.read(aiChatConsumeProvider),
        accessToken: ref.read(aiChatAccessTokenProvider),
        backend: () => ref.read(aiChatBackendProvider),
        client: ref.read(aiChatHttpClientProvider),
        upload: ref.read(aiChatUploadProvider),
        buildBody: _buildBody,
        userId: userId,
        now: ref.read(aiChatClockProvider),
      ),
      this,
    )..addListener(_onSession);
    _input.addListener(() => setState(() {}));
    _focus.addListener(_onFocus);
    _scroll.addListener(_onScroll);
    final prompt = ref.read(aiChatPendingPromptProvider);
    if (prompt != null) {
      _input.text = prompt;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(aiChatPendingPromptProvider.notifier).take();
      });
    }
    unawaited(_history.load().then((_) {
      if (!mounted || userId == null) return;
      _session.initialize(_history.messages, _welcome());
      _scrollToBottomSoon();
    }));
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _voiceTicker?.cancel();
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) unawaited(recorder.release());
    _session
      ..removeListener(_onSession)
      ..dispose();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ── session UI ──
  @override
  void showPremium() {
    if (mounted) unawaited(ref.read(aiPremiumModalProvider)(context));
  }

  @override
  void toast({required String title, String? description, bool destructive = false}) {
    if (mounted) AToastHost.of(context).show(title: title, description: description, destructive: destructive);
  }

  @override
  void pinToBottom() {
    _pinned = true;
    if (_showJumpDown) setState(() => _showJumpDown = false);
    _scrollToBottomSoon();
  }

  @override
  void clearInput() => _input.clear();

  @override
  void clearAttachedImage() {
    if (mounted) setState(() => _attached = null);
  }

  void _onSession() {
    if (!mounted) return;
    setState(() {});
    // Streaming: while pinned, stay at the bottom on every update.
    if (_pinned) _scrollToBottomSoon();
  }

  void _scrollToBottomSoon({bool smooth = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (smooth) {
        unawaited(_scroll.animateTo(max, duration: const Duration(milliseconds: 300), curve: Curves.easeOut));
      } else {
        _scroll.jumpTo(max);
      }
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final pinned = p.maxScrollExtent - p.pixels < 90;
    _pinned = pinned;
    if (_showJumpDown == pinned) setState(() => _showJumpDown = !pinned);
  }

  void _onFocus() {
    if (!_focus.hasFocus) return;
    // Keyboard opened: stay at the bottom when pinned.
    Timer(const Duration(milliseconds: 250), () {
      if (mounted && _pinned) _scrollToBottomSoon();
    });
  }

  // ── data ──
  String _welcome() {
    final user = ref.read(userStoreProvider);
    final partner = _partner;
    final lifeStage = partner != null ? partner.lifeStage : user.lifeStage;
    final preg = lifeStage == 'bump' ? user.getPregnancyData() : null;
    String? fruit;
    if (preg != null) {
      final day = PregnancyDayNavigation.of(partner != null ? partner.lastPeriodDate : user.lastPeriodDate).actualCurrentDay;
      final dayContent = ref.read(pregnancyContentByDayQuery(day > 0 ? day : null)).data;
      fruit = getDynamicFruitData(ref.read(fruitImagesQuery).data ?? const [], day, preg.currentWeek, dayContent).fruit;
    }
    final multiples = ref.read(authProfileProvider)?.row['multiples_type'];
    return aiWelcomeMessage(
      name: user.name,
      partner: partner != null,
      lifeStage: lifeStage,
      language: user.language.isEmpty ? 'az' : user.language,
      isMultiple: multiples is String && multiples.isNotEmpty && multiples != 'single',
      currentWeek: preg?.currentWeek,
      fruit: fruit,
    );
  }

  Map<String, Object?> _buildBody(List<Map<String, String>> conversation, String? imageBase64) {
    final user = ref.read(userStoreProvider);
    final partner = _partner;
    final profile = ref.read(authProfileProvider)?.row;
    final multiples = profile?['multiples_type'];
    final babyCount = profile?['baby_count'];
    return buildDrAnacanBody(
      conversation: conversation,
      lifeStage: partner != null ? partner.lifeStage : user.lifeStage,
      pregnancyWeek: user.getPregnancyData()?.currentWeek,
      partner: partner,
      language: user.language,
      imageBase64: imageBase64,
      profile: AiProfileInput(
        name: user.name,
        dueDate: storedDateKey(user.dueDate),
        babyName: user.babyName,
        babyBirthDate: storedDateKey(user.babyBirthDate),
        lastPeriodDate: storedDateKey(user.lastPeriodDate),
        cycleLength: user.cycleLength,
        periodLength: user.periodLength,
        multiplesType: multiples is String ? multiples : null,
        babyCount: babyCount is num ? babyCount.toInt() : null,
      ),
      woman: partner != null ? const AiWomanContext() : ref.read(aiWomanContextProvider),
    );
  }

  // ── actions ──
  void _send([String? text]) => unawaited(_session.send(text ?? _input.text, image: _attached));

  Future<void> _clearChat() => _session.clear(_welcome());

  Future<void> _startVoice() async {
    if (_voice != _VoiceState.idle) return;
    final recorder = ref.read(aiVoiceRecorderProvider)();
    _recorder = recorder;
    setState(() => _voice = _VoiceState.opening);
    try {
      await recorder.open();
    } catch (e) {
      _recorder = null;
      unawaited(recorder.release());
      if (!mounted) return;
      setState(() => _voice = _VoiceState.idle);
      final t = getAudioErrorToast(e);
      toast(title: t.title ?? '', description: t.description, destructive: true);
      return;
    }
    if (!mounted || !identical(_recorder, recorder)) {
      unawaited(recorder.release());
      return;
    }
    try {
      await recorder.start();
    } catch (e) {
      _recorder = null;
      unawaited(recorder.release());
      if (!mounted) return;
      setState(() => _voice = _VoiceState.idle);
      final t = getAudioErrorToast(e, source: 'audio');
      toast(title: t.title ?? '', description: t.description, destructive: true);
      return;
    }
    if (!mounted) return;
    _focus.unfocus();
    _voiceStart = DateTime.now();
    _voiceElapsed = Duration.zero;
    _voiceTicker?.cancel();
    _voiceTicker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final start = _voiceStart;
      if (!mounted || start == null) return;
      final elapsed = DateTime.now().difference(start);
      if (elapsed >= kAiVoiceMaxDuration) {
        unawaited(_finishVoice());
      } else if (elapsed.inSeconds != _voiceElapsed.inSeconds) {
        setState(() => _voiceElapsed = elapsed);
      }
    });
    setState(() => _voice = _VoiceState.recording);
  }

  Future<void> _cancelVoice() async {
    _voiceTicker?.cancel();
    final recorder = _recorder;
    _recorder = null;
    _voiceStart = null;
    if (recorder != null) await recorder.release();
    if (mounted) setState(() => _voice = _VoiceState.idle);
  }

  Future<void> _finishVoice() async {
    final recorder = _recorder;
    final start = _voiceStart;
    if (_voice != _VoiceState.recording || recorder == null || start == null) return;
    _voiceTicker?.cancel();
    _recorder = null;
    _voiceStart = null;
    final duration = DateTime.now().difference(start);
    setState(() => _voice = _VoiceState.transcribing);
    try {
      final file = await recorder.stop();
      if (file == null || duration < kAiVoiceMinDuration) {
        if (mounted) setState(() => _voice = _VoiceState.idle);
        if (file != null) toast(title: trInline('AIChatScreen.dart', 'Səs çox qısadır. Düyməyə basıb sualınızı deyin.'));
        return;
      }
      final language = ref.read(userStoreProvider).language;
      final result = await ref.read(aiVoiceTranscriberProvider)(
        audio: file.bytes,
        mimeType: file.type,
        duration: duration > kAiVoiceMaxDuration ? kAiVoiceMaxDuration : duration,
        language: language,
      );
      if (!mounted) return;
      setState(() => _voice = _VoiceState.idle);
      switch (result) {
        case AiVoiceText(:final text) when text.isNotEmpty:
          _input.value = TextEditingValue(
            text: appendTranscript(_input.text, text),
            selection: TextSelection.collapsed(offset: appendTranscript(_input.text, text).length),
          );
          _focus.requestFocus();
        case AiVoiceText():
          toast(title: trInline('AIChatScreen.dart', 'Səs aydın eşidilmədi. Yenidən cəhd edin.'));
        case AiVoiceLimit():
          showPremium();
        case AiVoiceFailed():
          toast(title: trInline('AIChatScreen.dart', 'Səsi mətnə çevirmək alınmadı. Yenidən cəhd edin.'), destructive: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _voice = _VoiceState.idle);
      final t = getAudioErrorToast(e, source: 'audio');
      toast(title: t.title ?? '', description: t.description, destructive: true);
    } finally {
      unawaited(recorder.release());
    }
  }

  Future<void> _pickImage() async {
    final picked = await ref.read(aiImagePickerProvider)();
    if (picked == null || !mounted) return;
    if (!picked.mimeType.startsWith('image/')) return;
    if (picked.originalBytes > _maxImageBytes) {
      toast(title: tr('aichat_image_too_big', 'Şəkil çox böyükdür (max 15MB)'), destructive: true);
      return;
    }
    setState(() => _attached = picked);
  }

  Future<void> _copy(String id, String content) async {
    try {
      await Clipboard.setData(ClipboardData(text: content));
      if (!mounted) return;
      setState(() => _copiedId = id);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _copiedId = null);
      });
    } catch (_) {
      toast(title: tr('aichat_copy_failed', 'Kopyalanmadı'), destructive: true);
    }
  }

  void _dismissWarn() {
    setState(() => _warnVisible = false);
    ref.read(localStoreProvider).setItem(kAiWarnDismissedKey, '1');
  }

  @override
  Widget build(BuildContext context) {
    final partner = _partner;
    final user = ref.watch(userStoreProvider);
    final lifeStage = partner != null ? partner.lifeStage : user.lifeStage;
    final online = ref.watch(onlineStatusProvider);
    final emergency = ref.watch(emergencyNumberProvider);
    final womanContext = partner == null ? ref.watch(aiWomanContextProvider) : null;
    // Artboard header line "Atlas · 13 ay ...": the child whose age and logs the answers use (mommy).
    final child = lifeStage == 'mommy' ? womanContext?.selectedChild : null;
    final childAge = womanContext?.childAge?.displayText ?? '';
    final knows = child != null && child.name.trim().isNotEmpty && childAge.isNotEmpty
        ? '${child.name.trim()} · $childAge'
        : null;
    // Day content + fruit images for the welcome message (`usePregnancyContentByDay`, `useFruitImages`).
    if (lifeStage == 'bump') {
      final day = PregnancyDayNavigation.of(partner != null ? partner.lastPeriodDate : user.lastPeriodDate).actualCurrentDay;
      ref.watch(pregnancyContentByDayQuery(day > 0 ? day : null));
      ref.watch(fruitImagesQuery);
    }
    final dynamicQuestions = [
      for (final q in ref.watch(aiSuggestedQuestionsQuery((lifeStage ?? 'bump', partner != null ? 'partner' : 'mother'))).data ?? const <Map<String, dynamic>>[])
        if (q['question'] is String) q['question'] as String,
    ];
    final suggested = aiSuggestedQuestions(dynamicQuestions: dynamicQuestions, partner: partner, lifeStage: lifeStage);
    final cardBuilder = ref.watch(aiAnswerCardProvider);
    final messages = _session.messages;
    final loading = _session.isLoading;

    final media = MediaQuery.of(context);
    // The tab ends above the nav; the keyboard covers more than that.
    final keyboard = math.max(0.0, media.viewInsets.bottom - (kPbNav + media.padding.bottom));

    final rows = <Widget>[];
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      rows.add(_AiMessageRow(key: ValueKey(m.id), message: m, copied: _copiedId == m.id, onCopy: _copy));
      final answered = !m.isUser && !m.isStreaming && m.content.isNotEmpty && i > 0 && messages[i - 1].isUser;
      if (answered && cardBuilder != null) {
        final card = cardBuilder(context, question: messages[i - 1].content, partner: partner);
        if (card != null) rows.add(KeyedSubtree(key: ValueKey('${m.id}-card'), child: card));
      }
    }

    final greetingName = (user.name ?? '').trim();
    final list = ListView(
      key: const ValueKey('ai-chat-list'),
      controller: _scroll,
      // v4: the list runs under the header (132px from the top of the artboard = 85px inside the tab).
      padding: const EdgeInsets.fromLTRB(20, 85, 20, 16),
      children: [
        _Greeting(
          name: greetingName,
          warn: _warnVisible
              ? _WarnLine(
                  expanded: _warnExpanded,
                  text: _warnExpanded
                      ? fillEmergencyNumber(
                          tr('aichatscreen_medical_disclaimer_banner',
                              'Anacan.AI tibbi məsləhət, diaqnoz və ya müalicə əvəzi DEYİL. Verilən məlumatlar yalnız informasiya xarakterli olub yalnız təhsil məqsədi daşıyır. Hər hansı tibbi qərar verməzdən əvvəl mütləq həkiminizə və ya ixtisaslı tibb işçisinə müraciət edin. Təcili hallarda {emergency} nömrəsinə zəng edin.'),
                          emergency)
                      : tr('aichatscreen_warn_short', 'Tibbi məsləhət əvəzi deyil — ətraflı üçün toxunun'),
                  onToggle: () => setState(() => _warnExpanded = !_warnExpanded),
                  onDismiss: _dismissWarn,
                )
              : null,
        ),
        const SizedBox(height: 14),
        ...rows,
      ],
    );

    // Artboard: the suggestion chips stay above the composer during the conversation too (hidden while answering).
    final showSuggestions = !loading;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Column(children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(child: list),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _Header(partner: partner != null, online: online, knows: knows, onReset: () => unawaited(_clearChat())),
            ),
            if (_showJumpDown)
              PositionedDirectional(
                end: 18,
                bottom: 12,
                child: _JumpDown(
                  loading: loading,
                  onTap: () {
                    _pinned = true;
                    setState(() => _showJumpDown = false);
                    _scrollToBottomSoon(smooth: true);
                  },
                ),
              ),
          ]),
        ),
        if (showSuggestions) _Suggestions(questions: suggested, onTap: _send),
        _InputArea(
          controller: _input,
          focus: _focus,
          loading: loading,
          attached: _attached,
          onPick: () => unawaited(_pickImage()),
          onRemoveImage: clearAttachedImage,
          onSend: () => _send(),
          onStop: _session.stop,
          voice: _voice,
          voiceElapsed: _voiceElapsed,
          onVoiceStart: ref.watch(aiVoiceAvailableProvider) ? () => unawaited(_startVoice()) : null,
          onVoiceFinish: () => unawaited(_finishVoice()),
          onVoiceCancel: () => unawaited(_cancelVoice()),
        ),
      ]),
    );
  }
}

const String _sparkleSvg = '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/>';

/// v4 header: 46px coral-gradient avatar, title 18px w600, status line 12px soft, 46px white "new chat" button; it
/// floats over the list on `linear-gradient(180deg, #F9CFD0 70%, transparent)`.
class _Header extends StatelessWidget {
  const _Header({required this.partner, required this.online, required this.knows, required this.onReset});
  final bool partner;
  final bool online;

  /// "Atlas · 1 yaş 1 ay" (the child whose context the answers use); shown while online instead of the
  /// status dot line.
  final String? knows;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final disclaimer = tr('aichatscreen_hekim_mesleheti_evezi_deyil_a1808c', '⚕️ Həkim məsləhəti əvəzi deyil').replaceFirst('⚕️ ', '');
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 11, 20, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [V4Auto(0xFFF9CFD0), V4Auto(0xFFF9CFD0), V4Auto(0x00F9CFD0)],
          stops: [0, 0.7, 1],
        ),
      ),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [V4Auto(0xFFFF8D89), V4.primary]),
            shape: BoxShape.circle,
            boxShadow: [v4Shadow(6, 16, const V4Auto(0x4DD93A40))],
          ),
          child: const Center(child: V4Svg(_sparkleSvg, size: 22, color: V4.onPrimary, strokeWidth: 1.8)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              header: true,
              child: Text(
                partner ? aiFeature37Text('pm_ata_ai') : tr('bottomnav_anacan_ai', 'Anacan.AI'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V4.t(18, weight: FontWeight.w600, height: 1.3),
              ),
            ),
            const SizedBox(height: 2),
            if (online && knows != null)
              Text(knows!, key: const ValueKey('ai-knows'), maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, color: V4.soft, height: 1.3))
            else
            Row(children: [
              Container(
                key: const ValueKey('ai-status-dot'),
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: online ? V4.green2 : V4.faint, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '${online ? tr('untranslated_onlayn_xfaffi', 'Onlayn') : tr('aichat_status_offline', 'Oflayn')} · $disclaimer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V4.t(12, color: V4.soft, height: 1.3),
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(width: 12),
        V4RoundButton(
          key: const ValueKey('ai-reset'),
          semanticLabel: trInline('AIChatScreen.dart', 'Yeni söhbət'),
          onTap: onReset,
          child: const V4Svg('<path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>', size: 20, strokeWidth: 1.8),
        ),
      ]),
    );
  }
}

/// The greeting card (`radius 28, linear-gradient(150deg, #FFFFFF, #FFE3E4), padding 18, gap 6`) with the
/// medical-disclaimer line under it.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.name, required this.warn});
  final String name;
  final Widget? warn;

  @override
  Widget build(BuildContext context) {
    final hello = name.isEmpty ? trInline('AIChatScreen.dart', 'Salam.') : trInline('AIChatScreen.dart', 'Salam, {name}.').replaceAll('{name}', name);
    return Container(
      key: const ValueKey('ai-greeting'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: V4.linear(150, const [V4.surface, V4Auto(0xFFFFE3E4)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '$hello\n'),
            TextSpan(text: trInline('AIChatScreen.dart', 'Bu gün nə ilə kömək edim?'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          style: V4.t(22, ls: -0.01, height: 1.2),
        ),
        if (warn != null) ...[const SizedBox(height: 6), warn!],
      ]),
    );
  }
}

/// The medical warning (tap: expand / collapse; x: dismiss for good), 12px soft like the design's note line.
class _WarnLine extends StatelessWidget {
  const _WarnLine({required this.expanded, required this.text, required this.onToggle, required this.onDismiss});
  final bool expanded;
  final String text;
  final VoidCallback onToggle;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey('ai-warn'),
      button: true,
      expanded: expanded,
      child: GestureDetector(
        key: const ValueKey('ai-warn-toggle'),
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(
              text,
              maxLines: expanded ? null : 2,
              overflow: expanded ? null : TextOverflow.ellipsis,
              style: V4.t(12, color: V4.soft, height: 1.45),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AIcon(expanded ? AIcons.chevronUp : AIcons.chevronDown, size: 13, strokeWidth: 2.2, color: V4.soft),
              const SizedBox(width: 6),
              Semantics(
                button: true,
                label: tr('aichatscreen_warn_close', 'Xəbərdarlığı bağla'),
                child: GestureDetector(
                  key: const ValueKey('ai-warn-close'),
                  onTap: onDismiss,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(color: Color(0x0F2A1A1F), shape: BoxShape.circle),
                    child: const Center(child: AIcon(AIcons.x, size: 10, strokeWidth: 2.4, color: V4.soft)),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// v4 chat typography: 14px / 1.5 paragraphs and list items.
/// Paragraphs are a blank line (21px) apart like the design's `white-space: pre-line` answer.
const ContentTypography _chatTypography = ContentTypography(h1: (20, 28), h2: (18, 26), h3: (16, 24), p: (14, 21), li: (14, 21), pMargin: 21);

/// Whether the last block of [md] is a plain paragraph (the one block the markdown pads below with `pMargin`).
bool markdownEndsWithParagraph(String md) {
  final lines = md.trimRight().split('\n');
  if (lines.isEmpty) return false;
  // The last block starts after the last blank line.
  var start = lines.length - 1;
  while (start > 0 && lines[start - 1].trim().isNotEmpty) {
    start--;
  }
  final first = lines[start].trimLeft();
  final last = lines.last.trimLeft();
  bool special(String l) =>
      RegExp(r'^([-*+]\s|\d+[.)]\s|>|\||#{1,6}\s|```|~~~|[-*_]{3,}\s*$)').hasMatch(l);
  if (special(first) || special(last)) return false;
  // An indented line under a list item is still the list.
  if (lines[start].startsWith('    ') || lines[start].startsWith('\t')) return false;
  return true;
}

/// Drops the trailing [trim] px of its child's height (the last paragraph's bottom margin of the markdown).
class _TrimBottom extends SingleChildRenderObjectWidget {
  const _TrimBottom({required this.trim, super.child});
  final double trim;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTrimBottom(trim);
  @override
  void updateRenderObject(BuildContext context, _RenderTrimBottom renderObject) => renderObject.trim = trim;
}

class _RenderTrimBottom extends RenderProxyBox {
  _RenderTrimBottom(this._trim);
  double _trim;
  set trim(double v) {
    if (v == _trim) return;
    _trim = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(Size(c.size.width, math.max(0, c.size.height - _trim)));
  }
}

/// `ChatMessageRow`: user `#D93A40` / white, AI white / ink; `max-width 290, radius 22 (6 at the tail),
/// padding 12 16, 14px / 1.5, 0 4px 14px rgba(196,38,46,.06)`.
class _AiMessageRow extends StatelessWidget {
  const _AiMessageRow({super.key, required this.message, required this.copied, required this.onCopy});
  final AiMessage message;
  final bool copied;
  final void Function(String id, String content) onCopy;

  @override
  Widget build(BuildContext context) {
    final user = message.isUser;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final align = user ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    if (message.isStreaming && message.content.isEmpty && !user) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Align(
          alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
          child: Semantics(label: tr('aichat_thinking', 'Düşünür...'), child: const _TypingDots()),
        ),
      );
    }
    final hasImage = message.previewBytes != null || (message.imageUrl != null && message.imageUrl!.isNotEmpty);
    final fg = user ? V4.onPrimary : V4.ink;
    final Widget body;
    if (!user && !message.isStreaming) {
      body = _TrimBottom(
        // Only a closing paragraph carries the bottom margin; a list, table, quote or code block ends flush, and
        // trimming it cut the last line in half.
        trim: markdownEndsWithParagraph(message.content) ? _chatTypography.pMargin : 0,
        child: MarkdownContent(content: message.content, variant: ContentVariant.chat, typography: _chatTypography, textColor: fg),
      );
    } else {
      body = Text.rich(TextSpan(children: [
        TextSpan(text: message.content),
        if (message.isStreaming && message.content.isNotEmpty) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Cursor()),
      ]));
    }
    const big = Radius.circular(22), tail = Radius.circular(6);
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: user ? V4.primary : V4.white,
        // The tail corner is physical in the CSS (bottom-right for the user, bottom-left for the AI).
        borderRadius: BorderRadius.only(topLeft: big, topRight: big, bottomLeft: user ? big : tail, bottomRight: user ? tail : big),
        boxShadow: [v4Shadow(4, 14, const V4Auto(0x0FC4262E))],
      ),
      child: DefaultTextStyle.merge(
        style: V4.t(14, color: fg, height: 1.5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (hasImage)
            Padding(
              padding: EdgeInsets.only(bottom: message.content.isNotEmpty ? 8 : 0),
              child: _BubbleImage(message: message),
            ),
          if (message.content.isNotEmpty || !hasImage) body,
        ]),
      ),
    );
    // Artboard bubbles carry no time row; the AI answer keeps only its small copy action.
    final time = message.isStreaming || user || message.content.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 4, left: 6, right: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ...[
                Semantics(
                  button: true,
                  label: tr('aichat_copy', 'Kopyala'),
                  child: GestureDetector(
                    key: ValueKey('ai-copy-${message.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onCopy(message.id, message.content),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: copied
                          ? Row(mainAxisSize: MainAxisSize.min, children: [
                              const AIcon(AIcons.check, size: 11, strokeWidth: 2.4, color: V4.greenInk),
                              const SizedBox(width: 3),
                              Text(tr('aichat_copied', 'Kopyalandı'), style: V4.t(10, color: V4.greenInk, weight: FontWeight.w600)),
                            ])
                          : const AIcon(AIcons.copy, size: 11, strokeWidth: 2.2, color: V4.faint),
                    ),
                  ),
                ),
              ],
            ]),
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: user ? MainAxisAlignment.end : MainAxisAlignment.start,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        children: [
          // Artboard: `max-width: 290px` of content + 16px padding each side for both bubbles.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 322),
              child: Column(crossAxisAlignment: align, mainAxisSize: MainAxisSize.min, children: [bubble, ?time]),
            ),
          ),
        ],
      ),
    );
  }
}

class _BubbleImage extends ConsumerWidget {
  const _BubbleImage({required this.message});
  final AiMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget? image;
    final bytes = message.previewBytes;
    if (bytes != null) {
      image = Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (message.imageUrl != null) {
      final src = ref.watch(chatMediaSrcProvider(message.imageUrl!)).value;
      if (src != null) image = CachedNetworkImage(imageUrl: src, fit: BoxFit.cover);
    }
    if (image == null) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220, maxHeight: 260),
      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: image),
    );
  }
}

/// `animate-pulse` (opacity 1 → .5 → 1, 2 s, cubic-bezier(.4, 0, .6, 1)) with a delay.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 2));
  Timer? _start;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!infiniteAnimationsAllowed(context)) {
      _start?.cancel();
      _c.stop();
      return;
    }
    if (_c.isAnimating || _start != null) return;
    _start = Timer(widget.delay, () {
      if (mounted) _c.repeat();
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final v = _c.value;
          final k = const Cubic(0.4, 0, 0.6, 1).transform(v < 0.5 ? v * 2 : (1 - v) * 2);
          return Opacity(opacity: 1 - 0.5 * k, child: child);
        },
        child: widget.child,
      );
}

/// Typing pill: `height 40, padding 0 16, radius 20, white`, dots 7px `#FF8D89, #E5727E, #D93A40` (gap 5).
class _TypingDots extends StatelessWidget {
  const _TypingDots();

  @override
  Widget build(BuildContext context) {
    const colors = [V4Auto(0xFFFF8D89), V4Auto(0xFFE5727E), V4.primary];
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          _Pulse(
            delay: Duration(milliseconds: i * 150),
            child: Container(width: 7, height: 7, decoration: BoxDecoration(color: colors[i], shape: BoxShape.circle)),
          ),
        ],
      ]),
    );
  }
}

class _Cursor extends StatelessWidget {
  const _Cursor();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 4),
        child: _Pulse(
          child: Container(width: 6, height: 14, decoration: BoxDecoration(color: V4.heart, borderRadius: BorderRadius.circular(2))),
        ),
      );
}

/// Suggested questions above the composer: `height 38, padding 0 14, radius 19, 1px #F3CDD1, white .92, 13px w500`.
class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.questions, required this.onTap});
  final List<String> questions;
  final void Function(String question) onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey('ai-suggestions'),
      container: true,
      label: tr('aichatscreen_meslehet_ucun_sual_secin_3c0236', 'Məsləhət üçün sual seçin:'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: ClipRect(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(children: [
              for (var i = 0; i < questions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                PressScale(
                  scale: 0.97,
                  onTap: () => onTap(questions[i]),
                  child: Semantics(
                    button: true,
                    child: Container(
                      key: ValueKey('ai-suggest-$i'),
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const V4Auto(0xEBFFFFFF),
                        border: Border.all(color: const V4Auto(0xFFF3CDD1)),
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Text(questions[i], maxLines: 1, style: V4.t(13, weight: FontWeight.w500, height: 1.2)),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _JumpDown extends StatelessWidget {
  const _JumpDown({required this.loading, required this.onTap});
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('aichat_jump_down', 'Ən son mesaja keç'),
      child: GestureDetector(
        key: const ValueKey('ai-jump-down'),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: V4.white, shape: BoxShape.circle, boxShadow: [v4Shadow(8, 24, const V4Auto(0x1F782837))]),
          child: const Center(child: V4Svg('<path d="M12 5v14M19 12l-7 7-7-7"/>', size: 18, color: V4.primary, strokeWidth: 2)),
        ),
      ),
    );
  }
}

/// Composer: `height 56, radius 28, white, padding 0 6 0 18, 0 8px 24px rgba(120,40,55,.12)`; 15px input; 44px
/// image button (`#F6EFEE`, the design's mic slot) and 44px `#D93A40` send / stop.
class _InputArea extends StatelessWidget {
  const _InputArea({
    required this.controller,
    required this.focus,
    required this.loading,
    required this.attached,
    required this.onPick,
    required this.onRemoveImage,
    required this.onSend,
    required this.onStop,
    this.voice = _VoiceState.idle,
    this.voiceElapsed = Duration.zero,
    this.onVoiceStart,
    this.onVoiceFinish,
    this.onVoiceCancel,
  });

  final _VoiceState voice;
  final Duration voiceElapsed;
  final VoidCallback? onVoiceStart;
  final VoidCallback? onVoiceFinish;
  final VoidCallback? onVoiceCancel;
  final TextEditingController controller;
  final FocusNode focus;
  final bool loading;
  final AiPickedImage? attached;
  final VoidCallback onPick;
  final VoidCallback onRemoveImage;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final canSend = controller.text.trim().isNotEmpty || attached != null;
    final image = attached;
    const fontSize = 15.0;
    // Empty composer: the coral button is the microphone (voice question); with text or an image it sends.
    final showMic = !loading && !canSend && onVoiceStart != null;
    final voiceBusy = voice != _VoiceState.idle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (image != null)
          Container(
            key: const ValueKey('ai-attached'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
            decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(20), boxShadow: V4.cardShadow),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(width: 42, height: 42, child: Image.memory(image.bytes, fit: BoxFit.cover, gaplessPlayback: true)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('aichat_image_attached', 'Şəkil qoşuldu — sualınızı yazın və göndərin'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: V4.t(12, color: V4.soft, height: 1.4),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: tr('aichat_image_remove', 'Şəkli sil'),
                child: GestureDetector(
                  key: const ValueKey('ai-attached-remove'),
                  onTap: onRemoveImage,
                  child: const Padding(padding: EdgeInsets.all(4), child: AIcon(AIcons.x, size: 15, strokeWidth: 2.2, color: V4.faint)),
                ),
              ),
            ]),
          ),
        // Taps on the input pill (attach, send, stop) keep the keyboard open; the app-wide KeyboardDismissScope
        // closes it for taps elsewhere.
        TextFieldTapRegion(
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 6, 6),
            decoration: BoxDecoration(
              color: V4.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [v4Shadow(8, 24, const V4Auto(0x1F782837))],
            ),
            child: voiceBusy
                ? _VoiceBar(state: voice, elapsed: voiceElapsed, onFinish: onVoiceFinish, onCancel: onVoiceCancel)
                : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Opacity(
                  opacity: loading ? 0.5 : 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44, maxHeight: 120),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Stack(children: [
                        if (controller.text.isEmpty)
                          IgnorePointer(
                            child: Text(trInline('AIChatScreen.dart', 'Sualınızı yazın…'),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(fontSize, color: V4.faint, height: 20 / fontSize)),
                          ),
                        Semantics(
                          textField: true,
                          label: tr('aichat_input_ph', 'Anacan.AI-yə sualınızı yazın...'),
                          child: EditableText(
                            key: const ValueKey('ai-input'),
                            controller: controller,
                            focusNode: focus,
                            readOnly: loading,
                            minLines: 1,
                            maxLines: 4,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => onSend(),
                            style: V4.t(fontSize, height: 20 / fontSize),
                            cursorColor: V4.primary,
                            backgroundCursorColor: V4.faint,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Semantics(
                button: true,
                enabled: !loading,
                label: tr('aichat_attach_image', 'Şəkil əlavə et'),
                child: GestureDetector(
                  key: const ValueKey('ai-attach'),
                  onTap: loading ? null : onPick,
                  child: Opacity(
                    opacity: loading ? 0.5 : 1,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: image != null ? V4.coralTint : const V4Auto(0xFFF6EFEE), shape: BoxShape.circle),
                      child: Center(
                        child: V4Svg(
                          '<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="9" cy="9" r="2"/><path d="M21 15l-3.1-3.1a2 2 0 0 0-2.8 0L6 21"/>',
                          size: 19,
                          color: image != null ? V4.primaryText : V4.soft3,
                          strokeWidth: 1.8,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (loading)
                _SendButton(
                  key: const ValueKey('ai-stop'),
                  label: tr('aichat_stop', 'Dayandır'),
                  enabled: true,
                  onTap: onStop,
                  child: Container(width: 12, height: 12, decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(3))),
                )
              else if (showMic)
                _SendButton(
                  key: const ValueKey('ai-mic'),
                  label: trInline('AIChatScreen.dart', 'Səslə soruş'),
                  enabled: true,
                  onTap: onVoiceStart!,
                  child: const V4Svg(_micSvg, size: 19, color: _white, strokeWidth: 1.8),
                )
              else
                _SendButton(
                  key: const ValueKey('ai-send'),
                  label: trInline('AIChatScreen.tsx', 'Send'),
                  enabled: canSend,
                  onTap: onSend,
                  child: const V4Svg('<path d="M12 19V5M5 12l7-7 7 7"/>', size: 19, color: _white, strokeWidth: 1.8),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// 44px `#D93A40` circle (`:active` scale .92); disabled only ignores taps (the design keeps the colour).
class _SendButton extends StatelessWidget {
  const _SendButton({super.key, required this.label, required this.enabled, required this.onTap, required this.child});
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressScale.css(
        scale: 0.92,
        enabled: enabled,
        onTap: enabled ? onTap : null,
        child: Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(color: V4.primary, shape: BoxShape.circle),
          child: Center(child: child),
        ),
      ),
    );
  }
}

enum _VoiceState { idle, opening, recording, transcribing }

const String _micSvg =
    '<rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 10v1a7 7 0 0 0 14 0v-1M12 18v4M8 22h8"/>';

/// The composer while a voice question is recorded / transcribed: cancel (x), pulsing dot + timer or
/// "converting" line, and the coral stop button (stops and converts to text).
class _VoiceBar extends StatelessWidget {
  const _VoiceBar({required this.state, required this.elapsed, required this.onFinish, required this.onCancel});
  final _VoiceState state;
  final Duration elapsed;
  final VoidCallback? onFinish;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final recording = state == _VoiceState.recording;
    final transcribing = state == _VoiceState.transcribing;
    return Row(key: const ValueKey('ai-voice-bar'), children: [
      Semantics(
        button: true,
        enabled: !transcribing,
        label: tr('consent_cancel', 'Ləğv et'),
        child: GestureDetector(
          key: const ValueKey('ai-voice-cancel'),
          behavior: HitTestBehavior.opaque,
          onTap: transcribing ? null : onCancel,
          child: Opacity(
            opacity: transcribing ? 0.4 : 1,
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: V4Auto(0xFFF6EFEE), shape: BoxShape.circle),
              child: const Center(child: AIcon(AIcons.x, size: 18, strokeWidth: 2, color: V4.soft3)),
            ),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Row(children: [
          if (recording) const _RecDot() else if (transcribing) const ALoader(size: 14, color: V4.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              transcribing
                  ? trInline('AIChatScreen.dart', 'Səs mətnə çevrilir…')
                  : recording
                      ? '${trInline('AIChatScreen.dart', 'Dinləyirəm…')}  ${formatVoiceElapsed(elapsed)}'
                      : trInline('AIChatScreen.dart', 'Dinləyirəm…'),
              key: const ValueKey('ai-voice-status'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V4.t(14, weight: FontWeight.w500, color: recording ? V4.ink : V4.soft, height: 1.3),
            ),
          ),
        ]),
      ),
      const SizedBox(width: 6),
      _SendButton(
        key: const ValueKey('ai-voice-stop'),
        label: trInline('AIChatScreen.dart', 'Dayandır və mətnə çevir'),
        enabled: recording,
        onTap: onFinish ?? () {},
        child: transcribing
            ? const ALoader(size: 16, color: _white)
            : Container(width: 12, height: 12, decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(3))),
      ),
    ]);
  }
}

/// A coral dot that pulses while recording.
class _RecDot extends StatefulWidget {
  const _RecDot();
  @override
  State<_RecDot> createState() => _RecDotState();
}

class _RecDotState extends State<_RecDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsDisabled(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating) {
      unawaited(_c.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
        child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: V4.primary, shape: BoxShape.circle)),
      );
}
