import type az from './az.json';
import { createFeatureText } from '@/lib/feature-text';

export type CorporateText = typeof az;

const text = createFeatureText<CorporateText>(import.meta.glob<{ default: CorporateText }>('./*.json'));
export const loadCorporateText = text.load;
export const useCorporateText = text.useText;
