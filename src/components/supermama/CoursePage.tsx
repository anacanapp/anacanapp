// Course page: lessons, free preview, purchase and playback. Access is always decided by the server
// (supermama_course_v1 `playable`, supermama-video for the signed URL, supermama-pay for payments).
import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { CheckCircle2, Info, Lock, Play, ShieldCheck } from 'lucide-react';
import { getPlatform, hasRevenueCatPlugin } from '@/lib/revenuecat';
import { smApi } from '@/lib/supermama/app';
import { formatAzn, promoFromUrl } from '@/lib/supermama/pricing';
import { buyWithStore, purchaseChannel, startWebCheckout } from '@/lib/supermama/purchase';
import type { SmCourseDetail, SmLesson, SmQuote } from '@/lib/supermama/api';
import { fmt, smErrorText, useSm } from './SupermamaTool';
import LessonPlayer from './LessonPlayer';
import { smImage } from './assets';

const mmss = (sec: number) => `${Math.floor(sec / 60)}:${String(Math.floor(sec % 60)).padStart(2, '0')}`;

export default function CoursePage({ courseId }: { courseId: string }) {
  const { t, language } = useSm();
  const course = useQuery({ queryKey: ['supermama', 'course', courseId, language], queryFn: () => smApi.course(courseId, language), staleTime: 15_000, meta: { persist: false } });
  const [playing, setPlaying] = useState<SmLesson | null>(null);

  if (course.isLoading) return <div className="sm-card" aria-busy="true" style={{ minHeight: 160 }} />;
  if (course.isError || !course.data) return <div className="sm-card"><p className="sm-error">{smErrorText(t, course.error)}</p></div>;
  const c = course.data;
  const lessons = c.lesson_list;
  const nextOf = (lesson: SmLesson) => lessons.slice(lessons.indexOf(lesson) + 1).find((l) => l.playable) ?? null;

  return (
    <div className="sm-wrap">
      {playing
        ? <LessonPlayer key={playing.id} lesson={playing} next={nextOf(playing)} onNext={(l) => setPlaying(l)} onProgress={() => void course.refetch()} />
        : <img className="sm-course-cover" src={smImage(c.cover_key, c.cover_url)} alt="" />}
      <section className="sm-card sm-col">
        <b style={{ fontSize: 18, color: 'var(--a-ink)' }}>{c.title}</b>
        {c.body && <p className="sm-p">{c.body}</p>}
        {c.expert && <p className="sm-small">{c.expert.name}{c.expert.role ? ` · ${c.expert.role}` : ''}</p>}
        {c.medical_reviewer && <p className="sm-small"><ShieldCheck size={13} style={{ display: 'inline', marginInlineEnd: 4 }} />{fmt(t.reviewed_by, { name: c.medical_reviewer })}</p>}
        <p className="sm-small">{fmt(t.lessons, { n: c.lessons })}{c.duration_sec ? ` · ${mmss(c.duration_sec)}` : ''}</p>
        {c.owned ? <p className="sm-ok"><CheckCircle2 size={14} style={{ display: 'inline', marginInlineEnd: 4 }} />{t.owned}</p>
          : c.purchase ? <Purchase course={c} /> : null}
      </section>
      <section className="sm-card">
        {lessons.map((l) => (
          <button key={l.id} type="button" className="sm-lesson" disabled={!l.playable} onClick={() => setPlaying(l)}>
            <span className={`sm-lesson-ico ${l.playable ? 'on' : ''}`}>{l.playable ? <Play size={15} /> : <Lock size={14} />}</span>
            <span className="sm-lesson-title">
              {l.title}
              <span className="sm-small" style={{ display: 'block', fontWeight: 500 }}>
                {l.duration_sec ? mmss(l.duration_sec) : ''}
                {l.free_preview && !c.owned ? ` · ${t.free_preview}` : ''}
                {l.progress?.completed ? ` · ${t.completed}` : ''}
                {!l.playable ? ` · ${t.locked}` : ''}
              </span>
            </span>
          </button>
        ))}
      </section>
      <p className="sm-note"><Info size={14} />{t.course_health_note}</p>
    </div>
  );
}

