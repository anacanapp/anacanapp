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
import '../data/purchase.dart' show formatAzn;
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
  bool _edit = false;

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
    final services = sm.catalog.services;
    final service = services.where((x) => x.id == _service).firstOrNull;
    if (_sent) {
      final pref = _pref == 'whatsapp' ? t('pref_whatsapp') : t('pref_call');
      return SmBox(
        key: const ValueKey('sm-request-sent'),
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
        child: SmCol(gap: 10, cross: CrossAxisAlignment.center, children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: a.green1, shape: BoxShape.circle),
            child: Center(child: AIcon(AIcons.check, size: 30, color: a.greenInk)),
          ),
          const SizedBox(height: 4),
          Text(t('sent_title'), textAlign: TextAlign.center, style: px(19, weight: FontWeight.w800, color: a.ink, height: 1.3)),
          Text(
            service == null ? t('sent_text') : t('sent_via', {'service': service.title, 'pref': pref}),
            textAlign: TextAlign.center,
            style: px(14, color: a.inkSoft, height: 1.45),
          ),
          const SizedBox(height: 6),
          SmBtn(label: t('close'), kind: SmBtnKind.ghost, onTap: widget.onDone),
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
    final times = [('any', t('time_any')), ('morning', t('time_morning')), ('afternoon', t('time_afternoon')), ('evening', t('time_evening'))];
    void changed(String _) => setState(() {});
    // Without a name or phone in the profile the fields start open.
    final edit = _edit || _name.text.trim().isEmpty || _phone.text.trim().isEmpty;
    final name = _name.text.trim();
    final price = service?.price;
    return SmWrap(children: [
      if (service != null) ...[
        SmPhoto(smImage(service.imageKey, service.imageUrl), height: 190, radius: 28),
        SmBox(
          small: true,
          child: SmCol(gap: 10, cross: CrossAxisAlignment.start, children: [
            if (service.body.isNotEmpty) Text(service.body, style: px(14.5, color: a.bodyText, height: 1.5)),
            SmPill(
              price != null && price > 0 ? t('service_price', {'price': formatAzn(price, t.language)}) : t('service_price_tbd'),
              bg: a.yellow1,
              fg: a.yellowInk,
            ),
          ]),
        ),
      ],
      SmSec(t('contact_me_title')),
      SmBox(
        child: SmCol(gap: 14, children: [
          if (service == null) SmSmall(t('request_sub')),
          if (widget.serviceId == null && services.isNotEmpty)
            SmField(
              label: t('services'),
              child: ShadSelect<String>(
                fieldKey: const ValueKey('sm-request-service'),
                value: _service,
                options: [('', Text(t('service_any'))), for (final s in services) (s.id, Text(s.title))],
                onChanged: (v) => setState(() => _service = v),
              ),
            ),
          if (!edit)
            Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: a.coralSoft, shape: BoxShape.circle),
                child: Center(child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: px(17, weight: FontWeight.w800, color: a.coralText))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: px(15, weight: FontWeight.w700, color: a.ink, height: 1.3)),
                  Text([_phone.text.trim(), ?note].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: px(13, color: a.inkSoft, height: 1.4)),
                ]),
              ),
              GestureDetector(
                key: const ValueKey('sm-request-edit'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _edit = true),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(t('edit'), style: px(14, weight: FontWeight.w600, color: a.coralText)),
                ),
              ),
            ])
          else ...[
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
          ],
          SmField(
            label: t('contact_pref'),
            child: Row(children: [
              Expanded(child: _PrefChip(label: t('pref_whatsapp'), icon: AIcons.messageCircle, on: _pref == 'whatsapp', onTap: () => setState(() => _pref = 'whatsapp'))),
              const SizedBox(width: 8),
              Expanded(child: _PrefChip(label: t('pref_call'), icon: AIcons.phone, on: _pref == 'call', onTap: () => setState(() => _pref = 'call'))),
            ]),
          ),
          if (edit) ...[
            SmField(
              label: t('preferred_time'),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (key, label) in times) SmChip(label: label, on: _time == key, onTap: () => setState(() => _time = key)),
              ]),
            ),
            SmField(label: t('message'), child: SmInput(controller: _message, maxLength: 1000, minLines: 3, onChanged: changed)),
          ],
          SmShieldNote(t('share_note')),
          if (note != null)
            SmCheck(boxKey: const ValueKey('sm-request-stage'), value: _shareStage, onChanged: (v) => setState(() => _shareStage = v), label: t('share_stage', {'note': note})),
          SmCheck(boxKey: const ValueKey('sm-request-consent'), value: _consent, onChanged: (v) => setState(() => _consent = v), label: t('consent_contact')),
          if (_error != null) SmMessage(_error!, ok: false),
          SmBtn(
            key: const ValueKey('sm-request-send'),
            label: _busy ? t('sending') : t('contact_me'),
            size: 60,
            block: true,
            onTap: _busy || input == null ? null : () => unawaited(_submit(input, t)),
          ),
        ]),
      ),
      SmNote(t('disclaimer')),
    ]);
  }
}

/// WhatsApp / call choice: a 44px pill with an icon, coral when chosen.
class _PrefChip extends StatelessWidget {
  const _PrefChip({required this.label, required this.icon, required this.on, required this.onTap});
  final String label;
  final AIconData icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final fg = on ? a.coralText : a.inkSoft;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: on ? a.pink1 : a.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? a.coral : a.lineStrong, width: on ? 1.5 : 1),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            AIcon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: px(14, weight: FontWeight.w600, color: fg))),
          ]),
        ),
      ),
    );
  }
}
