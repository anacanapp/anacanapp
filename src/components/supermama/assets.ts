// Supermama's own photos and logo (from the partner, compressed). Service images are matched by image_key.
import logo from '@/supermama/assets/sm-logo.webp';
import mark from '@/supermama/assets/sm-mark.png';
import yoqa from '@/supermama/assets/svc-yoqa-pilates.webp';
import fitnes from '@/supermama/assets/svc-fitnes.webp';
import masaj from '@/supermama/assets/svc-masaj.webp';
import emizdirme from '@/supermama/assets/svc-emizdirme.webp';
import berpa from '@/supermama/assets/svc-dogusdan-sonra-berpa.webp';
import psixoloji from '@/supermama/assets/svc-psixoloji-destek.webp';
import muhazireler from '@/supermama/assets/svc-muhazireler.webp';
import group from '@/supermama/assets/real-group.webp';
import postnatal from '@/supermama/assets/real-postnatal.webp';
import lecture from '@/supermama/assets/real-lecture.webp';

export const SM_LOGO = logo;
export const SM_MARK = mark;
export const SM_PHOTOS = { group, postnatal, lecture };

const SERVICE_IMAGES: Record<string, string> = {
  'yoqa-pilates': yoqa, fitnes, masaj, emizdirme, 'dogusdan-sonra-berpa': berpa, 'psixoloji-destek': psixoloji, muhazireler,
};

export function smImage(key: string | null | undefined, url?: string | null): string {
  if (url && /^https:\/\//.test(url)) return url;
  return (key && SERVICE_IMAGES[key]) || group;
}
