// The app's Supermama client: the shared API bound to the main session, and the flags hook.
import { useQuery } from '@tanstack/react-query';
import { supabase } from '@/integrations/supabase/client';
import { createSupermamaApi, type SmClient } from './api';
import { SUPERMAMA_FLAGS_OFF, type SupermamaFlags } from './flags';

export const smApi = createSupermamaApi(supabase as unknown as SmClient);

export const SUPERMAMA_FLAGS_QUERY = ['supermama', 'flags'] as const;

/** Flags from the server; everything off while loading, on error or when signed out. */
export function useSupermamaFlags(): SupermamaFlags {
  const { data } = useQuery({
    queryKey: SUPERMAMA_FLAGS_QUERY,
    queryFn: () => smApi.flags(),
    staleTime: 5 * 60_000,
    retry: 1,
    meta: { persist: false },
  });
  return data ?? SUPERMAMA_FLAGS_OFF;
}
