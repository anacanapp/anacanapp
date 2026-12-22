// Ported from: the "Ailə maliyyəsi" v4 prototype (hub(), moneyCard(), money(), add(), limits(), goals(), bills(),
//              report() and their click handlers in money.js `moneyClick`)
part of 'family_finance_tool.dart';

extension _FfMoneyScreens on _FfToolState {
  // ── section hub ──

  Widget _hub(FfState st, DateTime now) {
    final mods = ffModules();
    final total = mods.fold(0, (s, m) => s + m.lessons.length);
    final qTotal = mods.fold(0, (s, m) => s + m.lessons.fold(0, (a, l) => a + l.pages.where((p) => p.quiz != null).length));
    final done = st.progress.done.length;
    final answered = st.progress.answers.length;
    return _page(title: ffText('ff_title', 'Ailə maliyyəsi'), children: [
      FfHeading(ffText('ff_hub_h1', 'Pul haqqında'), ffText('ff_hub_h2', 'sakit danışaq')),
      FfSection(ffText('ff_my_money', 'Mənim pulum'), top: 0, action: ffText('ff_more', 'Ətraflı'), onAction: () => _go(FfScreen.money)),
      _moneyCard(st.money, now),
      FfSection(ffText('ff_learning', 'Öyrənmə')),
      FfCard(
        hero: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(ffText('ff_progress', 'Sizin irəliləyişiniz'), style: ffMuted())),
            Text(ffText('ff_lessons_of', '{n} / {total} dərs', {'n': done, 'total': total}), style: ffSmall()),
          ]),
          FfBar(total == 0 ? 0 : done / total),
          const SizedBox(height: 4),
          FfKpis([
            (ffText('ff_tools', 'Alətlər'), ffKpiText('${st.progress.usedTools.length} / ${kFfCalcIds.length}')),
            (ffText('ff_quiz_count', 'Test sualları'), ffKpiText('$answered / $qTotal')),
          ]),
        ]),
      ),
      FfCard(
        gradient: V4.linear(135, const [V4.lavTint, V4.surface]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            FfBadge(icon: 'bulb', label: ffText('ff_week_tip', 'Həftənin fikri'), bg: V4.lavTint, fg: V4.lavInk),
            const Spacer(),
            if (_sponsor) const FfSponsorTag(),
          ]),
          const SizedBox(height: 12),
          Text(ffText('ff_week_tip_text', 'Maaş gələn gün əvvəlcə yığım üçün ayırın, sonra xərcləyin.'), style: V4.t(16, weight: FontWeight.w600, height: 1.45)),
          const SizedBox(height: 4),
          Text(ffText('ff_week_tip_src', '“Kiçik, amma müntəzəm” dərsindən'), style: ffSmall()),
        ]),
      ),
      FfSection(ffText('ff_tools', 'Alətlər'), action: ffText('ff_all', 'Hamısı'), onAction: () => _go(FfScreen.tools)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(bottom: 8),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, id) in kFfCalcIds.indexed) ...[if (i > 0) const SizedBox(width: 10), _calcTile(id, width: 128)],
          ]),
        ),
      ),
      FfSection(ffText('ff_modules', 'Modullar'), note: ffText('ff_modules_count', '{m} modul · {n} dərs', {'m': mods.length, 'n': total})),
      for (final (i, m) in mods.indexed) _moduleRow(i, m, st.progress),
      _listRow(
        key: const ValueKey('ff-gloss'),
        icon: FfIconBox(icon: 'book', tint: V4.surfaceSoft, ink: V4.soft),
        title: ffText('ff_glossary', 'Maliyyə lüğəti'),
        subtitle: ffText('ff_glossary_count', '{n} termin sadə dillə', {'n': ffGlossary().length}),
        onTap: () => _go(FfScreen.gloss),
      ),
      FfDisclaimer(_sponsor
          ? ffText('ff_hub_disc_sponsor',
              'Bu bölmədəki materiallar tərəfdaşların dəstəyi ilə hazırlanır və "Sponsorluq" etiketi daşıyır. Anacan fərdi maliyyə məsləhəti vermir. Qərar verməzdən əvvəl şərtləri rəsmi mənbədən yoxlayın.')
          : ffText('ff_hub_disc', 'Anacan fərdi maliyyə məsləhəti vermir. Qərar verməzdən əvvəl şərtləri rəsmi mənbədən yoxlayın.')),
    ]);
  }

  Widget _moduleRow(int i, FfModule m, FfProgress p) {
    final dn = _modDone(i, m, p);
    return _listRow(
      key: ValueKey('ff-mod-$i'),
      icon: FfIconBox(icon: m.icon, tint: m.tint, ink: m.ink),
      above: _sponsor ? const FfSponsorTag() : null,
      title: m.name,
      subtitle: ffText('ff_mod_sub', '{n} dərs · {d} tamamlanıb', {'n': m.lessons.length, 'd': dn}),
      progress: m.lessons.isEmpty ? 0 : dn / m.lessons.length,
      onTap: () => _openModule(i),
    );
  }

  /// `.mod`: icon, texts, arrow.
  Widget _listRow({Key? key, required Widget icon, Widget? above, required String title, required String subtitle, double? progress, VoidCallback? onTap}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FfTap(
          key: key,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(24), boxShadow: kFfShadow),
            child: Row(children: [
              icon,
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  ?above,
                  Padding(
                    padding: EdgeInsets.only(top: above == null ? 0 : 6, bottom: 4),
                    child: Text(title, style: V4.t(16, weight: FontWeight.w700, height: 1.25)),
                  ),
                  Text(subtitle, style: ffSmall()),
                  if (progress != null) FfBar(progress, height: 5, margin: const EdgeInsets.only(top: 8)),
                ]),
              ),
              const SizedBox(width: 14),
              FfIcon('next', color: kFfInk3),
            ]),
          ),
        ),
      );

  /// `moneyCard()`: this month at a glance on the section hub.
  Widget _moneyCard(FfMoneyData d, DateTime now) {
    final s = ffStats(d, now);
    final up = ffUpcomingBills(d, now);
    Widget qa(String key, Widget icon, String label, FfScreen to, {bool primary = false}) => Expanded(
          child: FfTap(
            key: ValueKey('ff-qa-$key'),
            onTap: () => _go(to),
            child: Column(children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: primary ? V4.primary : V4.surfaceSoft, shape: BoxShape.circle),
                child: icon,
              ),
              const SizedBox(height: 6),
              Text(label, textAlign: TextAlign.center, style: V4.t(12, weight: FontWeight.w600, color: V4.soft, height: 1.3)),
            ]),
          ),
        );
    return FfCard(
      hero: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(ffText('ff_month_left', '{month} · qalan', {'month': ffMonthName(now.month)}), style: ffMuted())),
          if (_sponsor) const FfSponsorTag(),
        ]),
        Text(ffMoney(s.left), key: const ValueKey('ff-card-left'), style: ffBig(color: s.left < 0 ? V4.primaryText : null)),
        FfBar(d.income > 0 ? s.spent / d.income : 0),
        Row(children: [
          Expanded(child: Text(ffText('ff_spent_x', 'Xərclənib {amount}', {'amount': ffMoney(s.spent)}), style: ffSmall())),
          Text(ffText('ff_per_day_x', 'Gündə {amount}', {'amount': ffMoney(ffPerDay(d, now))}), style: ffSmall()),
        ]),
        if (up.isNotEmpty)
          FfAlert(
              icon: 'clock',
              text: ffText('ff_bills_soon', '{n} ödəniş 7 gün ərzində: {amount}', {'n': up.length, 'amount': ffMoney(ffSum(up.map((b) => b.amount)))})),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          qa('add', Text('+', style: V4.t(22, weight: FontWeight.w700, color: V4.onPrimary, height: 1)), ffText('ff_qa_add', 'Xərc'), FfScreen.add, primary: true),
          const SizedBox(width: 6),
          qa('money', const FfIcon('wallet', size: 20), ffText('ff_qa_month', 'Bu ay'), FfScreen.money),
          const SizedBox(width: 6),
          qa('goals', const FfIcon('target', size: 20), ffText('ff_qa_goals', 'Hədəflər'), FfScreen.goals),
          const SizedBox(width: 6),
          qa('bills', const FfIcon('clock', size: 20), ffText('ff_qa_bills', 'Ödənişlər'), FfScreen.bills),
        ]),
      ]),
    );
  }

  // ── this month ──

  Widget _note(Widget text) => FfCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          const FfIcon('info', size: 18, color: V4.lavInk),
          const SizedBox(width: 10),
          Expanded(child: text),
        ]),
      );

  Widget _link(String label, VoidCallback onTap, {Key? key}) => FfTap(
        key: key,
        onTap: onTap,
        child: Text(label,
            style: V4.t(13, weight: FontWeight.w700, color: V4.primaryText, height: 1.45)
                .copyWith(decoration: TextDecoration.underline, decorationColor: V4.primaryText)),
      );

  Widget _moneyScreen(FfMoneyData d, DateTime now) {
    final s = ffStats(d, now);
    final dl = ffDaysLeft(now);
    final unpaid = ffUnpaidBills(d, now);
    final recent = [for (final (i, t) in s.month.indexed) (i, t)]
      ..sort((a, b) {
        final c = b.$2.date.compareTo(a.$2.date);
        return c != 0 ? c : a.$1 - b.$1;
      });
    return _page(title: ffText('ff_month_budget', '{month} büdcəsi', {'month': ffMonthName(now.month)}), children: [
      if (d.sample)
        _note(Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
          Text(ffText('ff_sample_shown', 'Nümunə məlumat göstərilir.'), style: V4.t(13, height: 1.45)),
          _link(ffText('ff_start_fresh', 'Sıfırdan başla'), () => _reset(sample: false)),
        ]))
      else if (d.income == 0)
        _note(Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
          Text(ffText('ff_start_hint', 'Başlamaq üçün ailənin aylıq gəlirini və kateqoriya limitlərini yazın.'), style: V4.t(13, height: 1.45)),
          _link(ffText('ff_setup_plan', 'Planı qur'), () => _go(FfScreen.limits), key: const ValueKey('ff-setup-plan')),
        ])),
      FfCard(
        hero: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(ffText('ff_left_this_month', 'Bu ay qalan'), style: ffMuted())),
            if (_sponsor) const FfSponsorTag(),
          ]),
          Text(ffMoney(s.left), key: const ValueKey('ff-month-left'), style: ffBig(size: 40, color: s.left < 0 ? V4.primaryText : null)),
          FfBar(d.income > 0 ? s.spent / d.income : 0),
          Row(children: [
            Expanded(child: Text(ffText('ff_spent_c', 'Xərclənib: {amount}', {'amount': ffMoney(s.spent)}), style: ffSmall())),
            Text(ffText('ff_income_c', 'Gəlir: {amount}', {'amount': ffMoney(d.income)}), style: ffSmall()),
          ]),
          const SizedBox(height: 12),
          FfKpis([
            (ffText('ff_per_day', 'Gündə xərcləyə bilərsiniz'), ffKpiText(ffMoney(ffPerDay(d, now)))),
            (ffText('ff_to_month_end', 'Ayın sonuna'), ffKpiText(ffText('ff_n_days', '{n} gün', {'n': dl}))),
          ]),
          if (d.income > 0 && s.projection > d.income)
            FfAlert(
                text: ffText('ff_pace_over', 'Bu templə ay sonunda xərc {proj} olacaq, gəlirdən {over} çox.',
                    {'proj': ffMoney(s.projection), 'over': ffMoney(s.projection - d.income)})),
        ]),
      ),
      FfCta(label: ffText('ff_add_expense', '+ Xərc əlavə et'), buttonKey: const ValueKey('ff-add-expense'), onTap: () => _go(FfScreen.add)),
      if (unpaid.isNotEmpty) ...[
        FfSection(ffText('ff_pending_bills', 'Gözləyən ödənişlər'), action: ffText('ff_all', 'Hamısı'), onAction: () => _go(FfScreen.bills)),
        FfCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: ffRuledRows([for (final b in unpaid.take(3)) _billRow(b, now)])),
        ),
      ],
      FfSection(ffText('ff_categories', 'Kateqoriyalar'), action: ffText('ff_limits', 'Limitlər'), onAction: () => _go(FfScreen.limits)),
      FfCard(
        child: Column(children: [
          for (final c in kFfCategories) _categoryLine(c, s.byCategory[c.key]!, d.limit(c.key)),
        ]),
      ),
      FfSection(ffText('ff_recent', 'Son xərclər'), note: ffText('ff_n_ops', '{n} əməliyyat', {'n': s.month.length})),
      FfCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: s.month.isEmpty
            ? Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(ffText('ff_no_tx', 'Bu ay hələ xərc yoxdur.'), style: ffMuted()))
            : Column(children: ffRuledRows([for (final e in recent.take(12)) _txRow(e.$2)])),
      ),
      FfGrid(children: [
        FfTile(icon: 'target', tint: V4.greenTint, ink: V4.greenInk, label: ffText('ff_my_goals', 'Hədəflərim'), onTap: () => _go(FfScreen.goals)),
        FfTile(icon: 'chart', tint: V4.lavTint, ink: V4.lavInk, label: ffText('ff_monthly_report', 'Aylıq hesabat'), onTap: () => _go(FfScreen.report)),
      ]),
      FfDisclaimer(_sponsor
          ? ffText('ff_local_only_sponsor', 'Məlumat yalnız bu telefonda saxlanılır. Anacan-a və tərəfdaşa göndərilmir.')
          : ffText('ff_local_only', 'Məlumat yalnız bu telefonda saxlanılır və heç yerə göndərilmir.')),
    ]);
  }

  Widget _categoryLine(FfCategory c, double spent, double limit) {
    final pc = limit > 0 ? spent / limit * 100 : (spent > 0 ? 100.0 : 0.0);
    final over = pc > 100;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          FfDot(c.color),
          const SizedBox(width: 8),
          Expanded(child: Text(c.name, style: V4.t(14, weight: FontWeight.w600, height: 1.4))),
          Text('${ffMoney(spent)} / ${limit > 0 ? ffMoney(limit) : ffText('ff_no_limit', 'limit yoxdur')}',
              style: ffSmall(color: over ? V4.primaryText : null, weight: over ? FontWeight.w700 : FontWeight.w400)),
        ]),
        FfBar(pc / 100, height: 7, color: over ? V4.primaryText : c.color, margin: const EdgeInsets.only(top: 8)),
        if (limit > 0 && over)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(ffText('ff_limit_over', 'Limit {amount} keçilib', {'amount': ffMoney(spent - limit)}), style: ffSmall(color: V4.primaryText)),
          )
        else if (limit > 0 && pc >= 80)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(ffText('ff_limit_near', 'Limitə {amount} qalıb', {'amount': ffMoney(limit - spent)}), style: ffSmall()),
          ),
      ]),
    );
  }

  /// `txRow(t)`.
  Widget _txRow(FfTx t) {
    final c = ffCategory(t.cat);
    return Row(key: ValueKey('ff-tx-${t.id}'), children: [
      SizedBox(width: 36, child: Center(child: FfDot(c.color))),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.note.isNotEmpty ? t.note : c.name, style: V4.t(14, weight: FontWeight.w700, height: 1.4)),
          Text('${c.name} · ${ffDayMonth(t.date)}', style: ffSmall()),
        ]),
      ),
      const SizedBox(width: 10),
      Text('−${ffMoney(t.amount)}', style: V4.t(14, weight: FontWeight.w700)),
      const SizedBox(width: 10),
      FfDeleteButton(
        label: ffText('ff_delete', 'Sil'),
        onTap: () {
          _store.updateMoney((d, now) => ffDeleteExpense(d, t.id, now));
          _toast(ffText('ff_tx_deleted', 'Xərc silindi'));
        },
      ),
    ]);
  }

  /// `billRow(b)`.
  Widget _billRow(FfBill b, DateTime now) {
    final paid = ffBillPaid(b, now);
    final due = ffDueText(b.day - now.day);
    final small = ffSmall();
    return Row(key: ValueKey('ff-bill-${b.id}'), children: [
      Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: paid ? V4.greenTint : V4.surfaceSoft, borderRadius: BorderRadius.circular(12)),
        child: FfIcon(paid ? 'check' : b.isInstalment ? 'card' : 'clock', size: 18, color: paid ? V4.greenInk : V4.soft),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(b.name, style: V4.t(14, weight: FontWeight.w700, height: 1.4)),
          Text.rich(
            TextSpan(children: [
              if (paid)
                TextSpan(text: ffText('ff_paid_this_month', 'Bu ay ödənilib'))
              else
                TextSpan(text: due.text, style: due.urgent ? small.copyWith(color: V4.primaryText, fontWeight: FontWeight.w700) : null),
              TextSpan(text: ' · ${ffText('ff_every_month_day', 'hər ayın {day}-i', {'day': b.day})}'),
              if (b.isInstalment) TextSpan(text: ' · ${ffText('ff_months_left', '{n} ay qalıb', {'n': ffInstalmentsLeft(b, now)})}'),
            ]),
            style: small,
          ),
        ]),
      ),
      const SizedBox(width: 10),
      Text(ffMoney(b.amount), style: V4.t(14, weight: FontWeight.w700)),
      const SizedBox(width: 10),
      FfTap(
        key: ValueKey('ff-pay-${b.id}'),
        onTap: () {
          final nowPaid = _store.updateMoney((d, now) => ffToggleBillPaid(d, b.id, now));
          _toast(nowPaid ? ffText('ff_bill_paid', '{name}: ödənildi', {'name': b.name}) : ffText('ff_bill_unpaid', 'Ödəniş ləğv edildi'));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: paid ? V4.surfaceSoft : V4.primary, borderRadius: BorderRadius.circular(99)),
          child: Text(paid ? ffText('ff_undo', 'Ləğv') : ffText('ff_i_paid', 'Ödədim'),
              style: V4.t(12, weight: FontWeight.w700, color: paid ? V4.soft : V4.onPrimary, height: 1.2)),
        ),
      ),
    ]);
  }

  // ── new expense ──

  Widget _addScreen(FfMoneyData d, DateTime now) {
    final by = ffStats(d, now).byCategory;
    final l = d.limit(_cat);
    final date = _addDate ?? ffIso(now);
    final amountStyle = V4.t(44, weight: FontWeight.w800, height: 1.2);
    final cat = ffCategory(_cat);
    final rest = l - by[_cat]!;
    return _page(title: ffText('ff_new_expense', 'Yeni xərc'), children: [
      FfCard(
        hero: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_amount', 'Məbləğ'), style: ffSmall()),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: TextField(
                key: const ValueKey('ff-add-amount'),
                controller: _c('ax'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                style: amountStyle,
                cursorColor: V4.primary,
                decoration: InputDecoration(
                    isCollapsed: true, border: InputBorder.none, hintText: '0', hintStyle: amountStyle.copyWith(color: kFfInk3)),
              ),
            ),
            const SizedBox(width: 8),
            Text('₼', style: ffBig()),
          ]),
          const SizedBox(height: 10),
          FfChips(bottom: 0, children: [
            for (final v in const [5, 10, 20, 50])
              FfChip(
                label: '+$v',
                onTap: () {
                  final x = ffNum(_c('ax').text) + v;
                  _c('ax').text = ffFieldText(double.parse(x.toStringAsFixed(2)));
                },
              ),
          ]),
        ]),
      ),
      FfSection(ffText('ff_category', 'Kateqoriya'), top: 4),
      FfChips(children: [
        for (final c in kFfCategories) FfChip(key: ValueKey('ff-cat-${c.key}'), label: c.name, selected: _cat == c.key, onTap: () => _set(() => _cat = c.key)),
      ]),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: l > 0
            ? Text.rich(
                TextSpan(children: [
                  TextSpan(text: ffText('ff_cat_left', 'Bu ay {cat} üçün qalıb: ', {'cat': cat.name.toLowerCase()})),
                  TextSpan(text: ffMoney(rest), style: TextStyle(fontWeight: FontWeight.w700, color: rest < 0 ? V4.primaryText : V4.ink)),
                ]),
                style: ffSmall(),
              )
            : Text(ffText('ff_cat_no_limit', 'Bu kateqoriya üçün limit qoyulmayıb.'), style: ffSmall()),
      ),
      FfField(label: ffText('ff_note_optional', 'Qeyd (ixtiyari)'), controller: _c('an'), numeric: false, hint: ffText('ff_note_hint', 'məsələn, həftəlik bazarlıq')),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_date', 'Tarix'), style: V4.t(13, weight: FontWeight.w600, color: V4.soft, height: 1.3)),
          const SizedBox(height: 6),
          FfTap(
            onTap: () => _pickDate(now),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(color: V4.surfaceSoft, borderRadius: BorderRadius.circular(16)),
              child: Text('${ffDayMonth(date)} ${date.substring(0, 4)}', style: V4.t(16, weight: FontWeight.w600, height: 1.3)),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      FfCta(
        label: ffText('ff_save', 'Yadda saxla'),
        buttonKey: const ValueKey('ff-add-save'),
        onTap: () {
          final a = ffNum(_c('ax').text);
          final err = _store.updateMoney((d, now) => ffAddExpense(d, amount: a, cat: _cat, note: _c('an').text, date: _addDate, now: now));
          if (err != null) {
            _toast(err);
            return;
          }
          _go(FfScreen.money);
          _toast(ffText('ff_added', '{amount} əlavə olundu', {'amount': ffMoney(a)}));
        },
      ),
      FfDisclaimer(ffText('ff_tx_local', 'Xərc yalnız bu telefonda saxlanılır.')),
    ]);
  }

  Future<void> _pickDate(DateTime now) async {
    final current = DateTime.tryParse(_addDate ?? '') ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - 2, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked != null && mounted) _set(() => _addDate = ffIso(picked));
  }

  // ── income and limits ──

  void _syncLimitFields() {
    final d = ref.read(familyFinanceStoreProvider).money;
    _c('inc').text = ffFieldText(d.income);
    for (final c in kFfCategories) {
      _c('lim_${c.key}').text = ffFieldText(d.limit(c.key));
    }
  }

  Widget _limitsScreen(FfMoneyData d) {
    final sum = ffLimitSummary(d);
    return _page(title: ffText('ff_income_limits', 'Gəlir və limitlər'), children: [
      FfHeading(ffText('ff_monthly', 'Aylıq'), ffText('ff_plan', 'plan')),
      FfCard(
        child: FfField(
          fieldKey: const ValueKey('ff-income'),
          label: ffText('ff_family_income', 'Ailənin aylıq gəliri'),
          controller: _c('inc'),
          unit: '₼',
          onChanged: (v) => _store.updateMoney((d, _) {
            d.income = ffNum(v) < 0 ? 0 : ffNum(v);
            d.sample = false;
          }),
        ),
      ),
      FfSection(ffText('ff_category_limits', 'Kateqoriya limitləri'), top: 4),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final c in kFfCategories)
            FfField(
              fieldKey: ValueKey('ff-limit-${c.key}'),
              label: c.name,
              labelWidget: Row(children: [FfDot(c.color), const SizedBox(width: 8), Text(c.name)]),
              controller: _c('lim_${c.key}'),
              unit: '₼',
              onChanged: (v) => _store.updateMoney((d, _) {
                d.limits[c.key] = ffNum(v) < 0 ? 0 : ffNum(v);
                d.sample = false;
              }),
            ),
          FfResult(
            resultKey: const ValueKey('ff-limit-summary'),
            child: ffResultRows([
              (ffText('ff_limits_total', 'Limitlərin cəmi'), ffMoney(sum.total), null),
              (
                sum.rest >= 0 ? ffText('ff_left_for_savings', 'Yığım və ehtiyat üçün qalır') : ffText('ff_limits_exceed', 'Limitlər gəliri keçir'),
                ffMoney(sum.rest.abs()),
                sum.rest < 0 ? V4.primaryText : V4.greenInk,
              ),
              if (sum.savingsShare != null) (ffText('ff_savings_share', 'Gəlirin yığım payı'), '${sum.savingsShare}%', null),
            ]),
          ),
        ]),
      ),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_manage_data', 'Məlumatı idarə et'), style: V4.t(15, weight: FontWeight.w700)),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 10),
            child: Text(ffText('ff_all_local', 'Bütün məlumat bu telefonda saxlanılır.'), style: ffSmall()),
          ),
          FfGhost(
            top: 0,
            buttonKey: const ValueKey('ff-reset'),
            label: ffText('ff_reset_all', 'Hamısını sil və sıfırdan başla'),
            onTap: () => _confirmReset(),
          ),
          if (ref.read(familyFinanceDemoDataProvider)) FfGhost(label: ffText('ff_load_sample', 'Nümunə məlumatı yüklə'), onTap: () => _reset(sample: true)),
        ]),
      ),
    ]);
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        content: Text(ffText('ff_reset_confirm', 'Bütün xərclər, hədəflər və ödənişlər silinsin?')),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel)),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: Text(MaterialLocalizations.of(dialog).okButtonLabel)),
        ],
      ),
    );
    if (ok == true && mounted) _reset(sample: false);
  }

  /// `data-reset`.
  void _reset({required bool sample}) {
    _store.resetMoney(sample: sample);
    _go(sample ? FfScreen.money : FfScreen.limits);
    _toast(sample ? ffText('ff_sample_loaded', 'Nümunə məlumat yükləndi') : ffText('ff_reset_done', 'Sıfırlandı. Gəliri və limitləri yazın'));
  }

  // ── goals ──

  Widget _goalsScreen(FfMoneyData d, DateTime now) {
    final free = d.income - ffLimitsTotal(d);
    final needAll = ffGoalsNeed(d, now);
    return _page(title: ffText('ff_my_goals', 'Hədəflərim'), children: [
      FfHeading(ffText('ff_savings', 'Yığım'), ffText('ff_goals_h', 'hədəfləri')),
      if (d.goals.isNotEmpty)
        FfCard(
          hero: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FfKpis([
              (ffText('ff_collected', 'Toplanıb'), ffKpiText(ffMoney(ffSum(d.goals.map((g) => g.saved))))),
              (ffText('ff_needed_month', 'Ayda lazımdır'), ffKpiText(ffMoney(needAll))),
            ]),
            if (d.income != 0)
              needAll > free
                  ? FfAlert(
                      text: ffText('ff_goals_tight', 'Planınızda yığım üçün ayda {amount} qalır. Hədəf tarixlərini uzatmağı və ya limitləri azaltmağı düşünün.',
                          {'amount': ffMoney(free < 0 ? 0 : free)}))
                  : FfAlert(
                      ok: true,
                      icon: 'check',
                      text: ffText('ff_goals_ok', 'Planınız bütün hədəflərə çatmağa imkan verir: ayda {amount} qalır.', {'amount': ffMoney(free)})),
          ]),
        ),
      for (final g in d.goals) _goalCard(g, now),
      FfSection(ffText('ff_new_goal', 'Yeni hədəf')),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FfChips(children: [
            for (final n in [
              ffText('ff_gname_bagca', 'Bağça'),
              ffText('ff_gname_school', 'Məktəb'),
              ffText('ff_gname_edu', 'Təhsil'),
              ffText('ff_gname_emerg', 'Ehtiyat fondu'),
              ffText('ff_gname_trip', 'Səyahət'),
            ])
              FfChip(label: n, onTap: () => _c('gn').text = n),
          ]),
          FfField(fieldKey: const ValueKey('ff-goal-name'), label: ffText('ff_name', 'Ad'), controller: _c('gn'), numeric: false, hint: ffText('ff_goal_name_hint', 'məsələn, bağça')),
          FfTwo(children: [
            FfField(fieldKey: const ValueKey('ff-goal-target'), label: ffText('ff_amount', 'Məbləğ'), controller: _c('gt'), unit: '₼'),
            FfField(label: ffText('ff_duration', 'Müddət'), controller: _c('gm'), unit: ffText('ff_month_unit', 'ay'), hint: '12', integer: true),
          ]),
          const SizedBox(height: 4),
          FfCta(
            label: ffText('ff_create_goal', 'Hədəfi yarat'),
            buttonKey: const ValueKey('ff-goal-create'),
            onTap: () {
              final err = _store.updateMoney((d, now) =>
                  ffAddGoal(d, name: _c('gn').text, target: ffNum(_c('gt').text), months: ffRound(ffNum(_c('gm').text)), now: now));
              if (err != null) {
                _toast(err);
                return;
              }
              _c('gn').clear();
              _c('gt').clear();
              _c('gm').clear();
              _toast(ffText('ff_goal_created', 'Hədəf yaradıldı'));
            },
          ),
        ]),
      ),
      FfDisclaimer(ffText('ff_goals_disc', 'Hesablama faizsiz aparılır. Yığım məhsulunun şərtlərini bankdan yazılı soruşun.')),
    ]);
  }

  Widget _goalCard(FfGoal g, DateTime now) {
    final pc = g.target > 0 ? (g.saved / g.target).clamp(0.0, 1.0) : 1.0;
    final ml = ffMonthsTo(g.due, now);
    final need = ffGoalNeed(g, now);
    final last = g.history.isEmpty ? null : g.history.last;
    return FfCard(
      key: ValueKey('ff-goal-${g.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(g.name, style: V4.t(17, weight: FontWeight.w700, height: 1.3))),
          FfDeleteButton(
            label: ffText('ff_goal_delete', 'Hədəfi sil'),
            onTap: () {
              _store.updateMoney((d, _) => d.goals.removeWhere((x) => x.id == g.id));
              _toast(ffText('ff_goal_deleted', 'Hədəf silindi'));
            },
          ),
        ]),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(ffMoney(g.saved), style: ffBig(size: 26))),
          Text('/ ${ffMoney(g.target)}', style: ffSmall()),
        ]),
        FfBar(pc, color: V4.greenInk),
        if (g.done)
          Text(ffText('ff_goal_reached', 'Hədəfə çatdınız!'), style: ffSmall())
        else
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${ffYmName(g.due)} · '),
              TextSpan(text: ml > 0 ? ffText('ff_months_left', '{n} ay qalıb', {'n': ml}) : ffText('ff_date_passed', 'tarix keçib')),
              TextSpan(text: ' · ${ffText('ff_per_month_pre', 'ayda')} '),
              TextSpan(text: ffMoney(need), style: const TextStyle(fontWeight: FontWeight.w700, color: V4.ink)),
              TextSpan(text: ' ${ffText('ff_per_month_post', 'ayırsanız, vaxtında çatırsınız')}'),
            ]),
            style: ffSmall(),
          ),
        if (!g.done)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: V4.surfaceSoft, borderRadius: BorderRadius.circular(99)),
                  child: TextField(
                    key: ValueKey('ff-goal-in-${g.id}'),
                    controller: _c('gin_${g.id}'),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    style: V4.t(15, weight: FontWeight.w600, height: 1.3),
                    cursorColor: V4.primary,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: ffText('ff_amount_hint', 'Məbləğ, ₼'),
                      hintStyle: V4.t(15, weight: FontWeight.w600, color: kFfInk3, height: 1.3),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FfTap(
                key: ValueKey('ff-goal-add-${g.id}'),
                onTap: () {
                  final a = ffNum(_c('gin_${g.id}').text);
                  final err = _store.updateMoney((d, now) => ffDepositToGoal(d, g.id, a, now));
                  if (err != null) {
                    _toast(err);
                    return;
                  }
                  _c('gin_${g.id}').clear();
                  final reached = g.saved + a >= g.target;
                  _toast(reached
                      ? ffText('ff_goal_hit', '“{name}” hədəfinə çatdınız!', {'name': g.name})
                      : ffText('ff_added', '{amount} əlavə olundu', {'amount': ffMoney(a)}));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(99)),
                  child: Text(ffText('ff_add', 'Əlavə et'), style: V4.t(13, weight: FontWeight.w700, color: V4.onPrimary, height: 1.2)),
                ),
              ),
            ]),
          ),
        if (last != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                ffText('ff_last_deposit', 'Son əlavə: {amount}, {date} · cəmi {n} dəfə',
                    {'amount': ffMoney(last.amount), 'date': ffDayMonth(last.date), 'n': g.history.length}),
                style: ffSmall()),
          ),
      ]),
    );
  }

  // ── monthly payments ──

  Widget _billsScreen(FfMoneyData d, DateTime now) {
    final tot = ffSum(d.bills.map((b) => b.amount));
    final paid = [for (final b in d.bills) if (ffBillPaid(b, now)) b];
    final paidSum = ffSum(paid.map((b) => b.amount));
    return _page(title: ffText('ff_bills', 'Ödənişlər'), children: [
      FfHeading(ffText('ff_monthly', 'Aylıq'), ffText('ff_bills_h', 'ödənişlər')),
      FfCard(
        hero: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FfKpis([
            (ffText('ff_monthly_total', 'Aylıq cəmi'), ffKpiText(ffMoney(tot))),
            (ffText('ff_paid_count', 'Bu ay ödənilib'), ffKpiText('${paid.length} / ${d.bills.length}')),
          ]),
          FfBar(tot > 0 ? paidSum / tot : 0, color: V4.greenInk),
          Text(ffText('ff_bills_left', 'Qalan: {amount}. “Ödədim” düyməsi xərci avtomatik əlavə edir.', {'amount': ffMoney(tot - paidSum)}), style: ffSmall()),
        ]),
      ),
      FfCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: d.bills.isEmpty
            ? Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(ffText('ff_no_bills', 'Hələ ödəniş yoxdur.'), style: ffMuted()))
            : Column(children: ffRuledRows([for (final b in ffBillsOrdered(d, now)) _billRow(b, now)])),
      ),
      if (d.bills.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, runSpacing: 2, children: [
            Text(ffText('ff_delete_bill_hint', 'Ödənişi silmək üçün:'), style: ffSmall()),
            for (final (i, b) in d.bills.indexed) ...[
              if (i > 0) Text('·', style: ffSmall()),
              _link(b.name, () {
                _store.updateMoney((d, _) => d.bills.removeWhere((x) => x.id == b.id));
                _toast(ffText('ff_bill_deleted', 'Ödəniş silindi'));
              }, key: ValueKey('ff-bill-del-${b.id}')),
            ],
          ]),
        ),
      FfSection(ffText('ff_new_bill', 'Yeni ödəniş')),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FfChips(children: [
            FfChip(label: ffText('ff_every_month', 'Hər ay'), selected: _bk == 'bill', onTap: () => _set(() => _bk = 'bill')),
            FfChip(key: const ValueKey('ff-bill-inst'), label: ffText('ff_instalment', 'Taksit'), selected: _bk == 'inst', onTap: () => _set(() => _bk = 'inst')),
          ]),
          FfField(
            fieldKey: const ValueKey('ff-bill-name'),
            label: ffText('ff_name', 'Ad'),
            controller: _c('bn'),
            numeric: false,
            hint: _bk == 'inst' ? ffText('ff_bill_hint_inst', 'məsələn, soyuducu') : ffText('ff_bill_hint', 'məsələn, internet'),
          ),
          FfTwo(children: [
            FfField(fieldKey: const ValueKey('ff-bill-amount'), label: ffText('ff_amount', 'Məbləğ'), controller: _c('ba'), unit: '₼'),
            FfField(fieldKey: const ValueKey('ff-bill-day'), label: ffText('ff_day_of_month', 'Ayın günü'), controller: _c('bd'), hint: '1-28', integer: true),
          ]),
          if (_bk == 'inst')
            FfField(
                fieldKey: const ValueKey('ff-bill-months'),
                label: ffText('ff_months_remaining', 'Neçə ay qalıb'),
                controller: _c('bm'),
                unit: ffText('ff_month_unit', 'ay'),
                hint: '12',
                integer: true),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(ffText('ff_category', 'Kateqoriya'), style: ffSmall(weight: FontWeight.w600)),
          ),
          FfChips(children: [
            for (final c in kFfCategories) FfChip(label: c.name, selected: _bc == c.key, onTap: () => _set(() => _bc = c.key)),
          ]),
          FfCta(
            label: ffText('ff_add_bill', 'Ödənişi əlavə et'),
            buttonKey: const ValueKey('ff-bill-create'),
            onTap: () {
              final err = _store.updateMoney((d, now) => ffAddBill(d,
                  name: _c('bn').text,
                  amount: ffNum(_c('ba').text),
                  day: ffRound(ffNum(_c('bd').text)),
                  cat: _bc,
                  kind: _bk,
                  months: ffRound(ffNum(_c('bm').text)),
                  now: now));
              if (err != null) {
                _toast(err);
                return;
              }
              for (final k in const ['bn', 'ba', 'bd', 'bm']) {
                _c(k).clear();
              }
              _toast(ffText('ff_bill_added', 'Ödəniş əlavə olundu'));
            },
          ),
        ]),
      ),
    ]);
  }

  // ── monthly report ──

  Widget _reportScreen(FfMoneyData d, DateTime now) {
    final s = ffStats(d, now);
    final pb = ffSumByCategory(ffTxInMonth(d, ffAddMonths(now, -1)));
    final psp = ffSum(pb.values);
    var mx = 1.0;
    for (final c in kFfCategories) {
      mx = [mx, s.byCategory[c.key]!, pb[c.key]!].reduce((a, b) => a > b ? a : b);
    }
    final rest = d.income - s.projection;
    return _page(title: ffText('ff_monthly_report', 'Aylıq hesabat'), children: [
      FfHeading(ffMonthName(now.month), ffText('ff_report_h', 'hesabatı')),
      FfCard(
        hero: true,
        child: FfKpis([
          (ffText('ff_this_month_spent', 'Bu ay xərc'), ffKpiText(ffMoney(s.spent))),
          (ffText('ff_last_month', 'Keçən ay'), ffKpiText(ffMoney(psp))),
          (ffText('ff_month_end_proj', 'Ay sonu proqnozu'), ffKpiText(ffMoney(s.projection))),
          (ffText('ff_left_proj', 'Yığıma qalır (proqnoz)'), ffKpiText(ffMoney(rest), color: rest < 0 ? V4.primaryText : V4.greenInk)),
        ]),
      ),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_cats_compare', 'Kateqoriyalar: bu ay və keçən ay'), style: V4.t(15, weight: FontWeight.w700)),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: FfLegend([(V4.primary, ffText('ff_this_month', 'Bu ay')), (kFfInk3, ffMonthName(now.month == 1 ? 12 : now.month - 1))]),
          ),
          for (final c in kFfCategories)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(c.name, style: ffSmall(color: V4.ink, weight: FontWeight.w700))),
                  Text('${ffMoney(s.byCategory[c.key]!)} · ${ffMoney(pb[c.key]!)}', style: ffSmall()),
                ]),
                FfBar(s.byCategory[c.key]! / mx, height: 7, margin: const EdgeInsets.only(top: 8)),
                FfBar(pb[c.key]! / mx, height: 7, color: kFfInk3, margin: const EdgeInsets.only(top: 3)),
              ]),
            ),
          Text(ffText('ff_report_days', 'Bu ay {n} günün məlumatıdır; keçən ay tam aydır.', {'n': now.day}), style: ffSmall()),
        ]),
      ),
      FfSection(ffText('ff_what_we_see', 'Nə görürük?')),
      FfCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Column(
          children: ffRuledRows([
            for (final ins in ffInsights(d, now))
              Row(children: [
                FfIconBox(icon: ins.icon, tint: V4.lavTint, ink: V4.lavInk, size: 36, radius: 12, iconSize: 18),
                const SizedBox(width: 10),
                Expanded(child: FfRich(ins.text, style: V4.t(14, height: 1.45))),
              ]),
          ]),
        ),
      ),
      FfCta(
        label: ffText('ff_copy_report', 'Hesabatı kopyala'),
        buttonKey: const ValueKey('ff-copy-report'),
        onTap: () async {
          final ok = await _copy(ffReportText(ref.read(familyFinanceStoreProvider).money, _now));
          if (!mounted) return;
          _toast(ok ? ffText('ff_copied', 'Hesabat kopyalandı') : ffText('ff_copy_failed', 'Kopyalamaq alınmadı'));
        },
      ),
      FfGhost(label: ffText('ff_budget_lessons', 'Büdcə dərslərinə bax'), onTap: () => _openModule(0)),
      FfDisclaimer(ffText('ff_report_disc', 'Hesabat yalnız bu telefondakı qeydlərə əsaslanır və maliyyə məsləhəti deyil.')),
    ]);
  }
}

/// Lessons of module [i] the user finished.
int _modDone(int i, FfModule m, FfProgress p) => [for (var j = 0; j < m.lessons.length; j++) if (p.done.contains('$i-$j')) j].length;
