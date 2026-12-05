// Ported from: src/components/CountrySelect.tsx
//
// Searchable country picker: a trigger button and a bottom-aligned modal list (flags from countries.json,
// English names, search on name or ISO code).
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../data/countries.g.dart';
import '../widgets/entry_widgets.dart';

/// `filtered`: name or ISO-2 contains the trimmed, lower-cased query.
List<(String, String)> filterCountrySelect(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return kCountryRows;
  return [for (final c in kCountryRows) if (c.$2.toLowerCase().contains(q) || c.$1.toLowerCase().contains(q)) c];
}

String? countryName(String? iso) {
  if (iso == null) return null;
  for (final c in kCountryRows) {
    if (c.$1 == iso) return c.$2;
  }
  return null;
}

/// Trigger look: `a-input w-full flex items-center gap-2` (default) or the AuthScreen field classes.
enum CountryTriggerStyle { aInput, authField }

class CountrySelect extends StatelessWidget {
  const CountrySelect({
    super.key,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.triggerStyle = CountryTriggerStyle.aInput,
  });

  final String? value;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final CountryTriggerStyle triggerStyle;

  String get _placeholder => placeholder ?? tr('countryselect_olke_secin', 'Ölkə seçin');

  Future<void> _open(BuildContext context) async {
    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: _placeholder,
      barrierColor: const Color(0x80000000), // bg-black/50
      transitionDuration: animationsDisabled(context) ? Duration.zero : const Duration(milliseconds: 300),
      transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
      pageBuilder: (dialogContext, _, _) => Theme(
        data: Theme.of(context),
        child: Directionality(
          textDirection: Directionality.of(context),
          child: _CountryPickerSheet(value: value, title: _placeholder),
        ),
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final name = countryName(value);
    final auth = triggerStyle == CountryTriggerStyle.authField;
    final textStyle = AV4.text(15, height: 1.25);
    final content = Row(children: [
      Expanded(
        child: name != null
            ? Row(children: [
                Container(
                  width: 24,
                  height: 16,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: a.line)),
                  child: Image.asset(flagAsset(value!), fit: BoxFit.cover),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: textStyle.copyWith(color: a.ink, fontWeight: FontWeight.w500)),
                ),
              ])
            : Text(_placeholder, style: textStyle.copyWith(color: AV4.placeholder(context))),
      ),
      const SizedBox(width: 8),
      AIcon(AIcons.chevronDown, size: 18, color: a.inkSoft),
    ]);
    return GestureDetector(
      key: const ValueKey('country-select-trigger'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: Semantics(
        button: true,
        label: name ?? _placeholder,
        child: auth
            // Inside the auth card: the soft-fill field of [EntryField] (the caller draws the globe icon at start 18).
            ? Container(
                height: 56,
                padding: const EdgeInsetsDirectional.only(start: 46, end: 16),
                decoration: EntryField.decoration(context),
                child: content,
              )
            // On the page: white pill, height 56, no border.
            : Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: a.cardShadow),
                child: content,
              ),
      ),
    );
  }
}

class _CountryPickerSheet extends StatefulWidget {
  const _CountryPickerSheet({required this.value, required this.title});
  final String? value;
  final String title;

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final list = filterCountrySelect(_query);
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom > 0;
    return AScope(
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16 + mq.padding.top, 16, 16 + (keyboard ? 0 : mq.padding.bottom)),
            child: MotionIn(
              offset: const Offset(0, 40),
              spring: ASprings.spring(damping: 26),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 400, maxHeight: mq.size.height * 0.7),
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: a.cardShadow),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
                        child: Column(children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(children: [
                              Expanded(
                                child: Text(widget.title,
                                    style: AV4.text(18, weight: FontWeight.w600, ls: -0.01, color: a.ink, height: 1.25)),
                              ),
                              Semantics(
                                button: true,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => Navigator.of(context).pop(),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), shape: BoxShape.circle),
                                    child: AIcon(AIcons.x, size: 16, color: a.ink),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                          Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: EntryField.decoration(context),
                            child: Row(children: [
                              AIcon(AIcons.search, size: 18, color: a.inkSoft),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('country-select-search'),
                                  autofocus: true,
                                  onChanged: (v) => setState(() => _query = v),
                                  style: AV4.text(15, color: a.ink, height: 1.25),
                                  cursorColor: a.coral,
                                  decoration: InputDecoration(
                                    isCollapsed: true,
                                    border: InputBorder.none,
                                    hintText: tr('countryselect_axtar', 'Axtar...'),
                                    hintStyle: AV4.text(15, color: AV4.placeholder(context), height: 1.25),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        ]),
                      ),
                      Container(height: 1, color: a.line),
                      Flexible(
                        child: list.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(22),
                                child: Text(tr('countryselect_tapilmadi', 'Ölkə tapılmadı'),
                                    textAlign: TextAlign.center, style: AV4.text(13.5, color: AV4.soft2(context))),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                padding: const EdgeInsets.all(8),
                                itemCount: list.length,
                                itemBuilder: (context, i) {
                                  final (iso, name) = list[i];
                                  final selected = widget.value == iso;
                                  return GestureDetector(
                                    key: ValueKey('country-option-$iso'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => Navigator.of(context).pop(iso),
                                    child: Semantics(
                                      selected: selected,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                        decoration: BoxDecoration(
                                          color: selected ? a.coralSoft : null,
                                          borderRadius: BorderRadius.circular(18),
                                        ),
                                        child: Row(children: [
                                          Container(
                                            width: 28,
                                            height: 20,
                                            clipBehavior: Clip.antiAlias,
                                            decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(5), border: Border.all(color: a.line)),
                                            child: Image.asset(flagAsset(iso), fit: BoxFit.cover),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AV4.text(15,
                                                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                                                    color: selected ? a.coralText : a.ink)),
                                          ),
                                          if (selected) ...[
                                            const SizedBox(width: 12),
                                            AIcon(AIcons.check, size: 18, strokeWidth: 2.2, color: a.coral),
                                          ],
                                        ]),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
