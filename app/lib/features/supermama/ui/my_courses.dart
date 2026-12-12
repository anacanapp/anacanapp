// Ported from: src/components/supermama/MyCourses.tsx
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../supermama_providers.dart';
import 'hub.dart' show SmCourseRow;
import 'sm_ui.dart';
import 'supermama_tool.dart';

class SupermamaMyCourses extends ConsumerWidget {
  const SupermamaMyCourses({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final mine = ref.watch(supermamaMyCoursesQuery(sm.language));
    if (mine.isPending) return const SmCard(child: SizedBox(height: 120));
    if (mine.isError) return SmCard(child: SmMessage(t.error(mine.error), ok: false));
    final courses = mine.data ?? const [];
    return SmWrap(children: [
      if (courses.isEmpty) SmCard(child: SmSmall(t('no_my_courses'))),
      for (final c in courses) SmCourseRow(course: c, onOpen: () => sm.go(SmCourseView(c.id))),
    ]);
  }
}
