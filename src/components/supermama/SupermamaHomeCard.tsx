// Home card (flag home_card): opens the Supermama partner page. Hidden while flags load or are off.
import { ChevronRight } from 'lucide-react';
import { useUserStore } from '@/store/userStore';
import { useSupermamaText } from '@/data/supermama';
import { useSupermamaFlags } from '@/lib/supermama/app';
import { hubVisible } from '@/lib/supermama/flags';
import { SM_LOGO } from './assets';
import './supermama.css';

export default function SupermamaHomeCard({ onOpen }: { onOpen?: () => void }) {
  const flags = useSupermamaFlags();
  const language = useUserStore((s) => s.language);
  const t = useSupermamaText(language);
  if (!onOpen || !t || !flags.home_card || !hubVisible(flags)) return null;
  return (
    <div className="a-section" style={{ marginTop: 14 }}>
      <button type="button" className="sm-card sm-home" onClick={onOpen}>
        <img src={SM_LOGO} alt="" style={{ width: 56, height: 48, objectFit: 'contain', background: '#fff', borderRadius: 14, flex: 'none' }} />
        <div className="sm-col" style={{ gap: 2, minWidth: 0 }}>
          <span className="sm-badge" style={{ alignSelf: 'flex-start' }}>{t.partner}</span>
          <b style={{ fontSize: 15 }}>{t.home_title}</b>
          <span className="sm-small">{t.home_sub}</span>
        </div>
        <ChevronRight size={18} style={{ marginInlineStart: 'auto', flex: 'none' }} aria-label={t.home_cta} />
      </button>
    </div>
  );
}
