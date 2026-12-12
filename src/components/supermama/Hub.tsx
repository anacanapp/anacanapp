import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { BookOpen, CalendarDays, MessageCircleQuestion, Phone, PlayCircle, Send } from 'lucide-react';
import { useAuth } from '@/hooks/useAuth';
import { useUserStore } from '@/store/userStore';
import { smApi } from '@/lib/supermama/app';
import { formatAzn } from '@/lib/supermama/pricing';
import type { SmClass, SmCourse } from '@/lib/supermama/api';
import { fmt, smErrorText, useSm } from './SupermamaTool';
import { SM_LOGO, smImage } from './assets';

export default function Hub() {
  const { t, catalog, go } = useSm();
  const flags = catalog.flags!;
  const banner = catalog.banner;
  return (
    <div className="sm-wrap">
      <section className="sm-card sm-col">
        <div className="sm-hero">
          <img className="sm-logo" src={SM_LOGO} alt={t.tool_name} />
          <div className="sm-col" style={{ gap: 4 }}>
            <span className="sm-badge">{t.partner}</span>
            <p className="sm-small">{t.intro}</p>
          </div>
        </div>
        {flags.requests && (
          <button type="button" className="sm-btn block" onClick={() => go({ name: 'request' })}><Send size={16} />{t.request_cta}</button>
        )}
        <Contacts />
      </section>

      {banner && (
        <button type="button" className="sm-card sm-home" onClick={() => banner.target === 'course' && banner.course_id ? go({ name: 'course', courseId: banner.course_id }) : undefined}>
          {banner.image_url && <img className="sm-home-photo" src={banner.image_url} alt="" />}
          <div className="sm-col" style={{ gap: 2 }}>
            <b>{banner.title}</b>
            {banner.subtitle && <span className="sm-small">{banner.subtitle}</span>}
          </div>
        </button>
      )}

      {flags.courses && <Courses />}
      {(flags.services || flags.requests) && !!catalog.services?.length && <Services />}
      {flags.booking && <Schedule />}
      {flags.booking && <MyActivity />}
      {!!catalog.experts?.length && <Experts />}
      {flags.ask_expert && (
        <button type="button" className="sm-btn soft block" onClick={() => go({ name: 'ask' })}><MessageCircleQuestion size={16} />{t.ask}</button>
      )}
    </div>
  );
}

function Contacts() {
  const { t, catalog } = useSm();
  const p = catalog.partner;
  if (!p?.phone && !p?.whatsapp) return null;
  const digits = (v: string) => v.replace(/[^\d+]/g, '');
  return (
    <div className="sm-row" style={{ flexWrap: 'wrap' }}>
      {p.phone && <a className="sm-btn soft small" href={`tel:${digits(p.phone)}`}><Phone size={14} />{p.phone}</a>}
      {p.whatsapp && <a className="sm-btn soft small" href={`https://wa.me/${digits(p.whatsapp).replace('+', '')}`} target="_blank" rel="noreferrer">{t.pref_whatsapp}</a>}
    </div>
  );
}

function Services() {
  const { t, catalog, go } = useSm();
  const canRequest = catalog.flags!.requests;
  return (
    <section className="sm-col">
      <h2 className="sm-h2">{t.services}</h2>
      <div className="sm-services">
        {catalog.services!.map((s) => (
          <button key={s.id} type="button" className="sm-service" disabled={!canRequest} onClick={() => go({ name: 'request', serviceId: s.id })}>
            <img src={smImage(s.image_key, s.image_url)} alt="" loading="lazy" />
            <span>{s.title}</span>
          </button>
        ))}
      </div>
    </section>
  );
}

function Courses() {
  const { t, catalog, go, language } = useSm();
  const courses = catalog.courses ?? [];
  if (!courses.length) return null;
  return (
    <section className="sm-col">
      <div className="sm-between">
        <h2 className="sm-h2">{t.courses}</h2>
        <button type="button" className="sm-btn soft small" onClick={() => go({ name: 'my-courses' })}><BookOpen size={14} />{t.my_courses}</button>
      </div>
      {courses.map((c) => <CourseRow key={c.id} course={c} language={language} onOpen={() => go({ name: 'course', courseId: c.id })} />)}
    </section>
  );
}

export function CourseRow({ course, language, onOpen }: { course: SmCourse; language: string; onOpen: () => void }) {
  const { t } = useSm();
  return (
    <button type="button" className="sm-card sm-home" onClick={onOpen}>
      <img className="sm-home-photo" src={smImage(course.cover_key, course.cover_url)} alt="" loading="lazy" />
      <div className="sm-col" style={{ gap: 3, minWidth: 0 }}>
        <b style={{ fontSize: 14.5 }}>{course.title}</b>
        <span className="sm-small">{fmt(t.lessons, { n: course.lessons })}{course.free_lessons ? ` · ${fmt(t.free_lessons, { n: course.free_lessons })}` : ''}</span>
        {course.owned
          ? <span className="sm-ok">{t.owned}</span>
          : <span className="sm-price"><b style={{ fontSize: 16 }}>{formatAzn(course.price, language)}</b>{course.compare_at && course.compare_at > course.price ? <s>{formatAzn(course.compare_at, language)}</s> : null}</span>}
      </div>
      <PlayCircle size={22} style={{ marginInlineStart: 'auto', flex: 'none' }} />
    </button>
  );
}

