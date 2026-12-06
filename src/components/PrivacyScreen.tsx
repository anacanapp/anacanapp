import { useState } from 'react';
import { motion } from 'framer-motion';
import {
  ArrowLeft, Shield, Lock, Eye, Trash2,
  Download, UserX, AlertTriangle, Bot } from
'lucide-react';
import { Switch } from '@/components/ui/switch';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogDescription } from '@/components/ui/dialog';
import { supabase } from '@/integrations/supabase/client';
import { useAuth } from '@/hooks/useAuth';
import { useScrollToTop } from '@/hooks/useScrollToTop';
import { useToast } from '@/hooks/use-toast';
import { usePrivacyPreferences, type PrivacyPrefs } from '@/hooks/usePrivacyPreferences';
import { tr } from "@/lib/tr";
import ConsentControls from '@/components/privacy/ConsentControls';
import ConsentSettings from '@/components/privacy/ConsentSettings';
import { usePrivacyText } from '@/components/privacy/privacyCopy';
import { setPrivacyConsent, usePrivacyConsent } from '@/lib/privacyConsent';
import { todayKey } from '@/lib/local-date';

interface PrivacyScreenProps {
  onBack: () => void;
  onOpenAdSettings?: () => void;
  onOpenLegal?: (documentType: string) => void;
}

const SWITCH_CLS = "data-[state=checked]:bg-[var(--a-peach-2)]";

