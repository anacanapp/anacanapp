// Ported from: (v4 golden of the postpartum exercises list, design artboard Masqlar.dc.html, 390×844 light az)
import 'package:anacan/features/tools/exercises/exercises.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../health_support/health_harness.dart';
import '../v4_common/v4_golden_harness.dart';

Map<String, dynamic> _ex(String id, String name, String icon, String desc, int min, int kcal, String level) => {
      'id': id,
      'name': name,
      'duration_minutes': min,
      'calories': kcal,
      'level': level,
      'trimester': <int>[],
      'icon': icon,
      'description': desc,
      'steps': ['Bir', 'İki'],
      'is_postpartum': true,
      'postpartum_week_start': 0,
      'postpartum_week_end': null,
      'is_active': true,
      'sort_order': 1,
    };

void main() {
  testWidgets('golden: postpartum exercises list (Masqlar)', (tester) async {
    final birth = DateTime.now().subtract(const Duration(days: 58));
    final h = HealthHarness(user: {'lifeStage': 'mommy', 'babyBirthDate': birth.toIso8601String()}, tables: {
      'exercises': [
        _ex('kegel', 'Kegel məşqləri', '🧘', 'Çanaq dibi əzələlərini gücləndirir', 5, 10, 'easy'),
        _ex('walk', 'Gəzinti', '🚶', 'Ürək-damar sağlamlığı üçün', 20, 80, 'easy'),
        _ex('swim', 'Üzgüçülük', '🏊', 'Bütün bədən üçün yumşaq məşq', 30, 150, 'medium'),
      ],
    });
    await pumpV4Tool(tester, Exercises(onBack: () {}), overrides: h.overrides);
    await settle(tester);
    await expectV4Golden(tester, 'v4_exercises');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(days: 8));
  });
}
