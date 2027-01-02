import 'package:anacan/core/text/utf16_safe.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter_test/flutter_test.dart';

bool _wellFormed(String s) {
  for (var i = 0; i < s.length; i++) {
    final u = s.codeUnitAt(i);
    if (u >= 0xD800 && u <= 0xDBFF) {
      if (i + 1 >= s.length) return false;
      final n = s.codeUnitAt(i + 1);
      if (n < 0xDC00 || n > 0xDFFF) return false;
      i++;
    } else if (u >= 0xDC00 && u <= 0xDFFF) {
      return false;
    }
  }
  return true;
}

void main() {
  test('firstChar keeps a whole emoji', () {
    expect(firstChar('🌸Aysel'), '🌸');
    expect(firstChar('Aysel'), 'A');
    expect(firstChar(''), '');
    expect(firstChar(null), '');
  });

  test('safeSlice never splits a surrogate pair', () {
    const text = 'Salam 👶🏻 ana 🤰 və 💕💕💕';
    for (var s = 0; s <= text.length; s++) {
      for (var e = s; e <= text.length + 2; e++) {
        expect(_wellFormed(safeSlice(text, s, e)), isTrue, reason: '$s..$e');
      }
    }
    expect(safeSlice('ab', 0, 50), 'ab');
    expect(safeSlice('a💕', 0, 2), 'a');
  });

  test('wellFormed replaces lone surrogates', () {
    final broken = 'a${String.fromCharCode(0xD83D)}b';
    expect(_wellFormed(wellFormed(broken)), isTrue);
    expect(wellFormed('ok 💕'), 'ok 💕');
  });

  testWidgets('an emoji-first name renders as an avatar initial without a layout error', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: ClipOval(child: SizedBox(width: 40, height: 40, child: Center(child: Text(firstChar('💕Leyla'))))))));
    expect(tester.takeException(), isNull);
  });
}