const PrivacyScreen = ({ onBack, onOpenAdSettings, onOpenLegal }: PrivacyScreenProps) => {
  useScrollToTop();

  const { user, signOut } = useAuth();
  const { toast } = useToast();
  const [showDeleteDialog, setShowDeleteDialog] = useState(false);
  const [deleting, setDeleting] = useState(false);

  // DB-persist privacy ayarları (əvvəllər yalnız local state idi)
  const { prefs, updatePref, loading: prefsLoading } = usePrivacyPreferences();
  const consent = usePrivacyConsent();
  const pt = usePrivacyText();
  const changeConsent = async (next: { analytics: boolean; ads: boolean; attribution: boolean }) => {
    await setPrivacyConsent(next);
    if (next.analytics !== prefs.privacy_share_analytics) void updatePref('privacy_share_analytics', next.analytics);
    toast({ title: pt('saved') });
  };

  const handleToggle = async (key: keyof PrivacyPrefs, value: boolean) => {
    const ok = await updatePref(key, value);
    toast(ok ?
    { title: tr("privacyscreen_ayar_yenilendi_f0f876", 'Ayar yeniləndi') } :
    { title: tr("privacyscreen_xeta_3cdbb6", 'Xəta'), description: tr('privacy_save_failed', 'Yadda saxlanılmadı — yenidən cəhd edin.'), variant: 'destructive' });
  };

  const handleExportData = async () => {
    if (!user) return;

    toast({ title: tr("privacyscreen_melumatlar_hazirlanir_482381", 'Məlumatlar hazırlanır...'), description: tr("privacyscreen_bu_bir_nece_saniye_ceke_biler_49b373", 'Bu bir neçə saniyə çəkə bilər.') });

    try {
      // Fetch user data
      const { data: profile } = await supabase.from('profiles').select('*').eq('user_id', user.id).single();
      const { data: dailyLogs } = await supabase.from('daily_logs').select('*').eq('user_id', user.id);
      const { data: appointments } = await supabase.from('appointments').select('*').eq('user_id', user.id);
      const { data: notifications } = await supabase.from('notifications').select('*').eq('user_id', user.id);

      const exportData = {
        profile,
        dailyLogs,
        appointments,
        notifications,
        exportedAt: new Date().toISOString()
      };

      const blob = new Blob([JSON.stringify(exportData, null, 2)], { type: 'application/json' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `anacan-data-export-${todayKey()}.json`;
      a.click();
      URL.revokeObjectURL(url);

      toast({ title: tr("privacyscreen_melumatlar_yuklendi_f04800", 'Məlumatlar yükləndi!') });
    } catch (error: any) {
      toast({ title: tr("privacyscreen_xeta_3cdbb6", 'Xəta'), description: error.message, variant: 'destructive' });
    }
  };

  const handleDeleteAccount = async () => {
    if (!user) return;

    setDeleting(true);
    try {
      // Same server-side deletion as Settings: removes all user data and the auth user.
      const { data: { session } } = await supabase.auth.getSession();
      if (!session) throw new Error(tr("settingsscreen_sessiya_tapilmadi_2d6594", "Sessiya tapılmadı"));
      const { error } = await supabase.functions.invoke('delete-user-account', {
        headers: { Authorization: `Bearer ${session.access_token}` }
      });
      if (error) throw error;

      // Sign out
      await signOut();

      toast({ title: 'Hesab silindi', description: tr("privacyscreen_melumatlariniz_birdefelik_silindi_8f69e7", 'Məlumatlarınız birdəfəlik silindi.') });
    } catch (error: any) {
      toast({ title: tr("privacyscreen_xeta_3cdbb6", 'Xəta'), description: error.message, variant: 'destructive' });
    } finally {
      setDeleting(false);
      setShowDeleteDialog(false);
    }
  };

  // Palitra tint-ləri hər sıra üçün
  const privacyOptions = [
  {
    icon: Eye,
    title: tr("privacyscreen_profil_gorunurluyu_deeea5", 'Profil görünürlüyü'),
    description: tr("privacyscreen_diger_istifadeciler_profilinizi_gore_bil_f3544c", 'Digər istifadəçilər profilinizi görə bilər'),
    key: 'privacy_profile_visible' as const,
    bg: 'var(--a-blue-1)', ink: 'var(--a-blue-ink)'
  },
  {
    icon: UserX,
    title: tr("privacyscreen_cemiyyetde_goster_3e9674", 'Cəmiyyətdə göstər'),
    description: tr("privacyscreen_post_ve_story_leriniz_digerlerine_gorunu_cf12e6", 'Post və story-ləriniz digərlərinə görünür'),
    key: 'privacy_show_in_community' as const,
    bg: 'var(--a-lav-1)', ink: 'var(--a-lav-ink)'
  },
  {
    icon: Lock,
    title: tr("privacyscreen_mesajlara_icaze_ver_99d96f", 'Mesajlara icazə ver'),
    description: tr("privacyscreen_diger_istifadeciler_size_mesaj_gondere_b_c1b1fc", 'Digər istifadəçilər sizə mesaj göndərə bilər'),
    key: 'privacy_allow_messages' as const,
    bg: 'var(--a-pink-1)', ink: 'var(--a-pink-ink)'
  },
  {
    icon: Bot,
    title: tr('privacy_ai_no_replies_title', 'Anacan AI postlarıma cavab verməsin'),
    description: tr('privacy_ai_no_replies_desc', 'Süni zəka bələdçisi paylaşımlarınıza şərh yazmır və onları bəyənmir'),
    key: 'privacy_ai_no_replies' as const,
    bg: 'var(--a-lav-1)', ink: 'var(--a-lav-ink)'
  }
  ];


  return (
    <div className="a-scope safe-top min-h-screen pb-28 overflow-y-auto overflow-x-hidden" style={{ background: 'var(--a-bg)' }}>
      <div className="a-shell">
        {/* Top bar */}
        <header className="a-topbar">
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <motion.button onClick={onBack} className="a-icon-btn" whileTap={{ scale: 0.95 }} aria-label={tr("common_geri", "Geri")}>
              <ArrowLeft className="rtl:rotate-180" size={16} strokeWidth={2} />
            </motion.button>
            <div>
              <p className="a-eyebrow">{tr("privacyscreen_melumatlarinizi_idare_edin_efbcdb", "Məlumatlarınızı idarə edin")}</p>
              <p className="a-wordmark" style={{ fontSize: 16 }}>{tr("privacyscreen_gizlilik_tehlukesizlik_67bec6", "Gizlilik & Təhlükəsizlik")}</p>
            </div>
          </div>
        </header>

        <div className="space-y-3.5">
          {/* Privacy Settings */}
          <motion.div
            className="a-card"
            initial={{ y: 20, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}>

            <h3 className="a-card-title flex items-center gap-2" style={{ marginBottom: 12 }}>
              <Lock size={16} style={{ color: 'var(--a-accent-ink)' }} />
              {tr("privacyscreen_gizlilik_ayarlari_4055d3", "Gizlilik Ayarlar\u0131")}
            </h3>

            <div className="space-y-1">
              {privacyOptions.map((option, index) => {
                const Icon = option.icon;
                return (
                  <div key={index} className="flex items-center justify-between gap-3" style={{ padding: '10px 4px' }}>
                    <div className="flex items-center gap-3 min-w-0">
                      <div className="w-10 h-10 flex items-center justify-center shrink-0" style={{ borderRadius: 13, background: option.bg }}>
                        <Icon size={17} style={{ color: option.ink }} />
                      </div>
                      <div className="min-w-0">
                        <p style={{ fontSize: 13, fontWeight: 600, color: 'var(--a-ink)' }}>{option.title}</p>
                        <p style={{ fontSize: 11, color: 'var(--a-ink-soft)', marginTop: 1 }}>{option.description}</p>
                      </div>
                    </div>
                    <Switch
                      className={SWITCH_CLS}
                      checked={prefs[option.key]}
                      disabled={prefsLoading}
                      onCheckedChange={(checked) => handleToggle(option.key, checked)} />

                  </div>);

              })}
            </div>
          </motion.div>

          {/* Legal consents (health data / marketing / Terms acceptance) — docs/CONSENT_GATE.md */}
          <ConsentSettings />

          {/* Consent (analytics / ads / attribution) */}
          <motion.div className="a-card" initial={{ y: 20, opacity: 0 }} animate={{ y: 0, opacity: 1 }} transition={{ delay: 0.05 }}>
            <h3 className="a-card-title flex items-center gap-2" style={{ marginBottom: 4 }}>
              <Shield size={16} style={{ color: 'var(--a-accent-ink)' }} />
              {pt('section_title')}
            </h3>
            <p style={{ fontSize: 11, color: 'var(--a-ink-soft)', marginBottom: 6 }}>{pt('section_desc')}</p>
            <ConsentControls value={consent} onChange={changeConsent} onOpenAdSettings={onOpenAdSettings} />
          </motion.div>

          {/* Data Management */}
          <motion.div
            className="a-card"
            initial={{ y: 20, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ delay: 0.1 }}>

            <h3 className="a-card-title flex items-center gap-2" style={{ marginBottom: 12 }}>
              <Shield size={16} style={{ color: 'var(--a-accent-ink)' }} />
              {tr("privacyscreen_melumat_i_dareetmesi_19f40f", "M\u0259lumat \u0130dar\u0259etm\u0259si")}
            </h3>

            <div className="space-y-2.5">
              <motion.button
                onClick={handleExportData}
                className="w-full flex items-center gap-4 text-start transition-colors"
                style={{ padding: 14, borderRadius: 16, background: 'var(--a-surface-soft)' }}
                whileTap={{ scale: 0.98 }}>

                <div className="w-10 h-10 flex items-center justify-center shrink-0" style={{ borderRadius: 13, background: 'var(--a-green-1)' }}>
                  <Download size={17} style={{ color: 'var(--a-green-ink)' }} />
                </div>
                <div className="flex-1">
                  <p style={{ fontSize: 13.5, fontWeight: 700, color: 'var(--a-ink)' }}>{tr("privacyscreen_melumatlari_yukle_5cee89", "Məlumatları Yüklə")}</p>
                  <p style={{ fontSize: 11, color: 'var(--a-ink-soft)' }}>{tr("privacyscreen_butun_melumatlarinizi_json_formatinda_yu_0c02e5", "Bütün məlumatlarınızı JSON formatında yükləyin")}</p>
                </div>
              </motion.button>

              <motion.button
                onClick={() => setShowDeleteDialog(true)}
                className="w-full flex items-center gap-4 text-start transition-colors"
                style={{ padding: 14, borderRadius: 16, background: 'var(--a-alert-bg)' }}
                whileTap={{ scale: 0.98 }}>

                <div className="w-10 h-10 flex items-center justify-center shrink-0" style={{ borderRadius: 13, background: 'var(--a-chip-overlay)' }}>
                  <Trash2 size={17} style={{ color: 'var(--a-alert-ink)' }} />
                </div>
                <div className="flex-1">
                  <p style={{ fontSize: 13.5, fontWeight: 700, color: 'var(--a-alert-ink)' }}>{tr("privacyscreen_hesabi_sil_6abf24", "Hesabı Sil")}</p>
                  <p style={{ fontSize: 11, color: 'var(--a-alert-soft)' }}>{tr("privacyscreen_butun_melumatlarinizi_birdefelik_silin_41a068", "Bütün məlumatlarınızı birdəfəlik silin")}</p>
                </div>
              </motion.button>
            </div>
          </motion.div>

          {/* Privacy Policy Link */}
          <motion.div
            style={{ background: 'var(--a-disclaimer-bg)', border: '1px solid var(--a-disclaimer-border)', borderRadius: 'var(--a-radius-md)', padding: 16 }}
            initial={{ y: 20, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ delay: 0.2 }}>

            <p className="text-center" style={{ fontSize: 12.5, color: 'var(--a-disclaimer-ink)' }}>
              {tr("privacyscreen_gizlilik_siyasetimiz_ve_istifa_8c585b", "Gizlilik siyas\u0259timiz v\u0259 istifad\u0259 \u015F\u0259rtl\u0259rimiz haqq\u0131nda \u0259trafl\u0131 m\u0259lumat \xFC\xE7\xFCn")}{' '}
              <a href="#" onClick={(event) => { event.preventDefault(); onOpenLegal?.('privacy_policy'); }} style={{ color: 'var(--a-disclaimer-strong)', fontWeight: 700 }}>{tr("privacyscreen_buraya_klikleyin_c20d44", "buraya klikləyin")}</a>.
            </p>
          </motion.div>
        </div>
      </div>

      {/* Delete Account Dialog */}
      <Dialog open={showDeleteDialog} onOpenChange={setShowDeleteDialog}>
        <DialogContent className="a-scope rounded-[22px]">
          <DialogHeader>
            <DialogTitle className="flex items-center gap-2" style={{ color: 'var(--a-alert-ink)' }}>
              <AlertTriangle className="w-5 h-5" />
              {tr("privacyscreen_hesabi_silmek_6d444c", "Hesab\u0131 Silm\u0259k")}
            </DialogTitle>
            <DialogDescription className="text-start">
              {tr("privacyscreen_bu_emeliyyat_geri_qaytarila_bi_fdaca8", "Bu \u0259m\u0259liyyat geri qaytar\u0131la bilm\u0259z. B\xFCt\xFCn m\u0259lumatlar\u0131n\u0131z, o c\xFCml\u0259d\u0259n:")}
              <ul className="list-disc list-inside mt-2 space-y-1">
                <li>{tr("privacyscreen_profil_melumatlari_82c76c", "Profil məlumatları")}</li>
                <li>{tr("privacyscreen_gundelik_qeydler_285ea0", "Gündəlik qeydlər")}</li>
                <li>{tr("privacyscreen_gorusler_a729f1", "Görüşlər")}</li>
                <li>{tr("privacyscreen_bildirisler_54eb88", "Bildirişlər")}</li>
              </ul>
              {tr("privacyscreen_birdefelik_silinecek_d977cc", "bird\u0259f\u0259lik silin\u0259c\u0259k.")}
            </DialogDescription>
          </DialogHeader>
          <div className="flex gap-3 mt-4">
            <Button variant="outline" onClick={() => setShowDeleteDialog(false)} className="flex-1 rounded-full">
              {tr("privacyscreen_legv_et_b5e49c", "L\u0259\u011Fv et")}
            </Button>
            <Button
              variant="destructive"
              onClick={handleDeleteAccount}
              className="flex-1 rounded-full"
              disabled={deleting}>

              {deleting ? 'Silinir...' : tr("privacyscreen_beli_sil_fd44c5", "B\u0259li, Sil")}
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </div>);

};

export default PrivacyScreen;
