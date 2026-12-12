// Ported from: src/components/supermama/AskExpert.tsx
//
// Ask an expert. Answers are general guidance from the partner's team, never a diagnosis: the emergency line (103 /
// 112) is on top, the "talk to your doctor" disclaimer is under the form and under every answer.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show ShadSelect, px;
import '../supermama_providers.dart';
import 'hub.dart' show smDate;
import 'sm_ui.dart';
import 'supermama_tool.dart';

/// Whether a question may be sent: explicit consent and 10 characters at least.
bool smCanAsk({required bool consent, required String question, bool busy = false}) => !busy && consent && question.trim().length >= 10;

class SupermamaAskExpert extends ConsumerStatefulWidget {
  const SupermamaAskExpert({super.key});
  @override
  ConsumerState<SupermamaAskExpert> createState() => _SupermamaAskExpertState();
}

class _SupermamaAskExpertState extends ConsumerState<SupermamaAskExpert> {
  String _expert = '';
  final TextEditingController _question = TextEditingController();
  bool _consent = false;
  bool _busy = false;
  ({bool ok, String text})? _message;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _send(SmText t) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(supermamaApiProvider).ask(_expert.isEmpty ? null : _expert, _question.text.trim());
      if (!mounted) return;
      _question.clear();
      setState(() {
        _consent = false;
        _message = (ok: true, text: t('ask_sent'));
      });
      invalidateSupermama(ref, const ['supermama', 'questions']);
    } catch (e) {
      if (mounted) setState(() => _message = (ok: false, text: t.error(e)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final experts = sm.catalog.experts.where((e) => e.answersQuestions).toList();
    final questions = ref.watch(supermamaQuestionsQuery).data ?? const [];
    return SmWrap(children: [
      SmNote(t('emergency'), key: const ValueKey('sm-emergency'), icon: AIcons.triangleAlert),
      SmCard(
        child: SmCol(gap: 12, children: [
          SmSmall(t('ask_intro')),
          if (experts.isNotEmpty)
            ShadSelect<String>(
              value: _expert,
              options: [('', Text(t('expert_any'))), for (final e in experts) (e.id, Text(e.role.isNotEmpty ? '${e.name} · ${e.role}' : e.name))],
              onChanged: (v) => setState(() => _expert = v),
            ),
          SmInput(
            fieldKey: const ValueKey('sm-ask-question'),
            controller: _question,
            maxLength: 1500,
            minLines: 4,
            placeholder: t('question_placeholder'),
            onChanged: (_) => setState(() {}),
          ),
          SmCheck(boxKey: const ValueKey('sm-ask-consent'), value: _consent, onChanged: (v) => setState(() => _consent = v), label: t('consent_question')),
          if (_message != null) SmMessage(_message!.text, ok: _message!.ok),
          SmButton(
            key: const ValueKey('sm-ask-send'),
            label: t('ask_send'),
            block: true,
            onTap: smCanAsk(consent: _consent, question: _question.text, busy: _busy) ? () => unawaited(_send(t)) : null,
          ),
        ]),
      ),
      SmNote(t('disclaimer'), key: const ValueKey('sm-disclaimer')),
      if (questions.isNotEmpty) ...[
        SmH2(t('my_questions')),
        for (final q in questions)
          SmCard(
            child: SmCol(children: [
              SmSmall(smDate(q.createdAt, 'd MMM', sm.language)),
              SmP(q.question),
              if (q.status == 'answered' && q.answer != null)
                Container(
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: a.coral, width: 3))),
                  child: SmCol(gap: 4, children: [
                    if (q.expert != null) SmSmall(t('answer_from', {'name': q.expert})),
                    Text(q.answer!, style: px(14, color: a.ink, height: 1.5)),
                    SmSmall(t('disclaimer')),
                  ]),
                )
              else
                SmSmall(q.status == 'declined' ? t('status_declined') : t('status_open')),
            ]),
          ),
      ],
    ]);
  }
}
