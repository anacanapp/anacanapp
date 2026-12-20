import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/voice.dart';
import '../theme.dart';
import 'widgets.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  String _before = '';

  static const suggestions = [
    'Bu gün nə var?',
    'Sabah 15:00-a görüş qoy',
    'Ay sonuna nə qədər pul lazımdır?',
    'Bizneslərin kassası ay sonu necə olacaq?',
    'Dayəyə sabahkı plan üçün mesaj yaz',
    'Bu həftə kimin ad günü var?',
  ];

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> _send([String? text]) async {
    final t = (text ?? input.text).trim();
    if (t.isEmpty) return;
    input.clear();
    _toEnd();
    await context.read<AppState>().sendChat(t);
    _toEnd();
  }

  Future<void> _mic() async {
    final v = context.read<Voice>();
    if (v.listening) {
      await v.stopListening();
      return;
    }
    _before = input.text.isEmpty ? '' : '${input.text} ';
    final ok = await v.listen(
      onText: (t) => setState(() => input.text = '$_before$t'),
      onDone: (t) {},
    );
    if (!ok && mounted) toast(context, 'Səsli yazma bu cihazda işləmir və ya icazə verilməyib.');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final voice = context.watch<Voice>();
    final log = s.chatLog;
    return Scaffold(
      backgroundColor: RC.sheet,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(gradient: RC.gradient, shape: BoxShape.circle),
                child: const Center(child: RovaMark(size: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Rova', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  Text(s.isCloud ? (s.chatBusy ? 'yazır…' : 'Onlayn') : 'Oflayn rejim', style: const TextStyle(color: RC.muted, fontSize: 13)),
                ]),
              ),
              if (log.isNotEmpty)
                IconButton(
                  tooltip: 'Söhbəti təmizlə',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: () async {
                    if (await confirm(context, 'Söhbət silinsin?', 'Yalnız bu telefondakı söhbət tarixçəsi silinir.', ok: 'Sil')) {
                      await s.clearChat();
                    }
                  },
                ),
            ]),
          ),
          Expanded(
            child: log.isEmpty
                ? ListView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 20), children: [
                    RCard(
                      gradient: LinearGradient(colors: [RC.tint(RC.atelyx, .25), RC.tint(RC.hugg, .25)]),
                      child: Text(
                        '${s.profile.address.isEmpty ? 'Salam' : 'Salam, ${s.profile.address}'}. Yazın və ya mikrofona danışın: görüş qoyum, xatırladım, mesaj qaralaması hazırlayım, xərcləri hesablayım.',
                        style: const TextStyle(fontSize: 15, height: 1.45),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [for (final q in suggestions) Pill(q, onTap: () => _send(q))]),
                  ])
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: log.length + (s.chatBusy ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == log.length) return const _Typing();
                      final m = log[i];
                      return _Bubble(message: m, index: i, voice: voice);
                    },
                  ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + 76 + MediaQuery.of(context).padding.bottom),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: voice.listening ? 'Dinləyirəm…' : 'Rova-ya yazın',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: RC.line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: RC.line)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CircleIconButton(
                icon: voice.listening ? Icons.stop_rounded : Icons.mic_none_rounded,
                tooltip: voice.listening ? 'Dayandır' : 'Danış',
                dark: voice.listening,
                onTap: _mic,
              ),
              const SizedBox(width: 6),
              CircleIconButton(icon: Icons.arrow_upward_rounded, tooltip: 'Göndər', dark: true, onTap: s.chatBusy ? () {} : _send),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.index, required this.voice});
  final ChatMessage message;
  final int index;
  final Voice voice;
  @override
  Widget build(BuildContext context) {
    final me = message.role == 'user';
    final key = 'chat-$index';
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .82),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          decoration: BoxDecoration(
            color: me ? RC.ink : (message.error ? RC.tint(RC.event, .35) : Colors.white),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(me ? 20 : 6),
              bottomRight: Radius.circular(me ? 6 : 20),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(message.text, style: TextStyle(color: me ? Colors.white : RC.ink, fontSize: 15, height: 1.4)),
            if (message.actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final a in message.actions)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    const Icon(Icons.check_circle, size: 15, color: RC.ok),
                    const SizedBox(width: 6),
                    Expanded(child: Text(a, style: const TextStyle(fontSize: 12.5, color: RC.muted))),
                  ]),
                ),
            ],
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(hm(message.at), style: TextStyle(fontSize: 11, color: me ? Colors.white54 : RC.muted)),
              if (!me && !message.error) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => voice.toggleSpeak(key, message.text),
                  child: Icon(voice.speakingKey == key ? Icons.stop_circle_outlined : Icons.volume_up_outlined, size: 16, color: RC.muted, semanticLabel: 'Səsləndir'),
                ),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 10),
            Text('Rova işləyir…', style: TextStyle(color: RC.muted)),
          ]),
        ),
      );
}
