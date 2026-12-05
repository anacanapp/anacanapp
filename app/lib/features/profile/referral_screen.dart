// Ported from: src/components/ReferralScreen.tsx
//
// "Dostunu dəvət et": own code (copy / share), statistics trio, invited list with status chips, how-it-works
// steps, redeem box (only while the account has not redeemed a code), terms.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../settings/ui/settings_ui.dart';
import 'data/referral.dart';
import 'profile_interfaces.dart';
import 'profile_screen.dart' show DashedTopBorder, profileAvatarBuilderProvider;

class ReferralScreen extends ConsumerStatefulWidget {
  const ReferralScreen({super.key, required this.onBack});
  final VoidCallback onBack;
  @override
  ConsumerState<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends ConsumerState<ReferralScreen> {
  bool _copied = false;
  Timer? _copiedTimer;
  final TextEditingController _redeem = TextEditingController();

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _redeem.dispose();
    super.dispose();
  }

  Future<void> _copy(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      setState(() => _copied = true);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _copied = false);
      });
    } catch (_) {}
  }

  Future<void> _share(String code) async {
    final text = tr('ref_share_text_v3', 'Anacan — hamiləlik, analıq və tsikl bələdçisi! Qeydiyyatda dəvət kodumu daxil et: {code} 💛').replaceAll('{code}', code);
    await ref.read(shareServiceProvider).share(text: text);
  }

  Future<void> _handleRedeem() async {
    final c = _redeem.text.trim().toUpperCase();
    if (c.length < 4) return;
    final toast = toasts(context);
    try {
      final res = await ref.read(redeemReferralMutation.notifier).mutateAsync(c);
      if (res.success) {
        toast.show(
          title: tr('ref_redeem_success', 'Təbriklər! 🎉'),
          description: tr('ref_redeem_success_desc_v2', 'Dəvət kodu tətbiq olundu — dəvət edən dostunuz sizə görə mükafat qazanacaq'),
        );
        _redeem.clear();
        if (mounted) setState(() {});
      } else {
        final msg = res.error == 'own_code'
            ? tr('ref_err_own', 'Öz kodunuzu istifadə edə bilməzsiniz')
            : res.error == 'already_redeemed'
                ? tr('ref_err_already', 'Artıq bir dəvət kodu istifadə etmisiniz')
                : tr('ref_err_invalid', 'Kod tapılmadı — yoxlayıb yenidən yazın');
        toast.show(title: tr('ref_redeem_failed', 'Alınmadı'), description: msg, destructive: true);
      }
    } catch (_) {
      toast.show(title: tr('ref_redeem_failed', 'Alınmadı'), description: tr('ref_err_generic', 'Xəta baş verdi — yenidən cəhd edin'), destructive: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final codeQ = ref.watch(referralCodeQuery);
    final details = ref.watch(referralDetailsQuery).data;
    final redeeming = ref.watch(redeemReferralMutation).isPending;
    final referred = details?.referred ?? const <ReferredUser>[];
    final stats = referralStats(referred, redeemedAlready: details?.redeemedAlready ?? false);
    final code = codeQ.data;
    final avatar = ref.watch(profileAvatarBuilderProvider);
    final steps = <(String, String)>[
      ('📤', tr('ref_step1', 'Kodunu dostlarına göndər')),
      ('📲', tr('ref_step2_v3', 'Dostun tətbiqi yükləyib kodunu daxil edir')),
      ('👑', tr('ref_step3_v3', 'Dostun ödənişli Premium alanda sən +7 gün Premium qazanırsan')),
    ];
    // v4 stat tile: radius 22, tint background, 18px icon, 24px w700 number, 12px w600 label in the tint ink.
    Widget trio(AIconData icon, Color bg, Color ink, Object value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              AIcon(icon, size: 19, color: ink),
              const SizedBox(height: 10),
              Text('$value', style: AV4.text(24, weight: FontWeight.w700, color: ink, ls: -0.02, height: 1.1)),
              const SizedBox(height: 4),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: AV4.text(12, weight: FontWeight.w600, color: ink, height: 1.25)),
            ]),
          ),
        );
    final canRedeem = !redeeming && _redeem.text.trim().length >= 4;

    return AScope(
      child: ColoredBox(
        color: AV4.dark(context) ? a.bg : const Color(0x00000000),
        child: Stack(children: <Widget>[
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 96),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                    V4TopBar(
                      title: tr('ref_title', 'Dostunu dəvət et'),
                      eyebrowChild: Text(cssUpper(tr('ref_eyebrow', 'Referral proqramı')), maxLines: 1, overflow: TextOverflow.ellipsis),
                      onBack: widget.onBack,
                      backLabel: tr('common_geri', 'Geri'),
                    ),
                    FadeRise(
                      dy: 16,
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                        // v4 hero card: 150deg white to pink gradient, radius 28, hero shadow.
                        decoration: BoxDecoration(
                          color: AV4.dark(context) ? a.surface : null,
                          gradient: AV4.dark(context) ? null : V4.heroGradient,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: V4.heroShadow,
                        ),
                        child: Stack(clipBehavior: Clip.none, children: <Widget>[
                          Column(children: <Widget>[
                            Container(
                              width: 56,
                              height: 56,
                              margin: const EdgeInsets.only(bottom: 12),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: AV4.dark(context) ? a.coralSoft : a.surface, borderRadius: BorderRadius.circular(18), boxShadow: V4.cardShadow),
                              child: AIcon(AIcons.gift, size: 24, color: a.coralText),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(tr('ref_code_sub_v2', 'Sənin dəvət kodun. Paylaş, Premium günləri qazan'), textAlign: TextAlign.center, style: AV4.text(13, color: AV4.soft2(context), height: 1.45)),
                            ),
                            if (codeQ.isLoading)
                              ALoader(size: 22, color: a.peach2)
                            else if (code != null)
                              GestureDetector(
                                key: const ValueKey<String>('referral-copy'),
                                onTap: () => _copy(code),
                                child: CustomPaint(
                                  painter: DashedTopBorder(a.coral, width: 1.5, all: true, radius: 22),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                                    decoration: BoxDecoration(color: AV4.dark(context) ? a.surfaceSoft : const V4Auto(0xB3FFFFFF), borderRadius: BorderRadius.circular(22)),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                                      Text(code, style: AV4.text(26, weight: FontWeight.w700, color: a.ink, ls: 0.2)),
                                      const SizedBox(width: 10),
                                      _copied
                                          ? AIcon(AIcons.check, size: 18, strokeWidth: 2.6, color: a.greenInk)
                                          : AIcon(AIcons.copy, size: 16, strokeWidth: 2.2, color: a.inkSoft),
                                    ]),
                                  ),
                                ),
                              )
                            else
                              Text(tr('ref_code_unavailable', 'Kod hazırlanır — bir azdan yenidən baxın'), textAlign: TextAlign.center, style: AV4.text(13, color: AV4.soft2(context), height: 1.45)),
                            const SizedBox(height: 16),
                            Opacity(
                              opacity: code == null ? 0.45 : 1,
                              child: GestureDetector(
                                key: const ValueKey<String>('referral-share'),
                                onTap: code == null ? null : () => _share(code),
                                child: Container(
                                  height: 52,
                                  decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(26)),
                                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                                    AIcon(AIcons.share2, size: 17, strokeWidth: 2, color: a.onCoral),
                                    const SizedBox(width: 8),
                                    Text(tr('ref_share_btn', 'Kodu paylaş'), style: AV4.text(15, weight: FontWeight.w600, color: a.onCoral, height: 1)),
                                  ]),
                                ),
                              ),
                            ),
                          ]),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(children: <Widget>[
                      trio(AIcons.users, a.blue1, a.blueInk, stats.invitedCount, tr('ref_invited', 'Dəvət edilən')),
                      const SizedBox(width: 10),
                      trio(AIcons.crown, a.yellow1, a.yellowInk, stats.premiumCount, tr('ref_premium_count', 'Premium olan')),
                      const SizedBox(width: 10),
                      trio(AIcons.calendarPlus, a.green1, a.greenInk, stats.earnedDays, tr('ref_earned_days', 'Qazanılan gün')),
                    ]),
                    if (referred.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 8, 2, 12),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: <Widget>[
                          Expanded(child: Text(tr('ref_list_title', 'Dəvətlərin'), style: AV4.text(18, weight: FontWeight.w600, color: a.onBg, ls: -0.01))),
                          Text('${referred.length}', style: AV4.text(13, weight: FontWeight.w600, color: a.coralText)),
                        ]),
                      ),
                      ACard(
                        variant: ACardVariant.list,
                        child: Column(children: <Widget>[
                          for (var i = 0; i < referred.length; i++)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: a.line))),
                              child: Row(children: <Widget>[
                                Container(
                                  width: 44,
                                  height: 44,
                                  clipBehavior: Clip.antiAlias,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: a.coralSoft, shape: BoxShape.circle),
                                  child: referred[i].avatarUrl != null
                                      ? SizedBox.expand(child: avatar(referred[i].avatarUrl!))
                                      : Text(cssUpper(referred[i].name.isEmpty ? '' : referred[i].name.characters.first), style: AV4.text(16, weight: FontWeight.w600, color: a.coralText)),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                                    Text(referred[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        '${formatDateAz(referred[i].createdAt ?? '')}${referred[i].status == 'converted' && referred[i].convertedAt != null ? ' · ${tr('ref_converted_on', 'Premium:')} ${formatDateAz(referred[i].convertedAt!)}' : ''}',
                                        style: AV4.text(12.5, weight: FontWeight.w500, color: AV4.soft2(context), height: 1.35),
                                      ),
                                    ),
                                  ]),
                                ),
                                const SizedBox(width: 13),
                                Column(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
                                  _StatusChip(referred[i]),
                                  const SizedBox(height: 3),
                                  referred[i].rewarded
                                      ? Text('+${referred[i].rewardDays} ${tr('ref_days_short', 'gün')} ✓', style: AV4.text(11, weight: FontWeight.w600, color: a.greenInk))
                                      : Text(tr('ref_pending', 'gözlənilir'), style: AV4.text(11, weight: FontWeight.w500, color: AV4.placeholder(context))),
                                ]),
                              ]),
                            ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: 12),
                    ACard(
                      variant: ACardVariant.list,
                      child: Column(children: <Widget>[
                        for (var i = 0; i < steps.length; i++)
                          AListRow(
                            first: i == 0,
                            title: steps[i].$2,
                            leading: AListIcon(background: [a.coralSoft, a.blue1, a.yellow1][i % 3], child: Text(steps[i].$1, style: const TextStyle(fontSize: 19))),
                          ),
                      ]),
                    ),
                    if (!stats.redeemedAlready) ...<Widget>[
                      const SizedBox(height: 12),
                      FadeRise(
                        dy: 16,
                        delay: const Duration(milliseconds: 100),
                        child: ACard(
                          padding: const EdgeInsets.all(18),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(children: <Widget>[
                                AIcon(AIcons.ticket, size: 18, color: a.coralText),
                                const SizedBox(width: 8),
                                Expanded(child: Text(tr('ref_have_code', 'Dəvət kodun var?'), style: AV4.text(17, weight: FontWeight.w600, color: a.ink, ls: -0.01))),
                              ]),
                            ),
                            Row(children: <Widget>[
                              Expanded(
                                child: AInput(
                                  fieldKey: const ValueKey<String>('referral-input'),
                                  controller: _redeem,
                                  placeholder: trInline('ReferralScreen.tsx', 'ABC123'),
                                  height: 52,
                                  style: AV4.text(16, weight: FontWeight.w600, ls: 0.15),
                                  inputFormatters: <TextInputFormatter>[
                                    LengthLimitingTextInputFormatter(8),
                                    TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toUpperCase())),
                                  ],
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Opacity(
                                opacity: canRedeem ? 1 : 0.45,
                                child: GestureDetector(
                                  key: const ValueKey<String>('referral-redeem'),
                                  onTap: canRedeem ? _handleRedeem : null,
                                  child: Container(
                                    height: 52,
                                    constraints: const BoxConstraints(minWidth: 104),
                                    padding: const EdgeInsets.symmetric(horizontal: 20),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(26)),
                                    child: redeeming ? ALoader(size: 15, color: a.onCoral) : Text(tr('ref_redeem_btn', 'Tətbiq et'), style: AV4.text(15, weight: FontWeight.w600, color: a.onCoral)),
                                  ),
                                ),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    CustomPaint(
                      painter: DashedTopBorder(a.lineStrong),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(
                          tr('ref_terms_v3', 'Hər hesab yalnız 1 dəvət kodu istifadə edə bilər. +7 gün dostunun ilk ödənişi təsdiqlənəndə avtomatik verilir və mövcud müddətinin üstünə əlavə olunur.'),
                          textAlign: TextAlign.center,
                          style: AV4.text(12.5, color: AV4.soft2(context), height: 1.55),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.r);
  final ReferredUser r;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final (Color bg, Color ink, AIconData? icon, String text) = switch (r.status) {
      'converted' => (a.green1, a.greenInk, AIcons.crown, tr('ref_st_premium', 'Premium')),
      'trial' => (a.yellow1, a.warnInk, AIcons.hourglass, tr('ref_st_pending_v2', 'Ödəniş gözlənilir')),
      _ => (a.surfaceSoft, a.inkSoft, null, tr('ref_st_registered', 'Qeydiyyat')),
    };
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
        if (icon != null) ...<Widget>[AIcon(icon, size: 11, strokeWidth: 2.2, color: ink), const SizedBox(width: 4)],
        Text(text, style: AV4.text(11, weight: FontWeight.w600, color: ink)),
      ]),
    );
  }
}
