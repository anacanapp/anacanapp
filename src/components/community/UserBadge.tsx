import { Shield, Sparkles, BadgeCheck, Bot } from 'lucide-react';
import { tr } from '@/lib/group-i18n';
import { tr as trText } from '@/lib/tr';

/**
 * Paylaşılan community "author badge" komponentləri — əvvəllər PostCard.tsx
 * və CommentReply.tsx eyni konsepti iki fərqli stildə (CSS class vs Tailwind
 * gradient) ayrıca təkrarlayırdı. İndi hər ikisi buradan istifadə edir ki,
 * post və şərh görünüşləri tam vizual uyğunluqda olsun.
 */

/** `ai` = the Anacan AI community bot (profiles.is_bot, set only by the ops script). */
export type BadgeType = 'admin' | 'premium' | 'moderator' | 'ai' | null | undefined;

const BADGE_CONFIG: Record<string, { label: string; icon: typeof Shield; className: string }> = {
  admin: { label: 'Admin', icon: Shield, className: 'admin' },
  premium: { label: 'Premium', icon: Sparkles, className: '' },
  moderator: { label: 'Mod', icon: Shield, className: 'moderator' },
  ai: { label: 'AI', icon: Bot, className: 'ai' }
};

export const UserBadge = ({ type, premium }: { type: BadgeType; premium?: boolean }) => {
  const kinds: string[] = [];
  if (type === 'admin' || type === 'moderator' || type === 'ai') kinds.push(type);
  if (type !== 'ai' && (premium === true || premium === undefined && type === 'premium')) kinds.push('premium');
  return <>{kinds.map(kind => {
    const badge = BADGE_CONFIG[kind], Icon = badge.icon;
    const label = kind === 'admin' ? tr('group_administrator') : kind === 'moderator' ? tr('community_moderator_label')
      : kind === 'ai' ? trText('community_ai_badge', 'Süni Zəka - AI Bələdçi') : badge.label;
    return <span key={kind} className={`a-post-badge ${badge.className}`}><Icon size={9} />{label}</span>;
  })}</>;
};

/**
 * Mavi tik (Instagram-tipli "verified" nişanı) — göy dairə + ağ ✓.
 * BadgeCheck ikonunda `fill` = dairənin göy dolğusu, `color` = ✓ xəttinin
 * (və dairə konturunun) rəngi — ikonun öz strukturu buna görə iki rəngli görünür.
 */
export const VerifiedTick = ({ size = 14, className = '' }: { size?: number; className?: string }) => (
  <BadgeCheck
    size={size}
    strokeWidth={2.25}
    fill="#0095F6"
    color="#ffffff"
    className={`a-verified-tick ${className}`}
    aria-label={tr("userbadge_tesdiqlenmis_hesab", "Təsdiqlənmiş hesab")}
  />
);

/**
 * Mavi tik yalnız `is_verified=true` VƏ (müddət yoxdursa daimi, ya da
 * müddət hələ bitməyibsə) aktivdir. Bu hesablama client-side aparılır —
 * ayrıca "expire" cron/edge function lazım deyil, bayrağın özü DB-də qalır,
 * sadəcə görüntü anında müddət yoxlanılır.
 */
export const isVerifiedActive = (isVerified?: boolean | null, verifiedUntil?: string | null): boolean => {
  if (!isVerified) return false;
  if (!verifiedUntil) return true; // daimi
  return new Date(verifiedUntil).getTime() > Date.now();
};
