// Ported from: the "Ailə maliyyəsi" v4 prototype (tools(), tool() and the calculators `T[id].f()` / `T[id].r()`,
//              data-set, data-sec, data-savegoal and the input listener that recomputes `#res-<id>`)
part of 'family_finance_tool.dart';

/// `COL`: series colours of the calculators.
const List<Color> _kCol = [V4.primary, Color(0xFFF08A6C), Color(0xFFF4B860), Color(0xFF8CC7A1), Color(0xFF7FB2E5), Color(0xFFB49CE8)];

extension _FfCalcScreens on _FfToolState {
  Widget _toolsScreen() => _page(title: ffText('ff_tools', 'Alətlər'), children: [
        FfHeading(ffText('ff_tools_h1', 'Hesablayın,'), ffText('ff_tools_h2', 'sonra qərar verin')),
        FfGrid(children: [for (final id in kFfCalcIds) _calcTile(id)]),
        const SizedBox(height: 16),
        FfCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const FfIconBox(icon: 'lock', tint: V4.lavTint, ink: V4.lavInk, size: 40, radius: 12, iconSize: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ffText('ff_numbers_yours', 'Rəqəmləriniz sizdə qalır'), style: V4.t(14, weight: FontWeight.w700, height: 1.4)),
                Text(
                    _sponsor
                        ? ffText('ff_numbers_yours_t_sponsor', 'Bütün hesablamalar telefonda aparılır. Daxil etdiyiniz məbləğlər Anacan-a və tərəfdaşa göndərilmir.')
                        : ffText('ff_numbers_yours_t', 'Bütün hesablamalar telefonda aparılır. Daxil etdiyiniz məbləğlər heç yerə göndərilmir.'),
                    style: ffSmall()),
              ]),
            ),
          ]),
        ),
        FfDisclaimer(ffText('ff_tools_disc', 'Alətlər təxmini hesablama aparır və maliyyə məsləhəti deyil.')),
      ]);

  Widget _toolScreen() {
    final id = _tool;
    final look = ffCalcLook(id);
    return _page(title: ffCalcName(id), children: [
      FfCard(
        hero: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FfIconBox(icon: look.icon, tint: look.tint, ink: look.ink),
            const Spacer(),
            if (_sponsor) const FfSponsorTag(),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Semantics(header: true, child: Text(ffCalcName(id), style: V4.t(24, weight: FontWeight.w700, height: 1.15))),
          ),
          Text(ffCalcDescription(id), style: ffMuted()),
        ]),
      ),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ..._calcForm(id),
          FfResult(resultKey: ValueKey('ff-res-$id'), child: _calcResult(id)),
          if (id == 'goal' || id == 'emerg')
            FfGhost(
              buttonKey: const ValueKey('ff-save-goal'),
              icon: 'target',
              label: ffText('ff_save_as_goal', '“Hədəflərim”ə əlavə et və izlə'),
              onTap: () => _saveCalcGoal(id),
            ),
          if (id == 'budget') FfGhost(label: ffText('ff_budget_to_limits', 'Bu planı aylıq limitlərə köçür'), onTap: () => _go(FfScreen.limits)),
        ]),
      ),
      FfDisclaimer(ffText('ff_tool_disc', 'Öz rəqəmlərinizi yazın. Hesablama telefonda aparılır və maliyyə məsləhəti deyil.')),
    ]);
  }

  /// `data-savegoal`.
  void _saveCalcGoal(String id) {
    final g = id == 'emerg' ? ffEmergencyAsGoal(_v) : ffSavingsAsGoal(_v);
    final name = id == 'emerg' ? ffText('ff_gname_emerg', 'Ehtiyat fondu') : (_v['gN'] ?? '');
    if (!(g.target > 0)) {
      _toast(ffText('ff_err_amount', 'Məbləği yazın'));
      return;
    }
    _store.updateMoney((d, now) => ffAddGoal(d, name: name, target: g.target, saved: g.saved, months: g.months, now: now));
    _toast(ffText('ff_goal_saved', '“Hədəflərim”ə əlavə olundu'));
  }

  /// `F(k, label, unit)`.
  Widget _f(String k, String label, {String? unit = '₼', bool integer = false}) => FfField(
        fieldKey: ValueKey('ff-v-$k'),
        label: label,
        controller: _c('v_$k', _v[k] ?? ''),
        unit: unit,
        integer: integer,
        onChanged: (v) => _set(() => _v[k] = v),
      );

  String get _ay => ffText('ff_month_unit', 'ay');

  /// `T[id].f()`.
  List<Widget> _calcForm(String id) => switch (id) {
        'budget' => [
            _f('inc', ffText('ff_f_inc', 'Ailənin aylıq gəliri')),
            FfTwo(children: [_f('fix', ffText('ff_f_fix', 'Mütləq xərclər')), _f('bab', ffText('ff_f_bab', 'Körpə xərcləri'))]),
            _f('flex', ffText('ff_f_flex', 'Gözləyə bilən xərclər')),
          ],
        'baby' => [
            FfTwo(children: [
              _f('b1', ffText('ff_f_b1', 'Bez və gigiyena')),
              _f('b2', ffText('ff_f_b2', 'Qida')),
              _f('b3', ffText('ff_f_b3', 'Geyim')),
              _f('b4', ffText('ff_f_b4', 'Oyuncaq və kitab')),
              _f('b5', ffText('ff_f_b5', 'Gəzinti və nəqliyyat')),
              _f('b6', ffText('ff_f_b6', 'Digər')),
            ]),
          ],
        'emerg' => [
            _f('eE', ffText('ff_f_ee', 'Aylıq əsas xərclər')),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(ffText('ff_f_em', 'Hədəf: neçə aylıq xərc?'), style: ffSmall(weight: FontWeight.w600)),
            ),
            FfChips(children: [
              for (final m in const ['1', '3', '6'])
                FfChip(
                  key: ValueKey('ff-em-$m'),
                  label: ffText('ff_n_months', '{n} ay', {'n': m}),
                  selected: _v['eM'] == m,
                  onTap: () => _set(() => _v['eM'] = m),
                ),
            ]),
            FfTwo(children: [_f('eS', ffText('ff_f_es', 'Artıq var')), _f('eC', ffText('ff_f_ec', 'Aylıq ayıra bilərəm'))]),
          ],
        'goal' => [
            FfChips(children: [
              for (final n in [
                ffText('ff_gname_bagca', 'Bağça'),
                ffText('ff_gname_school', 'Məktəb'),
                ffText('ff_gname_edu', 'Təhsil'),
                ffText('ff_gname_bday', 'Ad günü'),
                ffText('ff_gname_trip', 'Səyahət'),
              ])
                FfChip(label: n, selected: _v['gN'] == n, onTap: () => _set(() => _v['gN'] = n)),
            ]),
            FfTwo(children: [
              _f('gT', ffText('ff_f_gt', 'Hədəf məbləğ')),
              _f('gM', ffText('ff_duration', 'Müddət'), unit: _ay),
              _f('gS', ffText('ff_f_es', 'Artıq var')),
              _f('gR', ffText('ff_f_gr', 'İllik faiz (ixtiyari)'), unit: '%'),
            ]),
          ],
        'grow' => [
            FfTwo(children: [_f('wD', ffText('ff_f_wd', 'Aylıq məbləğ')), _f('wY', ffText('ff_duration', 'Müddət'), unit: ffText('ff_year_unit', 'il'), integer: true)]),
            _f('wR', ffText('ff_f_wr', 'İllik faiz (özünüz yazın)'), unit: '%'),
          ],
        'inst' => [
            _f('iP', ffText('ff_f_ip', 'Məhsulun nağd qiyməti')),
            FfTwo(children: [_f('iN', ffText('ff_duration', 'Müddət'), unit: _ay), _f('iT', ffText('ff_f_it', 'Ümumi ödəniş'))]),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(ffText('ff_f_it_hint', 'Ümumi ödənişi müqavilədən və ya satıcıdan yazılı öyrənin.'), style: ffSmall()),
            ),
          ],
        'price' => [
            FfTwo(children: [
              _f('pM', ffText('ff_f_pm', 'Material')),
              _f('pH', ffText('ff_f_ph', 'İş vaxtı'), unit: ffText('ff_hour_unit', 'saat')),
              _f('pW', ffText('ff_f_pw', '1 saatın dəyəri')),
              _f('pO', ffText('ff_f_po', 'Qablaşdırma, çatdırılma')),
              _f('pG', ffText('ff_f_pg', 'Mənfəət'), unit: '%'),
              _f('pF', ffText('ff_f_pf', 'Ödəniş komissiyası'), unit: '%'),
            ]),
          ],
        _ => [_securityForm()],
      };

  Widget _securityForm() {
    final qs = ffSecurityQuestions();
    return Column(
      children: ffRuledRows(padding: const EdgeInsets.symmetric(vertical: 11), [
        for (final (i, q) in qs.indexed)
          Row(children: [
            Expanded(child: Text(q, style: V4.t(14, height: 1.45))),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: V4.surfaceSoft, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _switchButton(ffText('ff_yes', 'Bəli'), _sec[i] == true, () => _set(() => _sec[i] = true), ValueKey('ff-sec-$i-yes')),
                _switchButton(ffText('ff_no', 'Xeyr'), _sec[i] == false, () => _set(() => _sec[i] = false), ValueKey('ff-sec-$i-no')),
              ]),
            ),
          ]),
      ]),
    );
  }

  Widget _switchButton(String label, bool on, VoidCallback onTap, Key key) => Semantics(
        selected: on,
        child: FfTap(
          key: key,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: on ? V4.surface : null, borderRadius: BorderRadius.circular(99), boxShadow: on ? kFfShadow : null),
            child: Text(label, style: V4.t(12, weight: FontWeight.w700, color: on ? V4.ink : V4.soft, height: 1.3)),
          ),
        ),
      );

  /// `T[id].r()`.
  Widget _calcResult(String id) {
    final col = Column.new;
    switch (id) {
      case 'budget':
        final r = ffBudget(_v);
        final names = [ffText('ff_r_fix', 'Mütləq'), ffText('ff_r_bab', 'Körpə'), ffText('ff_r_flex', 'Gözləyə bilən'), ffText('ff_r_rest', 'Qalan')];
        Color c(int i) => i == 3 ? V4.greenInk : _kCol[i];
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_r_remaining', 'Qalan məbləğ'), style: ffSmall()),
          Text(ffMoney(r.remaining), key: const ValueKey('ff-budget-rest'), style: ffBig(color: r.remaining < 0 ? V4.primaryText : null)),
          FfStackBar([for (var i = 0; i < 4; i++) (r.widths[i], c(i))]),
          FfLegend([for (var i = 0; i < 4; i++) (c(i), '${names[i]}: ${r.percents[i]}%')]),
          const SizedBox(height: 10),
          Text(
              r.remaining < 0
                  ? ffText('ff_r_budget_over', 'Xərclər gəliri keçir. Gözləyə bilən xərcləri yenidən nəzərdən keçirin.')
                  : ffText('ff_r_budget_ok', 'Bu məbləğin bir hissəsini, məsələn {amount}, ehtiyat fonduna ayırmağı düşünün.', {'amount': ffMoney(r.suggestion)}),
              style: ffSmall()),
        ]);
      case 'baby':
        final r = ffBabyCosts(_v);
        final names = [
          ffText('ff_f_b1', 'Bez və gigiyena'), ffText('ff_f_b2', 'Qida'), ffText('ff_f_b3', 'Geyim'),
          ffText('ff_f_b4', 'Oyuncaq və kitab'), ffText('ff_r_b5', 'Gəzinti'), ffText('ff_f_b6', 'Digər'),
        ];
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FfTwo(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ffText('ff_r_monthly', 'Aylıq'), style: ffSmall()),
              Text(ffMoney(r.total), key: const ValueKey('ff-baby-total'), style: ffBig(size: 26)),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ffText('ff_r_yearly', 'İllik təxmini'), style: ffSmall()),
              Text(ffMoney(r.yearly), style: ffBig(size: 26)),
            ]),
          ]),
          const SizedBox(height: 10),
          for (var i = 0; i < 6; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [Expanded(child: Text(names[i], style: ffSmall())), Text('${r.percents[i]}%', style: ffSmall())]),
                FfBar(r.widths[i], height: 7, color: _kCol[i], margin: const EdgeInsets.only(top: 4)),
              ]),
            ),
        ]);
      case 'emerg':
        final r = ffEmergency(_v);
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_r_target', 'Hədəf məbləğ'), style: ffSmall()),
          Text(ffMoney(r.target), key: const ValueKey('ff-emerg-target'), style: ffBig()),
          FfBar(r.progress, color: V4.lavInk),
          Text(ffText('ff_r_collected_pct', '{pct}% toplanıb', {'pct': ffRound(r.progress * 100)}), style: ffSmall()),
          const SizedBox(height: 8),
          ffResultRows([
            (ffText('ff_r_gap', 'Çatışmayan'), ffMoney(r.gap), null),
            (
              ffText('ff_r_until', 'Hədəfə qədər'),
              r.gap > 0
                  ? (r.months > 0 ? ffText('ff_n_months', '{n} ay', {'n': r.months}) : ffText('ff_r_type_monthly', 'aylıq məbləğ yazın'))
                  : ffText('ff_r_goal_done', 'Hədəf tamamdır'),
              null,
            ),
          ]),
        ]);
      case 'goal':
        final r = ffSavingsGoal(_v);
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_r_goal_per_month', '{name} üçün ayda ayırmaq lazımdır', {'name': _v['gN'] ?? ''}), style: ffSmall()),
          Text(ffMoney(r.perMonth), key: const ValueKey('ff-goal-per-month'), style: ffBig()),
          FfStackBar([(r.savedShare, V4.greenInk), (r.depositShare, const Color(0xFF8CC7A1)), (r.interestShare, const Color(0xFFF4B860))]),
          FfLegend([
            (V4.greenInk, ffText('ff_f_es', 'Artıq var')),
            (const Color(0xFF8CC7A1), ffText('ff_r_deposits', 'Aylıq ayırmalar')),
            (const Color(0xFFF4B860), ffText('ff_r_interest', 'Faiz gəliri')),
          ]),
          const SizedBox(height: 10),
          Text(
              r.withRate
                  ? ffText('ff_r_rate_typed', 'Faiz dərəcəsini özünüz yazdınız. Real dərəcəni bankdan yazılı soruşun.')
                  : ffText('ff_r_no_rate', 'Faiz yazmasanız, hesab faizsiz aparılır.'),
              style: ffSmall()),
        ]);
      case 'grow':
        final r = ffGrowth(_v);
        final mx = r.balance == 0 ? 1.0 : r.balance;
        const interestColor = V4Color(0xFFF3B2B5, Color(0xFF7A3A40));
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FfTwo(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ffText('ff_r_invested', 'Qoyulan'), style: ffSmall()),
              Text(ffMoney(r.invested), style: ffBig(size: 24)),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ffText('ff_r_after_years', '{n} ildən sonra', {'n': r.years}), style: ffSmall()),
              Text(ffMoney(r.balance), key: const ValueKey('ff-grow-balance'), style: ffBig(size: 24)),
            ]),
          ]),
          Container(
            height: 120,
            margin: const EdgeInsets.only(top: 12, bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final (i, y) in r.shown.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final h = c.maxHeight;
                    double px(double v) => (v / mx * h).clamp(0.0, h).toDouble();
                    return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        height: px(y.balance - y.invested),
                        decoration: const BoxDecoration(color: interestColor, borderRadius: BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2))),
                      ),
                      const SizedBox(height: 2),
                      Container(
                        height: px(y.invested),
                        decoration: const BoxDecoration(color: V4.primary, borderRadius: BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2))),
                      ),
                    ]);
                  }),
                ),
              ],
            ]),
          ),
          Row(children: [
            for (final (i, y) in r.shown.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: Text('${y.year}', textAlign: TextAlign.center, style: V4.t(10, color: V4.soft))),
            ],
          ]),
          const SizedBox(height: 8),
          FfLegend([(V4.primary, ffText('ff_r_invested_amount', 'Qoyulan məbləğ')), (interestColor, ffText('ff_r_interest', 'Faiz gəliri'))]),
          const SizedBox(height: 8),
          Text(ffText('ff_r_grow_disc', 'Bu, təxmini hesablamadır. Vergi və bank şərtləri nəzərə alınmayıb.'), style: ffSmall()),
        ]);
      case 'inst':
        final r = ffInstalment(_v);
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_r_monthly_payment', 'Aylıq ödəniş'), style: ffSmall()),
          Text(ffMoney(r.monthly), key: const ValueKey('ff-inst-monthly'), style: ffBig()),
          const SizedBox(height: 8),
          ffResultRows([
            (ffText('ff_r_overpay', 'Əlavə ödəniş'), ffMoney(r.overpay), null),
            (ffText('ff_r_vs_cash', 'Nağd qiymətə görə'), ffText('ff_r_pct_more', '{pct}% çox', {'pct': r.overpayPct}), null),
            (ffText('ff_r_term', 'Ödəniş müddəti'), ffText('ff_n_months', '{n} ay', {'n': ffFieldText(r.months)}), null),
          ]),
        ]);
      case 'price':
        final r = ffPrice(_v);
        return col(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_r_price', 'Tövsiyə olunan satış qiyməti'), style: ffSmall()),
          Text(ffMoney(r.price), key: const ValueKey('ff-price'), style: ffBig()),
          const SizedBox(height: 8),
          ffResultRows([
            (ffText('ff_f_pm', 'Material'), ffMoney(r.material), null),
            (ffText('ff_r_labour', 'Əmək'), ffMoney(r.labour), null),
            (ffText('ff_r_extras', 'Əlavə xərclər'), ffMoney(r.extras), null),
            (ffText('ff_f_pg', 'Mənfəət'), ffMoney(r.profit), null),
            (ffText('ff_r_fee', 'Komissiya'), ffMoney(r.fee), null),
          ]),
        ]);
      default:
        final r = ffSecurity(_sec);
        final advice = ffSecurityAdvice();
        final verdict = r.score == r.total
            ? ffText('ff_sec_great', 'Əla vərdişlər')
            : r.score >= 6
                ? ffText('ff_sec_good', 'Yaxşı, amma inkişaf yeri var')
                : ffText('ff_sec_attention', 'Diqqət tələb edir');
        return Row(children: [
          SizedBox(
            width: 96,
            height: 96,
            child: CustomPaint(
              painter: _RingPainter(r.total == 0 ? 0 : r.score / r.total),
              child: Center(
                child: Container(
                  width: 74,
                  height: 74,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
                  child: Text('${r.score}/${r.total}', key: const ValueKey('ff-sec-score'), style: V4.t(22, weight: FontWeight.w800)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(verdict, style: V4.t(17, weight: FontWeight.w700, height: 1.3)),
              Text(
                  r.firstMissing != null
                      ? ffText('ff_sec_next', 'Növbəti addım: {step}', {'step': advice[r.firstMissing!]})
                      : ffText('ff_sec_share', 'Bu vərdişləri ailə üzvləri ilə də paylaşın.'),
                  style: ffSmall()),
            ]),
          ),
        ]);
    }
  }
}

/// `.ring`: `conic-gradient(blueInk pc%, surf 0)`.
class _RingPainter extends CustomPainter {
  _RingPainter(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(rect, Paint()..color = V4.surface);
    if (value > 0) {
      canvas.drawArc(rect, -1.5707963267948966, 6.283185307179586 * value.clamp(0.0, 1.0), true, Paint()..color = V4.blueInk);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value;
}
