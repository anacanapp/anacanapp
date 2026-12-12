import type az from './az.json';
import { createFeatureText } from '@/lib/feature-text';

// Supermama copy: az, ru and en; every other app language falls back to English (then Azerbaijani).
export type SupermamaText = typeof az;

const text = createFeatureText<SupermamaText>(import.meta.glob<{ default: SupermamaText }>('./*.json'));
export const loadSupermamaText = text.load;
export const useSupermamaText = text.useText;
