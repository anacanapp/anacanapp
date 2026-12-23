/* İnsan resursları paneli (anacan.az/website/biznes/panel/): the company programme seen by the employer's HR users.
   Shows only counts: places used, joins per month, join codes and the life-stage split with k-anonymity (k = 10,
   computed in the database: corporate_hr_overview_v1). No names, e-mails or health data reach this page.
   Codes: create, switch off, copy link, QR image. Leavers: the work e-mail is hashed (sha256) in the browser and the
   answer is the same whether or not the person had joined. Exports: CSV of the counts and a printable report (ESG). */
(function () {
  'use strict';
  var A = window.AnacanAccount;
  var $ = function (id) { return document.getElementById(id); };
  var app = $('app');
  var report = $('report');
  var accounts = [];
  var current = null;
  var data = null;
  var busy = false;

  var PACKAGE = { basic: 'Əsas', family_friendly: 'Ailəyə dost iş yeri', custom: 'Xüsusi əməkdaşlıq' };
  var STATUS = { active: 'Aktiv', paused: 'Dayandırılıb', ended: 'Bitib' };
  var STAGES = [
    ['flow', 'Tsikl və ailə planlaması'], ['bump', 'Hamiləlik'], ['mommy', 'Körpəli analar'],
    ['partner', 'Atalar və həyat yoldaşları'], ['unknown', 'Mərhələ seçilməyib'],
  ];
  var MONTHS = ['yan', 'fev', 'mar', 'apr', 'may', 'iyn', 'iyl', 'avq', 'sen', 'okt', 'noy', 'dek'];
  var ERRORS = {
    CORP_HR_ONLY: 'Bu hesabın şirkət panelinə icazəsi yoxdur.',
    CORP_LOGIN: 'Yenidən daxil olun.',
    CORP_CODE_LIMIT: 'Bir şirkət üçün ən çox 50 kod yaratmaq olar.',
    CORP_EMAIL_INVALID: 'E-poçt ünvanı düzgün deyil.',
  };
  function errorText(e) {
    var m = String((e && (e.message || e)) || '');
    for (var k in ERRORS) if (m.indexOf(k) >= 0) return ERRORS[k];
    return 'Alınmadı. Bir az sonra yenidən yoxlayın.';
  }
  var esc = A.esc;
  function day(v) { return v ? A.day(v) : '—'; }
  function link(code) { return 'https://app.anacan.az/sirket/' + encodeURIComponent(code); }
  function pct(a, b) { return b > 0 ? Math.round((a / b) * 100) : 0; }
  function monthLabel(ym) { var p = String(ym).split('-'); return MONTHS[Number(p[1]) - 1] + ' ' + p[0].slice(2); }

  async function rpc(name, args) {
    var c = await A.withTimeout(A.client(), 10000);
    var res = await A.withTimeout(c.rpc(name, args || {}), 20000);
    if (res.error) throw res.error;
    return res.data;
  }
  async function sha256(text) {
    var buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
    return Array.from(new Uint8Array(buf), function (b) { return b.toString(16).padStart(2, '0'); }).join('');
  }

  // ── Panels ───────────────────────────────────────────────────────────────────────────
  function kpis(d) {
    var left = d.ends_at ? Math.max(0, Math.ceil((new Date(d.ends_at) - Date.now()) / 86400000)) : 0;
    return '<div class="kpis">' +
      '<div class="kpi"><b>' + d.active + ' / ' + d.seats + '</b><span>qoşulan işçi / yer</span></div>' +
      '<div class="kpi"><b>' + pct(d.active, d.seats) + '%</b><span>yerlərin istifadəsi</span></div>' +
      '<div class="kpi"><b>' + esc(PACKAGE[d.package] || d.package) + '</b><span>paket</span></div>' +
      '<div class="kpi"><b>' + (d.live ? left + ' gün' : esc(STATUS[d.status] || d.status)) + '</b><span>' + (d.live ? 'müqavilənin bitməsinə (' + esc(day(d.ends_at)) + ')' : 'proqram hazırda işləmir') + '</span></div>' +
      '</div>';
  }
  function monthsPanel(d) {
    var rows = d.joined_by_month || [];
    var max = rows.reduce(function (m, r) { return Math.max(m, r.joined); }, 0) || 1;
    var bars = rows.map(function (r) {
      return '<div class="bar" title="' + esc(r.month) + ': ' + r.joined + '"><b>' + r.joined + '</b><i style="height:' + Math.max(2, Math.round((r.joined / max) * 100)) + '%"></i><em>' + esc(monthLabel(r.month)) + '</em></div>';
    }).join('');
    return '<section class="panel"><h2>Aylar üzrə qoşulma</h2>' + (rows.length ? '<div class="bars">' + bars + '</div>' : '<p class="empty">Hələ məlumat yoxdur.</p>') + '</section>';
  }
  function stagesPanel(d) {
    var s = d.stages || {};
    var body;
    if (!s.shown) {
      body = '<p class="empty">Qoşulan işçi sayı ' + (s.k || 10) + '-dan az olduğu üçün mərhələ bölgüsü göstərilmir. Bu, kiçik qruplarda heç kimin tanınmaması üçündür.</p>';
    } else {
      var total = d.active || 1;
      body = '<div class="stages">' + STAGES.map(function (st) {
        var n = s.cells ? s.cells[st[0]] : null;
        var hidden = n === null || n === undefined;
        return '<div class="stage"><span>' + esc(st[1]) + '</span><div class="track"><i style="width:' + (hidden ? 0 : pct(n, total)) + '%"></i></div><span class="n">' + (hidden ? '&lt; ' + s.k : n) + '</span></div>';
      }).join('') + '</div><p class="muted" style="margin-top:10px">' + s.k + '-dan az olan qruplar gizlədilir. Bir qrup gizlənəndə, onu hesablamaq olmasın deyə, növbəti kiçik qrup da gizlədilir.</p>';
    }
    return '<section class="panel"><h2>Anonim mərhələ bölgüsü</h2>' + body + '</section>';
  }
  function codesPanel(d) {
    var rows = (d.codes || []).map(function (c) {
      return '<tr><td><code>' + esc(c.code) + '</code>' + (c.is_active ? '' : ' <span class="pill" style="background:var(--soft)">söndürülüb</span>') + '</td>' +
        '<td>' + esc(c.label || '—') + '</td><td>' + c.uses + (c.max_uses ? ' / ' + c.max_uses : '') + '</td>' +
        '<td class="act"><button class="btn" data-copy="' + esc(c.code) + '">Keçid</button> <button class="btn" data-qr="' + esc(c.code) + '">QR</button> ' +
        '<button class="btn" data-toggle="' + esc(c.id) + '" data-on="' + (c.is_active ? '0' : '1') + '">' + (c.is_active ? 'Söndür' : 'Aktiv et') + '</button></td></tr>';
    }).join('');
    return '<section class="panel"><h2>Qoşulma kodları</h2>' +
      '<p class="muted">İşçi kodu tətbiqdə <b>Profil › Şirkət proqramı</b> bölməsinə yazır və ya QR-ı skan edir. ' +
      ((d.domains || []).length ? 'İş e-poçtu (' + esc(d.domains.map(function (x) { return '@' + x; }).join(', ')) + ') ilə də qoşulmaq olar.' : '') + '</p>' +
      (rows ? '<div style="overflow-x:auto"><table class="codes"><thead><tr><th>Kod</th><th>Qeyd</th><th>İstifadə</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>' : '<p class="empty">Hələ kod yoxdur.</p>') +
      '<form class="inline" id="newcode"><label class="field"><span>Qeyd (məs. Bakı ofisi)</span><input name="label" maxlength="80"></label>' +
      '<label class="field"><span>Limit</span><input name="limit" inputmode="numeric" maxlength="6" placeholder="yoxdur"></label>' +
      '<button class="btn" type="submit">Yeni kod</button></form></section>';
  }
  function leaversPanel() {
    return '<section class="panel"><h2>İşdən çıxan əməkdaş</h2>' +
      '<p class="muted">Əməkdaşın iş e-poçtunu yazın. Əgər o, iş e-poçtu ilə qoşulubsa, şirkət Premium-u bağlanır və yer boşalır. ' +
      'Cavab hər halda eynidir, beləliklə panel kimin Anacan istifadə etdiyini göstərmir. E-poçt serverə açıq göndərilmir, yalnız geri açılmayan izi (sha256) gedir.</p>' +
      '<form class="inline" id="release" style="grid-template-columns:minmax(0,1fr) auto"><label class="field"><span>İş e-poçtu</span><input name="email" type="email" autocomplete="off" required></label>' +
      '<button class="btn" type="submit">Yeri boşalt</button></form>' +
      '<p class="muted" style="margin-top:8px">Kodla qoşulan əməkdaşlar üçün kodu söndürə və ya bizə yaza bilərsiniz: info@anacan.az.</p></section>';
  }
  function exportsPanel() {
    return '<section class="panel"><h2>Hesabatlar</h2><p class="muted">Hər iki fayl yalnız ümumi saylardan ibarətdir.</p>' +
      '<div class="actions"><button class="btn" id="csv">Rəqəmlər (CSV)</button><button class="btn" id="print">Sosial məsuliyyət hesabatı (ESG, PDF)</button></div></section>';
  }

  function draw() {
    var d = data;
    var switcher = accounts.length > 1 ? '<label class="acc-switch">Şirkət: <select id="acc">' + accounts.map(function (a) {
      return '<option value="' + esc(a.id) + '"' + (a.id === current ? ' selected' : '') + '>' + esc(a.name) + '</option>';
    }).join('') + '</select></label>' : '';
    app.innerHTML = switcher + '<h2 style="margin:0 0 12px">' + esc(d.name) + '</h2>' + kpis(d) + monthsPanel(d) + stagesPanel(d) + codesPanel(d) + leaversPanel() + exportsPanel() +
      '<p class="muted" style="margin-top:12px">Yenilənib: ' + esc(new Date(d.generated_at).toLocaleString('az-AZ')) + '</p>';
    bind();
  }

  function bind() {
    var acc = $('acc');
    if (acc) acc.addEventListener('change', function () { current = acc.value; load(); });
    app.querySelectorAll('[data-copy]').forEach(function (b) {
      b.addEventListener('click', function () {
        var url = link(b.getAttribute('data-copy'));
        (navigator.clipboard ? navigator.clipboard.writeText(url) : Promise.reject()).then(function () { A.toast('Keçid köçürüldü'); }, function () { window.prompt('Keçid', url); });
      });
    });
    app.querySelectorAll('[data-qr]').forEach(function (b) { b.addEventListener('click', function () { showQr(b.getAttribute('data-qr')); }); });
    app.querySelectorAll('[data-toggle]').forEach(function (b) {
      b.addEventListener('click', async function () {
        if (busy) return; busy = true;
        try { await rpc('corporate_hr_code_toggle_v1', { p_code: b.getAttribute('data-toggle'), p_active: b.getAttribute('data-on') === '1' }); await load(); }
        catch (e) { A.toast(errorText(e), true); } finally { busy = false; }
      });
    });
    $('newcode').addEventListener('submit', async function (ev) {
      ev.preventDefault();
      if (busy) return; busy = true;
      var f = ev.target;
      var limit = parseInt(String(f.limit.value).replace(/\D/g, ''), 10);
      try {
        var r = await rpc('corporate_hr_code_create_v1', { p_account: current, p_label: f.label.value, p_max_uses: limit > 0 ? limit : null });
        A.toast('Yeni kod: ' + r.code); await load();
      } catch (e) { A.toast(errorText(e), true); } finally { busy = false; }
    });
    $('release').addEventListener('submit', async function (ev) {
      ev.preventDefault();
      var email = String(ev.target.email.value || '').trim().toLowerCase();
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) { A.toast(ERRORS.CORP_EMAIL_INVALID, true); return; }
      if (busy) return; busy = true;
      try {
        await rpc('corporate_hr_release_email_v1', { p_account: current, p_email_hash: await sha256(email) });
        ev.target.reset(); A.toast('Qeydə alındı. Bu e-poçtla qoşulan olubsa, yeri boşaldı.'); await load();
      } catch (e) { A.toast(errorText(e), true); } finally { busy = false; }
    });
    $('csv').addEventListener('click', downloadCsv);
    $('print').addEventListener('click', function () { report.innerHTML = reportHtml(data); report.hidden = false; setTimeout(function () { window.print(); }, 50); });
  }

  // ── QR ───────────────────────────────────────────────────────────────────────────────
  function qrCanvas(text, scale) {
    var q = window.qrcodegen.QrCode.encodeText(text, window.qrcodegen.QrCode.Ecc.MEDIUM);
    var border = 3, size = (q.size + border * 2) * scale;
    var c = document.createElement('canvas'); c.width = size; c.height = size;
    var x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, size, size); x.fillStyle = '#1d1516';
    for (var r = 0; r < q.size; r++) for (var col = 0; col < q.size; col++) if (q.getModule(col, r)) x.fillRect((col + border) * scale, (r + border) * scale, scale, scale);
    return c;
  }
  function showQr(code) {
    var url = link(code);
    var canvas = qrCanvas(url, 24);
    var m = document.createElement('div');
    m.className = 'modal'; m.setAttribute('role', 'dialog'); m.setAttribute('aria-modal', 'true');
    m.innerHTML = '<div class="panel qrbox" style="max-width:360px;width:100%"><h2>' + esc(code) + '</h2><div id="qrslot"></div><code style="font-size:12px;word-break:break-all">' + esc(url) + '</code>' +
      '<div class="actions" style="justify-content:center"><a class="btn" id="qrdl" download="anacan-' + esc(code) + '.png">PNG yüklə</a><button class="btn" id="qrclose">Bağla</button></div></div>';
    m.querySelector('#qrslot').appendChild(canvas);
    m.querySelector('#qrdl').href = canvas.toDataURL('image/png');
    var close = function () { m.remove(); };
    m.addEventListener('click', function (e) { if (e.target === m) close(); });
    m.querySelector('#qrclose').addEventListener('click', close);
    document.body.appendChild(m);
  }

  // ── Exports ──────────────────────────────────────────────────────────────────────────
  function csvCell(v) { var s = String(v == null ? '' : v); return /[",\n;]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; }
  function downloadCsv() {
    var d = data, rows = [['Bölmə', 'Göstərici', 'Dəyər']];
    rows.push(['Proqram', 'Şirkət', d.name], ['Proqram', 'Paket', PACKAGE[d.package] || d.package], ['Proqram', 'Yer sayı', d.seats],
      ['Proqram', 'Qoşulan işçi', d.active], ['Proqram', 'Yerlərin istifadəsi (%)', pct(d.active, d.seats)],
      ['Proqram', 'Başlanğıc', day(d.starts_at)], ['Proqram', 'Bitmə', day(d.ends_at)]);
    (d.joined_by_month || []).forEach(function (r) { rows.push(['Aylar üzrə qoşulma', r.month, r.joined]); });
    if (d.stages && d.stages.shown) STAGES.forEach(function (st) { var n = d.stages.cells[st[0]]; rows.push(['Mərhələ (anonim)', st[1], n == null ? '<' + d.stages.k : n]); });
    else rows.push(['Mərhələ (anonim)', 'Göstərilmir', 'qoşulan sayı ' + ((d.stages && d.stages.k) || 10) + '-dan azdır']);
    (d.codes || []).forEach(function (c) { rows.push(['Kod', c.code + (c.label ? ' (' + c.label + ')' : ''), c.uses]); });
    rows.push(['Hesabat', 'Tarix', new Date(d.generated_at).toISOString()]);
    var blob = new Blob(['﻿' + rows.map(function (r) { return r.map(csvCell).join(';'); }).join('\r\n')], { type: 'text/csv;charset=utf-8' });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob); a.download = 'anacan-' + d.name.replace(/[^\w-]+/g, '-').toLowerCase() + '-' + new Date().toISOString().slice(0, 10) + '.csv';
    document.body.appendChild(a); a.click(); setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 500);
  }
  function reportHtml(d) {
    var s = d.stages || {};
    var stageRows = s.shown ? STAGES.map(function (st) { var n = s.cells[st[0]]; return '<tr><td>' + esc(st[1]) + '</td><td>' + (n == null ? '&lt; ' + s.k : n) + '</td></tr>'; }).join('')
      : '<tr><td colspan="2">Qoşulan işçi sayı ' + (s.k || 10) + '-dan az olduğu üçün göstərilmir.</td></tr>';
    var monthRows = (d.joined_by_month || []).map(function (r) { return '<tr><td>' + esc(monthLabel(r.month)) + '</td><td>' + r.joined + '</td></tr>'; }).join('');
    return '<h1>Sosial məsuliyyət hesabatı</h1>' +
      '<p class="small">ESG hesabatının “S” (sosial) bölməsi üçün · ' + esc(d.name) + ' · Anacan iş yerində proqramı · Hazırlanıb: ' + esc(new Date(d.generated_at).toLocaleDateString('az-AZ')) + '</p>' +
      '<h2>1. Proqram</h2><table>' +
      '<tr><td>Paket</td><td>' + esc(PACKAGE[d.package] || d.package) + '</td></tr>' +
      '<tr><td>Müddət</td><td>' + esc(day(d.starts_at)) + ' – ' + esc(day(d.ends_at)) + '</td></tr>' +
      '<tr><td>Təklif olunan yer</td><td>' + d.seats + '</td></tr>' +
      '<tr><td>Qoşulan işçi</td><td>' + d.active + ' (' + pct(d.active, d.seats) + '%)</td></tr>' +
      '<tr><td>Nə verilir</td><td>Anacan Premium: tsikl, hamiləlik, analıq məzuniyyəti və körpənin ilk ili üçün tətbiq; atalar üçün tərəfdaş rejimi</td></tr></table>' +
      '<h2>2. Aylar üzrə qoşulma</h2><table><tr><th>Ay</th><th>Qoşulan</th></tr>' + monthRows + '</table>' +
      '<h2>3. Həyat mərhələsi üzrə anonim bölgü</h2><table><tr><th>Mərhələ</th><th>İşçi sayı</th></tr>' + stageRows + '</table>' +
      '<h2>4. Məxfilik və metodologiya</h2><table>' +
      '<tr><td>Şirkətə nə açılır</td><td>Yalnız ümumi saylar. Ad, e-poçt, tsikl, hamiləlik həftəsi və ya digər sağlamlıq məlumatı açılmır.</td></tr>' +
      '<tr><td>Kiçik qruplar</td><td>' + (s.k || 10) + '-dan az işçidən ibarət qrup gizlədilir; bir qrup gizlənəndə növbəti kiçik qrup da gizlədilir.</td></tr>' +
      '<tr><td>İş e-poçtu</td><td>Açıq saxlanmır; yalnız geri açılmayan izi (sha256) qalır.</td></tr>' +
      '<tr><td>Məlumat mənbəyi</td><td>Anacan proqramının daxili qeydləri, ' + esc(new Date(d.generated_at).toLocaleString('az-AZ')) + ' vəziyyəti.</td></tr></table>' +
      '<p class="small" style="margin-top:18px">Bu hesabat yalnız proqramdakı iştirak sayını göstərir. Sağlamlıq nəticələri və ya iş məhsuldarlığı haqqında iddia deyil. Anacan tibbi məsləhəti əvəz etmir.</p>';
  }

  // ── Boot ─────────────────────────────────────────────────────────────────────────────
  async function load() {
    try { data = await rpc('corporate_hr_overview_v1', { p_account: current }); draw(); }
    catch (e) { app.innerHTML = '<section class="panel"><p class="empty">' + esc(errorText(e)) + '</p></section>'; }
  }
  async function boot() {
    var s = null;
    try { s = await A.session(); } catch (e) { s = null; }
    A.renderWho($('who'), s);
    report.hidden = true;
    if (!s) {
      app.innerHTML = '<div class="panel" style="max-width:440px;margin:0 auto" id="login"></div>';
      A.renderLogin($('login'), { title: 'Daxil olun', subtitle: 'Şirkət panelinə Anacan hesabınızla daxil olun. Hesabınıza icazəni Anacan komandası verir.' });
      return;
    }
    if (await A.needsVerification()) {
      app.innerHTML = '<div class="panel" style="max-width:440px;margin:0 auto" id="verify"></div>';
      A.renderVerify($('verify'), s.user && s.user.email, boot);
      return;
    }
    try { accounts = (await rpc('corporate_hr_accounts_v1')) || []; } catch (e) { accounts = []; }
    if (!accounts.length) {
      app.innerHTML = '<section class="panel" style="max-width:520px;margin:0 auto"><h2>Panelə icazə yoxdur</h2><p class="empty">Bu hesab heç bir şirkət proqramına bağlı deyil. ' +
        'İcazə üçün <a href="mailto:info@anacan.az">info@anacan.az</a> ünvanına yazın və daxil olduğunuz e-poçtu göstərin.</p></section>';
      return;
    }
    if (!current || !accounts.some(function (a) { return a.id === current; })) current = accounts[0].id;
    await load();
  }
  window.addEventListener('afterprint', function () { report.hidden = true; });
  A.onChange(function () { boot(); });
  boot();
})();