function Purchase({ course }: { course: SmCourseDetail }) {
  const { t, language } = useSm();
  const queryClient = useQueryClient();
  const platform = getPlatform();
  const epoint = useQuery({ queryKey: ['supermama', 'epoint-ready'], queryFn: () => smApi.epointReady(), enabled: platform === 'web', staleTime: 5 * 60_000, meta: { persist: false } });
  const channel = purchaseChannel(course.id, platform, hasRevenueCatPlugin(), epoint.data === true);
  // A QR code from the partner's promo screen opens /tool/supermama?promo=CODE: the field starts filled in.
  const [promo, setPromo] = useState(promoFromUrl);
  const [showPromo, setShowPromo] = useState(() => promo !== '');
  const [quote, setQuote] = useState<SmQuote | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(null);

  const price = quote && !quote.promo_error ? quote.amount : course.price;
  const refresh = () => { void queryClient.invalidateQueries({ queryKey: ['supermama'] }); };

  const applyPromo = async () => {
    setBusy(true); setMessage(null);
    try {
      const q = await smApi.quote(course.id, promo.trim());
      setQuote(q);
      if (q.promo_error) setMessage({ ok: false, text: (t[`promo_err_${q.promo_error}` as keyof typeof t] as string | undefined) ?? t.err_generic });
      else setMessage({ ok: true, text: fmt(t.promo_ok, { discount: formatAzn(q.discount, language) }) });
    } catch (e) { setMessage({ ok: false, text: smErrorText(t, e) }); }
    setBusy(false);
  };

  const buy = async () => {
    setBusy(true); setMessage(null);
    if (channel === 'store') {
      const outcome = await buyWithStore(smApi, course.id);
      if (outcome === 'granted') { setMessage({ ok: true, text: t.purchase_done }); refresh(); }
      else if (outcome === 'pending') setMessage({ ok: true, text: t.purchase_pending });
      else if (outcome === 'failed') setMessage({ ok: false, text: t.purchase_failed });
    } else if (channel === 'epoint') {
      const code = quote && !quote.promo_error ? quote.promo_code : null;
      const result = await startWebCheckout(smApi, course.id, code, language);
      if (result.kind === 'redirect') { setMessage({ ok: true, text: t.paying }); window.location.assign(result.url); return; }
      if (result.kind === 'free') { setMessage({ ok: true, text: t.purchase_done }); refresh(); }
      else setMessage({ ok: false, text: result.code === 'SM_ALREADY_OWNED' ? t.already_owned
        : (t[`promo_err_${result.code.replace(/^SM_/, '')}` as keyof typeof t] as string | undefined) ?? t.purchase_failed });
    }
    setBusy(false);
  };

  if (channel === 'none') return <p className="sm-small">{t.purchase_unavailable}</p>;
  return (
    <div className="sm-col">
      <div className="sm-price">
        <b>{formatAzn(price, language)}</b>
        {course.compare_at && course.compare_at > price ? <s>{formatAzn(course.compare_at, language)}</s> : null}
      </div>
      <button type="button" className="sm-btn block" disabled={busy} onClick={() => void buy()}>
        {price === 0 ? t.buy_free : fmt(t.buy, { price: formatAzn(price, language) })}
      </button>
      {channel === 'epoint' && course.promo_codes && (
        showPromo ? (
          <div className="sm-row">
            <input className="sm-input" value={promo} maxLength={32} placeholder={t.promo_placeholder} autoCapitalize="characters"
              onChange={(e) => { setPromo(e.target.value.toUpperCase()); setQuote(null); }} />
            <button type="button" className="sm-btn soft small" disabled={busy || promo.trim().length < 3} onClick={() => void applyPromo()}>{t.promo_apply}</button>
          </div>
        ) : <button type="button" className="sm-btn soft small" onClick={() => setShowPromo(true)}>{t.promo_toggle}</button>
      )}
      {message && <p className={message.ok ? 'sm-ok' : 'sm-error'}>{message.text}</p>}
    </div>
  );
}
