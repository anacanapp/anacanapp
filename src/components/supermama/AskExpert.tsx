// Ask an expert. Answers are general guidance from the partner's team, never a diagnosis: every answer is shown with
// the "talk to your doctor" line and the emergency numbers.
import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { AlertTriangle, Info } from 'lucide-react';
import { smApi } from '@/lib/supermama/app';
import { fmt, smErrorText, useSm } from './SupermamaTool';

export default function AskExpert() {
  const { t, catalog, language } = useSm();
  const queryClient = useQueryClient();
  const experts = (catalog.experts ?? []).filter((e) => e.answers_questions);
  const questions = useQuery({ queryKey: ['supermama', 'questions'], queryFn: () => smApi.myQuestions(), staleTime: 15_000, meta: { persist: false } });
  const [expert, setExpert] = useState('');
  const [question, setQuestion] = useState('');
  const [consent, setConsent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(null);
  const locale = language === 'az' ? 'az-Latn-AZ' : language;

  const send = async () => {
    setBusy(true); setMessage(null);
    try {
      await smApi.ask(expert || null, question.trim());
      setQuestion(''); setConsent(false);
      setMessage({ ok: true, text: t.ask_sent });
      void queryClient.invalidateQueries({ queryKey: ['supermama', 'questions'] });
    } catch (e) { setMessage({ ok: false, text: smErrorText(t, e) }); }
    setBusy(false);
  };

  return (
    <div className="sm-wrap">
      <p className="sm-note"><AlertTriangle size={14} />{t.emergency}</p>
      <section className="sm-card sm-col">
        <p className="sm-small">{t.ask_intro}</p>
        {experts.length > 0 && (
          <select className="sm-select" value={expert} onChange={(e) => setExpert(e.target.value)}>
            <option value="">{t.expert_any}</option>
            {experts.map((e) => <option key={e.id} value={e.id}>{e.name}{e.role ? ` · ${e.role}` : ''}</option>)}
          </select>
        )}
        <textarea className="sm-textarea" value={question} maxLength={1500} placeholder={t.question_placeholder} onChange={(e) => setQuestion(e.target.value)} />
        <label className="sm-check"><input type="checkbox" checked={consent} onChange={(e) => setConsent(e.target.checked)} />{t.consent_question}</label>
        {message && <p className={message.ok ? 'sm-ok' : 'sm-error'}>{message.text}</p>}
        <button type="button" className="sm-btn block" disabled={busy || !consent || question.trim().length < 10} onClick={() => void send()}>{t.ask_send}</button>
      </section>
      <p className="sm-note"><Info size={14} />{t.disclaimer}</p>
      {!!questions.data?.length && (
        <section className="sm-col">
          <h2 className="sm-h2">{t.my_questions}</h2>
          {questions.data.map((q) => (
            <div key={q.id} className="sm-card sm-col">
              <span className="sm-small">{new Date(q.created_at).toLocaleDateString(locale, { day: 'numeric', month: 'short' })}</span>
              <p className="sm-p">{q.question}</p>
              {q.status === 'answered' && q.answer ? (
                <div className="sm-answer sm-col" style={{ gap: 4 }}>
                  {q.expert && <span className="sm-small">{fmt(t.answer_from, { name: q.expert })}</span>}
                  <p className="sm-p" style={{ whiteSpace: 'pre-wrap' }}>{q.answer}</p>
                  <p className="sm-small">{t.disclaimer}</p>
                </div>
              ) : <span className="sm-small">{q.status === 'declined' ? t.status_declined : t.status_open}</span>}
            </div>
          ))}
        </section>
      )}
    </div>
  );
}
