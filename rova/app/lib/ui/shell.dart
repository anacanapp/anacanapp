import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'calendar_screen.dart';
import 'chat_screen.dart';
import 'finance_screen.dart';
import 'more_screen.dart';
import 'today_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_ShellState>()?.select(tab);
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  final _keys = List.generate(5, (_) => GlobalKey<NavigatorState>());

  void select(int i) {
    if (i == index) {
      _keys[i].currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => index = i);
  }

  static const _tabs = [
    (Icons.wb_sunny_outlined, Icons.wb_sunny, 'Bu gün'),
    (Icons.calendar_today_outlined, Icons.calendar_today, 'Təqvim'),
    (null, null, 'Rova'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'Maliyyə'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Daha çox'),
  ];

  Widget _root(int i) => switch (i) {
        0 => const TodayScreen(),
        1 => const CalendarScreen(),
        2 => const ChatScreen(),
        3 => const FinanceScreen(),
        _ => const MoreScreen(),
      };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = _keys[index].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (index != 0) {
          setState(() => index = 0);
        }
      },
      child: Scaffold(
        backgroundColor: RC.sheet,
        extendBody: true,
        body: IndexedStack(
          index: index,
          children: [
            for (var i = 0; i < 5; i++)
              Navigator(
                key: _keys[i],
                onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _root(i)),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: RC.ink,
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: index == i,
                    label: _tabs[i].$3,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(26),
                      onTap: () => select(i),
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: index == i ? Colors.white : Colors.transparent, shape: BoxShape.circle),
                          child: Center(
                            child: i == 2
                                ? _RovaGlyph(active: index == i)
                                : Icon(index == i ? _tabs[i].$2 : _tabs[i].$1, size: 21, color: index == i ? RC.ink : Colors.white70),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RovaGlyph extends StatelessWidget {
  const _RovaGlyph({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size.square(22), painter: _P(active ? RC.ink : Colors.white70));
}

class _P extends CustomPainter {
  _P(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final p = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(4 * s, 21 * s)
        ..lineTo(4 * s, 11 * s)
        ..arcToPoint(Offset(20 * s, 11 * s), radius: Radius.circular(8 * s))
        ..lineTo(20 * s, 21 * s)
        ..moveTo(9 * s, 21 * s)
        ..lineTo(9 * s, 15 * s)
        ..arcToPoint(Offset(15 * s, 15 * s), radius: Radius.circular(3 * s))
        ..lineTo(15 * s, 21 * s)
        ..moveTo(3 * s, 21 * s)
        ..lineTo(21 * s, 21 * s),
      p,
    );
  }

  @override
  bool shouldRepaint(_P o) => o.c != c;
}
