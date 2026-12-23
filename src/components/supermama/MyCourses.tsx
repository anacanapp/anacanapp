import { useQuery } from '@tanstack/react-query';
import { smApi } from '@/lib/supermama/app';
import { CourseRow } from './Hub';
import { smErrorText, useSm } from './SupermamaTool';

export default function MyCourses() {
  const { t, language, go } = useSm();
  const mine = useQuery({ queryKey: ['supermama', 'my-courses', language], queryFn: () => smApi.myCourses(language), staleTime: 15_000, meta: { persist: false } });
  if (mine.isLoading) return <div className="sm-card" aria-busy="true" style={{ minHeight: 120 }} />;
  if (mine.isError) return <div className="sm-card"><p className="sm-error">{smErrorText(t, mine.error)}</p></div>;
  const courses = mine.data ?? [];
  return (
    <div className="sm-wrap">
      {!courses.length && <div className="sm-card"><p className="sm-small">{t.no_my_courses}</p></div>}
      {courses.map((c) => <CourseRow key={c.id} course={c} language={language} onOpen={() => go({ name: 'course', courseId: c.id })} />)}
    </div>
  );
}
