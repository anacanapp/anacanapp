// Ported from: src/components/supermama/SupermamaTool.tsx
//
// Supermama partner page (Tools tile `supermama`). Every section follows its own flag; the server checks the same
// flags again, so a hidden button is never the only guard. The page keeps its own small view stack (hub → request /
// course / my courses / ask), like the React tool.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/cache/cache.dart';
import '../../../shell/nav/back_button.dart' show BackLayer;
import '../../../shell/nav/shell_controller.dart' show backDispatcherProvider;
import '../../tools/kit/kit.dart';
import '../data/api.dart';
import '../data/flags.dart';
import '../supermama_providers.dart';
import 'ask_expert.dart';
import 'calendar.dart';
import 'course_page.dart';
import 'hub.dart';
import 'my_courses.dart';
import 'request_form.dart';
import 'sm_ui.dart';

/// `SmView`.
sealed class SmView {
  const SmView();
}

class SmHubView extends SmView {
  const SmHubView();
}

class SmRequestView extends SmView {
  const SmRequestView([this.serviceId]);
  final String? serviceId;
}

class SmCourseView extends SmView {
  const SmCourseView(this.courseId);
  final String courseId;
}

class SmMyCoursesView extends SmView {
  const SmMyCoursesView();
}

class SmAskView extends SmView {
  const SmAskView();
}

/// The week calendar of studio classes (concept "Dərs təqvimi").
class SmCalendarView extends SmView {
  const SmCalendarView();
}

/// `SmContext` (`useSm()`): copy, language, catalogue and navigation for the sections.
class SmScope extends InheritedWidget {
  const SmScope({super.key, required this.t, required this.catalog, required this.go, required this.reload, required super.child});
  final SmText t;
  final SmCatalog catalog;
  final void Function(SmView view) go;
  final VoidCallback reload;

  String get language => t.language;
  SupermamaFlags get flags => catalog.flags ?? SupermamaFlags.off;

  static SmScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SmScope>();
    assert(scope != null, 'SmScope outside SupermamaTool');
    return scope!;
  }

  @override
  bool updateShouldNotify(SmScope old) => old.t.language != t.language || old.catalog != catalog;
}

class SupermamaTool extends ConsumerStatefulWidget {
  const SupermamaTool({super.key, required this.onBack, this.initialCourseId});
  final VoidCallback onBack;
  final String? initialCourseId;

  @override
  ConsumerState<SupermamaTool> createState() => _SupermamaToolState();
}

class _SupermamaToolState extends ConsumerState<SupermamaTool> {
  late List<SmView> _stack = widget.initialCourseId != null ? [const SmHubView(), SmCourseView(widget.initialCourseId!)] : [const SmHubView()];
  VoidCallback? _unregisterBack;

  @override
  void initState() {
    super.initState();
    // Android back walks the page's own stack first (React leaves this to the tool's back button).
    _unregisterBack = ref.read(backDispatcherProvider).push(() {
      if (_stack.length <= 1 || !mounted) return false;
      setState(() => _stack = _stack.sublist(0, _stack.length - 1));
      return true;
    }, BackLayer.screen);
  }

  @override
  void dispose() {
    _unregisterBack?.call();
    super.dispose();
  }

  void _go(SmView view) => setState(() => _stack = [..._stack, view]);

  void _back() {
    if (_stack.length > 1) {
      setState(() => _stack = _stack.sublist(0, _stack.length - 1));
    } else {
      widget.onBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(smTextProvider);
    final query = ref.watch(supermamaCatalogQuery(t.language));
    // The catalogue answer carries the current flags; keep the shared flags query in step with it.
    ref.listen(supermamaCatalogQuery(t.language), (_, next) {
      final flags = next.data?.flags;
      if (flags != null) ref.read(queryClientProvider).setQueryDataValue(kSupermamaFlagsKey, flags);
    });

    if (query.isPending) return const ToolLoading();
    final data = query.data;
    if (query.isError || data == null) {
      return ToolPage(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          ToolHeader(title: t('tool_name'), onBack: widget.onBack),
          ToolEmpty(
            icon: Image.asset(kSmMark, width: 22),
            title: t('loading_error'),
            action: SmButton(label: t('retry'), soft: true, onTap: () => ref.read(supermamaCatalogQuery(t.language).notifier).refetch()),
          ),
        ]),
      );
    }
    final flags = data.flags;
    if (!data.enabled || flags == null || !supermamaHubVisible(flags)) {
      return ToolPage(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          ToolHeader(title: t('tool_name'), onBack: widget.onBack),
          ToolEmpty(key: const ValueKey('sm-off'), icon: Image.asset(kSmMark, width: 22), title: t('off')),
        ]),
      );
    }

    final view = _stack.last;
    String? serviceTitle(String? id) => data.services.where((s) => s.id == id).firstOrNull?.title;
    String? courseTitle(String id) => data.courses.where((c) => c.id == id).firstOrNull?.title;
    final (eyebrow, title) = switch (view) {
      SmHubView() => (t('partner'), t('tool_name')),
      SmRequestView(:final serviceId) => serviceTitle(serviceId) != null ? (t('eb_service'), serviceTitle(serviceId)!) : (t('tool_name'), t('request_title')),
      SmCourseView(:final courseId) => (t('eb_course'), courseTitle(courseId) ?? t('courses')),
      SmMyCoursesView() => (t('tool_name'), t('my_courses')),
      SmAskView() => (t('tool_name'), t('ask')),
      SmCalendarView() => (t('tool_name'), t('calendar_title')),
    };
    final body = switch (view) {
      SmHubView() => const SupermamaHub(),
      SmRequestView(:final serviceId) => SupermamaRequestForm(serviceId: serviceId, onDone: _back),
      SmCourseView(:final courseId) => SupermamaCoursePage(key: ValueKey('sm-course-$courseId'), courseId: courseId),
      SmMyCoursesView() => const SupermamaMyCourses(),
      SmAskView() => const SupermamaAskExpert(),
      SmCalendarView() => const SupermamaCalendar(),
    };
    return SmScope(
      t: t,
      catalog: data,
      go: _go,
      reload: () => invalidateSupermama(ref),
      child: ToolPage(
        key: ValueKey('sm-page-${_stack.length}-${view.runtimeType}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          ToolHeader(title: title, eyebrow: eyebrow, onBack: _back, actions: [SmLogoTile(label: t('tool_name'))]),
          body,
        ]),
      ),
    );
  }
}