function Schedule() {
  const { t, language } = useSm();
  const schedule = useQuery({ queryKey: ['supermama', 'schedule'], queryFn: () => smApi.schedule(14), staleTime: 30_000, meta: { persist: false } });
  const classes = schedule.data ?? [];
  return (
    <section className="sm-col">
      <h2 className="sm-h2"><CalendarDays size={16} style={{ display: 'inline', marginInlineEnd: 6 }} />{t.schedule}</h2>
      {schedule.isError && <p className="sm-error">{t.loading_error}</p>}
      {!schedule.isLoading && !schedule.isError && !classes.length && <p className="sm-small">{t.no_classes}</p>}
      {classes.map((c) => <ClassCard key={c.id} item={c} language={language} />)}
    </section>
  );
}

function ClassCard({ item, language }: { item: SmClass; language: string }) {
  const { t } = useSm();
  const queryClient = useQueryClient();
  const { user } = useAuth();
  const storeName = useUserStore((s) => s.name);
  const [open, setOpen] = useState(false);
  const [name, setName] = useState(storeName ?? '');
  const [phone, setPhone] = useState(user?.phone ? `+${user.phone.replace(/^\+/, '')}` : '');
  const [consent, setConsent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(null);
  const start = new Date(item.starts_at);
  const locale = language === 'az' ? 'az-Latn-AZ' : language;
  const refresh = () => { void queryClient.invalidateQueries({ queryKey: ['supermama', 'schedule'] }); void queryClient.invalidateQueries({ queryKey: ['supermama', 'activity'] }); };

  const book = async () => {
    setBusy(true); setMessage(null);
    try {
      const result = await smApi.book(item.id, name.trim(), phone.trim());
      setMessage({ ok: true, text: result.status === 'waitlist' ? t.waitlist_done : t.book_done });
      setOpen(false); refresh();
    } catch (error) { setMessage({ ok: false, text: smErrorText(t, error) }); }
    setBusy(false);
  };
  const cancel = async () => {
    if (!item.my_booking) return;
    setBusy(true);
    try { await smApi.cancelBooking(item.my_booking.id); refresh(); } catch (error) { setMessage({ ok: false, text: smErrorText(t, error) }); }
    setBusy(false);
  };

  return (
    <div className="sm-card sm-class">
      <div className="sm-row">
        <div className="sm-date">
          <b>{start.toLocaleDateString(locale, { day: 'numeric' })}</b>
          <small>{start.toLocaleDateString(locale, { month: 'short' })}</small>
        </div>
        <div className="sm-col" style={{ gap: 2, minWidth: 0, flex: 1 }}>
          <b style={{ fontSize: 14.5, color: 'var(--a-ink)' }}>{item.title}</b>
          <span className="sm-small">
            {start.toLocaleTimeString(locale, { hour: '2-digit', minute: '2-digit' })} · {fmt(t.minutes, { n: item.duration_min })} · {item.location === 'online' ? t.online : t.studio}
            {item.expert ? ` · ${item.expert}` : ''}
          </span>
          <span className="sm-small">{item.free > 0 ? fmt(t.free_places, { n: item.free }) : t.full}</span>
        </div>
      </div>
      {item.my_booking ? (
        <div className="sm-between">
          <span className="sm-ok">{item.my_booking.status === 'booked' ? t.booked : t.waitlisted}</span>
          <button type="button" className="sm-btn soft small" disabled={busy} onClick={() => void cancel()}>{t.cancel}</button>
        </div>
      ) : !open ? (
        <button type="button" className="sm-btn small" onClick={() => setOpen(true)}>{item.free > 0 ? t.book : t.waitlist_join}</button>
      ) : (
        <div className="sm-col">
          <label className="sm-field">{t.name}<input className="sm-input" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} autoComplete="name" /></label>
          <label className="sm-field">{t.phone}<input className="sm-input" value={phone} maxLength={24} inputMode="tel" placeholder={t.phone_hint} onChange={(e) => setPhone(e.target.value)} autoComplete="tel" /></label>
          <label className="sm-check"><input type="checkbox" checked={consent} onChange={(e) => setConsent(e.target.checked)} />{t.consent_contact}</label>
          <button type="button" className="sm-btn" disabled={busy || !consent || !name.trim() || !phone.trim()} onClick={() => void book()}>{t.book_confirm}</button>
        </div>
      )}
      {message && <p className={message.ok ? 'sm-ok' : 'sm-error'}>{message.text}</p>}
    </div>
  );
}

function MyActivity() {
  const { t, language } = useSm();
  const activity = useQuery({ queryKey: ['supermama', 'activity'], queryFn: () => smApi.activity(), staleTime: 30_000, meta: { persist: false } });
  const bookings = activity.data?.bookings ?? [];
  if (!bookings.length) return null;
  const locale = language === 'az' ? 'az-Latn-AZ' : language;
  return (
    <section className="sm-col">
      <h2 className="sm-h2">{t.my_activity}</h2>
      <div className="sm-card sm-col">
        {bookings.map((b) => (
          <div key={b.id} className="sm-between">
            <span className="sm-p">{b.title} · {new Date(b.starts_at).toLocaleString(locale, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</span>
            <span className="sm-small">{b.status === 'booked' ? t.booked : t.waitlisted}</span>
          </div>
        ))}
      </div>
    </section>
  );
}

function Experts() {
  const { t, catalog } = useSm();
  return (
    <section className="sm-col">
      <h2 className="sm-h2">{t.experts}</h2>
      {catalog.experts!.map((e) => (
        <div key={e.id} className="sm-card sm-expert">
          {e.photo_url ? <img className="sm-avatar" src={e.photo_url} alt="" loading="lazy" /> : <div className="sm-avatar" />}
          <div className="sm-col" style={{ gap: 2 }}>
            <b style={{ color: 'var(--a-ink)' }}>{e.name}</b>
            {e.role && <span className="sm-small">{e.role}</span>}
            {e.bio && <p className="sm-small">{e.bio}</p>}
          </div>
        </div>
      ))}
    </section>
  );
}
