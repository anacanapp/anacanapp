// Ported from: src/components/supermama/RequestForm.tsx
//
// One-tap request: name and phone come from the profile, the person only confirms the consent. The pregnancy week or
// baby age is a separate opt-in (health data) and is not sent unless ticked.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart' show authUserProvider;
import '../../../design/design.dart';
import '../../../domain/js_compat.dart' show DomainClock;
import '../../../state/user_store.dart';
import '../../settings/ui/settings_ui.dart' show ShadSelect, px;
import '../data/api.dart';
import '../data/stage.dart';
import '../supermama_providers.dart';
import 'hub.dart' show smProfilePhone;
import 'sm_ui.dart';
import 'supermama_tool.dart';

/// The request the form sends (`submit()`), or null while it may not be sent (no consent, name or phone).
SmRequestInput? smRequestFrom({
  required bool consent,
  required String name,
  required String phone,
  required String service,
  required String contactPref,
  required String preferredTime,
  required String message,
  required bool shareStage,
  required String? note,
}) {
  if (!consent || name.trim().isEmpty || phone.trim().isEmpty) return null;
  final share = shareStage && note != null;
  return SmRequestInput(
    name: name.trim(),
    phone: phone.trim(),
    serviceId: service.isEmpty ? null : service,
    contactPref: contactPref,
    preferredTime: preferredTime,
    message: message.trim().isEmpty ? null : message.trim(),
    stageNote: share ? note : null,
    shareStage: share,
  );
}

class SupermamaRequestForm extends ConsumerStatefulWidget {
  const SupermamaRequestForm({super.key, this.serviceId, required this.onDone});
  final String? serviceId;
  final VoidCallback onDone;
  @override
  ConsumerState<SupermamaRequestForm> createState() => _SupermamaRequestFormState();
}

class _SupermamaRequestFormState extends ConsumerState<SupermamaRequestForm> {
  late String _service = widget.serviceId ?? '';
  late final TextEditingController _name = TextEditingController(text: ref.read(userStoreProvider).name ?? '');
  late final TextEditingController _phone = TextEditingController(text: smProfilePhone(ref.read(authUserProvider)?.phone));
  final TextEditingController _message = TextEditingController();
  String _pref = 'call';
  String _time = 'any';
  bool _shareStage = false;
  bool _consent = false;
  bool _busy = false;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit(SmRequestInput input, SmText t) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(supermamaApiProvider).request(input);
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = t.error(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    if (_sent) {
      return SmCard(
        key: const ValueKey('sm-request-sent'),
        padding: const EdgeInsets.all(28),
        child: SmCol(cross: CrossAxisAlignment.center, children: [
          AIcon(AIcons.circleCheck, size: 40, color: a.greenInk),
          Text(t('sent_title'), textAlign: TextAlign.center, style: px(17, weight: FontWeight.w700, color: a.ink, height: 1.3)),
          Text(t('sent_text'), textAlign: TextAlign.center, style: px(12.5, color: a.inkSoft, height: 1.45)),
          SmButton(label: t('close'), soft: true, onTap: widget.onDone),
        ]),
      );
    }
    final store = ref.watch(userStoreProvider);
    final note = stageNote(
      lifeStage: store.lifeStage,
      dueDate: store.dueDate,
      babyBirthDate: store.babyBirthDate,
      now: DomainClock.now(),
      stageWeek: t('stage_week'),
      stageBaby: t('stage_baby'),
    );
    final input = smRequestFrom(
      consent: _consent,
      name: _name.text,
      phone: _phone.text,
      service: _service,
      contactPref: _pref,
      preferredTime: _time,
      message: _message.text,
      shareStage: _shareStage,
      note: note,
    );
    final services = sm.catalog.services;
    final times = [('any', t('time_any')), ('morning', t('time_morning')), ('afternoon', t('time_afternoon')), ('evening', t('time_evening'))];
    void changed(String _) => setState(() {});
    return SmWrap(children: [
      SmCard(
        child: SmCol(gap: 12, children: [
          SmSmall(t('request_sub')),
          if (services.isNotEmpty)
            SmField(
              label: t('services'),
              child: ShadSelect<String>(
                fieldKey: const ValueKey('sm-request-service'),
                value: _service,
                options: [('', Text(t('service_any'))), for (final s in services) (s.id, Text(s.title))],
                onChanged: (v) => setState(() => _service = v),
              ),
            ),
          SmField(label: t('name'), child: SmInput(fieldKey: const ValueKey('sm-request-name'), controller: _name, maxLength: 80, onChanged: changed)),
          SmField(
            label: t('phone'),
            child: SmInput(
              fieldKey: const ValueKey('sm-request-phone'),
              controller: _phone,
              maxLength: 24,
              keyboardType: TextInputType.phone,
              placeholder: t('phone_hint'),
              onChanged: changed,
            ),
          ),
          SmField(
            label: t('contact_pref'),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              SmChip(label: t('pref_call'), on: _pref == 'call', onTap: () => setState(() => _pref = 'call')),
              SmChip(label: t('pref_whatsapp'), on: _pref == 'whatsapp', onTap: () => setState(() => _pref = 'whatsapp')),
            ]),
          ),
          SmField(
            label: t('preferred_time'),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (key, label) in times) SmChip(label: label, on: _time == key, onTap: () => setState(() => _time = key)),
            ]),
          ),
          SmField(label: t('message'), child: SmInput(controller: _message, maxLength: 1000, minLines: 4, onChanged: changed)),
          if (note != null)
            SmCheck(boxKey: const ValueKey('sm-request-stage'), value: _shareStage, onChanged: (v) => setState(() => _shareStage = v), label: t('share_stage', {'note': note})),
          SmCheck(boxKey: const ValueKey('sm-request-consent'), value: _consent, onChanged: (v) => setState(() => _consent = v), label: t('consent_contact')),
          if (_error != null) SmMessage(_error!, ok: false),
          SmButton(
            key: const ValueKey('sm-request-send'),
            label: _busy ? t('sending') : t('send'),
            block: true,
            onTap: _busy || input == null ? null : () => unawaited(_submit(input, t)),
          ),
        ]),
      ),
      SmNote(t('disclaimer')),
    ]);
  }
}
