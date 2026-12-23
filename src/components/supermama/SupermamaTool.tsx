// Supermama partner page (ToolsHub virtual tool 'supermama'). Every section follows its own flag; the server checks the
// same flags again, so a hidden button is never the only guard.
import { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useUserStore } from '@/store/userStore';
import { useSupermamaText, type SupermamaText } from '@/data/supermama';
import { smApi, SUPERMAMA_FLAGS_QUERY } from '@/lib/supermama/app';
import { hubVisible } from '@/lib/supermama/flags';
import { SmError, type SmCatalog } from '@/lib/supermama/api';
import { fill } from '@/lib/feature-text';
import { ToolEmpty, ToolHeader, ToolLoading, ToolPage } from '../tools/anacan/ToolKit';
import Hub from './Hub';
import RequestForm from './RequestForm';
import CoursePage from './CoursePage';
import MyCourses from './MyCourses';
import AskExpert from './AskExpert';
import { SM_MARK } from './assets';
import './supermama.css';

export type SmView =
  | { name: 'hub' }
  | { name: 'request'; serviceId?: string | null }
  | { name: 'course'; courseId: string }
  | { name: 'my-courses' }
  | { name: 'ask' };

interface SmContextValue { t: SupermamaText; language: string; catalog: SmCatalog; go: (view: SmView) => void; reload: () => void }
const SmContext = createContext<SmContextValue | null>(null);
export function useSm(): SmContextValue {
  const value = useContext(SmContext);
  if (!value) throw new Error('useSm outside SupermamaTool');
  return value;
}

/** Message for a server refusal code (SmError.code), with a generic fallback. */
export function smErrorText(t: SupermamaText, error: unknown): string {
  const code = error instanceof SmError ? error.code : '';
  const key = `err_${code}` as keyof SupermamaText;
  return (t[key] as string | undefined) ?? t.err_generic;
}

export const fmt = fill;

export default function SupermamaTool({ onBack, initialCourseId = null }: { onBack: () => void; initialCourseId?: string | null }) {
  const language = useUserStore((s) => s.language);
  const t = useSupermamaText(language);
  const queryClient = useQueryClient();
  const [stack, setStack] = useState<SmView[]>(() => initialCourseId ? [{ name: 'hub' }, { name: 'course', courseId: initialCourseId }] : [{ name: 'hub' }]);
  const view = stack[stack.length - 1];
  const catalog = useQuery({ queryKey: ['supermama', 'catalog', language], queryFn: () => smApi.catalog(language), staleTime: 60_000, meta: { persist: false } });

  // The catalogue answer carries the current flags; keep the shared flags query in step with it.
  useEffect(() => {
    if (catalog.data?.flags) queryClient.setQueryData(SUPERMAMA_FLAGS_QUERY, catalog.data.flags);
  }, [catalog.data, queryClient]);

  const go = useCallback((next: SmView) => setStack((s) => [...s, next]), []);
  const back = useCallback(() => { if (stack.length > 1) setStack((s) => s.slice(0, -1)); else onBack(); }, [stack.length, onBack]);
  const reload = useCallback(() => { void queryClient.invalidateQueries({ queryKey: ['supermama'] }); }, [queryClient]);

  if (!t || catalog.isLoading) return <ToolLoading />;
  if (catalog.isError || !catalog.data) {
    return (
      <ToolPage>
        <ToolHeader title={t.tool_name} onBack={onBack} />
        <ToolEmpty icon={<img src={SM_MARK} alt="" width={22} />} title={t.loading_error} action={<button type="button" className="sm-btn soft" onClick={() => void catalog.refetch()}>{t.retry}</button>} />
      </ToolPage>
    );
  }
  const data = catalog.data;
  if (!data.enabled || !data.flags || !hubVisible(data.flags)) {
    return (
      <ToolPage>
        <ToolHeader title={t.tool_name} onBack={onBack} />
        <ToolEmpty icon={<img src={SM_MARK} alt="" width={22} />} title={t.off} />
      </ToolPage>
    );
  }
  const title = view.name === 'request' ? t.request_title : view.name === 'my-courses' ? t.my_courses : view.name === 'ask' ? t.ask : t.tool_name;
  return (
    <SmContext.Provider value={{ t, language, catalog: data, go, reload }}>
      <ToolPage>
        <ToolHeader title={title} eyebrow={view.name === 'hub' ? t.partner : undefined} onBack={back} />
        {view.name === 'hub' && <Hub />}
        {view.name === 'request' && <RequestForm serviceId={view.serviceId ?? null} onDone={back} />}
        {view.name === 'course' && <CoursePage courseId={view.courseId} />}
        {view.name === 'my-courses' && <MyCourses />}
        {view.name === 'ask' && <AskExpert />}
      </ToolPage>
    </SmContext.Provider>
  );
}
