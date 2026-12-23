import { todayKey } from '@/lib/local-date';
import { supabase } from '@/integrations/supabase/client';

/** Tables the app could export from the device before export-my-data existed. */
const DEVICE_FALLBACK_TABLES = [
  'profiles', 'daily_logs', 'appointments', 'baby_growth', 'baby_logs', 'weight_entries',
  'cycle_history', 'kick_sessions', 'contractions', 'blood_sugar_logs', 'notifications',
] as const;

export interface PersonalDataExport {
  format: string;
  exported_at: string;
  [key: string]: unknown;
}

/**
 * Full export comes from the export-my-data edge function (server-side
 * inventory of every personal-data table and file). If that function is not
 * reachable, a smaller export is assembled on the device and marked partial.
 */
export async function fetchMyDataExport(userId: string): Promise<PersonalDataExport> {
  try {
    const { data, error } = await supabase.functions.invoke('export-my-data', { body: {} });
    if (!error && data && typeof data === 'object' && (data as { format?: unknown }).format) return data as PersonalDataExport;
  } catch {
    // fall through to the device export
  }
  const tables: Record<string, unknown[]> = {};
  for (const table of DEVICE_FALLBACK_TABLES) {
    try {
      const { data } = await supabase.from(table as never).select('*').eq('user_id', userId);
      if (data?.length) tables[table] = data;
    } catch {
      // skip tables this device cannot read
    }
  }
  return { format: 'anacan-personal-data-export-device-v1', partial: true, exported_at: new Date().toISOString(), tables };
}

export function downloadJson(data: unknown, filename: string): void {
  const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
}

export async function exportMyData(userId: string): Promise<PersonalDataExport> {
  const data = await fetchMyDataExport(userId);
  downloadJson(data, `anacan-data-${todayKey()}.json`);
  return data;
}
