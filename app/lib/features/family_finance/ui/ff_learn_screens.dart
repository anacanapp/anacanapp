// Ported from: the "Ailə maliyyəsi" v4 prototype (mod(), pageBody(), read(), done(), gloss() and the lesson click
//              handlers: data-les, data-prev, data-nextpg, data-ans, data-ck)
part of 'family_finance_tool.dart';

extension _FfLearnScreens on _FfToolState {
  // ── module ──

  Widget _moduleScreen(FfProgress p) {
    final mods = ffModules();
    final m = mods[_mod];
    final dn = _modDone(_mod, m, p);
    final next = [for (var j = 0; j < m.lessons.length; j++) if (!p.done.contains('$_mod-$j')) j].firstOrNull;
    final tools = <String>{
      for (final l in m.lessons)
        for (final pg in l.pages)
          if (pg.tool != null) pg.tool!,
    }.toList();
    final minutes = m.lessons.fold(0, (a, l) => a + l.minutes);
    final sponsorName = ref.read(familyFinanceSponsorNameProvider);
    return _page(title: ffText('ff_module', 'Modul'), children: [
      FfCard(
        hero: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FfIconBox(icon: m.icon, tint: m.tint, ink: m.ink),
            const Spacer(),
            if (_sponsor) const FfSponsorTag(),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Semantics(header: true, child: Text(m.name, style: V4.t(26, weight: FontWeight.w700, height: 1.15))),
          ),
          Text(m.description, style: ffMuted()),
          FfBar(m.lessons.isEmpty ? 0 : dn / m.lessons.length),
          Text(ffText('ff_mod_stats', '{d} / {n} dərs · {min} dəqiqə', {'d': dn, 'n': m.lessons.length, 'min': minutes}), style: ffSmall()),
        ]),
      ),
      // The partner card (logo + name) is a sponsor slot: shown only when the slots are on and a partner is named.
      if (_sponsor && sponsorName != null && sponsorName.isNotEmpty)
        FfCard(
          child: Row(children: [
            V4DashedBorder(
              color: kFfInk3,
              radius: 9,
              width: 1.5,
              child: SizedBox(width: 64, height: 30, child: Center(child: Text('LOGO', style: V4.t(10, weight: FontWeight.w700, color: V4.soft)))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ffText('ff_partner', 'Tərəfdaş: {name}', {'name': sponsorName}), style: V4.t(14, weight: FontWeight.w700)),
                Text(ffText('ff_partner_text', 'Bu modul tərəfdaşın dəstəyi ilə hazırlanıb. Mətnlər Anacan redaksiyasının yoxlamasından keçir.'), style: ffSmall()),
              ]),
            ),
          ]),
        ),
      FfSection(ffText('ff_lessons', 'Dərslər'), top: 6),
      FfCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        child: Column(
          children: ffRuledRows(padding: const EdgeInsets.symmetric(vertical: 14), [
            for (final (j, l) in m.lessons.indexed) _lessonRow(j, l, p.done.contains('$_mod-$j')),
          ]),
        ),
      ),
      if (tools.isNotEmpty) ...[
        FfSection(ffText('ff_module_tools', 'Bu modulun alətləri'), top: 6),
        Padding(padding: const EdgeInsets.only(bottom: 16), child: FfGrid(children: [for (final id in tools) _calcTile(id)])),
      ],
      FfCta(
        buttonKey: const ValueKey('ff-mod-cta'),
        label: next == null ? ffText('ff_read_again', 'Yenidən oxu') : dn > 0 ? ffText('ff_continue', 'Davam et') : ffText('ff_start', 'Başla'),
        onTap: () => _openLesson(next ?? 0),
      ),
    ]);
  }

  Widget _lessonRow(int j, FfLesson l, bool ok) {
    final hasQuiz = l.pages.any((p) => p.quiz != null), hasTool = l.pages.any((p) => p.tool != null);
    return FfTap(
      key: ValueKey('ff-les-$j'),
      onTap: () => _openLesson(j),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: ok ? V4.primary : V4.surfaceSoft, shape: BoxShape.circle),
          child: ok ? const FfIcon('check', size: 16, color: V4.onPrimary, stroke: 3) : Text('${j + 1}', style: V4.t(14, weight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.title, style: V4.t(15, weight: FontWeight.w600, height: 1.35)),
            Text(
              [
                ffText('ff_min_short', '{n} dəq', {'n': l.minutes}),
                ffText('ff_cards', '{n} kart', {'n': l.pages.length}),
                if (hasQuiz) ffText('ff_test_lower', 'test'),
                if (hasTool) ffText('ff_tool_lower', 'alət'),
              ].join(' · '),
              style: ffSmall(),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        const FfIcon('next', color: kFfInk3),
      ]),
    );
  }

  // ── lesson reader ──

  Widget _readScreen(FfProgress p) {
    final m = ffModules()[_mod];
    final l = m.lessons[_les];
    final pg = l.pages[_pg];
    final last = _pg == l.pages.length - 1;
    final key = '$_mod-$_les-$_pg';
    return _page(title: l.title, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          for (var i = 0; i < l.pages.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i <= _pg ? V4.primary : const V4Color(0x1F2A1A1F, Color(0x26FFFFFF)),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ],
        ]),
      ),
      FfCard(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 340),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (_sponsor) const FfSponsorTag(),
              const Spacer(),
              const FfIcon('clock', size: 14, color: V4.soft),
              const SizedBox(width: 4),
              Text(ffText('ff_read_meta', '{min} dəq · {i}/{n}', {'min': l.minutes, 'i': _pg + 1, 'n': l.pages.length}), style: ffSmall()),
            ]),
            ..._pageBody(pg, key, p),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 0),
        child: Row(children: [
          Visibility(
            visible: _pg > 0,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: V4RoundButton(
              size: 56,
              semanticLabel: ffText('ff_prev', 'Əvvəlki'),
              shadow: kFfShadow,
              onTap: () {
                _pg = _pg > 0 ? _pg - 1 : 0;
                _go(FfScreen.read);
              },
              child: const FfIcon('back'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FfCta(
              buttonKey: const ValueKey('ff-next-page'),
              label: last ? ffText('ff_finish_lesson', 'Dərsi bitir') : ffText('ff_next', 'Davam'),
              onTap: () {
                if (!last) {
                  _pg++;
                  _go(FfScreen.read);
                  return;
                }
                _store.updateProgress((p) => p.copyWith(done: {...p.done, '$_mod-$_les'}));
                _go(FfScreen.done);
              },
            ),
          ),
        ]),
      ),
      FfDisclaimer(ffText('ff_read_footer', '{module} · Dərs {i} / {n}.', {'module': m.name, 'i': _les + 1, 'n': m.lessons.length})),
    ]);
  }

  /// `pageBody(pg, key)`.
  List<Widget> _pageBody(FfPage pg, String key, FfProgress p) {
    final kind = pg.quiz != null
        ? ffText('ff_kind_test', 'Test')
        : pg.myth != null
            ? ffText('ff_kind_myth', 'Mif və fakt')
            : pg.tool != null
                ? ffText('ff_kind_tool', 'Alət')
                : pg.checklist != null
                    ? ffText('ff_kind_check', 'Yoxlama siyahısı')
                    : null;
    final body = V4.t(16, height: 1.45);
    return [
      if (kind != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(cssUpper(kind), style: V4.t(11, weight: FontWeight.w800, color: V4.primaryText, ls: 0.08)),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 12),
        child: Semantics(header: true, child: Text(pg.heading, style: V4.t(25, weight: FontWeight.w700, ls: -0.01, height: 1.15))),
      ),
      if (pg.text != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: FfRich(pg.text!, style: body)),
      if (pg.story != null)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: V4.lavTint, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(cssUpper(pg.example ? ffText('ff_example', 'Nümunə') : ffText('ff_good_to_know', 'Bilmək faydalıdır')),
                  style: V4.t(12, weight: FontWeight.w700, color: V4.lavInk, ls: 0.06)),
            ),
            FfRich(pg.story!, style: V4.t(15, height: 1.45)),
          ]),
        ),
      if (pg.tips != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(children: [for (final (i, t) in pg.tips!.indexed) _numbered(i + 1, t)]),
        ),
      if (pg.table != null) _table(pg.table!),
      if (pg.myth != null) ...[
        _mythBox(ffText('ff_myth', 'Mif'), pg.myth!, V4.surfaceSoft, V4.soft),
        _mythBox(ffText('ff_fact', 'Fakt'), pg.fact ?? '', V4.greenTint, V4.greenInk),
      ],
      if (pg.checklist != null) ...[
        Column(
          children: ffRuledRows(padding: const EdgeInsets.symmetric(vertical: 10), [
            for (final (i, c) in pg.checklist!.indexed) _checkRow('$key-$i', c, p.checks.contains('$key-$i')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              ffText('ff_checked', '{n} / {total} qeyd olunub',
                  {'n': [for (var i = 0; i < pg.checklist!.length; i++) if (p.checks.contains('$key-$i')) i].length, 'total': pg.checklist!.length}),
              style: ffSmall()),
        ),
      ],
      if (pg.tool != null) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(ffText('ff_tool_intro', 'Öz rəqəmlərinizi yazın. Məlumat telefonunuzdan çıxmır.'), style: ffMuted()),
        ),
        ..._calcForm(pg.tool!),
        FfResult(resultKey: ValueKey('ff-res-${pg.tool}'), child: _calcResult(pg.tool!)),
      ],
      if (pg.quiz != null) ..._quiz(pg.quiz!, key, p.answers[key]),
      if (pg.sponsorNote != null && _sponsor) _blueNote(pg.sponsorNote!),
      if (!ffIsPlaceholder(pg.placeholder)) _blueNote(pg.placeholder!),
    ];
  }

  Widget _blueNote(String text) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: V4.blueTint, borderRadius: BorderRadius.circular(16)),
        child: Text(text, style: V4.t(13, weight: FontWeight.w600, color: V4.blueInk, height: 1.45)),
      );

  /// `.tips li`.
  Widget _numbered(int n, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
            child: Text('$n', style: V4.t(13, weight: FontWeight.w700, color: V4.primaryText, height: 1)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: FfRich(text, style: V4.t(15, height: 1.45)))),
        ]),
      );

  Widget _table(List<List<String>> rows) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            for (final (ri, r) in rows.indexed)
              TableRow(
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: V4.line))),
                children: [
                  for (final (ci, c) in r.indexed)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: ri == 0 ? 6 : 9),
                      child: Text(c,
                          style: ri == 0
                              ? V4.t(11, weight: FontWeight.w700, color: V4.soft, height: 1.3)
                              : V4.t(13, weight: ci == 0 ? FontWeight.w700 : FontWeight.w400, height: 1.4)),
                    ),
                ],
              ),
          ],
        ),
      );

  Widget _mythBox(String label, String text, Color bg, Color labelColor) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(cssUpper(label), style: V4.t(11, weight: FontWeight.w700, color: labelColor, ls: 0.08)),
          const SizedBox(height: 2),
          FfRich(text, style: V4.t(15, height: 1.45)),
        ]),
      );

  Widget _checkRow(String id, String text, bool on) => FfTap(
        key: ValueKey('ff-ck-$id'),
        onTap: () => _store.updateProgress((p) => p.copyWith(checks: on ? ({...p.checks}..remove(id)) : {...p.checks, id})),
        child: Semantics(
          checked: on,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? V4.primary : null,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: on ? V4.primary : kFfInk3, width: 2),
              ),
              child: on ? const FfIcon('check', size: 14, color: V4.onPrimary, stroke: 3.5) : null,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: V4.t(15, color: on ? V4.soft : V4.ink, height: 1.45))),
          ]),
        ),
      );

  List<Widget> _quiz(FfQuiz q, String key, int? answer) {
    final answered = answer != null;
    final right = answer == q.correct;
    return [
      Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(q.question, style: V4.t(16, weight: FontWeight.w600, height: 1.45))),
      for (final (i, o) in q.answers.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FfTap(
            key: ValueKey('ff-ans-$key-$i'),
            onTap: answered ? null : () => _store.updateProgress((p) => p.copyWith(answers: {...p.answers, key: i})),
            child: () {
              final ok = answered && i == q.correct, no = answered && !ok && i == answer;
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  color: ok ? V4.greenTint : no ? V4.coralTint : V4.surfaceSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ok ? V4.greenInk : no ? V4.primaryText : const Color(0x00000000), width: 2),
                ),
                child: Text(o, style: V4.t(15, weight: FontWeight.w600, color: ok ? V4.greenInk : no ? V4.primaryText : V4.ink, height: 1.4)),
              );
            }(),
          ),
        ),
      if (answered)
        Container(
          key: const ValueKey('ff-quiz-feedback'),
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: right ? V4.greenTint : V4.coralTint, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(right ? ffText('ff_correct', 'Düzdür!') : ffText('ff_look_again', 'Bir daha baxaq'), style: V4.t(14, weight: FontWeight.w700, height: 1.45)),
            const SizedBox(height: 2),
            Text(q.explanation, style: V4.t(14, height: 1.45)),
          ]),
        ),
    ];
  }

  // ── lesson finished ──

  Widget _doneScreen(FfProgress p) {
    final m = ffModules()[_mod];
    final l = m.lessons[_les];
    final dn = _modDone(_mod, m, p);
    final next = [for (var j = 0; j < m.lessons.length; j++) if (!p.done.contains('$_mod-$j')) j].firstOrNull;
    final qs = [for (final (i, pg) in l.pages.indexed) if (pg.quiz != null) (pg.quiz!, '$_mod-$_les-$i')];
    final ok = qs.where((e) => p.answers[e.$2] == e.$1.correct).length;
    final tool = l.pages.where((pg) => pg.tool != null).firstOrNull?.tool;
    final share = m.lessons.isEmpty ? 0.0 : dn / m.lessons.length;
    return _page(title: ffText('ff_lesson_done', 'Dərs tamamlandı'), children: [
      Center(
        child: Container(
          width: 110,
          height: 110,
          margin: const EdgeInsets.only(top: 14, bottom: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: V4.primary, shape: BoxShape.circle, boxShadow: [v4Shadow(18, 36, const V4Color(0x59D93A40, Color(0x59000000)))]),
          child: const FfIcon('check', size: 52, color: V4.onPrimary, stroke: 2.5),
        ),
      ),
      FfHeading(ffText('ff_great', 'Əla'), ffText('ff_lesson_over', 'dərs bitdi!'), bottom: 8, center: true),
      Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(l.title, textAlign: TextAlign.center, style: ffMuted())),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          FfBadge(icon: 'award', label: ffText('ff_lessons_short', '{d} / {n} dərs', {'d': dn, 'n': m.lessons.length})),
          if (qs.isNotEmpty)
            FfBadge(icon: 'star', label: ffText('ff_test_score', 'Test: {ok} / {n}', {'ok': ok, 'n': qs.length}), bg: V4.greenTint, fg: V4.greenInk),
        ]),
      ),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ffText('ff_remember', 'Yadda saxlayın'), style: V4.t(16, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final (i, k) in l.keyPoints.indexed) _numbered(i + 1, k),
        ]),
      ),
      FfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FfBar(share, margin: const EdgeInsets.only(bottom: 8)),
          Text(ffText('ff_module_pct', 'Modulun {pct}%-i tamamlanıb', {'pct': ffRound(share * 100)}), style: ffSmall()),
        ]),
      ),
      if (next != null)
        FfCta(
          buttonKey: const ValueKey('ff-next-lesson'),
          label: ffText('ff_next_lesson', 'Növbəti dərs: {title}', {'title': m.lessons[next].title}),
          onTap: () => _openLesson(next),
        )
      else
        FfCta(label: ffText('ff_other_modules', 'Digər modullara bax'), onTap: () => _go(FfScreen.hub)),
      if (tool != null) FfGhost(label: ffText('ff_reopen_tool', 'Aləti yenidən aç: {name}', {'name': ffCalcName(tool)}), onTap: () => _openTool(tool)),
      FfGhost(label: ffText('ff_back_to_section', 'Bölməyə qayıt'), onTap: () => _go(FfScreen.hub)),
    ]);
  }

  // ── glossary ──

  Widget _glossScreen() {
    final q = _fold(_c('gq').text);
    final terms = [for (final g in ffGlossary()) if (q.isEmpty || _fold(g.$1).contains(q) || _fold(g.$2).contains(q)) g];
    return _page(title: ffText('ff_glossary_short', 'Lüğət'), children: [
      FfHeading(ffText('ff_finance', 'Maliyyə'), ffText('ff_glossary_h', 'lüğəti')),
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(99), boxShadow: kFfShadow),
        child: Row(children: [
          const FfIcon('search', size: 18, color: V4.soft),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const ValueKey('ff-gloss-search'),
              controller: _c('gq'),
              onChanged: (_) => _set(() {}),
              style: V4.t(14, height: 1.3),
              cursorColor: V4.primary,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: ffText('ff_search_term', 'Termin axtarın…'),
                hintStyle: V4.t(14, color: V4.soft, height: 1.3),
              ),
            ),
          ),
        ]),
      ),
      FfCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        child: terms.isEmpty
            ? Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(ffText('ff_no_terms', 'Termin tapılmadı.'), style: ffMuted()))
            : Column(
                children: ffRuledRows(padding: const EdgeInsets.symmetric(vertical: 14), [
                  for (final (a, b) in terms)
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a, style: V4.t(15, weight: FontWeight.w700, height: 1.4)),
                      const SizedBox(height: 6),
                      Text(b, style: V4.t(14, color: V4.soft, height: 1.45)),
                    ]),
                ]),
              ),
      ),
      FfDisclaimer(ffText('ff_gloss_disc', 'Təriflər sadələşdirilib. Məhsulun dəqiq şərtləri müqavilədə yazılır.')),
    ]);
  }
}
