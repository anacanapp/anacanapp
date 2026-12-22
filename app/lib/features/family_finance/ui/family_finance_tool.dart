// Ported from: the "Ailə maliyyəsi" v4 prototype (index.v4.html + money.js: screens hub, money, add, limits, goals,
//              bills, report, mod, read / quiz, done, tools, tool, gloss; the click handlers `moneyClick` and the
//              document click / input listeners)
//
// The family finance section, opened from the Tools hub (`family-finance`). One tool page with the prototype's inner
// screens; Android back walks the prototype's back targets (`top(title, to)`) and leaves the tool from the section
// hub. Not ported: the partner dashboard ("Tərəfdaş paneli": aggregate numbers for a sponsor, all sample figures;
// it is not a user screen).
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../shell/nav/shell_controller.dart' show backDispatcherProvider, scrollMemoryProvider;
import '../../../shell/nav/back_button.dart' show BackLayer;
import '../../settings/ui/settings_ui.dart' show cssUpper;
import '../../tools/hub/fold_text.dart' show foldText;
import '../../tools/v4_common/v4_tool.dart';
import '../data/family_finance_store.dart';
import '../data/ff_content.dart';
import '../domain/calculators.dart';
import '../domain/money.dart';
import '../ff_copy.dart';
import 'ff_widgets.dart';

part 'ff_money_screens.dart';
part 'ff_learn_screens.dart';
part 'ff_calc_screens.dart';

/// Inner screens (`S.screen`).
enum FfScreen { hub, money, add, limits, goals, bills, report, mod, read, done, tools, tool, gloss }

/// The calculators' tile look (`T[id].i / c / k`).
({String icon, Color tint, Color ink}) ffCalcLook(String id) => switch (id) {
      'budget' => (icon: 'wallet', tint: V4.pinkTint, ink: const V4Color(0xFFB1275B, Color(0xFFFF9EC0))),
      'baby' => (icon: 'baby', tint: V4.pinkTint, ink: const V4Color(0xFFB1275B, Color(0xFFFF9EC0))),
      'emerg' => (icon: 'umbrella', tint: V4.lavTint, ink: V4.lavInk),
      'goal' => (icon: 'target', tint: V4.greenTint, ink: V4.greenInk),
      'grow' => (icon: 'chart', tint: V4.greenTint, ink: V4.greenInk),
      'inst' => (icon: 'card', tint: const V4Color(0xFFE0F3F1, Color(0xFF1A3230)), ink: const V4Color(0xFF1E6E66, Color(0xFF86D6CC))),
      'price' => (icon: 'calc', tint: V4.amberTint, ink: V4.amberInk),
      _ => (icon: 'shield', tint: V4.blueTint, ink: V4.blueInk),
    };

/// `T[id].n`.
String ffCalcName(String id) => switch (id) {
      'budget' => ffText('ff_calc_budget', 'Büdcə planı'),
      'baby' => ffText('ff_calc_baby', 'Körpə xərcləri'),
      'emerg' => ffText('ff_calc_emerg', 'Ehtiyat fondu'),
      'goal' => ffText('ff_calc_goal', 'Yığım hədəfi'),
      'grow' => ffText('ff_calc_grow', 'Yığımın böyüməsi'),
      'inst' => ffText('ff_calc_inst', 'Taksit hesablayıcısı'),
      'price' => ffText('ff_calc_price', 'Qiymət hesablayıcısı'),
      _ => ffText('ff_calc_sec', 'Kart təhlükəsizliyi yoxlaması'),
    };

/// `T[id].d`.
String ffCalcDescription(String id) => switch (id) {
      'budget' => ffText('ff_calc_budget_d', 'Gəliri və xərcləri yazın, qalan məbləği görün.'),
      'baby' => ffText('ff_calc_baby_d', 'Aylıq körpə xərclərini kateqoriyalar üzrə planlayın.'),
      'emerg' => ffText('ff_calc_emerg_d', 'Neçə aylıq əsas xərci ehtiyatda saxlamaq istədiyinizi seçin.'),
      'goal' => ffText('ff_calc_goal_d', 'Hədəf məbləğə çatmaq üçün ayda nə qədər ayırmaq lazımdır?'),
      'grow' => ffText('ff_calc_grow_d', 'Aylıq kiçik məbləğ illər ərzində necə böyüyür?'),
      'inst' => ffText('ff_calc_inst_d', 'Aylıq ödənişi və əlavə ödənilən məbləği görün.'),
      'price' => ffText('ff_calc_price_d', 'Ev biznesində bir məhsulun qiymətini hesablayın.'),
      _ => ffText('ff_calc_sec_d', '8 sual: vərdişləriniz nə qədər təhlükəsizdir?'),
    };

