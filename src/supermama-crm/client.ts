// super.anacan.az has its own browser session: never import the consumer app's SDK singleton here.
// It talks only to the managed (Google) API, where the Supermama tables live.
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { quotaManagedStorage } from '@/lib/local-storage';
import { crmBackendConfig, crmStorageKey } from './config';

export { CRM_MANAGED_ORIGINS, crmBackendConfig, crmStorageKey, functionsUrl } from './config';

let client: SupabaseClient | undefined;
export function getCrmClient(): SupabaseClient {
  if (!client) {
    const config = crmBackendConfig(import.meta.env);
    client = createClient(config.url, config.key, {
      auth: { storageKey: crmStorageKey(config.url), persistSession: true, autoRefreshToken: true, detectSessionInUrl: false,
        storage: quotaManagedStorage(window.localStorage) },
    });
  }
  return client;
}
