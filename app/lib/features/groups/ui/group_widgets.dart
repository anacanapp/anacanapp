// Ported from: the repeated bits of src/components/community/{ChatGroupsPanel,GroupChatScreen}.tsx (scope / people
//              chips, the bordered inputs, the public / private choice)
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../../design/design.dart';
import '../../chat/copy/chat_copy.dart' show groupTr;

/// `rounded-full px-4 py-2 text-xs font-semibold` (scope tabs) / `px-3 py-1.5 text-[11px]` (people tabs);
/// selected: `bg-primary text-primary-foreground`.
class GroupChip extends StatelessWidget {
  const GroupChip({super.key, required this.label, required this.selected, required this.onTap, this.tab = false, this.small = false});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool tab;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: !tab,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          // v4 chip: height 44 (34 small, inside dialogs), radius = h/2, 13px w600; selected coral + white.
          height: small ? 34 : 44,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: small ? 14 : 16),
          decoration: BoxDecoration(
            color: selected ? context.a.coral : (small ? AV4.fieldFill(context, inCard: true) : context.a.surface),
            borderRadius: BorderRadius.circular(small ? 17 : 22),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: V4.t(13, weight: FontWeight.w600, color: selected ? context.a.onCoral : (small ? context.a.inkSoft : context.a.ink), height: 1.2),
          ),
        ),
      ),
    );
  }
}

/// `<input>` / `<textarea>` with `rounded-xl border` (and the label as placeholder when [placeholder]).
class GroupTextField extends StatelessWidget {
  const GroupTextField({super.key, required this.controller, required this.label, required this.maxLength, this.multiline = false, this.placeholder = false});
  final TextEditingController controller;
  final String label;
  final int maxLength;
  final bool multiline;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final base = V4.t(15, color: context.a.ink, height: 20 / 15);
    // The `<input>` loses text-sm to keyboard.css on phones (16px, 20px line box); the textarea keeps it.
    final style = multiline ? base : phoneInputStyle(context, base, lineHeightPx: 20);
    return Semantics(
      label: label,
      textField: true,
      child: Container(
        // v4 in-card field: soft fill, 1px line, radius 22.
        padding: placeholder ? const EdgeInsets.symmetric(horizontal: 18, vertical: 14) : const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), border: Border.all(color: context.a.line), borderRadius: BorderRadius.circular(multiline ? 22 : 26)),
        child: Material(
          type: MaterialType.transparency,
          child: TextField(
            key: ValueKey('group-field:$label'),
            controller: controller,
            maxLength: maxLength,
            minLines: multiline ? 2 : 1,
            maxLines: multiline ? 4 : 1,
            style: style,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              counterText: '',
              hintText: placeholder ? label : null,
              hintStyle: style.copyWith(color: AV4.placeholder(context)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The public / private choice (`aria-pressed`, `border-primary bg-primary/10` when chosen), with its note.
class GroupVisibilityOption extends StatelessWidget {
  const GroupVisibilityOption({super.key, required this.selected, required this.public, required this.onTap, this.note = false});
  final bool selected;
  final bool public;
  final bool note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = groupTr(public ? 'group_public' : 'group_private');
    final noteText = groupTr(public ? 'group_public_note' : 'group_private_note');
    return Semantics(
      button: true,
      toggled: selected,
      label: note ? '$label $noteText' : label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? context.a.coralSoft : AV4.fieldFill(context, inCard: true),
            border: Border.all(color: selected ? context.a.coral : context.a.line, width: selected ? 1.5 : 1),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(crossAxisAlignment: note ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            if (note)
              Row(children: [
                AIcon(public ? AIcons.globe : AIcons.lockKeyhole, size: 16, color: selected ? context.a.coralText : context.a.ink),
                const SizedBox(width: 8),
                Flexible(child: Text(label, style: V4.t(14, weight: FontWeight.w600, color: context.a.ink, height: 1.4))),
              ])
            else
              Text(label, style: V4.t(14, weight: FontWeight.w600, color: selected ? context.a.coralText : context.a.ink, height: 1.4)),
            if (note) ...[
              const SizedBox(height: 4),
              Text(noteText, style: V4.t(12, color: context.a.inkSoft, height: 1.4)),
            ],
          ]),
        ),
      ),
    );
  }
}
