// Backend address for super.anacan.az (CRM and website widget). No SDK import here, so the small widget bundle
// does not pull in supabase-js.
export const CRM_MANAGED_ORIGINS = ['https://api.anacan.az', 'https://gcp.anacan.az'];

export function crmBackendConfig(env: Record<string, string | boolean | undefined>): { url: string; key: string } {
  const url = env.VITE_SUPABASE_URL, key = env.VITE_SUPABASE_PUBLISHABLE_KEY;
  if (typeof url !== 'string' || !CRM_MANAGED_ORIGINS.includes(url) || typeof key !== 'string' || !key.trim()) {
    throw new Error('SUPERMAMA_CRM_MANAGED_CONFIGURATION_REQUIRED');
  }
  return { url, key };
}

export const crmStorageKey = (url: string) => `anacan-supermama-crm-auth-v1:${new URL(url).hostname}`;

export function functionsUrl(name: string, env: Record<string, string | boolean | undefined> = import.meta.env): string {
  return `${crmBackendConfig(env).url}/functions/v1/${name}`;
}