class FamilyFinanceTool extends ConsumerStatefulWidget {
  const FamilyFinanceTool({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<FamilyFinanceTool> createState() => _FfToolState();
}

class _FfToolState extends ConsumerState<FamilyFinanceTool> {
  FfScreen _screen = FfScreen.hub;
  int _mod = 0, _les = 0, _pg = 0;
  String _tool = 'budget';

  // Money form state (`S.cat`, `S.bk`, `S.bc`).
  String _cat = 'erzaq', _bk = 'bill', _bc = 'ev';
  String? _addDate;

  // Calculator inputs (`V`, session only) and the card-safety answers (`SECA`).
  late final Map<String, String> _v = {...kFfCalcDefaults, 'gN': ffText('ff_gname_bagca', 'Bağça')};
  final List<bool?> _sec = List<bool?>.filled(8, null);

  final Map<String, TextEditingController> _ctl = {};
  VoidCallback? _releaseBack;

  TextEditingController _c(String key, [String initial = '']) => _ctl.putIfAbsent(key, () => TextEditingController(text: initial));

  FamilyFinanceStore get _store => ref.read(familyFinanceStoreProvider.notifier);
  DateTime get _now => ref.read(familyFinanceClockProvider)();
  bool get _sponsor => ref.read(familyFinanceSponsorSlotsProvider);

  @override
  void initState() {
    super.initState();
    _releaseBack = ref.read(backDispatcherProvider).push(() {
      _back();
      return true;
    }, BackLayer.screen);
  }

  @override
  void dispose() {
    _releaseBack?.call();
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ── navigation ──

  /// The prototype's back target of each screen (`top(title, to)`).
  FfScreen? get _backTarget => switch (_screen) {
        FfScreen.hub => null,
        FfScreen.add || FfScreen.limits || FfScreen.goals || FfScreen.bills || FfScreen.report => FfScreen.money,
        FfScreen.read || FfScreen.done => FfScreen.mod,
        FfScreen.tool => FfScreen.tools,
        _ => FfScreen.hub,
      };

  void _back() {
    final to = _backTarget;
    if (to == null) {
      widget.onBack();
    } else {
      _go(to);
    }
  }

  void _go(FfScreen to) {
    if (to == FfScreen.limits) _syncLimitFields();
    if (to == FfScreen.add) {
      _c('ax').clear();
      _c('an').clear();
      _addDate = null;
    }
    setState(() => _screen = to);
    ref.read(scrollMemoryProvider).scrollToTop();
  }

  void _openModule(int i) {
    _mod = i;
    _go(FfScreen.mod);
  }

  void _openLesson(int i) {
    _les = i;
    _pg = 0;
    _go(FfScreen.read);
  }

  void _openTool(String id) {
    _tool = id;
    _store.markToolUsed(id);
    _go(FfScreen.tool);
  }

  void _set(VoidCallback f) => setState(f);

  void _toast(String text) {
    AToastHost.of(context).message(text);
  }

  // ── shared chrome ──

  Widget _page({required String title, required List<Widget> children}) => V4ToolPage(children: [
        V4ToolTop(
          title: title,
          eyebrow: _screen == FfScreen.hub ? null : ffText('ff_title', 'Ailə maliyyəsi'),
          onBack: _back,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          // Transparent Material: the text fields need one above them (the tool body sits on the shell background).
          child: Material(
            type: MaterialType.transparency,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ]);

  Widget _calcTile(String id, {double? width}) {
    final look = ffCalcLook(id);
    return FfTile(
      key: ValueKey('ff-tile-$id'),
      icon: look.icon,
      tint: look.tint,
      ink: look.ink,
      label: ffCalcName(id),
      width: width,
      onTap: () => _openTool(id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(familyFinanceStoreProvider);
    ref.watch(familyFinanceSponsorSlotsProvider);
    final now = _now;
    return KeyedSubtree(
      key: ValueKey('ff-screen-${_screen.name}'),
      child: switch (_screen) {
        FfScreen.hub => _hub(st, now),
        FfScreen.money => _moneyScreen(st.money, now),
        FfScreen.add => _addScreen(st.money, now),
        FfScreen.limits => _limitsScreen(st.money),
        FfScreen.goals => _goalsScreen(st.money, now),
        FfScreen.bills => _billsScreen(st.money, now),
        FfScreen.report => _reportScreen(st.money, now),
        FfScreen.mod => _moduleScreen(st.progress),
        FfScreen.read => _readScreen(st.progress),
        FfScreen.done => _doneScreen(st.progress),
        FfScreen.tools => _toolsScreen(),
        FfScreen.tool => _toolScreen(),
        FfScreen.gloss => _glossScreen(),
      },
    );
  }
}

/// A number as typed in a field (`1500`, `12.5`, empty for 0).
String ffFieldText(double v) {
  if (v == 0) return '';
  return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

/// Keeps [foldText] reachable from the parts.
String _fold(String s) => foldText(s);

/// Copies [text] to the clipboard; false when the platform refuses.
Future<bool> _copy(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return false;
  }
}
